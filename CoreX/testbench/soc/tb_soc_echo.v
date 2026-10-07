`timescale 1ns / 1ps

// System test: Block Guide 2.3.3 UART echo (firmware/uart_echo.s) running on
// the whole SoC at the real 25 MHz clock and 115200 baud. Black box -- only
// rx_i / tx_o are used, so it runs unchanged on a canvas export.
//
// Mirrors the organizer's host test (`./emu -t1 20 -r1 20`): send a byte,
// expect the same byte back. The first byte sent is 20.
module testbench();

    localparam integer CLK_NS  = 40;                       // 25 MHz
    localparam integer DIVISOR = 25_000_000 / 115_200;     // 217
    localparam real    BIT_NS  = DIVISOR * CLK_NS;         // 8680 ns
    localparam integer N       = 24;

    reg clk = 0, rst = 1;
    always #(CLK_NS / 2) clk = ~clk;

    reg  rx = 1'b1;           // host -> chip
    wire tx;                  // chip -> host
    wire [7:0] pins_io;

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

    // ---- bytes to send: emu's 20 first, then the edge patterns, then random
    reg [7:0] msg [0:N-1];
    integer i;
    initial begin
        msg[0] = 8'd20; msg[1] = 8'h00; msg[2] = 8'hFF; msg[3] = 8'h55;
        msg[4] = 8'hAA; msg[5] = 8'h01; msg[6] = 8'h80; msg[7] = 8'h7E;
        for (i = 8; i < N; i = i + 1) msg[i] = $random;
    end

    // ---- host transmitter
    task host_send(input [7:0] b, input real bit_ns);
        integer k;
        begin
            rx = 1'b0; #(bit_ns);
            for (k = 0; k < 8; k = k + 1) begin rx = b[k]; #(bit_ns); end
            rx = 1'b1; #(bit_ns);
        end
    endtask

    // ---- host receiver: decodes every frame on tx_o, in order
    integer got_n = 0, mk;
    reg [7:0] got_b;
    reg st, sp;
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
                if (got_n == 0) $display("INFO: emu-style test: sent 20, echoed %0d", got_b);
            end
            got_n = got_n + 1;
        end
    end

    real err;
    integer gap;
    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);

        repeat (4) @(posedge clk);
        @(negedge clk) rst = 0;
        check(tx === 1'b1, "tx_o idles high after reset", tx, 1);
        repeat (DIVISOR * 3) @(posedge clk);        // firmware boot, line idle

        // Phase 1: exact baud, back to back (stop bit straight into next start).
        for (i = 0; i < N / 2; i = i + 1) host_send(msg[i], BIT_NS);

        // Phase 2: host clock +/-2 % off with 1-3 idle bits between frames
        // (an echo with no FIFO can't absorb a *faster* continuous stream).
        for (i = N / 2; i < N; i = i + 1) begin
            err = (i % 2) ? 1.02 : 0.98;
            host_send(msg[i], BIT_NS * err);
            gap = 1 + (i % 3);
            #(BIT_NS * gap);
        end

        #(BIT_NS * 30);                              // last echo drains; nothing more
        check(got_n == N, "number of echoed frames", got_n, N);
        check(tx === 1'b1, "tx_o idle at the end", tx, 1);

        $display("tb_soc_echo: sent %0d bytes, %0d echoed back", N, got_n);
        $display("tb_soc_echo: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_soc_echo PASSED");
        else             $display("tb_soc_echo FAILED");
        $finish;
    end

    initial begin
        #(BIT_NS * 12 * (N + 20));
        $display("tb_soc_echo: watchdog expired (%0d of %0d echoed)", got_n, N);
        $display("tb_soc_echo FAILED");
        $finish;
    end
endmodule
