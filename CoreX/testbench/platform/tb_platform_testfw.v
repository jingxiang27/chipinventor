`timescale 1ns / 1ps

// ChipInventor platform test: the organizer's test firmware
// (firmware/organizer_main.s: GPIO P3-P0 -> P7-P4 copy + UART echo with
// TRANSMIT) on the whole SoC. Canvas IMEM block: IMEM_TESTFW.
//
// Driven like `./emu -d 0xF0 -i <nib> -t1 <byte> -r1 <byte> -o <nib<<4>`.
// As in tb_platform_gpio, the platform's hdl.v has GPIO_PADS.pins_io dropped,
// so the pins are reached one step inside the pads: GPIO's i_Pins_In is
// forced and o_Pins_Out / o_Pins_Oe are watched. If the canvas renames the
// GPIO block, change GPIO_INST (search hdl.v for "GPIO blk").
`define GPIO_INST DUT.blk4579_59

module testbench();

    localparam integer CLK_NS  = 40;                       // 25 MHz
    localparam integer DIVISOR = 25_000_000 / 115_200;     // 217
    localparam real    BIT_NS  = DIVISOR * CLK_NS;
    localparam integer N       = 4;

    reg clk = 0, rst = 1;
    always #(CLK_NS / 2) clk = ~clk;

    reg  rx = 1'b1;
    wire tx;
    top DUT (.clk_i(clk), .rst_i(rst), .rx_i(rx), .tx_o(tx));

    reg  [7:0] pins_in = 8'h00;
    wire [7:0] pins_out = `GPIO_INST.o_Pins_Out;
    wire [7:0] pins_oe  = `GPIO_INST.o_Pins_Oe;
    initial force `GPIO_INST.i_Pins_In = pins_in;

    integer checks = 0, errors = 0, i, k, mk;
    reg [7:0] got_b, bytes [0:N-1];
    reg [3:0] nib [0:N-1];
    reg st, sp, ok;

    task check(input cond, input [8*56-1:0] what, input [31:0] got, input [31:0] want);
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

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(2, testbench);
        bytes[0] = 8'h20; nib[0] = 4'h2;       // the lecture's example
        bytes[1] = 8'hA5; nib[1] = 4'hF;
        bytes[2] = 8'h00; nib[2] = 4'h9;
        bytes[3] = 8'hFF; nib[3] = 4'h6;
        $display("Organizer test firmware on the SoC: GPIO nibble copy + UART echo");

        repeat (4) @(posedge clk);
        @(negedge clk) rst = 0;
        repeat (DIVISOR) @(posedge clk);
        check(pins_oe === 8'hF0, "firmware sets DATADIR = 0xF0", pins_oe, 8'hF0);

        for (i = 0; i < N; i = i + 1) begin
            @(negedge clk) pins_in[3:0] = nib[i];
            repeat (300) @(posedge clk);
            fork
                host_send(bytes[i]);
                host_recv(got_b, ok);
            join
            check(ok, "echo frame start/stop bits", ok, 1);
            check(got_b === bytes[i], "echoed byte", got_b, bytes[i]);
            repeat (100) @(posedge clk);
            check(pins_out[7:4] === nib[i], "P7-P4 = P3-P0 after the echo", pins_out[7:4], nib[i]);
            $display("  step %0d: -i 0x%02h -t1 0x%02h -> -r1 0x%02h, -o 0x%02h", i,
                     nib[i], bytes[i], got_b, {pins_out[7:4], 4'h0});
        end

        $display("tb_platform_testfw: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_platform_testfw PASSED");
        else             $display("tb_platform_testfw FAILED");
        $finish;
    end

    initial begin
        #(BIT_NS * 30 * (N + 4));
        $display("tb_platform_testfw: watchdog expired");
        $display("tb_platform_testfw FAILED");
        $finish;
    end
endmodule
