`timescale 1ns / 1ps

// System test: the guide's 2.3.3 echo AS PRINTED (firmware/uart_echo_guide.s)
// writes TXDATA but never sets TRANSMIT. On a spec UART (2.2.1; the lecture
// rules out auto-send on a TXDATA write) it must therefore echo NOTHING.
// This is the check that the UART is TRANSMIT-only -- including on a canvas
// export whose UART block overrides TX_ON_TXDATA_WRITE.
module testbench();

    localparam integer CLK_NS  = 40;                       // 25 MHz
    localparam integer DIVISOR = 25_000_000 / 115_200;
    localparam real    BIT_NS  = DIVISOR * CLK_NS;

    reg clk = 0, rst = 1;
    always #(CLK_NS / 2) clk = ~clk;

    reg  rx = 1'b1;
    wire tx;
    wire [7:0] pins_io;

    top DUT (.clk_i(clk), .rst_i(rst), .rx_i(rx), .tx_o(tx), .pins_io_0(pins_io[0]), .pins_io_1(pins_io[1]), .pins_io_2(pins_io[2]), .pins_io_3(pins_io[3]), .pins_io_4(pins_io[4]), .pins_io_5(pins_io[5]), .pins_io_6(pins_io[6]), .pins_io_7(pins_io[7]));

    integer checks = 0, errors = 0, i, k, frames = 0;
    reg [7:0] msg [0:2];

    task check(input cond, input [8*64-1:0] what, input [31:0] got, input [31:0] want);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("  [FAIL] t=%0t %0s: got 0x%0h, expected 0x%0h", $time, what, got, want);
            end
        end
    endtask

    // Count frames: each start bit, then skip the rest of that frame.
    initial begin
        @(negedge rst);
        forever begin
            @(negedge tx);
            frames = frames + 1;
            #(BIT_NS * 10);
        end
    end

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);
        msg[0] = 8'd20; msg[1] = 8'h55; msg[2] = 8'hA3;

        repeat (4) @(posedge clk);
        @(negedge clk) rst = 0;
        repeat (DIVISOR * 3) @(posedge clk);

        for (i = 0; i < 3; i = i + 1) begin
            rx = 1'b0; #(BIT_NS);
            for (k = 0; k < 8; k = k + 1) begin rx = msg[i][k]; #(BIT_NS); end
            rx = 1'b1; #(BIT_NS * 3);
        end
        #(BIT_NS * 30);                    // ample time for any (wrong) echo

        check(frames == 0, "frames on tx_o (TXDATA alone must not send)", frames, 0);
        check(tx === 1'b1, "tx_o idle", tx, 1);

        $display("tb_soc_echo_guide: guide's echo without TRANSMIT sent %0d frames (want 0)", frames);
        $display("tb_soc_echo_guide: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_soc_echo_guide PASSED");
        else             $display("tb_soc_echo_guide FAILED");
        $finish;
    end
endmodule
