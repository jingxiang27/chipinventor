`timescale 1ns / 1ps

// System test: RackSentinel (apps/rack_sentinel/rack_sentinel.s, ROM
// IMEM_DATA_CENTER) on the whole SoC, chip pins only -- spec
// apps/rack_sentinel/SPEC.md. Drives the chip exactly as ./emu would and prints
// the complete ./emu command line for every self-contained emulator run
// ("EMU RUN"). Wire order is [CMD][DATA][CRC_LO][CRC_HI]: ./emu sends
// multi-byte values least-significant byte first, so a command is
// -t4 0x{CRC16}{DATA}{CMD}.

// Canvas instance names (the same in stage3_top.v): register file (x6 = t1 is
// the inter-byte timeout counter) and DMEM (state words).
`define RF   DUT.blk2832_43
`define DMEM DUT.blk2976_48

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
    reg  [3:0] pin_in = 4'h0;                              // P0 reset button, P1 leak sensor
    assign pins_io[3:0] = pin_in;

    top DUT (.clk_i(clk), .rst_i(rst), .rx_i(rx), .tx_o(tx), .pins_io_0(pins_io[0]), .pins_io_1(pins_io[1]), .pins_io_2(pins_io[2]), .pins_io_3(pins_io[3]), .pins_io_4(pins_io[4]), .pins_io_5(pins_io[5]), .pins_io_6(pins_io[6]), .pins_io_7(pins_io[7]));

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
    // expect n reply bytes == want (arrival order, first byte most significant)
    // and, if check_o, P7-P4 == want_o[7:4].
    task step(input [7:0] c, input [7:0] d, input bad_crc, input integer n,
              input [31:0] want, input check_o, input [7:0] want_o, input [8*48-1:0] what);
        reg [15:0] crc;
        reg [31:0] v;
        reg ok;
        begin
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

    // ---------------- ./emu runs (each: from reset, <= 8 reply bytes) ----
    string  emu_args, emu_name;
    integer emu_bytes, emu_err0;

    task emu_begin(input string name);
        begin
            do_reset;                                  // ./emu resets the FPGA first
            emu_name = name; emu_args = "-d 0xF0"; emu_bytes = 0; emu_err0 = errors;
        end
    endtask

    // One -t4 command + its -r1/-r4 reply (+ -o if check_o). want is in arrival
    // order (first byte = MSB); ./emu puts the first byte in the LSB.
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

    // -i: drive P3-P0 (P0 reset button, P1 leak sensor), then let the firmware see it
    task emu_in(input [3:0] v);
        begin
            pin_in = v;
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
            rst = 1'b1; pin_in = 4'h0; rx = 1'b1;
            repeat (4) @(posedge clk);
            @(negedge clk) rst = 1'b0;
            repeat (DIVISOR * 2) @(posedge clk);    // boot: DATADIR + state init
        end
    endtask

    // Operator reset: press, hold ~3000 cycles, release (edge-triggered in firmware)
    task press_reset;
        begin
            pin_in[0] = 1'b1; repeat (3000) @(posedge clk);
            pin_in[0] = 1'b0; repeat (3000) @(posedge clk);
        end
    endtask

    task hold_reset(input level);
        begin
            pin_in[0] = level; repeat (3000) @(posedge clk);
        end
    endtask

    task set_leak(input level);
        begin
            pin_in[1] = level; repeat (3000) @(posedge clk);
        end
    endtask

    reg [15:0] c16;
    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench.rx, testbench.tx, testbench.pins_io, testbench.pin_in);
        check(crc16(8'h20, 8'h1C) === 16'hC854, "reference CRC model", crc16(8'h20, 8'h1C), 16'hC854);
        do_reset;

        // ==== scenarios begin ====
        // ---- S1: boot ----
        step(8'h50, 8'h00, 0, 4, 32'h00000000, 1, 8'h00, "S1 boot STATUS, outputs off");
        step(8'h52, 8'h00, 0, 4, 32'h00000000, 0, 8'h00, "S1 boot COUNTERS");
        step(8'h51, 8'h00, 0, 4, 32'h00000000, 0, 8'h00, "S1 boot ENERGY = 0 Wh");

        // ---- S2: bad CRC rejected and counted ----
        step(8'h50, 8'h00, 1, 1, 32'h5A, 0, 8'h00, "S2 bad CRC -> 5A");
        step(8'h52, 8'h00, 0, 4, 32'h01000000, 0, 8'h00, "S2 COUNTERS: 1 CRC reject");

        // ---- S3: invalid commands and reserved data ----
        step(8'h77, 8'h00, 0, 1, 32'h3C, 0, 8'h00, "S3 unknown command 0x77");
        step(8'h20, 8'd0,  0, 1, 32'h3C, 1, 8'h00, "S3 TEMP raw 0 rejected");
        step(8'h20, 8'd255,0, 1, 32'h3C, 1, 8'h00, "S3 TEMP raw 255 rejected");
        step(8'h21, 8'd255,0, 1, 32'h3C, 1, 8'h00, "S3 CURRENT raw 255 rejected");
        step(8'h45, 8'd179,0, 1, 32'h3C, 0, 8'h00, "S3 SET_VOLTAGE 179 rejected");
        step(8'h45, 8'd255,0, 1, 32'h3C, 0, 8'h00, "S3 SET_VOLTAGE 255 rejected");
        step(8'h46, 8'd0,  0, 1, 32'h3C, 0, 8'h00, "S3 SET_POWER_LIMIT 0 rejected");
        step(8'h46, 8'd255,0, 1, 32'h3C, 0, 8'h00, "S3 SET_POWER_LIMIT 255 rejected");
        step(8'h50, 8'h01, 0, 1, 32'h3C, 0, 8'h00, "S3 STATUS data 1 rejected");
        step(8'h51, 8'h01, 0, 1, 32'h3C, 0, 8'h00, "S3 ENERGY data 1 rejected");
        step(8'h52, 8'h01, 0, 1, 32'h3C, 0, 8'h00, "S3 COUNTERS data 1 rejected");
        step(8'h30, 8'd2,  0, 1, 32'h3C, 0, 8'h00, "S3 FETCH_LOG 2 rejected");
        step(8'h31, 8'h10, 0, 1, 32'h3C, 0, 8'h00, "S3 FLIP_TEST bits 7:4 != 0 rejected");
        step(8'h50, 8'h00, 0, 4, 32'h00000000, 1, 8'h00, "S3 rejected commands changed nothing");

        // ---- S4: ASHRAE class boundaries (runaway off) ----
        do_reset;
        step(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "S4 SET_RISE 0 (runaway off)");
        step(8'h20, 8'd1,   0, 1, 32'hA5, 1, 8'h00, "S4 0.5 C (raw 1) -> Normal");
        step(8'h20, 8'd53,  0, 1, 32'hA5, 1, 8'h00, "S4 26.5 C -> Normal");
        step(8'h20, 8'd54,  0, 1, 32'hA5, 1, 8'h10, "S4 27.0 C -> Warm, fan boost");
        step(8'h20, 8'd63,  0, 1, 32'hA5, 1, 8'h10, "S4 31.5 C -> Warm");
        step(8'h20, 8'd64,  0, 1, 32'hA5, 1, 8'h20, "S4 32.0 C -> Hot, fans max");
        step(8'h20, 8'd69,  0, 1, 32'hA5, 1, 8'h20, "S4 34.5 C -> Hot");
        step(8'h20, 8'd70,  0, 1, 32'hA5, 1, 8'hA0, "S4 35.0 C -> Critical, EPO");
        step(8'h20, 8'd254, 0, 1, 32'hA5, 1, 8'hA0, "S4 127.0 C (raw 254) -> Critical");
        step(8'h50, 8'h00,  0, 4, 32'h4BFE0001, 0, 8'h00, "S4 STATUS: Critical, EPO, 1 trip");

        // ---- S5: EPO latches; reset only when the cause is gone ----
        do_reset;
        step(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "S5 SET_RISE 0");
        step(8'h20, 8'd70,  0, 1, 32'hA5, 1, 8'hA0, "S5 35.0 C -> EPO");
        press_reset;
        check(pins_io[7:4] === 4'hA, "S5 reset ignored while Critical", pins_io[7:4], 4'hA);
        step(8'h20, 8'd69,  0, 1, 32'hA5, 1, 8'hA0, "S5 34.5 C Hot: EPO stays latched");
        press_reset;
        check(pins_io[7:4] === 4'h2, "S5 reset accepted: EPO off, fans max", pins_io[7:4], 4'h2);
        step(8'h20, 8'd70,  0, 1, 32'hA5, 1, 8'hA0, "S5 Critical again -> EPO again");
        step(8'h50, 8'h00,  0, 4, 32'h4B460002, 0, 8'h00, "S5 STATUS: 2 EPO trips");

        // ---- S6: a HELD reset button never clears the EPO ----
        do_reset;
        step(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "S6 SET_RISE 0");
        hold_reset(1'b1);
        step(8'h20, 8'd70,  0, 1, 32'hA5, 1, 8'hA0, "S6 EPO while the button is held");
        step(8'h20, 8'd60,  0, 1, 32'hA5, 1, 8'h90, "S6 30.0 C Warm: EPO stays latched");
        hold_reset(1'b1);
        check(pins_io[7:4] === 4'h9, "S6 held button does not reset", pins_io[7:4], 4'h9);
        hold_reset(1'b0);
        press_reset;
        check(pins_io[7:4] === 4'h1, "S6 a new press resets", pins_io[7:4], 4'h1);

        // ---- S7: water leak on P1 trips the EPO with no UART traffic ----
        do_reset;
        set_leak(1'b1);
        check(pins_io[7:4] === 4'h8, "S7 leak -> EPO at once", pins_io[7:4], 4'h8);
        step(8'h50, 8'h00,  0, 4, 32'h18000001, 0, 8'h00, "S7 STATUS: leak + EPO, 1 trip");
        press_reset;
        check(pins_io[7:4] === 4'h8, "S7 reset ignored while wet", pins_io[7:4], 4'h8);
        set_leak(1'b0);
        check(pins_io[7:4] === 4'h8, "S7 leak gone: EPO stays latched", pins_io[7:4], 4'h8);
        press_reset;
        check(pins_io[7:4] === 4'h0, "S7 reset accepted when dry", pins_io[7:4], 4'h0);
        set_leak(1'b1);
        check(pins_io[7:4] === 4'h8, "S7 second leak -> EPO again", pins_io[7:4], 4'h8);
        set_leak(1'b0);
        press_reset;
        step(8'h50, 8'h00,  0, 4, 32'h00000002, 1, 8'h00, "S7 STATUS: 2 trips, EPO off");

        // ---- S8: thermal runaway (default limit 4 raw = 2.0 C per reading) ----
        do_reset;
        step(8'h20, 8'd48,  0, 1, 32'hA5, 1, 8'h00, "S8 24.0 C (first reading: no rise)");
        step(8'h20, 8'd51,  0, 1, 32'hA5, 1, 8'h00, "S8 +1.5 C: no runaway");
        step(8'h20, 8'd55,  0, 1, 32'hA5, 1, 8'h90, "S8 +2.0 C: runaway -> EPO (Warm)");
        press_reset;
        check(pins_io[7:4] === 4'h9, "S8 reset ignored: latest reading is a runaway", pins_io[7:4], 4'h9);
        step(8'h20, 8'd55,  0, 1, 32'hA5, 1, 8'h90, "S8 steady: runaway over, EPO latched");
        press_reset;
        check(pins_io[7:4] === 4'h1, "S8 reset accepted", pins_io[7:4], 4'h1);
        step(8'h20, 8'd40,  0, 1, 32'hA5, 1, 8'h00, "S8 cooling -7.5 C: never a runaway");
        step(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "S8 SET_RISE 0 disables");
        step(8'h20, 8'd62,  0, 1, 32'hA5, 1, 8'h10, "S8 +11.0 C with runaway off: Warm only");
        step(8'h50, 8'h00,  0, 4, 32'h413E0001, 0, 8'h00, "S8 STATUS: Warm, 1 trip");

        // ---- S9: power = V x I (Zmmul), overload at the limit ----
        do_reset;
        step(8'h21, 8'd0,   0, 1, 32'hA5, 1, 8'h00, "S9 0 A");
        step(8'h21, 8'd128, 0, 1, 32'hA5, 1, 8'h00, "S9 25.6 A x 230 V = 5.888 kW < 5.9");
        step(8'h21, 8'd129, 0, 1, 32'hA5, 1, 8'h40, "S9 25.8 A = 5.934 kW -> overload");
        step(8'h21, 8'd254, 0, 1, 32'hA5, 1, 8'h40, "S9 50.8 A -> overload");
        step(8'h21, 8'd0,   0, 1, 32'hA5, 1, 8'h00, "S9 0 A -> overload cleared");
        step(8'h46, 8'd30,  0, 1, 32'hA5, 0, 8'h00, "S9 SET_POWER_LIMIT 3.0 kW");
        step(8'h21, 8'd66,  0, 1, 32'hA5, 1, 8'h40, "S9 13.2 A = 3.036 kW -> overload");
        step(8'h21, 8'd65,  0, 1, 32'hA5, 1, 8'h00, "S9 13.0 A = 2.990 kW -> ok");
        step(8'h45, 8'd180, 0, 1, 32'hA5, 0, 8'h00, "S9 SET_VOLTAGE 180 V");
        step(8'h21, 8'd84,  0, 1, 32'hA5, 1, 8'h40, "S9 16.8 A x 180 V = 3.024 kW -> overload");
        step(8'h21, 8'd83,  0, 1, 32'hA5, 1, 8'h00, "S9 16.6 A x 180 V = 2.988 kW -> ok");
        step(8'h45, 8'd254, 0, 1, 32'hA5, 0, 8'h00, "S9 SET_VOLTAGE 254 V");
        step(8'h46, 8'd254, 0, 1, 32'hA5, 0, 8'h00, "S9 SET_POWER_LIMIT 25.4 kW");
        step(8'h21, 8'd254, 0, 1, 32'hA5, 1, 8'h00, "S9 50.8 A x 254 V = 12.9 kW -> ok");
        step(8'h50, 8'h00,  0, 4, 32'h0000FE00, 0, 8'h00, "S9 STATUS: current raw 254");
        step(8'h46, 8'd1,   0, 1, 32'hA5, 0, 8'h00, "S9 SET_POWER_LIMIT 100 W");
        step(8'h21, 8'd10,  0, 1, 32'hA5, 1, 8'h40, "S9 2 A -> overload");
        step(8'h20, 8'd70,  0, 1, 32'hA5, 1, 8'hE0, "S9 Critical too: fans max + overload + EPO");

        // ---- S10: energy in Wh = E / 300 by mulhu (no divider) ----
        do_reset;
        step(8'h21, 8'd100, 0, 1, 32'hA5, 0, 8'h00, "S10 20.0 A for 1 min");
        step(8'h21, 8'd100, 0, 1, 32'hA5, 0, 8'h00, "S10 20.0 A for 1 min");
        step(8'h21, 8'd100, 0, 1, 32'hA5, 0, 8'h00, "S10 20.0 A for 1 min");
        step(8'h51, 8'h00,  0, 4, 32'hE6000000, 0, 8'h00, "S10 ENERGY 3 x 4.6 kW-min = 230 Wh");
        step(8'h21, 8'd1,   0, 1, 32'hA5, 0, 8'h00, "S10 0.2 A for 1 min");
        step(8'h51, 8'h00,  0, 4, 32'hE6000000, 0, 8'h00, "S10 ENERGY 230.77 Wh -> 230 (floor)");
        step(8'h21, 8'd70,  0, 1, 32'hA5, 0, 8'h00, "S10 14.0 A for 1 min");
        step(8'h51, 8'h00,  0, 4, 32'h1C010000, 0, 8'h00, "S10 ENERGY 85,330 / 300 = 284 Wh");
        @(negedge clk) `DMEM.r_Ram[28] = 32'hFFFFFF00;   // ST_ENERGY near the top
        step(8'h21, 8'd254, 0, 1, 32'hA5, 0, 8'h00, "S10 reading that would overflow");
        check(`DMEM.r_Ram[28] === 32'hFFFFFFFF, "S10 energy saturates at 0xFFFFFFFF", `DMEM.r_Ram[28], 32'hFFFFFFFF);
        step(8'h51, 8'h00,  0, 4, 32'h0D74DA00, 0, 8'h00, "S10 ENERGY 0xFFFFFFFF / 300 = 14,316,557 Wh");
        step(8'h21, 8'd254, 0, 1, 32'hA5, 0, 8'h00, "S10 another reading");
        step(8'h51, 8'h00,  0, 4, 32'h0D74DA00, 0, 8'h00, "S10 ENERGY stays saturated");

        // ---- S11: log -- empty entries, then the newest 8 of 10, oldest first ----
        do_reset;
        step(8'h20, 8'd11, 0, 1, 32'hA5, 0, 8'h00, "S11 reading 11");
        step(8'h20, 8'd12, 0, 1, 32'hA5, 0, 8'h00, "S11 reading 12");
        step(8'h20, 8'd13, 0, 1, 32'hA5, 0, 8'h00, "S11 reading 13");
        // Stored codewords follow the flood terminal's ECC layout: log words are DMEM words 16..23.
        check(`DMEM.r_Ram[16] === 32'h0AA, "S11 codeword of raw 11", `DMEM.r_Ram[16], 32'h0AA);
        check(`DMEM.r_Ram[17] === 32'h0C3, "S11 codeword of raw 12", `DMEM.r_Ram[17], 32'h0C3);
        check(`DMEM.r_Ram[18] === 32'h0CC, "S11 codeword of raw 13", `DMEM.r_Ram[18], 32'h0CC);
        step(8'h30, 8'd0,  0, 4, 32'h00000000, 0, 8'h00, "S11 FETCH_LOG 0: 4 empty entries");
        step(8'h30, 8'd1,  0, 4, 32'h000B0C0D, 0, 8'h00, "S11 FETCH_LOG 1: empty, 11, 12, 13");
        step(8'h20, 8'd14, 0, 1, 32'hA5, 0, 8'h00, "S11 reading 14");
        step(8'h20, 8'd15, 0, 1, 32'hA5, 0, 8'h00, "S11 reading 15");
        step(8'h20, 8'd16, 0, 1, 32'hA5, 0, 8'h00, "S11 reading 16");
        step(8'h20, 8'd17, 0, 1, 32'hA5, 0, 8'h00, "S11 reading 17");
        step(8'h20, 8'd18, 0, 1, 32'hA5, 0, 8'h00, "S11 reading 18");
        step(8'h20, 8'd19, 0, 1, 32'hA5, 0, 8'h00, "S11 reading 19");
        step(8'h20, 8'd20, 0, 1, 32'hA5, 0, 8'h00, "S11 reading 20");
        step(8'h30, 8'd0,  0, 4, 32'h0D0E0F10, 0, 8'h00, "S11 FETCH_LOG 0: 13..16 (oldest)");
        step(8'h30, 8'd1,  0, 4, 32'h11121314, 0, 8'h00, "S11 FETCH_LOG 1: 17..20 (newest)");

        // ---- S12: ECC -- single flip corrected and scrubbed, double flip flagged ----
        step(8'h31, 8'h02, 0, 1, 32'hA5, 0, 8'h00, "S12 FLIP_TEST entry 2, one bit");
        step(8'h30, 8'd0,  0, 4, 32'h0D0E0F10, 0, 8'h00, "S12 FETCH_LOG 0: corrected value");
        step(8'h52, 8'h00, 0, 4, 32'h00010000, 0, 8'h00, "S12 COUNTERS: ECC corrected = 1");
        step(8'h30, 8'd0,  0, 4, 32'h0D0E0F10, 0, 8'h00, "S12 refetch after scrub");
        step(8'h52, 8'h00, 0, 4, 32'h00010000, 0, 8'h00, "S12 COUNTERS: still 1 (scrubbed)");
        step(8'h31, 8'h0D, 0, 1, 32'hA5, 0, 8'h00, "S12 FLIP_TEST entry 5, two bits");
        step(8'h30, 8'd1,  0, 4, 32'h11FF1314, 0, 8'h00, "S12 FETCH_LOG 1: entry 5 = FF");
        step(8'h52, 8'h00, 0, 4, 32'h00010100, 0, 8'h00, "S12 COUNTERS: uncorrectable = 1");
        step(8'h30, 8'd1,  0, 4, 32'h11FF1314, 0, 8'h00, "S12 refetch: still FF");
        step(8'h52, 8'h00, 0, 4, 32'h00010100, 0, 8'h00, "S12 COUNTERS: still 1");

        // ---- S13: remote threshold update, order Warm < Hot < Critical enforced ----
        do_reset;
        step(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "S13 SET_RISE 0");
        step(8'h41, 8'h04,  0, 1, 32'h3C, 0, 8'h00, "S13 SET_WARM without STAGE rejected");
        step(8'h40, 8'h01,  0, 1, 32'hA5, 0, 8'h00, "S13 STAGE_HIGH 0x01");
        step(8'h50, 8'h00,  0, 4, 32'h80000000, 0, 8'h00, "S13 STATUS: stage pending");
        step(8'h41, 8'h04,  0, 1, 32'hA5, 0, 8'h00, "S13 SET_WARM 0x0104 = 26.0 C");
        step(8'h20, 8'd52,  0, 1, 32'hA5, 1, 8'h10, "S13 26.0 C -> Warm under new threshold");
        step(8'h40, 8'h01,  0, 1, 32'hA5, 0, 8'h00, "S13 STAGE_HIGH 0x01");
        step(8'h41, 8'h68,  0, 1, 32'h3C, 0, 8'h00, "S13 Warm 36.0 C > Hot rejected");
        step(8'h42, 8'h5E,  0, 1, 32'h3C, 0, 8'h00, "S13 stage consumed by the rejection");
        step(8'h40, 8'h01,  0, 1, 32'hA5, 0, 8'h00, "S13 STAGE_HIGH 0x01");
        step(8'h42, 8'h5E,  0, 1, 32'h3C, 0, 8'h00, "S13 Hot = Critical (35.0 C) rejected");
        step(8'h40, 8'h01,  0, 1, 32'hA5, 0, 8'h00, "S13 STAGE_HIGH 0x01");
        step(8'h43, 8'h54,  0, 1, 32'hA5, 0, 8'h00, "S13 SET_CRIT 0x0154 = 34.0 C");
        step(8'h20, 8'd68,  0, 1, 32'hA5, 1, 8'hA0, "S13 34.0 C -> Critical under new threshold");
        step(8'h20, 8'd52,  0, 1, 32'hA5, 1, 8'h90, "S13 26.0 C Warm: rejected updates changed nothing");

        // ---- S14: framing -- fragment dropped, long gaps accepted, timeout sized for ./emu ----
        do_reset;
        c16 = crc16(8'h50, 8'h00);
        send_byte(8'h50); send_byte(8'h00);
        // The real timeout is 10 s of simulated time at 25 MHz: fast-forward the
        // live loop counter; the drop-and-resync code itself runs unchanged.
        fast_forward_timeout;
        expect_silence(BYTE_NS * 30, "S14 no reply to a 2-byte fragment");
        step(8'h50, 8'h00, 0, 4, 32'h00000000, 0, 8'h00, "S14 STATUS after resync");
        begin : s14b
            reg [31:0] v; reg ok;
            fork
                begin send_byte(8'h50); send_byte(8'h00); #(BYTE_NS * 4);
                      send_byte(c16[7:0]); send_byte(c16[15:8]); end
                recv_reply(4, v, ok);
            join
            check(ok && v === 32'h00000000, "S14 packet with a 4-byte-time gap accepted", v, 0);
        end
        begin : s14c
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
            $display("  S14 inter-byte timeout left: %0d loops x %0.1f cycles = %0.3f s at 250 MHz",
                     n2, cyc_per_loop, fpga_s);
            check(n1 > n2 && fpga_s >= 0.5, "S14 inter-byte timeout >= 0.5 s at 250 MHz", n2, 0);
            fork
                begin send_byte(8'h00); send_byte(c16[7:0]); send_byte(c16[15:8]); end
                recv_reply(4, v, ok);
            join
            check(ok && v === 32'h00000000, "S14 packet completed after the pause accepted", v, 0);
        end
        // ==== scenarios end ====

        // ==== emu runs begin ====
        // ---- EMU-R1 ----
        emu_begin("R1 normal rack: 22.0 C, 20 A, STATUS");
        emu_cmd(8'h20, 8'd44,  0, 1, 32'hA5, 1, 8'h00, "R1 TEMP 22.0 C");
        emu_cmd(8'h21, 8'd100, 0, 1, 32'hA5, 1, 8'h00, "R1 CURRENT 20.0 A");
        emu_cmd(8'h50, 8'h00,  0, 4, 32'h402C6400, 0, 8'h00, "R1 STATUS");
        emu_end;
        // ---- EMU-R2 ----
        emu_begin("R2 heating up: Normal -> Warm (fan boost) -> Hot (fans max)");
        emu_cmd(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "R2 SET_RISE 0");
        emu_cmd(8'h20, 8'd53,  0, 1, 32'hA5, 1, 8'h00, "R2 26.5 C Normal");
        emu_cmd(8'h20, 8'd54,  0, 1, 32'hA5, 1, 8'h10, "R2 27.0 C Warm");
        emu_cmd(8'h20, 8'd64,  0, 1, 32'hA5, 1, 8'h20, "R2 32.0 C Hot");
        emu_end;
        // ---- EMU-R3 ----
        emu_begin("R3 Critical -> EPO latched; reset refused until it cools");
        emu_cmd(8'h20, 8'd70,  0, 1, 32'hA5, 1, 8'hA0, "R3 35.0 C Critical, EPO");
        emu_in(4'h1);
        emu_out(8'hA0, "R3 reset refused while Critical");
        emu_in(4'h0);
        emu_cmd(8'h20, 8'd60,  0, 1, 32'hA5, 1, 8'h90, "R3 30.0 C Warm, EPO still latched");
        emu_in(4'h1);
        emu_out(8'h10, "R3 reset accepted");
        emu_in(4'h0);
        emu_cmd(8'h50, 8'h00,  0, 4, 32'h413C0001, 0, 8'h00, "R3 STATUS: 1 EPO trip");
        emu_end;
        // ---- EMU-R4 ----
        emu_begin("R4 cooling failure: thermal runaway trips the EPO before Warm");
        emu_cmd(8'h20, 8'd48,  0, 1, 32'hA5, 1, 8'h00, "R4 24.0 C");
        emu_cmd(8'h20, 8'd53,  0, 1, 32'hA5, 1, 8'h80, "R4 +2.5 C in one reading: EPO");
        emu_cmd(8'h20, 8'd54,  0, 1, 32'hA5, 1, 8'h90, "R4 27.0 C: Warm, EPO latched");
        emu_in(4'h1);
        emu_out(8'h10, "R4 reset accepted");
        emu_in(4'h0);
        emu_cmd(8'h50, 8'h00,  0, 4, 32'h41360001, 0, 8'h00, "R4 STATUS: 1 EPO trip");
        emu_end;
        // ---- EMU-R5 ----
        emu_begin("R5 water leak on P1: EPO at once, reset only when dry");
        emu_in(4'h2);
        emu_out(8'h80, "R5 leak -> EPO");
        emu_in(4'h0);
        emu_out(8'h80, "R5 dry again: EPO stays latched");
        emu_in(4'h1);
        emu_out(8'h00, "R5 reset accepted");
        emu_in(4'h0);
        emu_cmd(8'h50, 8'h00,  0, 4, 32'h00000001, 0, 8'h00, "R5 STATUS: 1 EPO trip");
        emu_end;
        // ---- EMU-R6 ----
        emu_begin("R6 power = V x I: overload at 80 % of a 32 A feed");
        emu_cmd(8'h21, 8'd100, 0, 1, 32'hA5, 1, 8'h00, "R6 20.0 A x 230 V = 4.60 kW");
        emu_cmd(8'h21, 8'd130, 0, 1, 32'hA5, 1, 8'h40, "R6 26.0 A = 5.98 kW: overload");
        emu_cmd(8'h21, 8'd125, 0, 1, 32'hA5, 1, 8'h00, "R6 25.0 A = 5.75 kW: ok");
        emu_cmd(8'h45, 8'd240, 0, 1, 32'hA5, 0, 8'h00, "R6 SET_VOLTAGE 240 V");
        emu_cmd(8'h21, 8'd125, 0, 1, 32'hA5, 1, 8'h40, "R6 25.0 A x 240 V = 6.00 kW: overload");
        emu_end;
        // ---- EMU-R7 ----
        emu_begin("R7 energy metering: 3 minutes at 4.6 kW = 230 Wh (mulhu)");
        emu_cmd(8'h21, 8'd100, 0, 1, 32'hA5, 0, 8'h00, "R7 20.0 A, minute 1");
        emu_cmd(8'h21, 8'd100, 0, 1, 32'hA5, 0, 8'h00, "R7 20.0 A, minute 2");
        emu_cmd(8'h21, 8'd100, 0, 1, 32'hA5, 0, 8'h00, "R7 20.0 A, minute 3");
        emu_cmd(8'h51, 8'h00,  0, 4, 32'hE6000000, 0, 8'h00, "R7 ENERGY 230 Wh");
        emu_end;
        // ---- EMU-R8 ----
        emu_begin("R8 ECC: a bit flip in the temperature log is corrected");
        emu_cmd(8'h20, 8'd44,  0, 1, 32'hA5, 0, 8'h00, "R8 22.0 C");
        emu_cmd(8'h20, 8'd45,  0, 1, 32'hA5, 0, 8'h00, "R8 22.5 C");
        emu_cmd(8'h20, 8'd46,  0, 1, 32'hA5, 0, 8'h00, "R8 23.0 C");
        emu_cmd(8'h31, 8'h06,  0, 1, 32'hA5, 0, 8'h00, "R8 FLIP_TEST entry 6, 1 bit");
        emu_cmd(8'h30, 8'd1,   0, 4, 32'h002C2D2E, 0, 8'h00, "R8 FETCH_LOG 1: corrected");
        emu_end;
        // ==== emu runs end ====

        $display("tb_soc_rack: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_soc_rack PASSED");
        else             $display("tb_soc_rack FAILED");
        $finish;
    end

    initial begin
        #(BYTE_NS * 5000);
        $display("tb_soc_rack: watchdog expired");
        $display("tb_soc_rack FAILED");
        $finish;
    end
endmodule
