// Test-only wrapper so GPIO_PADS can be simulated on the ChipInventor canvas.
//
// The canvas drops connections to a custom block's `inout` port, so the pad
// ring cannot be tested per-block there directly. Here the tristate net stays
// *inside* the block, where the canvas cannot touch it, and every port is an
// ordinary input or output.
//
// The board's external device is modelled by i_Ext_En / i_Ext_Val, and the pad
// state leaves through three plain buses, since `z` and `x` cannot travel out
// of a normal output pin:
//
//   pad[i] floating (z)   -> o_Pad_Float[i] = 1
//   pad[i] contention (x) -> o_Pad_Conflict[i] = 1
//   otherwise             -> o_Pad_Value[i] = the 0/1 on the pin
//
// NOT part of the chip: simulation only (it compares against x and z), and
// never instantiated by stage3_top.v. The real design uses GPIO_PADS directly.
module GPIO_PADS_CANVAS (
    // from GPIO
    input  wire [7:0] i_Pins_Out,
    input  wire [7:0] i_Pins_Oe,

    // external device on the board: drives pin i when i_Ext_En[i] = 1
    input  wire [7:0] i_Ext_En,
    input  wire [7:0] i_Ext_Val,

    // what GPIO would see
    output wire [7:0] o_Pins_In,

    // pad state, decoded into plain 0/1 buses
    output wire [7:0] o_Pad_Value,
    output wire [7:0] o_Pad_Float,
    output wire [7:0] o_Pad_Conflict
);
    wire [7:0] w_Pad;

    GPIO_PADS u_pads (
        .i_Pins_Out (i_Pins_Out),
        .i_Pins_Oe  (i_Pins_Oe),
        .o_Pins_In  (o_Pins_In),
        .pins_io    (w_Pad)
    );

    // The external device, wired to the same net -- this is what a second
    // driver on a chip pin looks like.
    genvar g;
    generate for (g = 0; g < 8; g = g + 1) begin : ext
        assign w_Pad[g]          = i_Ext_En[g] ? i_Ext_Val[g] : 1'bz;
        assign o_Pad_Float[g]    = (w_Pad[g] === 1'bz);
        assign o_Pad_Conflict[g] = (w_Pad[g] === 1'bx);
        assign o_Pad_Value[g]    = (w_Pad[g] === 1'b1);
    end endgenerate
endmodule
