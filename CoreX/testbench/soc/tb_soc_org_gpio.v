`timescale 1ns / 1ps

// System test: the organizer's gpio.s (firmware/organizer_gpio.s) on the
// whole SoC, chip pins only. DATADIR |= 0xF0 (P3-P0 inputs, P7-P4 outputs),
// then forever P7-P4 <= P3-P0. Checks every one of the 16 nibble values,
// that P7-P4 are strongly driven, and that P3-P0 are never driven by the chip.
module testbench();

    localparam integer CLK_NS  = 40;     // 25 MHz
    localparam integer MAX_LAT = 80;     // cycles from input change to output

    reg clk = 0, rst = 1;
    always #(CLK_NS / 2) clk = ~clk;

    wire [7:0] pins_io;
    reg  [3:0] board = 4'h0;             // the board drives P3-P0 only
    assign pins_io[3:0] = board;

    top DUT (.clk_i(clk), .rst_i(rst), .rx_i(1'b1), .tx_o(), .pins_io_0(pins_io[0]), .pins_io_1(pins_io[1]), .pins_io_2(pins_io[2]), .pins_io_3(pins_io[3]), .pins_io_4(pins_io[4]), .pins_io_5(pins_io[5]), .pins_io_6(pins_io[6]), .pins_io_7(pins_io[7]));

    integer checks = 0, errors = 0, v, lat, max_lat = 0, order [0:15];

    task check(input cond, input [8*64-1:0] what, input [31:0] got, input [31:0] want);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("  [FAIL] t=%0t %0s: got 0x%0h, expected 0x%0h", $time, what, got, want);
            end
        end
    endtask

    // An input pin also driven by the chip would read x against the board.
    always @(posedge clk)
        if (!rst && ^pins_io[3:0] === 1'bx) begin
            errors = errors + 1;
            $display("  [FAIL] t=%0t contention on P3-P0: pins_io=%b", $time, pins_io);
        end

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);
        // Every nibble once, in a scrambled order (so each step changes
        // several bits at a time).
        for (v = 0; v < 16; v = v + 1) order[v] = (v * 7 + 3) % 16;

        repeat (4) @(posedge clk);
        @(negedge clk) rst = 0;
        #1 check(pins_io[7:4] === 4'bzzzz, "P7-P4 undriven right after reset", pins_io[7:4], 4'hz);

        for (v = 0; v < 16; v = v + 1) begin
            @(negedge clk) board = order[v];
            lat = 0;
            while (pins_io[7:4] !== board && lat < 10 * MAX_LAT) begin @(posedge clk); lat = lat + 1; end
            check(pins_io[7:4] === board, "P7-P4 = P3-P0", pins_io[7:4], board);
            if (v > 0) begin
                check(lat <= MAX_LAT, "input -> output latency within bound (cycles)", lat, MAX_LAT);
                if (lat > max_lat) max_lat = lat;
            end
            repeat (2 * MAX_LAT) @(posedge clk);
            check(pins_io[7:4] === board, "P7-P4 stable while P3-P0 stable", pins_io[7:4], board);
        end

        $display("tb_soc_org_gpio: all 16 nibbles copied P3-P0 -> P7-P4, worst latency %0d cycles", max_lat);
        $display("tb_soc_org_gpio: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_soc_org_gpio PASSED");
        else             $display("tb_soc_org_gpio FAILED");
        $finish;
    end

    initial begin
        #(CLK_NS * 100_000);
        $display("tb_soc_org_gpio: watchdog expired");
        $display("tb_soc_org_gpio FAILED");
        $finish;
    end
endmodule
