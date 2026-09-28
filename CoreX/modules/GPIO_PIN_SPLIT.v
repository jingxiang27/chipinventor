// GPIO pin splitter for the ChipInventor canvas (organizer guidance, 2026-09-28):
// each built-in Inout Pin block is ONE physical pin, so the 8 pins need 8 Inout
// Pin blocks wired to the individual bits of GPIO's pin buses. The canvas cannot
// pick one bit of a bus, and an input port accepts only one wire, so this block
// does the fan-out and fan-in: 8-bit buses in, one wire per pin out, and the 8
// pin wires gathered back into GPIO's i_Pins_In. Pure wiring -- no logic, no
// inout ports.
//
// ChipInventor's Inout Pin generates  assign pin = D ? C : 1'bZ;
// i.e. D = direction (1 = drive the pin), C = the value driven (checked in the
// canvas export of 2026-09-28). So o_C<k> carries DATAOUT bit k and o_D<k>
// carries DATADIR bit k, and each pin is wired C to C, D to D.
//
// Canvas wiring:
//   GPIO.o_Pins_Out -> i_Pins_Out     GPIO.o_Pins_Oe -> i_Pins_Oe     o_Pins_In -> GPIO.i_Pins_In
//   for k = 0..7:  o_C<k> -> Inout Pin pins_io_<k> C,   o_D<k> -> its D,   its pin side -> i_P<k>
module GPIO_PIN_SPLIT (
    input  wire [7:0] i_Pins_Out,   // from GPIO.o_Pins_Out (DATAOUT)
    input  wire [7:0] i_Pins_Oe,    // from GPIO.o_Pins_Oe  (DATADIR, 1 = output)
    output wire [7:0] o_Pins_In,    // to   GPIO.i_Pins_In

    // to Inout Pin k: C (value driven) and D (direction, 1 = output)
    output wire       o_C0, o_C1, o_C2, o_C3, o_C4, o_C5, o_C6, o_C7,
    output wire       o_D0, o_D1, o_D2, o_D3, o_D4, o_D5, o_D6, o_D7,

    // from Inout Pin k: the pin itself
    input  wire       i_P0, i_P1, i_P2, i_P3, i_P4, i_P5, i_P6, i_P7
);
    assign {o_C7, o_C6, o_C5, o_C4, o_C3, o_C2, o_C1, o_C0} = i_Pins_Out;
    assign {o_D7, o_D6, o_D5, o_D4, o_D3, o_D2, o_D1, o_D0} = i_Pins_Oe;
    assign o_Pins_In = {i_P7, i_P6, i_P5, i_P4, i_P3, i_P2, i_P1, i_P0};
endmodule
