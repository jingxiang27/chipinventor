`timescale 1ns / 1ps

// ChipInventor platform test: RackSentinel. Paste apps/rack_sentinel/hdl_rack.v
// as the design and this file as the testbench. Runs the 9 self-contained ./emu
// demonstrations (each from reset, <= 8 reply bytes) and prints the verified
// ./emu command line for each ("EMU RUN"). GENERATED from tb_soc_rack.v by
// gen_platform_tb.py -- edit that file instead.

// Canvas instance names (the same in stage3_top.v): register file (x6 = t1 is
// the inter-byte timeout counter) and DMEM (state words).
`define RF   DUT.blk2832_43
`define DMEM DUT.blk2976_48

module testbench();

    // ---- Which emulator runs to execute (1..9) --------------------------
    // The ChipInventor platform stops simulations after ~3 ms of simulated
    // time: run the demos in batches by editing these two lines.
    // Simulated time per run (ms): R1 2.0, R2 2.3, R3 2.3, R4 2.7, R5 1.2, R6 2.7, R7 2.5, R8 2.6, R9 2.7
    // -- run one at a time: FIRST_RUN = LAST_RUN = k, for k = 1 .. 9.
    localparam integer FIRST_RUN = 1;
    localparam integer LAST_RUN  = 9;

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
            repeat (1000) @(posedge clk);          // > 2 sync flops + one poll of check_inputs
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
            repeat (DIVISOR * 16) @(posedge clk);   // boot: DATADIR, state, six default codewords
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


        // ==== emu runs begin ====
        if (FIRST_RUN <= 1 && 1 <= LAST_RUN) begin
            emu_begin("R1 normal rack: 22.0 C, 20 A, STATUS");
            emu_cmd(8'h20, 8'd44,  0, 1, 32'hA5, 1, 8'h00, "R1 TEMP 22.0 C");
            emu_cmd(8'h21, 8'd100, 0, 1, 32'hA5, 1, 8'h00, "R1 CURRENT 20.0 A");
            emu_cmd(8'h50, 8'h00,  0, 4, 32'h402C6400, 0, 8'h00, "R1 STATUS");
            emu_end;
        end
        if (FIRST_RUN <= 2 && 2 <= LAST_RUN) begin
            emu_begin("R2 heating up: Normal -> Warm (fan boost) -> Hot (fans max)");
            emu_cmd(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "R2 SET_RISE 0");
            emu_cmd(8'h20, 8'd53,  0, 1, 32'hA5, 1, 8'h00, "R2 26.5 C Normal");
            emu_cmd(8'h20, 8'd54,  0, 1, 32'hA5, 1, 8'h10, "R2 27.0 C Warm");
            emu_cmd(8'h20, 8'd64,  0, 1, 32'hA5, 1, 8'h20, "R2 32.0 C Hot");
            emu_end;
        end
        if (FIRST_RUN <= 3 && 3 <= LAST_RUN) begin
            emu_begin("R3 Critical -> EPO latched; reset refused until it cools; trip record");
            emu_cmd(8'h20, 8'd70,  0, 1, 32'hA5, 1, 8'hA0, "R3 35.0 C Critical, EPO");
            emu_in(4'h1);
            emu_out(8'hA0, "R3 reset refused while Critical");
            emu_in(4'h0);
            emu_cmd(8'h20, 8'd60,  0, 1, 32'hA5, 1, 8'h90, "R3 30.0 C Warm, EPO still latched");
            emu_in(4'h1);
            emu_out(8'h10, "R3 reset accepted");
            emu_in(4'h0);
            emu_cmd(8'h53, 8'h00,  0, 4, 32'h01460001, 0, 8'h00, "R3 TRIP_INFO: over-temperature at 35.0 C");
            emu_end;
        end
        if (FIRST_RUN <= 4 && 4 <= LAST_RUN) begin
            emu_begin("R4 cooling failure: thermal runaway trips the EPO before Warm");
            emu_cmd(8'h20, 8'd48,  0, 1, 32'hA5, 1, 8'h00, "R4 24.0 C");
            emu_cmd(8'h20, 8'd53,  0, 1, 32'hA5, 1, 8'h80, "R4 +2.5 C in one reading: EPO");
            emu_cmd(8'h20, 8'd54,  0, 1, 32'hA5, 1, 8'h90, "R4 27.0 C: Warm, EPO latched");
            emu_in(4'h1);
            emu_out(8'h10, "R4 reset accepted");
            emu_in(4'h0);
            emu_cmd(8'h53, 8'h00,  0, 4, 32'h02350001, 0, 8'h00, "R4 TRIP_INFO: runaway at 26.5 C");
            emu_end;
        end
        if (FIRST_RUN <= 5 && 5 <= LAST_RUN) begin
            emu_begin("R5 water leak on P1: EPO at once, reset only when dry");
            emu_in(4'h2);
            emu_out(8'h80, "R5 leak -> EPO");
            emu_in(4'h0);
            emu_out(8'h80, "R5 dry again: EPO stays latched");
            emu_in(4'h1);
            emu_out(8'h00, "R5 reset accepted");
            emu_in(4'h0);
            emu_cmd(8'h53, 8'h00,  0, 4, 32'h04000001, 0, 8'h00, "R5 TRIP_INFO: leak");
            emu_end;
        end
        if (FIRST_RUN <= 6 && 6 <= LAST_RUN) begin
            emu_begin("R6 power = V x I: overload at 80 % of a 32 A feed");
            emu_cmd(8'h21, 8'd100, 0, 1, 32'hA5, 1, 8'h00, "R6 20.0 A x 230 V = 4.60 kW");
            emu_cmd(8'h21, 8'd130, 0, 1, 32'hA5, 1, 8'h40, "R6 26.0 A = 5.98 kW: overload");
            emu_cmd(8'h21, 8'd125, 0, 1, 32'hA5, 1, 8'h00, "R6 25.0 A = 5.75 kW: ok");
            emu_cmd(8'h45, 8'd240, 0, 1, 32'hA5, 0, 8'h00, "R6 SET_VOLTAGE 240 V");
            emu_cmd(8'h21, 8'd125, 0, 1, 32'hA5, 1, 8'h40, "R6 25.0 A x 240 V = 6.00 kW: overload");
            emu_end;
        end
        if (FIRST_RUN <= 7 && 7 <= LAST_RUN) begin
            emu_begin("R7 energy metering: 3 minutes at 4.6 kW = 230 Wh (mulhu)");
            emu_cmd(8'h21, 8'd100, 0, 1, 32'hA5, 0, 8'h00, "R7 20.0 A, minute 1");
            emu_cmd(8'h21, 8'd100, 0, 1, 32'hA5, 0, 8'h00, "R7 20.0 A, minute 2");
            emu_cmd(8'h21, 8'd100, 0, 1, 32'hA5, 0, 8'h00, "R7 20.0 A, minute 3");
            emu_cmd(8'h51, 8'h00,  0, 4, 32'hE6000000, 0, 8'h00, "R7 ENERGY 230 Wh");
            emu_end;
        end
        if (FIRST_RUN <= 8 && 8 <= LAST_RUN) begin
            emu_begin("R8 memory fault, 1 bit: the Critical threshold is corrected, protection intact");
            emu_cmd(8'h31, 8'h02,  0, 1, 32'hA5, 0, 8'h00, "R8 FLIP_TEST: 1 bit in Critical");
            emu_cmd(8'h20, 8'd69,  0, 1, 32'hA5, 1, 8'h20, "R8 34.5 C is still Hot");
            emu_cmd(8'h20, 8'd70,  0, 1, 32'hA5, 1, 8'hA0, "R8 35.0 C is still Critical");
            emu_cmd(8'h52, 8'h00,  0, 4, 32'h00010000, 0, 8'h00, "R8 COUNTERS: 1 corrected");
            emu_end;
        end
        if (FIRST_RUN <= 9 && 9 <= LAST_RUN) begin
            emu_begin("R9 memory fault, 2 bits: fail-safe EPO until the setting is rewritten");
            emu_cmd(8'h31, 8'h12,  0, 1, 32'hA5, 0, 8'h00, "R9 FLIP_TEST: 2 bits in Critical");
            emu_cmd(8'h20, 8'd44,  0, 1, 32'hA5, 1, 8'h80, "R9 22.0 C: setting unreadable -> EPO");
            emu_in(4'h1);
            emu_out(8'h80, "R9 reset refused");
            emu_in(4'h0);
            emu_cmd(8'h43, 8'd70,  0, 1, 32'hA5, 0, 8'h00, "R9 SET_CRIT 35.0 C");
            emu_in(4'h1);
            emu_out(8'h00, "R9 reset accepted");
            emu_in(4'h0);
            emu_cmd(8'h53, 8'h00,  0, 4, 32'h082C0001, 0, 8'h00, "R9 TRIP_INFO: cause config");
            emu_end;
        end
        // ==== emu runs end ====

        $display("tb_platform_rack: runs R%0d..R%0d, %0d checks, %0d failures", FIRST_RUN, LAST_RUN, checks, errors);
        if (errors == 0) $display("tb_platform_rack PASSED");
        else             $display("tb_platform_rack FAILED");
        $finish;
    end

    initial begin
        #(BYTE_NS * 5000);
        $display("tb_platform_rack: watchdog expired");
        $display("tb_platform_rack FAILED");
        $finish;
    end
endmodule
