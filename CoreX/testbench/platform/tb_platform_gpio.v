`timescale 1ns / 1ps

// ChipInventor platform test: GPIO on the whole SoC, running
// firmware/gpio_follow.s (guide 1.3.2 + the missing shift: P1 follows P0).
// Canvas IMEM block: IMEM_GPIO_FOLLOW.
//
// The platform simulates its own hdl.v, where the canvas has dropped the
// GPIO_PADS.pins_io connection, so the chip pins can't be used here. This
// test works one step inside the pads instead: it drives GPIO's pin input
// and watches GPIO's pin outputs through the hierarchy. That still exercises
// core -> decoder -> GPIO -> firmware end to end; only the 8 pad assigns are
// left out (tb_gpio_pads_canvas covers those).
//
// If the canvas renames the GPIO block, change GPIO_INST below to the new
// instance name from hdl.v (search for "GPIO blk").
`define GPIO_INST DUT.blk4579_59

module testbench();

    localparam integer CLK_NS  = 40;     // 25 MHz
    localparam integer MAX_LAT = 80;     // cycles from P0 change to P1

    reg clk = 0, rst = 1;
    always #(CLK_NS / 2) clk = ~clk;

    top DUT (.clk_i(clk), .rst_i(rst), .rx_i(1'b1), .tx_o());

    reg  [7:0] pins_in = 8'h00;          // what the board puts on the pins
    wire [7:0] pins_out = `GPIO_INST.o_Pins_Out;   // DATAOUT
    wire [7:0] pins_oe  = `GPIO_INST.o_Pins_Oe;    // DATADIR, 1 = output

    initial force `GPIO_INST.i_Pins_In = pins_in;

    integer checks = 0, errors = 0, k, lat, max_lat = 0;

    task check(input cond, input [8*56-1:0] what, input [31:0] got, input [31:0] want);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("  [FAIL] t=%0t %0s: got 0x%0h, expected 0x%0h", $time, what, got, want);
            end
        end
    endtask

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(2, testbench);
        $display("GPIO on the SoC: firmware makes P1 follow P0");

        repeat (4) @(posedge clk);
        @(negedge clk) rst = 0;
        #1 check(pins_oe === 8'h00, "all pins inputs after reset (DATADIR = 0)", pins_oe, 0);

        // Firmware sets DATADIR = 0x02: P1 output, every other pin input.
        k = 0;
        while (pins_oe !== 8'h02 && k < 400) begin @(posedge clk); k = k + 1; end
        check(pins_oe === 8'h02, "firmware sets DATADIR = 0x02 (only P1 output)", pins_oe, 8'h02);
        $display("  DATADIR = 0x%02h after %0d cycles", pins_oe, k);

        // P1 must follow P0; the other input pins change too and must not matter.
        for (k = 0; k < 10; k = k + 1) begin
            @(negedge clk);
            pins_in[0]   = ~pins_in[0];
            pins_in[7:2] = $random;
            lat = 0;
            while (pins_out[1] !== pins_in[0] && lat < 10 * MAX_LAT) begin
                @(posedge clk); lat = lat + 1;
            end
            check(pins_out[1] === pins_in[0], "P1 follows P0", pins_out[1], pins_in[0]);
            check(lat <= MAX_LAT, "P0 -> P1 latency within bound (cycles)", lat, MAX_LAT);
            if (lat > max_lat) max_lat = lat;
            $display("  P0 = %b -> P1 = %b after %0d cycles", pins_in[0], pins_out[1], lat);
            repeat (2 * MAX_LAT) @(posedge clk);
            check(pins_out[1] === pins_in[0], "P1 stable while P0 is stable", pins_out[1], pins_in[0]);
            check(pins_oe === 8'h02, "DATADIR still 0x02", pins_oe, 8'h02);
        end

        $display("tb_platform_gpio: P1 followed P0 through 10 edges, worst latency %0d cycles", max_lat);
        $display("tb_platform_gpio: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_platform_gpio PASSED");
        else             $display("tb_platform_gpio FAILED");
        $finish;
    end

    initial begin
        #(CLK_NS * 50_000);
        $display("tb_platform_gpio: watchdog expired");
        $display("tb_platform_gpio FAILED");
        $finish;
    end
endmodule
