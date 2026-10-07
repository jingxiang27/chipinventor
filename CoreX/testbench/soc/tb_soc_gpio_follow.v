`timescale 1ns / 1ps

// System test: firmware/gpio_follow.s -- the Block Guide 1.3.2 example with
// the one-line fix (slli t0, t0, 1) so P1 really follows P0, as its comments
// intend. Black box -- only chip pins are used, so this runs unchanged on a
// canvas export (whose new instance names differ).
//
// Expected: DATADIR = 0x02 (P1 output, rest inputs), then forever
// DATAOUT <= DATAIN << 1. P1 follows P0; no other pin is ever driven.
module testbench();

    localparam integer CLK_NS  = 40;     // 25 MHz, the canvas CLOCK_PERIOD
    localparam integer MAX_LAT = 80;     // cycles from P0 change to P1 (loop + sync)

    reg clk = 0, rst = 1;
    always #(CLK_NS / 2) clk = ~clk;

    wire [7:0] pins_io;
    reg  [7:0] ext_val = 0;
    // The board drives every pin except P1; P1 has a pull-up so an
    // undriven P1 (before the firmware configures it) reads 1, not z.
    genvar g;
    generate for (g = 0; g < 8; g = g + 1) begin : board
        if (g == 1) begin : pu
            pullup (pins_io[g]);
        end else begin : drv
            assign pins_io[g] = ext_val[g];
        end
    end endgenerate

    top DUT (.clk_i(clk), .rst_i(rst), .rx_i(1'b1), .tx_o(), .pins_io_0(pins_io[0]), .pins_io_1(pins_io[1]), .pins_io_2(pins_io[2]), .pins_io_3(pins_io[3]), .pins_io_4(pins_io[4]), .pins_io_5(pins_io[5]), .pins_io_6(pins_io[6]), .pins_io_7(pins_io[7]));

    integer checks = 0, errors = 0, k, lat, max_lat = 0;

    task check(input cond, input [8*72-1:0] what, input [31:0] got, input [31:0] want);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("  [FAIL] t=%0t %0s: got 0x%0h, expected 0x%0h", $time, what, got, want);
            end
        end
    endtask

    // Wait until P1 == want; returns the number of cycles it took.
    task wait_p1(input want, output integer cycles);
        begin
            cycles = 0;
            while (pins_io[1] !== want && cycles < 10 * MAX_LAT) begin
                @(posedge clk); cycles = cycles + 1;
            end
        end
    endtask

    // Nothing but P1 may ever be driven by the chip: an input pin the chip
    // also drove would show as x against the board's driver.
    always @(posedge clk)
        if (!rst && ^{pins_io[7:2], pins_io[0]} === 1'bx) begin
            errors = errors + 1;
            $display("  [FAIL] t=%0t contention on an input pin: pins_io=%b", $time, pins_io);
        end

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);

        ext_val = 8'b1010_1100;              // P0 = 0, P2..P7 a mixed pattern
        repeat (4) @(posedge clk);
        @(negedge clk) rst = 0;
        #1 check(pins_io[1] === 1'b1, "P1 undriven (input) right after reset", pins_io[1], 1);

        // Firmware configures DATADIR = 0x02, then copies P0 (= 0) to P1.
        wait_p1(1'b0, lat);
        check(lat < 10 * MAX_LAT, "firmware takes P1 over as an output (P0=0)", pins_io[1], 0);
        $display("INFO: P1 driven by firmware %0d cycles after reset", lat);

        // P1 must follow P0, both directions, with bounded latency.
        for (k = 0; k < 40; k = k + 1) begin
            @(negedge clk);
            ext_val[0] = ~ext_val[0];
            ext_val[7:2] = $random;          // inputs change too; must never be driven
            wait_p1(ext_val[0], lat);
            check(pins_io[1] === ext_val[0], "P1 follows P0", pins_io[1], ext_val[0]);
            check(lat <= MAX_LAT, "P0 -> P1 latency within bound (cycles)", lat, MAX_LAT);
            if (lat > max_lat) max_lat = lat;
            // ...and holds while P0 is stable
            repeat (3 * MAX_LAT) @(posedge clk);
            check(pins_io[1] === ext_val[0], "P1 stable while P0 is stable", pins_io[1], ext_val[0]);
            check(pins_io[7:2] === ext_val[7:2] && pins_io[0] === ext_val[0],
                  "input pins carry only the board's values", pins_io, ext_val);
        end

        // A pulse on P0 shorter than the loop may be missed -- that's the
        // polling firmware, not the hardware -- but a long one must not be.
        @(negedge clk) ext_val[0] = ~ext_val[0];
        repeat (2 * MAX_LAT) @(posedge clk);
        @(negedge clk) ext_val[0] = ~ext_val[0];
        wait_p1(ext_val[0], lat);
        check(pins_io[1] === ext_val[0], "P1 returns after a long P0 pulse", pins_io[1], ext_val[0]);

        $display("tb_soc_gpio_follow: P1 followed P0 through 41 edges, worst latency %0d cycles", max_lat);
        $display("tb_soc_gpio_follow: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_soc_gpio_follow PASSED");
        else             $display("tb_soc_gpio_follow FAILED");
        $finish;
    end

    initial begin
        #(CLK_NS * 200_000);
        $display("tb_soc_gpio_follow: watchdog expired");
        $display("tb_soc_gpio_follow FAILED");
        $finish;
    end
endmodule
