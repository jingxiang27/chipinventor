`timescale 1ns / 1ps

// ChipInventor platform test: Block Guide 2.3.3 UART echo on the whole SoC.
// Canvas IMEM block: IMEM_ECHO.
//
// A short version of testbench/soc/tb_soc_echo.v sized for the platform:
// 4 bytes instead of 24 (the full one writes a ~51 MB waveform), and the
// waveform holds only the testbench and top-level signals. Uses only
// rx_i / tx_o, so it works on the platform's own (unpatched) hdl.v.
//
// The first byte is 20, as in the organizer's `./emu -t1 20 -r1 20`.
module testbench();

    localparam integer CLK_NS  = 40;                       // 25 MHz
    localparam integer DIVISOR = 25_000_000 / 115_200;     // 217 clocks/bit
    localparam real    BIT_NS  = DIVISOR * CLK_NS;         // 8680 ns
    localparam integer N       = 4;

    reg clk = 0, rst = 1;
    always #(CLK_NS / 2) clk = ~clk;

    reg  rx = 1'b1;           // host -> chip
    wire tx;                  // chip -> host

    top DUT (.clk_i(clk), .rst_i(rst), .rx_i(rx), .tx_o(tx));

    reg [7:0] msg [0:N-1];
    integer checks = 0, errors = 0, got_n = 0, i, k, mk;
    reg [7:0] got_b;
    reg st, sp;

    task check(input cond, input [8*48-1:0] what, input [31:0] got, input [31:0] want);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("  [FAIL] t=%0t %0s: got 0x%0h, expected 0x%0h", $time, what, got, want);
            end
        end
    endtask

    // Host receiver: decodes every frame on tx_o at bit centres.
    initial begin
        @(negedge rst);
        forever begin
            @(negedge tx);
            #(BIT_NS / 2.0) st = tx;
            for (mk = 0; mk < 8; mk = mk + 1) begin #(BIT_NS) got_b[mk] = tx; end
            #(BIT_NS) sp = tx;
            check(st === 1'b0 && sp === 1'b1, "echo frame start/stop bits", {st, sp}, 2'b01);
            if (got_n >= N) check(1'b0, "extra frame nobody sent", got_b, 0);
            else begin
                check(got_b === msg[got_n], "echoed byte", got_b, msg[got_n]);
                $display("  byte %0d: sent 0x%02h (%0d), echoed 0x%02h (%0d)",
                         got_n, msg[got_n], msg[got_n], got_b, got_b);
            end
            got_n = got_n + 1;
        end
    end

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(2, testbench);          // testbench + top-level nets only
        msg[0] = 8'd20; msg[1] = 8'h55; msg[2] = 8'hAA; msg[3] = 8'hFF;
        $display("UART echo on the SoC: 25 MHz, 115200 baud, %0d bytes", N);

        repeat (4) @(posedge clk);
        @(negedge clk) rst = 0;
        check(tx === 1'b1, "tx_o idles high after reset", tx, 1);
        repeat (DIVISOR) @(posedge clk);  // firmware boots; line idle

        for (i = 0; i < N; i = i + 1) begin
            rx = 1'b0; #(BIT_NS);                                   // start
            for (k = 0; k < 8; k = k + 1) begin rx = msg[i][k]; #(BIT_NS); end
            rx = 1'b1; #(BIT_NS);                                   // stop
            #(BIT_NS * 2);                                          // idle gap
        end

        #(BIT_NS * 14);                   // last echo drains
        check(got_n == N, "number of echoed frames", got_n, N);

        $display("tb_platform_echo: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_platform_echo PASSED");
        else             $display("tb_platform_echo FAILED");
        $finish;
    end

    initial begin
        #(BIT_NS * 12 * (N + 10));
        $display("tb_platform_echo: watchdog expired (%0d of %0d echoed)", got_n, N);
        $display("tb_platform_echo FAILED");
        $finish;
    end
endmodule
