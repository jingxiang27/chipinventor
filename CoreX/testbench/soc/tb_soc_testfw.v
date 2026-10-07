`timescale 1ns / 1ps

// System test: the organizer's test firmware (firmware/organizer_main.s) on
// the whole SoC, driven the way `./emu` drives the FPGA:
//     ./emu -d 0xF0 -i <nibble> -t1 <byte> -r1 <byte> -o <nibble << 4>
// Each loop pass copies P3-P0 to P7-P4, then blocks until a byte arrives and
// echoes it (with TRANSMIT). So a new input nibble only reaches P7-P4 after
// the next byte has been echoed -- the "order matters" behaviour from the
// lecture, checked explicitly here.
module testbench();

    localparam integer CLK_NS  = 40;                       // 25 MHz
    localparam integer DIVISOR = 25_000_000 / 115_200;     // 217
    localparam real    BIT_NS  = DIVISOR * CLK_NS;
    localparam integer N       = 8;

    reg clk = 0, rst = 1;
    always #(CLK_NS / 2) clk = ~clk;

    reg  rx = 1'b1;
    wire tx;
    wire [7:0] pins_io;
    reg  [3:0] board = 4'h0;
    assign pins_io[3:0] = board;

    top DUT (.clk_i(clk), .rst_i(rst), .rx_i(rx), .tx_o(tx), .pins_io_0(pins_io[0]), .pins_io_1(pins_io[1]), .pins_io_2(pins_io[2]), .pins_io_3(pins_io[3]), .pins_io_4(pins_io[4]), .pins_io_5(pins_io[5]), .pins_io_6(pins_io[6]), .pins_io_7(pins_io[7]));

    integer checks = 0, errors = 0, i, k, mk;
    reg [7:0] got_b, bytes [0:N-1];
    reg [3:0] nib [0:N-1];
    reg st, sp;

    task check(input cond, input [8*64-1:0] what, input [31:0] got, input [31:0] want);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("  [FAIL] t=%0t %0s: got 0x%0h, expected 0x%0h", $time, what, got, want);
            end
        end
    endtask

    task host_send(input [7:0] b);
        begin
            rx = 1'b0; #(BIT_NS);
            for (k = 0; k < 8; k = k + 1) begin rx = b[k]; #(BIT_NS); end
            rx = 1'b1; #(BIT_NS);
        end
    endtask

    task host_recv(output [7:0] b, output ok);
        integer w;
        begin
            ok = 1'b0; w = 0;
            while (tx !== 1'b0 && w < 30 * DIVISOR) begin @(posedge clk); w = w + 1; end
            if (tx === 1'b0) begin
                #(BIT_NS / 2.0) st = tx;
                for (mk = 0; mk < 8; mk = mk + 1) begin #(BIT_NS) b[mk] = tx; end
                #(BIT_NS) sp = tx;
                ok = (st === 1'b0) && (sp === 1'b1);
            end
        end
    endtask

    always @(posedge clk)
        if (!rst && ^pins_io[3:0] === 1'bx) begin
            errors = errors + 1;
            $display("  [FAIL] t=%0t contention on P3-P0: pins_io=%b", $time, pins_io);
        end

    reg ok;
    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);
        bytes[0] = 8'h20; nib[0] = 4'h2;       // the lecture's example: -i 0x02 -t1 0x20
        for (i = 1; i < N; i = i + 1) begin bytes[i] = $random; nib[i] = $random; end

        repeat (4) @(posedge clk);
        @(negedge clk) rst = 0;
        repeat (DIVISOR) @(posedge clk);
        check(pins_io[7:4] === 4'h0, "after boot P7-P4 = initial P3-P0 (0)", pins_io[7:4], 0);

        for (i = 0; i < N; i = i + 1) begin
            // -i : new input nibble. The firmware is blocked waiting for RX,
            // so the outputs must NOT change yet.
            @(negedge clk) board = nib[i];
            repeat (300) @(posedge clk);
            if (i > 0 && nib[i] != nib[i-1])
                check(pins_io[7:4] === nib[i-1], "outputs hold until a byte is echoed", pins_io[7:4], nib[i-1]);

            // -t1 / -r1 : send a byte, expect it back
            fork
                host_send(bytes[i]);
                host_recv(got_b, ok);
            join
            check(ok, "echo frame start/stop bits", ok, 1);
            check(got_b === bytes[i], "echoed byte", got_b, bytes[i]);

            // -o : after the echo the loop has passed the GPIO copy again
            repeat (100) @(posedge clk);
            check(pins_io[7:4] === nib[i], "P7-P4 = P3-P0 after the echo", pins_io[7:4], nib[i]);
            $display("  step %0d: -i 0x%02h -t1 0x%02h -r1 0x%02h -o 0x%02h", i,
                     nib[i], bytes[i], got_b, {pins_io[7:4], 4'h0});
        end

        $display("tb_soc_testfw: %0d emu-style steps passed through GPIO + UART", N);
        $display("tb_soc_testfw: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_soc_testfw PASSED");
        else             $display("tb_soc_testfw FAILED");
        $finish;
    end

    initial begin
        #(BIT_NS * 30 * (N + 4));
        $display("tb_soc_testfw: watchdog expired");
        $display("tb_soc_testfw FAILED");
        $finish;
    end
endmodule
