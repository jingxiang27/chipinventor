`timescale 1ns / 1ps

// Official Stage 3 GPIO + UART test firmware (CCX_Malaysia_Edition_Stage_3/
// RVBL-GPIO-UART-Test-Firmware, ROM IMEM_TESTFW) on the whole SoC, written to
// that README's "Testbench requirements" and "Expected evidence":
//   * GPIO: 0xA applied to P3-P0 BEFORE the firmware's first GPIO read,
//           expect 0xA on P7-P4 (DATAOUT = 0xA0);
//   * UART: send 0x30 through RX, expect 0x30 back through TX;
//   * a timeout with a clear failure if a response is missing;
//   * the waveform shows clock, reset, P3-P0, P7-P4, RX and TX.
// A second round (0x5 / 0x55) shows the documented ordering: a new GPIO value
// is only processed after the next UART echo completes.
module testbench();

    localparam integer CLK_NS  = 40;                       // 25 MHz
    localparam integer DIVISOR = 25_000_000 / 115_200;     // 217
    localparam real    BIT_NS  = DIVISOR * CLK_NS;
    localparam integer TIMEOUT_CYCLES = DIVISOR * 10 * 20; // 20 byte-times

    reg clk = 0, rst = 1;
    always #(CLK_NS / 2) clk = ~clk;

    reg  rx = 1'b1;                        // UART RX (into the processor)
    wire tx;                               // UART TX (out of the processor)
    wire [7:0] pins_io;
    reg  [3:0] p3_p0 = 4'hA;               // stimulus present from reset
    assign pins_io[3:0] = p3_p0;
    wire [3:0] p7_p4 = pins_io[7:4];       // processor outputs

    top DUT (.clk_i(clk), .rst_i(rst), .rx_i(rx), .tx_o(tx), .pins_io_0(pins_io[0]), .pins_io_1(pins_io[1]), .pins_io_2(pins_io[2]), .pins_io_3(pins_io[3]), .pins_io_4(pins_io[4]), .pins_io_5(pins_io[5]), .pins_io_6(pins_io[6]), .pins_io_7(pins_io[7]));

    integer errors = 0;

    // Uppercase hex with a fixed number of digits (Icarus prints %h lowercase)
    function string HX(input [31:0] v, input integer digits);
        integer i;
        reg [3:0] d;
        string s;
        begin
            s = "";
            for (i = digits - 1; i >= 0; i = i - 1) begin
                d = v[i*4 +: 4];
                s = {s, $sformatf("%c", (d < 10) ? (8'd48 + d) : (8'd55 + d))};
            end
            HX = s;
        end
    endfunction

    task uart_send(input [7:0] b);
        integer k;
        begin
            rx = 1'b0; #(BIT_NS);
            for (k = 0; k < 8; k = k + 1) begin rx = b[k]; #(BIT_NS); end
            rx = 1'b1; #(BIT_NS);
        end
    endtask

    // Receive one byte from TX within TIMEOUT_CYCLES; ok = 0 on timeout or bad frame.
    task uart_recv(output [7:0] b, output ok);
        integer m, w;
        reg st, sp;
        begin
            ok = 1'b0; b = 8'h00; w = 0;
            while (tx !== 1'b0 && w < TIMEOUT_CYCLES) begin @(posedge clk); w = w + 1; end
            if (tx === 1'b0) begin
                #(BIT_NS / 2.0) st = tx;
                for (m = 0; m < 8; m = m + 1) begin #(BIT_NS) b[m] = tx; end
                #(BIT_NS) sp = tx;
                ok = (st === 1'b0) && (sp === 1'b1);
            end
        end
    endtask

    // Wait until P7-P4 == want (or timeout), then report.
    task expect_gpio(input [3:0] in_val);
        integer w;
        begin
            w = 0;
            while (p7_p4 !== in_val && w < TIMEOUT_CYCLES) begin @(posedge clk); w = w + 1; end
            if (p7_p4 === in_val)
                $display("[PASS] GPIO: P3-P0 = 0x%s, P7-P4 = 0x%s", HX(p3_p0, 1), HX(p7_p4, 1));
            else begin
                errors = errors + 1;
                $display("[FAIL] GPIO: P3-P0 = 0x%s, P7-P4 = 0x%s (expected 0x%s, timeout)", HX(p3_p0, 1), HX(p7_p4, 1), HX(in_val, 1));
            end
        end
    endtask

    task expect_uart_echo(input [7:0] sent);
        reg [7:0] got;
        reg ok;
        begin
            fork
                uart_send(sent);
                uart_recv(got, ok);
            join
            if (ok && got === sent)
                $display("[PASS] UART: RX = 0x%s, TX = 0x%s", HX(sent, 2), HX(got, 2));
            else begin
                errors = errors + 1;
                if (ok) $display("[FAIL] UART: RX = 0x%s, TX = 0x%s", HX(sent, 2), HX(got, 2));
                else    $display("[FAIL] UART: RX = 0x%s, no TX response (timeout)", HX(sent, 2));
            end
        end
    endtask

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(1, testbench);           // clk, rst, p3_p0, p7_p4, rx, tx, pins_io
        $display("Official GPIO + UART test firmware   (./emu -d 0xF0 -i 0x0A -o 0xA0 -t1 0x30 -r1 0x30)");

        repeat (4) @(posedge clk);
        @(negedge clk) rst = 1'b0;

        // Round 1: the README's minimum
        expect_gpio(4'hA);
        expect_uart_echo(8'h30);

        // Round 2: a new input is processed only after the next echo
        @(negedge clk) p3_p0 = 4'h5;
        repeat (TIMEOUT_CYCLES / 4) @(posedge clk);
        if (p7_p4 === 4'hA)
            $display("[PASS] GPIO: P7-P4 holds 0xA while the firmware waits for UART (new P3-P0 = 0x5 not yet read)");
        else begin
            errors = errors + 1;
            $display("[FAIL] GPIO: P7-P4 changed to 0x%s before the UART echo", HX(p7_p4, 1));
        end
        expect_uart_echo(8'h55);
        expect_gpio(4'h5);

        if (errors == 0)
            $display("[PASS] GPIO and UART firmware test completed successfully");
        else
            $display("[FAIL] GPIO and UART firmware test: %0d failure(s)", errors);
        $finish;
    end

    initial begin
        #(BIT_NS * 10 * 400);
        $display("[FAIL] GPIO and UART firmware test: global timeout");
        $finish;
    end
endmodule
