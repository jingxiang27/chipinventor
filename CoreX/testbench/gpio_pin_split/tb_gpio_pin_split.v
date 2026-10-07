`timescale 1ns / 1ps

// GPIO_PIN_SPLIT with eight ChipInventor Inout Pins (pin = D ? C : 1'bZ):
// for all 256 direction patterns, an output pin shows its DATAOUT bit, an
// input pin floats and reads back what the outside drives, and every C/D
// wire carries the right bit.
module testbench();
    reg  [7:0] out, oe, ext;
    wire [7:0] pin_in, pads, c, d;
    GPIO_PIN_SPLIT u (.i_Pins_Out(out), .i_Pins_Oe(oe), .o_Pins_In(pin_in),
        .o_C0(c[0]), .o_C1(c[1]), .o_C2(c[2]), .o_C3(c[3]), .o_C4(c[4]), .o_C5(c[5]), .o_C6(c[6]), .o_C7(c[7]),
        .o_D0(d[0]), .o_D1(d[1]), .o_D2(d[2]), .o_D3(d[3]), .o_D4(d[4]), .o_D5(d[5]), .o_D6(d[6]), .o_D7(d[7]),
        .i_P0(pads[0]), .i_P1(pads[1]), .i_P2(pads[2]), .i_P3(pads[3]),
        .i_P4(pads[4]), .i_P5(pads[5]), .i_P6(pads[6]), .i_P7(pads[7]));
    genvar k;
    generate for (k = 0; k < 8; k = k + 1) begin : pin
        assign pads[k] = d[k] ? c[k] : 1'bz;      // the Inout Pin block
        assign pads[k] = ext[k];                   // the outside world (z = released)
    end endgenerate

    integer i, b, checks = 0, errors = 0;
    initial begin
        for (i = 0; i < 256; i = i + 1) begin
            oe = i; out = ~i ^ 8'h5A;
            for (b = 0; b < 8; b = b + 1) ext[b] = oe[b] ? 1'bz : ((i >> b) ^ b);
            #1;
            for (b = 0; b < 8; b = b + 1) begin
                checks = checks + 3;
                if (c[b] !== out[b]) errors = errors + 1;                       // C = value
                if (d[b] !== oe[b])  errors = errors + 1;                       // D = direction
                if (pin_in[b] !== (oe[b] ? out[b] : ext[b])) errors = errors + 1;
            end
            ext = 8'hzz; #1;                       // released inputs float
            for (b = 0; b < 8; b = b + 1) begin
                checks = checks + 1;
                if (pads[b] !== (oe[b] ? out[b] : 1'bz)) errors = errors + 1;
            end
        end
        $display("tb_gpio_pin_split: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_gpio_pin_split PASSED");
        else             $display("tb_gpio_pin_split FAILED");
        $finish;
    end
endmodule
