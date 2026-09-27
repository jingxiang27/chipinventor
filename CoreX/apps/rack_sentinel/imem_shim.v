// Local simulation only: stage3_top.v instantiates `IMEM`, while this app's ROM
// module is named IMEM_DATA_CENTER (the ChipInventor canvas block name).
module IMEM (
    input  wire [31:0] i_Address,
    input  wire        i_Oe,
    output wire [31:0] o_Data
);
    IMEM_DATA_CENTER rom (.i_Address(i_Address), .i_Oe(i_Oe), .o_Data(o_Data));
endmodule
