`timescale 1ns / 1ps

// System test: flood telemetry terminal (firmware/flood_terminal.s) on the
// whole SoC, chip pins only -- spec docs/superpowers/specs/2026-09-25-flood-
// terminal-design.md. Drives the chip exactly as ./emu would and prints the
// complete ./emu command line for every self-contained emulator run ("EMU RUN").
// Wire order is [CMD][DATA][CRC_LO][CRC_HI]: ./emu sends multi-byte values
// least-significant byte first, so a command is -t4 0x{CRC16}{DATA}{CMD}.
// Register file (canvas instance name, same in stage3_top.v): x6 = t1 is the
// firmware's inter-byte timeout counter (S13a, S13c).
`define RF DUT.blk2832_43

module testbench();

    localparam integer CLK_NS  = 40;                       // 25 MHz
    localparam integer DIVISOR = 25_000_000 / 115_200;     // 217
    localparam real    BIT_NS  = DIVISOR * CLK_NS;         // 8680 ns
    localparam real    BYTE_NS = BIT_NS * 10;

    reg clk = 0, rst = 1;
    always #(CLK_NS / 2) clk = ~clk;

    reg  rx = 1'b1;
    wire tx;
    wire [7:0] pins_io;
    reg  button = 1'b0;                                    // P0: siren acknowledge
    assign pins_io[3:0] = {3'b000, button};

    top DUT (.clk_i(clk), .rst_i(rst), .rx_i(rx), .tx_o(tx), .pins_io(pins_io));

    integer checks = 0, errors = 0;

    task check(input cond, input [8*64-1:0] what, input [31:0] got, input [31:0] want);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("  [FAIL] t=%0t %0s: got 0x%0h, expected 0x%0h", $time, what, got, want);
            end
        end
    endtask

    // CCSDS CRC-16 (poly 0x1021, init 0xFFFF) over [c, d] -- the reference model
    function [15:0] crc16(input [7:0] c, input [7:0] d);
        integer i;
        reg [15:0] r;
        begin
            r = 16'hFFFF ^ {c, 8'h00};
            for (i = 0; i < 8; i = i + 1) r = r[15] ? ((r << 1) ^ 16'h1021) : (r << 1);
            r = r ^ {d, 8'h00};
            for (i = 0; i < 8; i = i + 1) r = r[15] ? ((r << 1) ^ 16'h1021) : (r << 1);
            crc16 = r;
        end
    endfunction

    task send_byte(input [7:0] b);
        integer k;
        begin
            rx = 1'b0; #(BIT_NS);
            for (k = 0; k < 8; k = k + 1) begin rx = b[k]; #(BIT_NS); end
            rx = 1'b1; #(BIT_NS);
        end
    endtask

    // One byte from tx_o; ok = 0 if no valid frame starts within wait_ns.
    task recv_byte(input real wait_ns, output [7:0] b, output ok);
        integer m;
        realtime t_end;
        reg st, sp;
        begin
            ok = 1'b0; b = 8'h00; t_end = $realtime + wait_ns;
            while (tx !== 1'b0 && $realtime < t_end) @(posedge clk);
            if (tx === 1'b0) begin
                #(BIT_NS / 2.0) st = tx;
                for (m = 0; m < 8; m = m + 1) begin #(BIT_NS) b[m] = tx; end
                #(BIT_NS) sp = tx;
                ok = (st === 1'b0) && (sp === 1'b1);
                #(BIT_NS / 2.0);
            end
        end
    endtask

    // n reply bytes, first byte most significant.
    task recv_reply(input integer n, output [31:0] v, output ok);
        integer i;
        reg [7:0] b;
        reg o;
        begin
            v = 0; ok = 1'b1;
            for (i = 0; i < n; i = i + 1) begin
                recv_byte(BYTE_NS * 40, b, o);
                ok = ok & o;
                v = (v << 8) | b;
            end
        end
    endtask

    // One ./emu step: send [c][d][CRC] (CRC's low bit flipped if bad_crc),
    // expect n reply bytes == want and, if check_o, P7-P4 == want_o[7:4].
    task step(input [7:0] c, input [7:0] d, input bad_crc, input integer n,
              input [31:0] want, input check_o, input [7:0] want_o, input [8*48-1:0] what);
        reg [15:0] crc;
        reg [31:0] v;
        reg ok;
        integer e0;
        begin
            e0 = errors;
            crc = crc16(c, d) ^ (bad_crc ? 16'h0001 : 16'h0000);
            fork
                begin send_byte(c); send_byte(d); send_byte(crc[7:0]); send_byte(crc[15:8]); end
                recv_reply(n, v, ok);
            join
            check(ok, what, ok, 1);
            check(v === want, what, v, want);
            repeat (200) @(posedge clk);
            if (check_o) check(pins_io[7:4] === want_o[7:4], what, pins_io[7:4], want_o[7:4]);
        end
    endtask

    // ---------------- ./emu runs (each: from reset, <= 8 reply bytes) ----
    // Uppercase hex with a fixed number of digits (Icarus prints %h lowercase)
    function string HX(input [31:0] v, input integer digits);
        integer i;
        reg [3:0] dg;
        string t;
        begin
            t = "";
            for (i = digits - 1; i >= 0; i = i - 1) begin
                dg = v[i*4 +: 4];
                t = {t, $sformatf("%c", (dg < 10) ? (8'd48 + dg) : (8'd55 + dg))};
            end
            HX = t;
        end
    endfunction

    string  emu_args, emu_name;
    integer emu_bytes, emu_err0;

    task emu_begin(input string name);
        begin
            do_reset;                                  // ./emu resets the FPGA first
            emu_name = name; emu_args = "-d 0xF0"; emu_bytes = 0; emu_err0 = errors;
        end
    endtask

    // One -t4 command (bad_crc: CRC low bit flipped) + its -r1/-r4 reply
    // (+ -o if check_o). want is in arrival order (first byte = MSB), as in
    // step(); ./emu puts the first byte in the LSB, so values are byte-swapped.
    task emu_cmd(input [7:0] c, input [7:0] d, input bad_crc, input integer n, input [31:0] want,
                 input check_o, input [7:0] want_o, input [8*48-1:0] what);
        reg [15:0] crc;
        begin
            step(c, d, bad_crc, n, want, check_o, want_o, what);
            crc = crc16(c, d) ^ (bad_crc ? 16'h0001 : 16'h0000);
            emu_args = {emu_args, " -t4 0x", HX({crc, d, c}, 8)};
            if (n == 1) emu_args = {emu_args, " -r1 0x", HX(want[7:0], 2)};
            else        emu_args = {emu_args, " -r4 0x", HX({want[7:0], want[15:8], want[23:16], want[31:24]}, 8)};
            if (check_o) emu_args = {emu_args, " -o 0x", HX(want_o, 2)};
            emu_bytes = emu_bytes + n;
        end
    endtask

    // -i: drive P3-P0 (P0 = acknowledge button), then let the firmware see it
    task emu_in(input [3:0] v);
        begin
            button = v[0];
            repeat (3000) @(posedge clk);
            emu_args = {emu_args, " -i 0x", HX(v, 2)};
        end
    endtask

    task emu_out(input [7:0] want_o, input [8*48-1:0] what);
        begin
            check(pins_io[7:4] === want_o[7:4], what, pins_io[7:4], want_o[7:4]);
            emu_args = {emu_args, " -o 0x", HX(want_o, 2)};
        end
    endtask

    task emu_end;
        begin
            check(emu_bytes <= 8, "emu run within the 8-byte reply limit", emu_bytes, 8);
            if (errors == emu_err0)
                $display("EMU RUN %0s -- verified, %0d of 8 reply bytes:\n  ./emu %0s", emu_name, emu_bytes, emu_args);
            else
                $display("  [FAIL] EMU RUN %0s", emu_name);
        end
    endtask

    task expect_silence(input real ns, input [8*48-1:0] what);
        reg [7:0] b;
        reg ok;
        begin
            recv_byte(ns, b, ok);
            check(ok == 1'b0, what, b, 0);
        end
    endtask

    // Shorten the live timeout counter (x6) while the firmware waits for the
    // next byte of a packet; retried if an in-flight writeback overwrote it.
    task fast_forward_timeout;
        integer tries;
        begin
            tries = 0;
            do begin
                @(negedge clk) `RF.registers[6] = 32'd100;
                repeat (60) @(posedge clk);
                tries = tries + 1;
            end while (`RF.registers[6] >= 200 && tries < 5);
        end
    endtask

    task do_reset;
        begin
            rst = 1'b1; button = 1'b0; rx = 1'b1;
            repeat (4) @(posedge clk);
            @(negedge clk) rst = 1'b0;
            repeat (DIVISOR * 2) @(posedge clk);    // boot: DATADIR + state init
        end
    endtask

    // Acknowledge: press, hold ~3000 cycles, release (edge-triggered in firmware)
    task press_button;
        begin
            button = 1'b1; repeat (3000) @(posedge clk);
            button = 1'b0; repeat (3000) @(posedge clk);
        end
    endtask

    task hold_button(input level);
        begin
            button = level; repeat (3000) @(posedge clk);
        end
    endtask

    reg [15:0] c16;
    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench.rx, testbench.tx, testbench.pins_io, testbench.button);
        check(crc16(8'h20, 8'h1C) === 16'hC854, "reference CRC model (spec table)", crc16(8'h20, 8'h1C), 16'hC854);

        // ---- S1: boot status ----
        do_reset;
        step(8'h50, 8'h00, 0, 4, 32'h00000000, 1, 8'h00, "S1 boot STATUS");

        // ---- S6: bad CRC is rejected and counted ----
        step(8'h50, 8'h00, 1, 1, 32'h5A, 0, 8'h00, "S6 bad CRC -> 5A");
        step(8'h50, 8'h00, 0, 4, 32'h00000100, 0, 8'h00, "S6 STATUS: CRC reject count = 1");

        // ---- S7: invalid commands / reserved data ----
        step(8'h77, 8'h00, 0, 1, 32'h3C, 0, 8'h00, "S7 unknown command 0x77");
        step(8'h50, 8'h01, 0, 1, 32'h3C, 0, 8'h00, "S7 STATUS with data 1");

        // ---- S13a: fragment, then silence, then a whole packet is accepted ----
        // The real timeout is sized for the 250 MHz FPGA (S13c), which is 10 s of
        // simulated time at 25 MHz, so the live loop counter is fast-forwarded;
        // the firmware's drop-and-resync path itself runs unchanged.
        c16 = crc16(8'h50, 8'h00);
        send_byte(8'h50); send_byte(8'h00);
        fast_forward_timeout;
        expect_silence(BYTE_NS * 30, "S13a no reply to a 2-byte fragment");
        step(8'h50, 8'h00, 0, 4, 32'h00000100, 0, 8'h00, "S13a STATUS after resync");

        // ---- S13b: a 4-byte-time gap inside a packet is NOT a timeout ----
        begin : s13b
            reg [31:0] v; reg ok;
            fork
                begin send_byte(8'h50); send_byte(8'h00); #(BYTE_NS * 4);
                      send_byte(c16[7:0]); send_byte(c16[15:8]); end
                recv_reply(4, v, ok);
            join
            check(ok && v === 32'h00000100, "S13b packet with a 4-byte-time gap accepted", v, 32'h100);
        end

        // ---- S13c: ./emu timing. emu.c sleeps 50 ms before every AXI access,
        // so the bytes of one -t4 reach the FPGA (250 MHz) >= 100 ms apart. Measure
        // the inter-byte timeout from the live loop counter and the measured
        // cycles per loop; require >= 0.5 s at 250 MHz. ----
        begin : s13c
            reg [31:0] n1, n2, v; reg ok;
            realtime t1, t2;
            real cyc_per_loop, fpga_s;
            send_byte(8'h50);
            #(100_000);
            @(negedge clk) begin n1 = `RF.registers[6]; t1 = $realtime; end
            #(200_000);
            @(negedge clk) begin n2 = `RF.registers[6]; t2 = $realtime; end
            cyc_per_loop = (n1 > n2) ? ((t2 - t1) / CLK_NS) / (n1 - n2) : 0.0;
            fpga_s = n2 * cyc_per_loop / 250.0e6;
            $display("  S13c inter-byte timeout left: %0d loops x %0.1f cycles = %0.3f s at 250 MHz",
                     n2, cyc_per_loop, fpga_s);
            check(n1 > n2 && fpga_s >= 0.5, "S13c inter-byte timeout >= 0.5 s at 250 MHz", n2, 0);
            fork
                begin send_byte(8'h00); send_byte(c16[7:0]); send_byte(c16[15:8]); end
                recv_reply(4, v, ok);
            join
            check(ok && v === 32'h00000100, "S13c packet completed after the pause accepted", v, 32'h100);
        end

        // ---- S2: today's level 3.40 m ----
        do_reset;
        step(8'h20, 8'd28, 0, 1, 32'hA5, 1, 8'h00, "S2 READING 3.40 m -> Normal");
        step(8'h50, 8'h00, 0, 4, 32'h401C0000, 0, 8'h00, "S2 STATUS: reading received, raw 0x1C");

        // ---- S3: official thresholds, boundaries (rapid rise off) ----
        do_reset;
        step(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "S3 SET_RISE 0 (rapid rise off)");
        step(8'h20, 8'd1,   0, 1, 32'hA5, 1, 8'h00, "S3 2.05 m (raw 1) -> Normal");
        step(8'h20, 8'd139, 0, 1, 32'hA5, 1, 8'h00, "S3 8.95 m -> Normal");
        step(8'h20, 8'd140, 0, 1, 32'hA5, 1, 8'h10, "S3 9.00 m -> Alert");
        step(8'h20, 8'd156, 0, 1, 32'hA5, 1, 8'h10, "S3 9.80 m -> Alert");
        step(8'h20, 8'd157, 0, 1, 32'hA5, 1, 8'h20, "S3 9.85 m -> Warning");
        step(8'h20, 8'd172, 0, 1, 32'hA5, 1, 8'h20, "S3 10.60 m -> Warning");
        step(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'hC0, "S3 10.65 m -> Danger + siren");
        step(8'h20, 8'd254, 0, 1, 32'hA5, 1, 8'hC0, "S3 14.70 m (raw 254) -> Danger");
        step(8'h50, 8'h00,  0, 4, 32'h4FFE0000, 0, 8'h00, "S3 STATUS: Danger, above normal, siren");

        // ---- S7: out-of-range readings ----
        step(8'h20, 8'd0,   0, 1, 32'h3C, 1, 8'hC0, "S7 raw 0 rejected, outputs unchanged");
        step(8'h20, 8'd255, 0, 1, 32'h3C, 1, 8'hC0, "S7 raw 255 rejected");

        // ---- S12: rapid rise (default limit 10 = 0.50 m per reading) ----
        do_reset;
        step(8'h20, 8'd28, 0, 1, 32'hA5, 1, 8'h00, "S12 3.40 m (first reading: no rise)");
        step(8'h20, 8'd32, 0, 1, 32'hA5, 1, 8'h00, "S12 +0.20 m: slow rise, no siren");
        step(8'h20, 8'd48, 0, 1, 32'hA5, 1, 8'h80, "S12 +0.80 m: rapid rise -> siren while Normal");
        step(8'h20, 8'd50, 0, 1, 32'hA5, 1, 8'h00, "S12 +0.10 m: rapid over, siren off");
        step(8'h20, 8'd30, 0, 1, 32'hA5, 1, 8'h00, "S12 falling -1.00 m: never rapid");
        step(8'h44, 8'd0,  0, 1, 32'hA5, 0, 8'h00, "S12 SET_RISE 0 disables");
        step(8'h20, 8'd60, 0, 1, 32'hA5, 1, 8'h00, "S12 +1.50 m with rapid rise off");
        // ---- S4/S5a: acknowledge at Danger, re-arm when it clears ----
        do_reset;
        step(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "S5a SET_RISE 0");
        step(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'hC0, "S5a 10.65 m -> Danger + siren");
        press_button;
        check(pins_io[7:4] === 4'h4, "S4 acknowledge: siren off, Danger LED on", pins_io[7:4], 4'h4);
        step(8'h50, 8'h00,  0, 4, 32'h57AD0000, 0, 8'h00, "S4 STATUS: silenced, Danger, above normal");
        step(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'h40, "S5a still Danger: stays silenced");
        step(8'h20, 8'd172, 0, 1, 32'hA5, 1, 8'h20, "S5a back to Warning: silence cleared");
        step(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'hC0, "S5a Danger again: siren sounds");

        // ---- S5b: silenced during a rapid-rise siren, re-armed by a higher class ----
        do_reset;
        step(8'h44, 8'd17,  0, 1, 32'hA5, 0, 8'h00, "S5b SET_RISE 17 (0.85 m)");
        step(8'h20, 8'd140, 0, 1, 32'hA5, 1, 8'h10, "S5b 9.00 m -> Alert");
        step(8'h20, 8'd157, 0, 1, 32'hA5, 1, 8'hA0, "S5b +0.85 m -> Warning + rapid siren");
        press_button;
        check(pins_io[7:4] === 4'h2, "S5b acknowledged: Warning LED, siren off", pins_io[7:4], 4'h2);
        step(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'hC0, "S5b +0.80 m -> Danger (higher class) re-arms");

        // ---- S5c: a HELD button cannot swallow a re-armed siren ----
        do_reset;
        step(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "S5c SET_RISE 0");
        step(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'hC0, "S5c Danger + siren");
        hold_button(1'b1);
        check(pins_io[7:4] === 4'h4, "S5c press (held) silences", pins_io[7:4], 4'h4);
        step(8'h44, 8'd10,  0, 1, 32'hA5, 0, 8'h00, "S5c SET_RISE 10 (button still held)");
        step(8'h20, 8'd200, 0, 1, 32'hA5, 1, 8'hC0, "S5c rapid rise re-arms despite held button");
        hold_button(1'b1);
        check(pins_io[7:4] === 4'hC, "S5c held button does not re-silence", pins_io[7:4], 4'hC);
        hold_button(1'b0);
        press_button;
        check(pins_io[7:4] === 4'h4, "S5c a new press silences again", pins_io[7:4], 4'h4);
        // ---- S8: log -- empty entries, then the newest 8 of 10, oldest first ----
        do_reset;
        step(8'h44, 8'd0,  0, 1, 32'hA5, 0, 8'h00, "S8 SET_RISE 0");
        step(8'h20, 8'd11, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 11");
        step(8'h20, 8'd12, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 12");
        step(8'h20, 8'd13, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 13");
        // Stored codewords follow the spec 8.8 layout (values computed
        // independently from the spec): log words are DMEM words 16..23.
        check(DUT.blk2976_48.r_Ram[16] === 32'h0AA, "S8 codeword of raw 11 (spec 8.8 layout)", DUT.blk2976_48.r_Ram[16], 32'h0AA);
        check(DUT.blk2976_48.r_Ram[17] === 32'h0C3, "S8 codeword of raw 12", DUT.blk2976_48.r_Ram[17], 32'h0C3);
        check(DUT.blk2976_48.r_Ram[18] === 32'h0CC, "S8 codeword of raw 13", DUT.blk2976_48.r_Ram[18], 32'h0CC);
        step(8'h30, 8'd0,  0, 4, 32'h00000000, 0, 8'h00, "S8 FETCH_LOG 0: 4 empty entries");
        step(8'h30, 8'd1,  0, 4, 32'h000B0C0D, 0, 8'h00, "S8 FETCH_LOG 1: empty, 11, 12, 13");
        step(8'h20, 8'd14, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 14");
        step(8'h20, 8'd15, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 15");
        step(8'h20, 8'd16, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 16");
        step(8'h20, 8'd17, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 17");
        step(8'h20, 8'd18, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 18");
        step(8'h20, 8'd19, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 19");
        step(8'h20, 8'd20, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 20");
        step(8'h30, 8'd0,  0, 4, 32'h0D0E0F10, 0, 8'h00, "S8 FETCH_LOG 0: 13..16 (oldest)");
        step(8'h30, 8'd1,  0, 4, 32'h11121314, 0, 8'h00, "S8 FETCH_LOG 1: 17..20 (newest)");
        step(8'h30, 8'd2,  0, 1, 32'h3C, 0, 8'h00, "S8 FETCH_LOG 2 rejected");

        // ---- S9: single bit flip corrected, scrubbed, counted once ----
        step(8'h31, 8'h02, 0, 1, 32'hA5, 0, 8'h00, "S9 FLIP_TEST entry 2, one bit");
        step(8'h30, 8'd0,  0, 4, 32'h0D0E0F10, 0, 8'h00, "S9 FETCH_LOG 0: corrected value");
        step(8'h50, 8'h00, 0, 4, 32'h40140001, 0, 8'h00, "S9 STATUS: ECC corrected = 1");
        step(8'h30, 8'd0,  0, 4, 32'h0D0E0F10, 0, 8'h00, "S9 refetch after scrub");
        step(8'h50, 8'h00, 0, 4, 32'h40140001, 0, 8'h00, "S9 STATUS: still 1 (scrubbed)");

        // ---- S10: double bit flip detected, flagged 0xFF, counted once ----
        step(8'h31, 8'h0D, 0, 1, 32'hA5, 0, 8'h00, "S10 FLIP_TEST entry 5, two bits");
        step(8'h30, 8'd1,  0, 4, 32'h11FF1314, 0, 8'h00, "S10 FETCH_LOG 1: entry 5 = FF");
        step(8'h50, 8'h00, 0, 4, 32'h40140011, 0, 8'h00, "S10 STATUS: uncorrectable = 1");
        step(8'h30, 8'd1,  0, 4, 32'h11FF1314, 0, 8'h00, "S10 refetch: still FF");
        step(8'h50, 8'h00, 0, 4, 32'h40140011, 0, 8'h00, "S10 STATUS: still 1");
        step(8'h31, 8'h10, 0, 1, 32'h3C, 0, 8'h00, "S10 FLIP_TEST bits 7:4 != 0 rejected");
        // ---- S11: remote threshold update (F4) ----
        do_reset;
        step(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "S11 SET_RISE 0");
        step(8'h41, 8'h20,  0, 1, 32'h3C, 0, 8'h00, "S11 SET_ALERT without STAGE rejected");
        step(8'h40, 8'h03,  0, 1, 32'hA5, 0, 8'h00, "S11 STAGE_HIGH 0x03");
        step(8'h50, 8'h00,  0, 4, 32'h80000000, 0, 8'h00, "S11 STATUS: stage pending");
        step(8'h41, 8'h20,  0, 1, 32'hA5, 0, 8'h00, "S11 SET_ALERT 0x0320 = 8.00 m");
        step(8'h20, 8'd120, 0, 1, 32'hA5, 1, 8'h10, "S11 8.00 m -> Alert under new threshold");
        step(8'h40, 8'h04,  0, 1, 32'hA5, 0, 8'h00, "S11 STAGE_HIGH 0x04");
        step(8'h41, 8'h4C,  0, 1, 32'h3C, 0, 8'h00, "S11 Alert 11.00 m > Warning rejected");
        step(8'h42, 8'h29,  0, 1, 32'h3C, 0, 8'h00, "S11 stage consumed by the rejection");
        step(8'h40, 8'h04,  0, 1, 32'hA5, 0, 8'h00, "S11 STAGE_HIGH 0x04");
        step(8'h42, 8'h29,  0, 1, 32'h3C, 0, 8'h00, "S11 Warning = Danger (10.65) rejected");
        step(8'h40, 8'h03,  0, 1, 32'hA5, 0, 8'h00, "S11 STAGE_HIGH 0x03");
        step(8'h43, 8'hE8,  0, 1, 32'hA5, 0, 8'h00, "S11 SET_DANGER 0x03E8 = 10.00 m");
        step(8'h20, 8'd160, 0, 1, 32'hA5, 1, 8'hC0, "S11 10.00 m -> Danger under new threshold");
        step(8'h20, 8'd120, 0, 1, 32'hA5, 1, 8'h10, "S11 rejected updates changed nothing");
        // ---- EMU-R1: normal river + telemetry ----
        emu_begin("R1 normal river (3.40 m) + STATUS telemetry");
        emu_cmd(8'h20, 8'd28,  0, 1, 32'hA5, 1, 8'h00, "R1 READING 3.40 m");
        emu_cmd(8'h50, 8'h00,  0, 4, 32'h401C0000, 0, 8'h00, "R1 STATUS");
        emu_end;

        // ---- EMU-R2: rising river, official JPS levels ----
        emu_begin("R2 rising river: Normal -> Alert -> Warning");
        emu_cmd(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "R2 SET_RISE 0");
        emu_cmd(8'h20, 8'd139, 0, 1, 32'hA5, 1, 8'h00, "R2 8.95 m Normal");
        emu_cmd(8'h20, 8'd140, 0, 1, 32'hA5, 1, 8'h10, "R2 9.00 m Alert");
        emu_cmd(8'h20, 8'd157, 0, 1, 32'hA5, 1, 8'h20, "R2 9.85 m Warning");
        emu_end;

        // ---- EMU-R3: Danger, siren, acknowledge ----
        emu_begin("R3 Danger -> siren -> acknowledge (P0)");
        emu_cmd(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "R3 SET_RISE 0");
        emu_cmd(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'hC0, "R3 10.65 m Danger + siren");
        emu_in(4'h1);
        emu_out(8'h40, "R3 acknowledged: siren off, Danger LED on");
        emu_in(4'h0);
        emu_cmd(8'h50, 8'h00,  0, 4, 32'h57AD0000, 0, 8'h00, "R3 STATUS: silenced");
        emu_end;

        // ---- EMU-R4: flash flood ----
        emu_begin("R4 flash flood: siren on a rapid rise, before Alert");
        emu_cmd(8'h20, 8'd28,  0, 1, 32'hA5, 1, 8'h00, "R4 3.40 m");
        emu_cmd(8'h20, 8'd44,  0, 1, 32'hA5, 1, 8'h80, "R4 +0.80 m: rapid rise, siren");
        emu_cmd(8'h20, 8'd45,  0, 1, 32'hA5, 1, 8'h00, "R4 +0.05 m: siren off");
        emu_end;

        // ---- EMU-R5: corrupted command ----
        emu_begin("R5 corrupted command rejected, good one accepted");
        emu_cmd(8'h20, 8'd28,  1, 1, 32'h5A, 1, 8'h00, "R5 bad CRC rejected");
        emu_cmd(8'h20, 8'd28,  0, 1, 32'hA5, 1, 8'h00, "R5 good READING");
        emu_cmd(8'h50, 8'h00,  0, 4, 32'h401C0100, 0, 8'h00, "R5 STATUS: 1 CRC reject");
        emu_end;

        // ---- EMU-R6: ECC single-bit repair ----
        emu_begin("R6 ECC: single bit flip corrected");
        emu_cmd(8'h20, 8'd11,  0, 1, 32'hA5, 0, 8'h00, "R6 reading 11");
        emu_cmd(8'h20, 8'd12,  0, 1, 32'hA5, 0, 8'h00, "R6 reading 12");
        emu_cmd(8'h20, 8'd13,  0, 1, 32'hA5, 0, 8'h00, "R6 reading 13");
        emu_cmd(8'h31, 8'h06,  0, 1, 32'hA5, 0, 8'h00, "R6 FLIP_TEST entry 6, 1 bit");
        emu_cmd(8'h30, 8'd1,   0, 4, 32'h000B0C0D, 0, 8'h00, "R6 FETCH_LOG 1: corrected");
        emu_end;

        // ---- EMU-R7: ECC double-bit detection ----
        emu_begin("R7 ECC: double bit flip detected (0xFF)");
        emu_cmd(8'h20, 8'd11,  0, 1, 32'hA5, 0, 8'h00, "R7 reading 11");
        emu_cmd(8'h20, 8'd12,  0, 1, 32'hA5, 0, 8'h00, "R7 reading 12");
        emu_cmd(8'h20, 8'd13,  0, 1, 32'hA5, 0, 8'h00, "R7 reading 13");
        emu_cmd(8'h31, 8'h0E,  0, 1, 32'hA5, 0, 8'h00, "R7 FLIP_TEST entry 6, 2 bits");
        emu_cmd(8'h30, 8'd1,   0, 4, 32'h000BFF0D, 0, 8'h00, "R7 FETCH_LOG 1: flagged FF");
        emu_end;

        // ---- EMU-R8: remote threshold update ----
        emu_begin("R8 remote threshold update from HQ");
        emu_cmd(8'h40, 8'h03,  0, 1, 32'hA5, 0, 8'h00, "R8 STAGE_HIGH 0x03");
        emu_cmd(8'h41, 8'h20,  0, 1, 32'hA5, 0, 8'h00, "R8 SET_ALERT 8.00 m");
        emu_cmd(8'h20, 8'd120, 0, 1, 32'hA5, 1, 8'h10, "R8 8.00 m now Alert");
        emu_cmd(8'h40, 8'h04,  0, 1, 32'hA5, 0, 8'h00, "R8 STAGE_HIGH 0x04");
        emu_cmd(8'h41, 8'h4C,  0, 1, 32'h3C, 0, 8'h00, "R8 Alert 11.00 m > Warning rejected");
        emu_end;

        // ==== end of scenarios ====
        $display("tb_soc_flood: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_soc_flood PASSED");
        else             $display("tb_soc_flood FAILED");
        $finish;
    end

    initial begin
        #(BYTE_NS * 3000);
        $display("tb_soc_flood: watchdog expired");
        $display("tb_soc_flood FAILED");
        $finish;
    end
endmodule
