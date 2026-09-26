`timescale 1ns / 1ps

// ChipInventor platform test: flood telemetry terminal. Paste
// CoreX/chipinventor/hdl_flood.v as the design. Runs the 8 self-contained
// ./emu demonstrations (each from reset, <= 8 reply bytes) and prints the
// verified ./emu command line for each ("EMU RUN"). Wire order is
// [CMD][DATA][CRC_LO][CRC_HI]: ./emu sends LSB first, so -t4 0x{CRC16}{DATA}{CMD}.
module testbench();

    // ---- Which emulator runs to execute (1..8) --------------------------
    // The ChipInventor platform stops long simulations (a full 1..8 run is
    // 15.4 ms of simulated time; the platform stopped after ~3 ms). Run the
    // demos in short batches by editing these two lines, e.g. 1/2, 3/4, 5/5,
    // 6/6, 7/7, 8/8. Simulated time per run: R1 1.2, R2 1.9, R3 1.9, R4 1.4,
    // R5 1.6, R6 2.6, R7 2.6, R8 2.3 ms.
    localparam integer FIRST_RUN = 1;
    localparam integer LAST_RUN  = 8;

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

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench.rx, testbench.tx, testbench.pins_io, testbench.button);
        check(crc16(8'h20, 8'h1C) === 16'hC854, "reference CRC model (spec table)", crc16(8'h20, 8'h1C), 16'hC854);

        if (FIRST_RUN <= 1 && 1 <= LAST_RUN) begin
            // ---- EMU-R1: normal river + telemetry ----
            emu_begin("R1 normal river (3.40 m) + STATUS telemetry");
            emu_cmd(8'h20, 8'd28,  0, 1, 32'hA5, 1, 8'h00, "R1 READING 3.40 m");
            emu_cmd(8'h50, 8'h00,  0, 4, 32'h401C0000, 0, 8'h00, "R1 STATUS");
            emu_end;
        end

        if (FIRST_RUN <= 2 && 2 <= LAST_RUN) begin
            // ---- EMU-R2: rising river, official JPS levels ----
            emu_begin("R2 rising river: Normal -> Alert -> Warning");
            emu_cmd(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "R2 SET_RISE 0");
            emu_cmd(8'h20, 8'd139, 0, 1, 32'hA5, 1, 8'h00, "R2 8.95 m Normal");
            emu_cmd(8'h20, 8'd140, 0, 1, 32'hA5, 1, 8'h10, "R2 9.00 m Alert");
            emu_cmd(8'h20, 8'd157, 0, 1, 32'hA5, 1, 8'h20, "R2 9.85 m Warning");
            emu_end;
        end

        if (FIRST_RUN <= 3 && 3 <= LAST_RUN) begin
            // ---- EMU-R3: Danger, siren, acknowledge ----
            emu_begin("R3 Danger -> siren -> acknowledge (P0)");
            emu_cmd(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "R3 SET_RISE 0");
            emu_cmd(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'hC0, "R3 10.65 m Danger + siren");
            emu_in(4'h1);
            emu_out(8'h40, "R3 acknowledged: siren off, Danger LED on");
            emu_in(4'h0);
            emu_cmd(8'h50, 8'h00,  0, 4, 32'h57AD0000, 0, 8'h00, "R3 STATUS: silenced");
            emu_end;
        end

        if (FIRST_RUN <= 4 && 4 <= LAST_RUN) begin
            // ---- EMU-R4: flash flood ----
            emu_begin("R4 flash flood: siren on a rapid rise, before Alert");
            emu_cmd(8'h20, 8'd28,  0, 1, 32'hA5, 1, 8'h00, "R4 3.40 m");
            emu_cmd(8'h20, 8'd44,  0, 1, 32'hA5, 1, 8'h80, "R4 +0.80 m: rapid rise, siren");
            emu_cmd(8'h20, 8'd45,  0, 1, 32'hA5, 1, 8'h00, "R4 +0.05 m: siren off");
            emu_end;
        end

        if (FIRST_RUN <= 5 && 5 <= LAST_RUN) begin
            // ---- EMU-R5: corrupted command ----
            emu_begin("R5 corrupted command rejected, good one accepted");
            emu_cmd(8'h20, 8'd28,  1, 1, 32'h5A, 1, 8'h00, "R5 bad CRC rejected");
            emu_cmd(8'h20, 8'd28,  0, 1, 32'hA5, 1, 8'h00, "R5 good READING");
            emu_cmd(8'h50, 8'h00,  0, 4, 32'h401C0100, 0, 8'h00, "R5 STATUS: 1 CRC reject");
            emu_end;
        end

        if (FIRST_RUN <= 6 && 6 <= LAST_RUN) begin
            // ---- EMU-R6: ECC single-bit repair ----
            emu_begin("R6 ECC: single bit flip corrected");
            emu_cmd(8'h20, 8'd11,  0, 1, 32'hA5, 0, 8'h00, "R6 reading 11");
            emu_cmd(8'h20, 8'd12,  0, 1, 32'hA5, 0, 8'h00, "R6 reading 12");
            emu_cmd(8'h20, 8'd13,  0, 1, 32'hA5, 0, 8'h00, "R6 reading 13");
            emu_cmd(8'h31, 8'h06,  0, 1, 32'hA5, 0, 8'h00, "R6 FLIP_TEST entry 6, 1 bit");
            emu_cmd(8'h30, 8'd1,   0, 4, 32'h000B0C0D, 0, 8'h00, "R6 FETCH_LOG 1: corrected");
            emu_end;
        end

        if (FIRST_RUN <= 7 && 7 <= LAST_RUN) begin
            // ---- EMU-R7: ECC double-bit detection ----
            emu_begin("R7 ECC: double bit flip detected (0xFF)");
            emu_cmd(8'h20, 8'd11,  0, 1, 32'hA5, 0, 8'h00, "R7 reading 11");
            emu_cmd(8'h20, 8'd12,  0, 1, 32'hA5, 0, 8'h00, "R7 reading 12");
            emu_cmd(8'h20, 8'd13,  0, 1, 32'hA5, 0, 8'h00, "R7 reading 13");
            emu_cmd(8'h31, 8'h0E,  0, 1, 32'hA5, 0, 8'h00, "R7 FLIP_TEST entry 6, 2 bits");
            emu_cmd(8'h30, 8'd1,   0, 4, 32'h000BFF0D, 0, 8'h00, "R7 FETCH_LOG 1: flagged FF");
            emu_end;
        end

        if (FIRST_RUN <= 8 && 8 <= LAST_RUN) begin
            // ---- EMU-R8: remote threshold update ----
            emu_begin("R8 remote threshold update from HQ");
            emu_cmd(8'h40, 8'h03,  0, 1, 32'hA5, 0, 8'h00, "R8 STAGE_HIGH 0x03");
            emu_cmd(8'h41, 8'h20,  0, 1, 32'hA5, 0, 8'h00, "R8 SET_ALERT 8.00 m");
            emu_cmd(8'h20, 8'd120, 0, 1, 32'hA5, 1, 8'h10, "R8 8.00 m now Alert");
            emu_cmd(8'h40, 8'h04,  0, 1, 32'hA5, 0, 8'h00, "R8 STAGE_HIGH 0x04");
            emu_cmd(8'h41, 8'h4C,  0, 1, 32'h3C, 0, 8'h00, "R8 Alert 11.00 m > Warning rejected");
            emu_end;
        end

        // ==== end of scenarios ====
        $display("tb_platform_flood: runs R%0d..R%0d, %0d checks, %0d failures", FIRST_RUN, LAST_RUN, checks, errors);
        if (errors == 0) $display("tb_platform_flood PASSED");
        else             $display("tb_platform_flood FAILED");
        $finish;
    end

    initial begin
        #(BYTE_NS * 3000);
        $display("tb_platform_flood: watchdog expired");
        $display("tb_platform_flood FAILED");
        $finish;
    end
endmodule
