// GPIO pad ring: turns GPIO's split pin signals into the 8 bidirectional
// pins_io of the SoC.
//
// ChipInventor's built-in Inout Pin block generates `assign p = C ? D : 1'bZ;`
// which treats an 8-bit C as a single condition and zero-fills the 1'bZ,
// so pins configured as inputs get driven to 0. Each pin here has its own
// enable instead, as DATADIR requires.
//
// This is the only place in the design with a tristate. Keep it at the top
// level (the FPGA/AXI wrapper uses GPIO's split signals directly).
module GPIO_PADS (
    // from GPIO
    input  wire [7:0] i_Pins_Out,   // DATAOUT
    input  wire [7:0] i_Pins_Oe,    // DATADIR, 1 = output
    output wire [7:0] o_Pins_In,    // raw pad value, to GPIO's i_Pins_In

    // chip pins
    inout  wire [7:0] pins_io
);
    assign pins_io[0] = i_Pins_Oe[0] ? i_Pins_Out[0] : 1'bz;
    assign pins_io[1] = i_Pins_Oe[1] ? i_Pins_Out[1] : 1'bz;
    assign pins_io[2] = i_Pins_Oe[2] ? i_Pins_Out[2] : 1'bz;
    assign pins_io[3] = i_Pins_Oe[3] ? i_Pins_Out[3] : 1'bz;
    assign pins_io[4] = i_Pins_Oe[4] ? i_Pins_Out[4] : 1'bz;
    assign pins_io[5] = i_Pins_Oe[5] ? i_Pins_Out[5] : 1'bz;
    assign pins_io[6] = i_Pins_Oe[6] ? i_Pins_Out[6] : 1'bz;
    assign pins_io[7] = i_Pins_Oe[7] ? i_Pins_Out[7] : 1'bz;

    // GPIO synchronizes this and freezes DATAIN for output pins (guide §1.3.1).
    assign o_Pins_In = pins_io;
endmodule
