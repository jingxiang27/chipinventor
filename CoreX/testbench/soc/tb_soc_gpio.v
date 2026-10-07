`timescale 1ns / 1ps

// System test: Block Guide 1.3.2 GPIO example, VERBATIM (firmware/gpio_example.s)
// on the whole SoC. Black box -- chip pins only, so it runs unchanged on a
// canvas export.
//
// What the verbatim code actually does (see the note in gpio_example.s):
// DATADIR = 0x02, then forever DATAOUT <= DATAIN. P0 lands in DATAOUT bit 0,
// which drives nothing (P0 is an input). P1 is driven with DATAIN bit 1 --
// P1's own input value, frozen when P1 became an output (guide 1.3.1). So:
//   * P1 is taken over by the chip (strong drive) shortly after reset,
//   * at the level it had before configuration, and holds it forever,
//     whatever P0 does,
//   * no other pin is ever driven.
// Run twice: P1 weakly pulled up, then pulled down. Getting 1 and then 0 is
// the §1.3.1 freeze made visible. For "P1 follows P0" see tb_soc_gpio_follow.
module testbench();

    localparam integer CLK_NS = 40;     // 25 MHz

    reg clk = 0, rst = 1;
    always #(CLK_NS / 2) clk = ~clk;

    wire [7:0] pins_io;
    reg  [7:0] ext_val = 0;
    reg        pull = 1'b1;              // board resistor on P1
    genvar g;
    generate for (g = 0; g < 8; g = g + 1) begin : board
        if (g == 1) begin : pu
            assign (weak1, weak0) pins_io[g] = pull;
        end else begin : drv
            assign pins_io[g] = ext_val[g];
        end
    end endgenerate

    top DUT (.clk_i(clk), .rst_i(rst), .rx_i(1'b1), .tx_o(), .pins_io_0(pins_io[0]), .pins_io_1(pins_io[1]), .pins_io_2(pins_io[2]), .pins_io_3(pins_io[3]), .pins_io_4(pins_io[4]), .pins_io_5(pins_io[5]), .pins_io_6(pins_io[6]), .pins_io_7(pins_io[7]));

    integer checks = 0, errors = 0, k, n;

    task check(input cond, input [8*72-1:0] what, input [31:0] got, input [31:0] want);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("  [FAIL] t=%0t %0s: got 0x%0h, expected 0x%0h", $time, what, got, want);
            end
        end
    endtask

    // "St1", "We0", ... -- who is driving P1 and to what
    function [8*3-1:0] p1_strength;
        input dummy;
        reg [8*8-1:0] s;
        begin
            $sformat(s, "%v", pins_io[1]);
            p1_strength = s[8*3-1:0];
        end
    endfunction
    // A function, not a wire: a wire built from a function call is only
    // re-evaluated when the call's arguments change, which here is never.
    function p1_driven;
        input dummy;
        p1_driven = (p1_strength(0) == "St0") || (p1_strength(0) == "St1");
    endfunction

    always @(posedge clk)
        if (!rst && ^{pins_io[7:2], pins_io[0]} === 1'bx) begin
            errors = errors + 1;
            $display("  [FAIL] t=%0t contention on an input pin: pins_io=%b", $time, pins_io);
        end

    task run_phase(input v);
        begin
            pull = v; ext_val = 8'b1010_1100;
            rst = 1; repeat (4) @(posedge clk);
            @(negedge clk) rst = 0;
            #1 check(!p1_driven(0) && pins_io[1] === v, "P1 undriven after reset (only the pull)", pins_io[1], v);

            // Firmware configures P1 as an output; after the first loop pass
            // it drives DATAIN[1], which holds the pulled level.
            n = 0;
            while (!(p1_driven(0) && pins_io[1] === v) && n < 400) begin @(posedge clk); n = n + 1; end
            check(p1_driven(0), "chip drives P1 (strong) after configuration", p1_driven(0), 1);
            check(pins_io[1] === v, "P1 driven at its pre-configuration level", pins_io[1], v);
            $display("INFO: pull=%0d: P1 driven %s by the chip %0d cycles after reset", v, p1_strength(0), n);

            // P0 toggles; P1 must not move, not even for a cycle.
            for (k = 0; k < 40; k = k + 1) begin
                @(negedge clk);
                ext_val[0] = ~ext_val[0];
                ext_val[7:2] = $random;
                repeat (100) begin
                    @(posedge clk);
                    check(p1_driven(0) && pins_io[1] === v,
                          "P1 holds its frozen level while P0 toggles", pins_io[1], v);
                end
            end
            check(pins_io[7:2] === ext_val[7:2] && pins_io[0] === ext_val[0],
                  "input pins carry only the board's values", pins_io, ext_val);
        end
    endtask

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);
        run_phase(1'b1);
        run_phase(1'b0);
        $display("tb_soc_gpio: verbatim 1.3.2 code: P1 froze at 1 (pull-up) and 0 (pull-down), ignored 80 P0 edges");
        $display("tb_soc_gpio: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_soc_gpio PASSED");
        else             $display("tb_soc_gpio FAILED");
        $finish;
    end

    initial begin
        #(CLK_NS * 200_000);
        $display("tb_soc_gpio: watchdog expired");
        $display("tb_soc_gpio FAILED");
        $finish;
    end
endmodule
