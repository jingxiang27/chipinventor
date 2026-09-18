

//  ---------- INLCUDED BLOCK: alu  ---------- 
module alu (
    input  wire [31:0] a_i,
    input  wire [31:0] b_i,
    input  wire [3:0]  sel_i,
    output reg  [31:0] q_o
);
 
    // ---- Table 9 operation select ------------------------------------
    localparam [3:0] ALU_PASS_B = 4'h0;
    localparam [3:0] ALU_ADD    = 4'h1;
    localparam [3:0] ALU_SUB    = 4'h2;
    localparam [3:0] ALU_AND    = 4'h3;
    localparam [3:0] ALU_OR     = 4'h4;
    localparam [3:0] ALU_XOR    = 4'h5;
    localparam [3:0] ALU_SLL    = 4'h6;
    localparam [3:0] ALU_SRL    = 4'h7;
    localparam [3:0] ALU_MRS    = 4'h8;  // arithmetic shift right (SRA)
    localparam [3:0] ALU_SLT    = 4'h9;
    localparam [3:0] ALU_SLTU   = 4'hA;
 
    wire [4:0] shamt = b_i[4:0];
 
    always @(*) begin
        case (sel_i)
            ALU_PASS_B : q_o = b_i;
            ALU_ADD    : q_o = a_i + b_i;
            ALU_SUB    : q_o = a_i - b_i;
            ALU_AND    : q_o = a_i & b_i;
            ALU_OR     : q_o = a_i | b_i;
            ALU_XOR    : q_o = a_i ^ b_i;
            ALU_SLL    : q_o = a_i << shamt;
            ALU_SRL    : q_o = a_i >> shamt;
            ALU_MRS    : q_o = $signed(a_i) >>> shamt;
            ALU_SLT    : q_o = ($signed(a_i) < $signed(b_i)) ? 32'd1 : 32'd0;
            ALU_SLTU   : q_o = (a_i < b_i)                   ? 32'd1 : 32'd0;
            default    : q_o = 32'h0000_0000;
        endcase
    end
 
endmodule



//  ---------- INLCUDED BLOCK: CRC16_Unit  ---------- 
`timescale 1ns / 1ps

module CRC16_Unit (
    input  wire [31:0] i_rs1,     // Data payload
    input  wire [31:0] i_rs2,     // Running CRC state
    input  wire [3:0]  i_CRC_Op,  // Operation selector from Control Unit
    output reg  [31:0] o_Result
);

    reg [15:0] temp_crc;
    integer i;

    always @(*) begin
        // Start with the current CRC state from rs1
        temp_crc = i_rs2[15:0]; 
        
       case (i_CRC_Op)
            4'h0: begin // CRCB: 8 bits from rs1
                for (i = 7; i >= 0; i = i - 1) begin
                    if (temp_crc[15] ^ i_rs1[i])
                        temp_crc = (temp_crc << 1) ^ 16'h1021;
                    else
                        temp_crc = temp_crc << 1;
                end
                o_Result = {16'd0, temp_crc};
            end
            4'h1: begin // CRCH: 16 bits from rs1
                for (i = 15; i >= 0; i = i - 1) begin
                    if (temp_crc[15] ^ i_rs1[i])
                        temp_crc = (temp_crc << 1) ^ 16'h1021;
                    else
                        temp_crc = temp_crc << 1;
                end
                o_Result = {16'd0, temp_crc};
            end
            4'h2: begin // CRCW: 32 bits from rs1
                for (i = 31; i >= 0; i = i - 1) begin
                    if (temp_crc[15] ^ i_rs1[i])
                        temp_crc = (temp_crc << 1) ^ 16'h1021;
                    else
                        temp_crc = temp_crc << 1;
                end
                o_Result = {16'd0, temp_crc};
            end
            default: o_Result = 32'd0;
        endcase
    end
endmodule



//  ---------- INLCUDED BLOCK: MULT_Unit  ---------- 
module MULT_Unit (
    input  wire [31:0] i_rs1,
    input  wire [31:0] i_rs2,
    input  wire [3:0]  i_Mul_Op,   // Table 10 selector
    output reg  [31:0] o_Result
);
 
    // Table 10 operation select
    localparam [3:0] OP_MUL    = 4'h0;  // rd = (rs1_s * rs2_s)[31:0]
    localparam [3:0] OP_MULH   = 4'h1;  // rd = (rs1_s * rs2_s)[63:32]
    localparam [3:0] OP_MULHSU = 4'h2;  // rd = (rs1_s * rs2_u)[63:32]
    localparam [3:0] OP_MULHU  = 4'h3;  // rd = (rs1_u * rs2_u)[63:32]
 
    wire [63:0] prod_uu;
    wire [63:0] corr_a;      // correction for rs1 being negative
    wire [63:0] corr_b;      // correction for rs2 being negative
 
    assign prod_uu = i_rs1 * i_rs2;
    assign corr_a  = i_rs1[31] ? {i_rs2, 32'h0000_0000} : 64'd0;
    assign corr_b  = i_rs2[31] ? {i_rs1, 32'h0000_0000} : 64'd0;
 
    wire [63:0] prod_ss;     // both signed
    wire [63:0] prod_su;     // rs1 signed, rs2 unsigned
    wire [63:0] prod_uu_r;   // both unsigned
 
    assign prod_ss   = prod_uu - corr_a - corr_b;
    assign prod_su   = prod_uu - corr_a;
    assign prod_uu_r = prod_uu;
 
    always @(i_Mul_Op or prod_ss or prod_su or prod_uu_r) begin
        case (i_Mul_Op)
            OP_MUL    : o_Result = prod_ss[31:0];
            OP_MULH   : o_Result = prod_ss[63:32];
            OP_MULHSU : o_Result = prod_su[63:32];
            OP_MULHU  : o_Result = prod_uu_r[63:32];
            default   : o_Result = 32'h0000_0000;
        endcase
    end
 
endmodule



//  ---------- INLCUDED BLOCK: LSU  ---------- 
`timescale 1ns / 1ps
module LSU (
    // Interface to RISC-V Datapath / Core
    input  wire [31:0] core_data_o,    // Data to be stored (Store instructions)
    input  wire [31:0] core_address_o, // Memory address calculated by ALU
    input  wire [2:0]  op_size_o,      // Operation size / type (funct3)
    input  wire        we_i,           // Write Enable from Control Unit
    input  wire        oe_i,           // Output Enable (Read) from Control Unit
    output reg  [31:0] core_data_i,    // Data returned to the core (Load instructions)

    // Interface to DMEM / Address Decoder
    input  wire [31:0] mem_data_i,     // Raw 32-bit word read from DMEM
    output reg  [31:0] mem_address_i,  // Aligned address sent to memory (bottom 2 bits ignored)
    output reg  [3:0]  byte_write_i,   // 4-bit byte-enable write mask for DMEM
    output reg  [31:0] mem_data_o      // Formatted data written to DMEM
);

    // Extract bottom 2 bits for byte offset within the 32-bit word
    wire [1:0] byte_offset = core_address_o[1:0];

    // Align address to 4 bytes by clearing the bottom 2 bits
    always @(*) begin
        mem_address_i = {core_address_o[31:2], 2'b00};
    end

    // ---------------------------------------------------------
    // STORE LOGIC (Writing to Memory)
    // ---------------------------------------------------------
     always @(*) begin
        mem_data_o   = 32'd0;
        byte_write_i = 4'b0000;
        if (we_i) begin
            case (op_size_o)                     // was op_size_o[1:0]
                3'b000: case (byte_offset)       // sb
                    2'b00: begin mem_data_o = {24'd0, core_data_o[7:0]};       byte_write_i = 4'b0001; end
                    2'b01: begin mem_data_o = {16'd0, core_data_o[7:0], 8'd0}; byte_write_i = 4'b0010; end
                    2'b10: begin mem_data_o = {8'd0, core_data_o[7:0], 16'd0}; byte_write_i = 4'b0100; end
                    2'b11: begin mem_data_o = {core_data_o[7:0], 24'd0};       byte_write_i = 4'b1000; end
                endcase
                3'b001: case (byte_offset[1])    // sh
                    1'b0: begin mem_data_o = {16'd0, core_data_o[15:0]};       byte_write_i = 4'b0011; end
                    1'b1: begin mem_data_o = {core_data_o[15:0], 16'd0};       byte_write_i = 4'b1100; end
                endcase
                3'b010: begin                    // sw
                    mem_data_o = core_data_o;    byte_write_i = 4'b1111;
                end
                default: begin
                    mem_data_o = 32'd0;          byte_write_i = 4'b0000;
                end
            endcase
        end
    end
    // ---------------------------------------------------------
    // LOAD LOGIC (Reading from Memory)
    // ---------------------------------------------------------
    always @(*) begin
        case (op_size_o)
            3'b000: begin // lb: Load Byte with Sign Extension
                case (byte_offset)
                    2'b00: core_data_i = {{24{mem_data_i[7]}},  mem_data_i[7:0]};
                    2'b01: core_data_i = {{24{mem_data_i[15]}}, mem_data_i[15:8]};
                    2'b10: core_data_i = {{24{mem_data_i[23]}}, mem_data_i[23:16]};
                    2'b11: core_data_i = {{24{mem_data_i[31]}}, mem_data_i[31:24]};
                endcase
            end
            3'b001: begin // lh: Load Half-word with Sign Extension
                case (byte_offset[1])
                    1'b0:  core_data_i = {{16{mem_data_i[15]}}, mem_data_i[15:0]};
                    1'b1:  core_data_i = {{16{mem_data_i[31]}}, mem_data_i[31:16]};
                endcase
            end
            3'b010: begin // lw: Load Word
                core_data_i = mem_data_i;
            end
            3'b100: begin // lbu: Load Byte Unsigned (Zero Extension)
                case (byte_offset)
                    2'b00: core_data_i = {24'd0, mem_data_i[7:0]};
                    2'b01: core_data_i = {24'd0, mem_data_i[15:8]};
                    2'b10: core_data_i = {24'd0, mem_data_i[23:16]};
                    2'b11: core_data_i = {24'd0, mem_data_i[31:24]};
                endcase
            end
            3'b101: begin // lhu: Load Half-word Unsigned (Zero Extension)
                case (byte_offset[1])
                    1'b0:  core_data_i = {16'd0, mem_data_i[15:0]};
                    1'b1:  core_data_i = {16'd0, mem_data_i[31:16]};
                endcase
            end
            default: core_data_i = mem_data_i;
        endcase
    end

endmodule



//  ---------- INLCUDED BLOCK: BRANCH_COMPARATOR  ---------- 
module BRANCH_COMPARATOR (
    input  wire [31:0] i_Reg_A,
    input  wire [31:0] i_Reg_B,
    input  wire [2:0]  i_Branch_Sel,
    output reg         o_Branch_Taken
);
    localparam c_BEQ  = 3'b000;
    localparam c_BNE  = 3'b001;
    localparam c_BLT  = 3'b100;
    localparam c_BGE  = 3'b101;
    localparam c_BLTU = 3'b110;
    localparam c_BGEU = 3'b111;

    wire w_Equal       = (i_Reg_A == i_Reg_B);
    wire w_LT_Unsigned = (i_Reg_A < i_Reg_B);
    wire w_LT_Signed   = (i_Reg_A[31] ^ i_Reg_B[31]) ? i_Reg_A[31] : w_LT_Unsigned;

    always @(*) begin
        case (i_Branch_Sel)
            c_BEQ  : o_Branch_Taken = w_Equal;
            c_BNE  : o_Branch_Taken = !w_Equal;
            c_BLT  : o_Branch_Taken = w_LT_Signed;
            c_BGE  : o_Branch_Taken = !w_LT_Signed;
            c_BLTU : o_Branch_Taken = w_LT_Unsigned;
            c_BGEU : o_Branch_Taken = !w_LT_Unsigned;
            default: o_Branch_Taken = 1'b0;
        endcase
    end
endmodule



//  ---------- INLCUDED BLOCK: IMM_GENERATOR  ---------- 
module IMM_GENERATOR (
    input      [31:0] i_Instruction,
    output reg [31:0] o_Immediate
);
    /* Instruction Opcodes */
    localparam c_OPCODE_JAL    = 7'b1101111;
    localparam c_OPCODE_BRANCH = 7'b1100011;
    localparam c_OPCODE_STORE  = 7'b0100011;
    localparam c_OPCODE_LUI    = 7'b0110111;
    localparam c_OPCODE_AUIPC  = 7'b0010111;
 
    wire [11:0] w_I_Type_Imm = i_Instruction[31:20];
    wire [11:0] w_S_Type_Imm = {i_Instruction[31:25], i_Instruction[11:7]};
    wire [12:0] w_B_Type_Imm = {i_Instruction[31], i_Instruction[7],
                                i_Instruction[30:25], i_Instruction[11:8], 1'b0};
    wire [20:0] w_J_Type_Imm = {i_Instruction[31], i_Instruction[19:12], i_Instruction[20],
                                i_Instruction[30:25], i_Instruction[24:21], 1'b0};
    // U-type is already a full 32-bit value; no sign extension.
    wire [31:0] w_U_Type_Imm = {i_Instruction[31:12], 12'b0};
 
    always @ (*) begin
        case (i_Instruction[6:0])
            c_OPCODE_JAL:    o_Immediate = $signed(w_J_Type_Imm);
            c_OPCODE_BRANCH: o_Immediate = $signed(w_B_Type_Imm);
            c_OPCODE_STORE:  o_Immediate = $signed(w_S_Type_Imm);
            c_OPCODE_LUI:    o_Immediate = w_U_Type_Imm;
            c_OPCODE_AUIPC:  o_Immediate = w_U_Type_Imm;
            default:         o_Immediate = $signed(w_I_Type_Imm);
        endcase
    end
endmodule



//  ---------- INLCUDED BLOCK: Register_File  ---------- 
`timescale 1ns / 1ps

module Register_File (
    input  wire        i_clk,         // System clock
    input  wire        i_rst,         // Reset signal
    input  wire        i_we,          // Write Enable from Control Unit
    input  wire [4:0]  i_rs1_addr,    // 5-bit address for rs1
    input  wire [4:0]  i_rs2_addr,    // 5-bit address for rs2
    input  wire [4:0]  i_rd_addr,     // 5-bit address for destination register rd
    input  wire [31:0] i_rd_data,     // 32-bit data to write back
    
    output wire [31:0] o_rs1_data,    // Data output for rs1
    output wire [31:0] o_rs2_data     // Data output for rs2
);

    // Array of 32 registers, each 32 bits wide
    reg [31:0] registers [0:31];
    integer i;

    // ---------------------------------------------------------
    // Asynchronous Read Logic
    // x0 is hardwired to 0. If the address is 0, return 32'd0.
    // ---------------------------------------------------------
    assign o_rs1_data = (i_rs1_addr == 5'd0) ? 32'd0 : registers[i_rs1_addr];
    assign o_rs2_data = (i_rs2_addr == 5'd0) ? 32'd0 : registers[i_rs2_addr];

    // ---------------------------------------------------------
    // Synchronous Write Logic
    // ---------------------------------------------------------
    always @(posedge i_clk) begin
        if (i_rst) begin
            // Clear all registers on reset (excluding x0 which is structurally 0)
            for (i = 1; i < 32; i = i + 1) begin
                registers[i] <= 32'd0;
            end
        end else if (i_we) begin
            // Only write if Write Enable is high AND the target is NOT x0[cite: 1]
            if (i_rd_addr != 5'd0) begin
                registers[i_rd_addr] <= i_rd_data;
            end
        end
    end

endmodule



//  ---------- INLCUDED BLOCK: Address_Decoder  ---------- 
module Address_Decoder (
    input  wire [31:0] i_core_address,
    input  wire        i_core_we,
    input  wire        i_core_oe,
    input  wire [3:0]  i_core_bw,
 
    output reg  [31:0] o_imem_address,
    output reg         o_imem_oe,
    input  wire [31:0] i_imem_data,
 
    output reg  [31:0] o_dmem_address,
    output reg         o_dmem_we,
    output reg         o_dmem_oe,
    output reg  [3:0]  o_dmem_bw,
    input  wire [31:0] i_dmem_data,
 
    output reg  [31:0] o_core_data
);
    localparam [31:0] IMEM_BASE = 32'h00400000;
    localparam [31:0] DMEM_BASE = 32'h10010000;
    localparam [31:0] IMEM_MASK = 32'hFFC00000;   // 4 MB region
    localparam [31:0] DMEM_MASK = 32'hFFFFE000;   // 8 kB region
 
    always @(*) begin
        // Defaults prevent latches
        o_imem_address = {i_core_address[31:2], 2'b00};
        o_imem_oe      = 1'b0;
 
        o_dmem_address = {i_core_address[31:2], 2'b00};
        o_dmem_we      = 1'b0;
        o_dmem_oe      = 1'b0;
        o_dmem_bw      = 4'b0000;
 
        o_core_data    = 32'd0;
 
        if ((i_core_address & IMEM_MASK) == IMEM_BASE) begin
            // IMEM: read only. we and bw are never routed here.
            o_imem_oe   = i_core_oe;
            o_core_data = i_imem_data;
        end
        else if ((i_core_address & DMEM_MASK) == DMEM_BASE) begin
            o_dmem_oe   = i_core_oe;
            o_dmem_we   = i_core_we;
            o_dmem_bw   = i_core_bw;
            o_core_data = i_dmem_data;
        end
    end
endmodule



//  ---------- INLCUDED BLOCK: IMEM  ---------- 
module IMEM (
    input  wire [31:0] i_Address,
    input  wire        i_Oe,          // routed per 4.4; unused internally
    output wire [31:0] o_Data
);
    localparam DEPTH_W  = 1024;       // 1024 words = 4 kB implemented
    localparam IDX_HI   = 11;         // log2(DEPTH_W*4) - 1
 
    reg [31:0] r_Rom [0:DEPTH_W-1];
 
    wire [IDX_HI-2:0] w_Index = i_Address[IDX_HI:2];
 
    assign o_Data = r_Rom[w_Index];
 
    // Firmware image. Yosys infers a ROM from an initial-populated
    // array, so this survives synthesis; it is also what the simulator
    // uses. Replace the filename with the official validation firmware
    // when it is released.
    integer k;
    initial begin
       
        for (k = 0; k < DEPTH_W; k = k + 1) r_Rom[k] = 32'h0000_0000;
            // ISA test program - all 47 instructions
        r_Rom[0] = 32'h00000F93;
        r_Rom[1] = 32'h100101B7;
        r_Rom[2] = 32'h06400313;
        r_Rom[3] = 32'h02500393;
        r_Rom[4] = 32'h007302B3;
        r_Rom[5] = 32'h00000237;
        r_Rom[6] = 32'h08920213;
        r_Rom[7] = 32'h00100F13;
        r_Rom[8] = 32'h00428463;
        r_Rom[9] = 32'h001F8F93;
        r_Rom[10] = 32'h407302B3;
        r_Rom[11] = 32'h00000237;
        r_Rom[12] = 32'h03F20213;
        r_Rom[13] = 32'h00200F13;
        r_Rom[14] = 32'h00428463;
        r_Rom[15] = 32'h001F8F93;
        r_Rom[16] = 32'h00100313;
        r_Rom[17] = 32'h00400393;
        r_Rom[18] = 32'h007312B3;
        r_Rom[19] = 32'h00000237;
        r_Rom[20] = 32'h01020213;
        r_Rom[21] = 32'h00300F13;
        r_Rom[22] = 32'h00428463;
        r_Rom[23] = 32'h001F8F93;
        r_Rom[24] = 32'hFFB00313;
        r_Rom[25] = 32'h00300393;
        r_Rom[26] = 32'h007322B3;
        r_Rom[27] = 32'h00000237;
        r_Rom[28] = 32'h00120213;
        r_Rom[29] = 32'h00400F13;
        r_Rom[30] = 32'h00428463;
        r_Rom[31] = 32'h001F8F93;
        r_Rom[32] = 32'h007332B3;
        r_Rom[33] = 32'h00000237;
        r_Rom[34] = 32'h00020213;
        r_Rom[35] = 32'h00500F13;
        r_Rom[36] = 32'h00428463;
        r_Rom[37] = 32'h001F8F93;
        r_Rom[38] = 32'h00F00313;
        r_Rom[39] = 32'h03300393;
        r_Rom[40] = 32'h007342B3;
        r_Rom[41] = 32'h00000237;
        r_Rom[42] = 32'h03C20213;
        r_Rom[43] = 32'h00600F13;
        r_Rom[44] = 32'h00428463;
        r_Rom[45] = 32'h001F8F93;
        r_Rom[46] = 32'h007362B3;
        r_Rom[47] = 32'h00000237;
        r_Rom[48] = 32'h03F20213;
        r_Rom[49] = 32'h00700F13;
        r_Rom[50] = 32'h00428463;
        r_Rom[51] = 32'h001F8F93;
        r_Rom[52] = 32'h007372B3;
        r_Rom[53] = 32'h00000237;
        r_Rom[54] = 32'h00320213;
        r_Rom[55] = 32'h00800F13;
        r_Rom[56] = 32'h00428463;
        r_Rom[57] = 32'h001F8F93;
        r_Rom[58] = 32'hFF000313;
        r_Rom[59] = 32'h00200393;
        r_Rom[60] = 32'h007352B3;
        r_Rom[61] = 32'h40000237;
        r_Rom[62] = 32'hFFC20213;
        r_Rom[63] = 32'h00900F13;
        r_Rom[64] = 32'h00428463;
        r_Rom[65] = 32'h001F8F93;
        r_Rom[66] = 32'h407352B3;
        r_Rom[67] = 32'h00000237;
        r_Rom[68] = 32'hFFC20213;
        r_Rom[69] = 32'h00A00F13;
        r_Rom[70] = 32'h00428463;
        r_Rom[71] = 32'h001F8F93;
        r_Rom[72] = 32'h03200313;
        r_Rom[73] = 32'hFEC30293;
        r_Rom[74] = 32'h00000237;
        r_Rom[75] = 32'h01E20213;
        r_Rom[76] = 32'h00B00F13;
        r_Rom[77] = 32'h00428463;
        r_Rom[78] = 32'h001F8F93;
        r_Rom[79] = 32'h06432293;
        r_Rom[80] = 32'h00000237;
        r_Rom[81] = 32'h00120213;
        r_Rom[82] = 32'h00C00F13;
        r_Rom[83] = 32'h00428463;
        r_Rom[84] = 32'h001F8F93;
        r_Rom[85] = 32'h06433293;
        r_Rom[86] = 32'h00000237;
        r_Rom[87] = 32'h00120213;
        r_Rom[88] = 32'h00D00F13;
        r_Rom[89] = 32'h00428463;
        r_Rom[90] = 32'h001F8F93;
        r_Rom[91] = 32'h00F34293;
        r_Rom[92] = 32'h00000237;
        r_Rom[93] = 32'h03D20213;
        r_Rom[94] = 32'h00E00F13;
        r_Rom[95] = 32'h00428463;
        r_Rom[96] = 32'h001F8F93;
        r_Rom[97] = 32'h00F36293;
        r_Rom[98] = 32'h00000237;
        r_Rom[99] = 32'h03F20213;
        r_Rom[100] = 32'h00F00F13;
        r_Rom[101] = 32'h00428463;
        r_Rom[102] = 32'h001F8F93;
        r_Rom[103] = 32'h00F37293;
        r_Rom[104] = 32'h00000237;
        r_Rom[105] = 32'h00220213;
        r_Rom[106] = 32'h01000F13;
        r_Rom[107] = 32'h00428463;
        r_Rom[108] = 32'h001F8F93;
        r_Rom[109] = 32'h00331293;
        r_Rom[110] = 32'h00000237;
        r_Rom[111] = 32'h19020213;
        r_Rom[112] = 32'h01100F13;
        r_Rom[113] = 32'h00428463;
        r_Rom[114] = 32'h001F8F93;
        r_Rom[115] = 32'h00235293;
        r_Rom[116] = 32'h00000237;
        r_Rom[117] = 32'h00C20213;
        r_Rom[118] = 32'h01200F13;
        r_Rom[119] = 32'h00428463;
        r_Rom[120] = 32'h001F8F93;
        r_Rom[121] = 32'hFC000313;
        r_Rom[122] = 32'h40235293;
        r_Rom[123] = 32'h00000237;
        r_Rom[124] = 32'hFF020213;
        r_Rom[125] = 32'h01300F13;
        r_Rom[126] = 32'h00428463;
        r_Rom[127] = 32'h001F8F93;
        r_Rom[128] = 32'hF4F3F237;
        r_Rom[129] = 32'h2F120213;
        r_Rom[130] = 32'h00020333;
        r_Rom[131] = 32'h0061A023;
        r_Rom[132] = 32'h0001A283;
        r_Rom[133] = 32'hF4F3F237;
        r_Rom[134] = 32'h2F120213;
        r_Rom[135] = 32'h01400F13;
        r_Rom[136] = 32'h00428463;
        r_Rom[137] = 32'h001F8F93;
        r_Rom[138] = 32'h0001C283;
        r_Rom[139] = 32'h00000237;
        r_Rom[140] = 32'h0F120213;
        r_Rom[141] = 32'h01500F13;
        r_Rom[142] = 32'h00428463;
        r_Rom[143] = 32'h001F8F93;
        r_Rom[144] = 32'h00018283;
        r_Rom[145] = 32'h00000237;
        r_Rom[146] = 32'hFF120213;
        r_Rom[147] = 32'h01600F13;
        r_Rom[148] = 32'h00428463;
        r_Rom[149] = 32'h001F8F93;
        r_Rom[150] = 32'h0001D283;
        r_Rom[151] = 32'h0000F237;
        r_Rom[152] = 32'h2F120213;
        r_Rom[153] = 32'h01700F13;
        r_Rom[154] = 32'h00428463;
        r_Rom[155] = 32'h001F8F93;
        r_Rom[156] = 32'h00019283;
        r_Rom[157] = 32'hFFFFF237;
        r_Rom[158] = 32'h2F120213;
        r_Rom[159] = 32'h01800F13;
        r_Rom[160] = 32'h00428463;
        r_Rom[161] = 32'h001F8F93;
        r_Rom[162] = 32'h0021C283;
        r_Rom[163] = 32'h00000237;
        r_Rom[164] = 32'h0F320213;
        r_Rom[165] = 32'h01900F13;
        r_Rom[166] = 32'h00428463;
        r_Rom[167] = 32'h001F8F93;
        r_Rom[168] = 32'h01200313;
        r_Rom[169] = 32'h00618123;
        r_Rom[170] = 32'h0001A283;
        r_Rom[171] = 32'hF412F237;
        r_Rom[172] = 32'h2F120213;
        r_Rom[173] = 32'h01A00F13;
        r_Rom[174] = 32'h00428463;
        r_Rom[175] = 32'h001F8F93;
        r_Rom[176] = 32'h00005237;
        r_Rom[177] = 32'h67820213;
        r_Rom[178] = 32'h00020333;
        r_Rom[179] = 32'h00619223;
        r_Rom[180] = 32'h0041D283;
        r_Rom[181] = 32'h00005237;
        r_Rom[182] = 32'h67820213;
        r_Rom[183] = 32'h01B00F13;
        r_Rom[184] = 32'h00428463;
        r_Rom[185] = 32'h001F8F93;
        r_Rom[186] = 32'h00500313;
        r_Rom[187] = 32'h00500393;
        r_Rom[188] = 32'h00000293;
        r_Rom[189] = 32'h00730463;
        r_Rom[190] = 32'h00100293;
        r_Rom[191] = 32'h00000237;
        r_Rom[192] = 32'h00020213;
        r_Rom[193] = 32'h01C00F13;
        r_Rom[194] = 32'h00428463;
        r_Rom[195] = 32'h001F8F93;
        r_Rom[196] = 32'h00900393;
        r_Rom[197] = 32'h00000293;
        r_Rom[198] = 32'h00731463;
        r_Rom[199] = 32'h00100293;
        r_Rom[200] = 32'h00000237;
        r_Rom[201] = 32'h00020213;
        r_Rom[202] = 32'h01D00F13;
        r_Rom[203] = 32'h00428463;
        r_Rom[204] = 32'h001F8F93;
        r_Rom[205] = 32'h00000293;
        r_Rom[206] = 32'h00734463;
        r_Rom[207] = 32'h00100293;
        r_Rom[208] = 32'h00000237;
        r_Rom[209] = 32'h00020213;
        r_Rom[210] = 32'h01E00F13;
        r_Rom[211] = 32'h00428463;
        r_Rom[212] = 32'h001F8F93;
        r_Rom[213] = 32'h00000293;
        r_Rom[214] = 32'h0063D463;
        r_Rom[215] = 32'h00100293;
        r_Rom[216] = 32'h00000237;
        r_Rom[217] = 32'h00020213;
        r_Rom[218] = 32'h01F00F13;
        r_Rom[219] = 32'h00428463;
        r_Rom[220] = 32'h001F8F93;
        r_Rom[221] = 32'hFFF00313;
        r_Rom[222] = 32'h00000293;
        r_Rom[223] = 32'h0063E463;
        r_Rom[224] = 32'h00100293;
        r_Rom[225] = 32'h00000237;
        r_Rom[226] = 32'h00020213;
        r_Rom[227] = 32'h02000F13;
        r_Rom[228] = 32'h00428463;
        r_Rom[229] = 32'h001F8F93;
        r_Rom[230] = 32'h00000293;
        r_Rom[231] = 32'h00737463;
        r_Rom[232] = 32'h00100293;
        r_Rom[233] = 32'h00000237;
        r_Rom[234] = 32'h00020213;
        r_Rom[235] = 32'h02100F13;
        r_Rom[236] = 32'h00428463;
        r_Rom[237] = 32'h001F8F93;
        r_Rom[238] = 32'hABCDE2B7;
        r_Rom[239] = 32'hABCDE237;
        r_Rom[240] = 32'h00020213;
        r_Rom[241] = 32'h02200F13;
        r_Rom[242] = 32'h00428463;
        r_Rom[243] = 32'h001F8F93;
        r_Rom[244] = 32'h00000297;
        r_Rom[245] = 32'h00400237;
        r_Rom[246] = 32'h3D020213;
        r_Rom[247] = 32'h02300F13;
        r_Rom[248] = 32'h00428463;
        r_Rom[249] = 32'h001F8F93;
        r_Rom[250] = 32'h00000293;
        r_Rom[251] = 32'h008000EF;
        r_Rom[252] = 32'h00100293;
        r_Rom[253] = 32'h00000237;
        r_Rom[254] = 32'h00020213;
        r_Rom[255] = 32'h02400F13;
        r_Rom[256] = 32'h00428463;
        r_Rom[257] = 32'h001F8F93;
        r_Rom[258] = 32'h00000293;
        r_Rom[259] = 32'h00000117;
        r_Rom[260] = 32'h01010113;
        r_Rom[261] = 32'h000100E7;
        r_Rom[262] = 32'h00100293;
        r_Rom[263] = 32'h00000237;
        r_Rom[264] = 32'h00020213;
        r_Rom[265] = 32'h02500F13;
        r_Rom[266] = 32'h00428463;
        r_Rom[267] = 32'h001F8F93;
        r_Rom[268] = 32'h04D00293;
        r_Rom[269] = 32'h0FF0000F;
        r_Rom[270] = 32'h00000073;
        r_Rom[271] = 32'h00100073;
        r_Rom[272] = 32'h00000237;
        r_Rom[273] = 32'h04D20213;
        r_Rom[274] = 32'h02600F13;
        r_Rom[275] = 32'h00428463;
        r_Rom[276] = 32'h001F8F93;
        r_Rom[277] = 32'h00010237;
        r_Rom[278] = 32'hFFF20213;
        r_Rom[279] = 32'h00020333;
        r_Rom[280] = 32'h00010237;
        r_Rom[281] = 32'h00120213;
        r_Rom[282] = 32'h000203B3;
        r_Rom[283] = 32'h027302B3;
        r_Rom[284] = 32'h00000237;
        r_Rom[285] = 32'hFFF20213;
        r_Rom[286] = 32'h02700F13;
        r_Rom[287] = 32'h00428463;
        r_Rom[288] = 32'h001F8F93;
        r_Rom[289] = 32'hFFF00313;
        r_Rom[290] = 32'hFFF00393;
        r_Rom[291] = 32'h027312B3;
        r_Rom[292] = 32'h00000237;
        r_Rom[293] = 32'h00020213;
        r_Rom[294] = 32'h02800F13;
        r_Rom[295] = 32'h00428463;
        r_Rom[296] = 32'h001F8F93;
        r_Rom[297] = 32'h027332B3;
        r_Rom[298] = 32'h00000237;
        r_Rom[299] = 32'hFFE20213;
        r_Rom[300] = 32'h02900F13;
        r_Rom[301] = 32'h00428463;
        r_Rom[302] = 32'h001F8F93;
        r_Rom[303] = 32'hFFF00313;
        r_Rom[304] = 32'h00200393;
        r_Rom[305] = 32'h027322B3;
        r_Rom[306] = 32'h00000237;
        r_Rom[307] = 32'hFFF20213;
        r_Rom[308] = 32'h02A00F13;
        r_Rom[309] = 32'h00428463;
        r_Rom[310] = 32'h001F8F93;
        r_Rom[311] = 32'h00010137;
        r_Rom[312] = 32'hFFF10113;
        r_Rom[313] = 32'h01200093;
        r_Rom[314] = 32'h80208133;
        r_Rom[315] = 32'h03400093;
        r_Rom[316] = 32'h80208133;
        r_Rom[317] = 32'h05600093;
        r_Rom[318] = 32'h80208133;
        r_Rom[319] = 32'h07800093;
        r_Rom[320] = 32'h80208133;
        r_Rom[321] = 32'h09000093;
        r_Rom[322] = 32'h80208133;
        r_Rom[323] = 32'h0AB00093;
        r_Rom[324] = 32'h80208133;
        r_Rom[325] = 32'h0CD00093;
        r_Rom[326] = 32'h80208133;
        r_Rom[327] = 32'h0EF00093;
        r_Rom[328] = 32'h80208133;
        r_Rom[329] = 32'h000102B3;
        r_Rom[330] = 32'h00002237;
        r_Rom[331] = 32'hE8220213;
        r_Rom[332] = 32'h02B00F13;
        r_Rom[333] = 32'h00428463;
        r_Rom[334] = 32'h001F8F93;
        r_Rom[335] = 32'h00010137;
        r_Rom[336] = 32'hFFF10113;
        r_Rom[337] = 32'h000010B7;
        r_Rom[338] = 32'h23408093;
        r_Rom[339] = 32'h80209133;
        r_Rom[340] = 32'h000050B7;
        r_Rom[341] = 32'h67808093;
        r_Rom[342] = 32'h80209133;
        r_Rom[343] = 32'h000090B7;
        r_Rom[344] = 32'h0AB08093;
        r_Rom[345] = 32'h80209133;
        r_Rom[346] = 32'h0000D0B7;
        r_Rom[347] = 32'hDEF08093;
        r_Rom[348] = 32'h80209133;
        r_Rom[349] = 32'h000102B3;
        r_Rom[350] = 32'h00002237;
        r_Rom[351] = 32'hE8220213;
        r_Rom[352] = 32'h02C00F13;
        r_Rom[353] = 32'h00428463;
        r_Rom[354] = 32'h001F8F93;
        r_Rom[355] = 32'h00010137;
        r_Rom[356] = 32'hFFF10113;
        r_Rom[357] = 32'h123450B7;
        r_Rom[358] = 32'h67808093;
        r_Rom[359] = 32'h8020A133;
        r_Rom[360] = 32'h90ABD0B7;
        r_Rom[361] = 32'hDEF08093;
        r_Rom[362] = 32'h8020A133;
        r_Rom[363] = 32'h000102B3;
        r_Rom[364] = 32'h00002237;
        r_Rom[365] = 32'hE8220213;
        r_Rom[366] = 32'h02D00F13;
        r_Rom[367] = 32'h00428463;
        r_Rom[368] = 32'h001F8F93;
        r_Rom[369] = 32'h05F1A023;
        r_Rom[370] = 32'h0000006F;
 
    end
endmodule



//  ---------- INLCUDED BLOCK: DMEM  ---------- 
module DMEM (
    input  wire        i_Clk,
    input  wire [31:0] i_Address,
    input  wire        i_We,
    input  wire        i_Oe,
    input  wire [3:0]  i_Bw,
    input  wire [31:0] i_Data,
    output reg  [31:0] o_Data
);
    localparam DEPTH_W = 2048;        // 2048 words = 8 kB
    localparam IDX_HI  = 12;          // log2(8192) - 1
 
    reg [31:0] r_Ram [0:DEPTH_W-1];
 
    wire [IDX_HI-2:0] w_Index = i_Address[IDX_HI:2];
 
    always @(posedge i_Clk) begin
        // synchronous read: capture before any write commits
        if (i_Oe) o_Data <= r_Ram[w_Index];
 
        // per-byte write
        if (i_We) begin
            if (i_Bw[0]) r_Ram[w_Index][7:0]   <= i_Data[7:0];
            if (i_Bw[1]) r_Ram[w_Index][15:8]  <= i_Data[15:8];
            if (i_Bw[2]) r_Ram[w_Index][23:16] <= i_Data[23:16];
            if (i_Bw[3]) r_Ram[w_Index][31:24] <= i_Data[31:24];
        end
    end
endmodule



//  ---------- INLCUDED BLOCK: Control_Unit  ---------- 
`timescale 1ns / 1ps
module Control_Unit (
    input  wire        i_Clk,
    input  wire        i_Rst,
    input  wire [31:0] i_Instruction,
    input  wire        i_Branch_Taken,

    output reg  [1:0]  o_State,
    output reg         o_IR_Write,
    output reg         o_PC_Write,
    output reg  [1:0]  o_PC_Src,
    output reg  [3:0]  o_ALU_Op,
    output reg         o_ALU_SrcA,
    output reg         o_ALU_SrcB,
    output reg  [3:0]  o_Mul_Op,
    output reg  [3:0]  o_CRC_Op,
    output reg  [2:0]  o_WB_Sel,
    output reg         o_RD_We,
    output reg         o_Mem_We,
    output reg         o_Mem_Oe,
    output reg         o_Addr_Src
);

    // ---- states ------------------------------------------------------
    localparam [1:0] S_FETCH     = 2'd0;
    localparam [1:0] S_DECODE    = 2'd1;
    localparam [1:0] S_EXECUTE   = 2'd2;
    localparam [1:0] S_WRITEBACK = 2'd3;

    // ---- opcodes -----------------------------------------------------
    localparam [6:0] OP_LUI    = 7'b0110111;
    localparam [6:0] OP_AUIPC  = 7'b0010111;
    localparam [6:0] OP_JAL    = 7'b1101111;
    localparam [6:0] OP_JALR   = 7'b1100111;
    localparam [6:0] OP_BRANCH = 7'b1100011;
    localparam [6:0] OP_LOAD   = 7'b0000011;
    localparam [6:0] OP_STORE  = 7'b0100011;
    localparam [6:0] OP_IMM    = 7'b0010011;
    localparam [6:0] OP_REG    = 7'b0110011;
    localparam [6:0] OP_FENCE  = 7'b0001111;
    localparam [6:0] OP_SYSTEM = 7'b1110011;

    // ---- ALU selects (Table 9) ---------------------------------------
    localparam [3:0] ALU_PASS_B = 4'h0, ALU_ADD = 4'h1, ALU_SUB  = 4'h2,
                     ALU_AND    = 4'h3, ALU_OR  = 4'h4, ALU_XOR  = 4'h5,
                     ALU_SLL    = 4'h6, ALU_SRL = 4'h7, ALU_MRS  = 4'h8,
                     ALU_SLT    = 4'h9, ALU_SLTU = 4'hA;

    wire [6:0] w_Opcode = i_Instruction[6:0];
    wire [2:0] w_Funct3 = i_Instruction[14:12];
    wire [6:0] w_Funct7 = i_Instruction[31:25];

    wire w_Is_Alt   = (w_Funct7 == 7'b0100000);   // SUB / SRA
    wire w_Is_Mul   = (w_Opcode == OP_REG) && (w_Funct7 == 7'b0000001);
    wire w_Is_Crc   = (w_Opcode == OP_REG) && (w_Funct7 == 7'b1000000);
    wire w_Is_AluR  = (w_Opcode == OP_REG) && !w_Is_Mul && !w_Is_Crc;

    // ---- ALU operation decode ----------------------------------------
    reg [3:0] r_Alu_From_Funct3;
    always @(*) begin
        case (w_Funct3)
            3'b000 : r_Alu_From_Funct3 = (w_Is_AluR && w_Is_Alt) ? ALU_SUB : ALU_ADD;
            3'b001 : r_Alu_From_Funct3 = ALU_SLL;
            3'b010 : r_Alu_From_Funct3 = ALU_SLT;
            3'b011 : r_Alu_From_Funct3 = ALU_SLTU;
            3'b100 : r_Alu_From_Funct3 = ALU_XOR;
            3'b101 : r_Alu_From_Funct3 = w_Is_Alt ? ALU_MRS : ALU_SRL;
            3'b110 : r_Alu_From_Funct3 = ALU_OR;
            3'b111 : r_Alu_From_Funct3 = ALU_AND;
        endcase
    end

    // ---- state register ----------------------------------------------
    always @(posedge i_Clk) begin
        if (i_Rst) o_State <= S_FETCH;
        else begin
            case (o_State)
                S_FETCH     : o_State <= S_DECODE;
                S_DECODE    : o_State <= S_EXECUTE;
                S_EXECUTE   : o_State <= S_WRITEBACK;
                S_WRITEBACK : o_State <= S_FETCH;
            endcase
        end
    end

    // ---- control word --------------------------------------------------
    always @(*) begin
        // safe defaults
        o_IR_Write = 1'b0;
        o_PC_Write = 1'b0;
        o_PC_Src   = 2'd0;
        o_ALU_Op   = ALU_ADD;
        o_ALU_SrcA = 1'b0;
        o_ALU_SrcB = 1'b0;
        o_Mul_Op   = 4'h0;
        o_CRC_Op   = 4'h0;
        o_WB_Sel   = 3'd0;
        o_RD_We    = 1'b0;
        o_Mem_We   = 1'b0;
        o_Mem_Oe   = 1'b0;
        o_Addr_Src = 1'b0;      // PC

        case (o_State)

        // ------------------------------------------------------------
        S_FETCH: begin
            o_Addr_Src = 1'b0;          // address = PC
            o_Mem_Oe   = 1'b1;          // read IMEM
            o_IR_Write = 1'b1;          // capture instruction at end of cycle
        end

        // ------------------------------------------------------------
        S_DECODE: begin
            // register file reads are asynchronous; immediate generator
            // is combinational. Nothing to drive.
        end

        // ------------------------------------------------------------
        S_EXECUTE: begin
            case (w_Opcode)
                OP_REG: begin
                    o_ALU_SrcA = 1'b0;  // rs1
                    o_ALU_SrcB = 1'b0;  // rs2
                    o_ALU_Op   = r_Alu_From_Funct3;
                    o_Mul_Op   = {2'b00, w_Funct3[1:0]};
                    o_CRC_Op   = {2'b00, w_Funct3[1:0]};
                end
                OP_IMM: begin
                    o_ALU_SrcA = 1'b0;  // rs1
                    o_ALU_SrcB = 1'b1;  // immediate
                    o_ALU_Op   = r_Alu_From_Funct3;
                end
                OP_LOAD: begin
                    o_ALU_SrcA = 1'b0;
                    o_ALU_SrcB = 1'b1;
                    o_ALU_Op   = ALU_ADD;     // rs1 + imm
                    o_Addr_Src = 1'b1;        // address = ALU result
                    o_Mem_Oe   = 1'b1;        // DMEM captures on this edge
                end
                OP_STORE: begin
                    o_ALU_SrcA = 1'b0;
                    o_ALU_SrcB = 1'b1;
                    o_ALU_Op   = ALU_ADD;
                    o_Addr_Src = 1'b1;
                    o_Mem_We   = 1'b1;        // write commits on this edge
                end
                OP_BRANCH: begin
                    o_ALU_SrcA = 1'b1;        // PC
                    o_ALU_SrcB = 1'b1;        // immediate
                    o_ALU_Op   = ALU_ADD;     // branch target = PC + imm
                end
                OP_JAL: begin
                    o_ALU_SrcA = 1'b1;        // PC
                    o_ALU_SrcB = 1'b1;
                    o_ALU_Op   = ALU_ADD;
                end
                OP_JALR: begin
                    o_ALU_SrcA = 1'b0;        // rs1
                    o_ALU_SrcB = 1'b1;
                    o_ALU_Op   = ALU_ADD;
                end
                OP_LUI: begin
                    o_ALU_SrcB = 1'b1;
                    o_ALU_Op   = ALU_PASS_B;  // Q = immediate
                end
                OP_AUIPC: begin
                    o_ALU_SrcA = 1'b1;        // PC
                    o_ALU_SrcB = 1'b1;
                    o_ALU_Op   = ALU_ADD;
                end
                default: begin                // FENCE, SYSTEM: no side effect
                    o_ALU_Op = ALU_ADD;
                end
            endcase
        end

        // ------------------------------------------------------------
        S_WRITEBACK: begin
            o_PC_Write = 1'b1;                // every instruction advances PC

            case (w_Opcode)
                OP_REG: begin
                    o_RD_We  = 1'b1;
                    o_WB_Sel = w_Is_Mul ? 3'd2 : (w_Is_Crc ? 3'd3 : 3'd0);
                    o_Mul_Op = {2'b00, w_Funct3[1:0]};
                    o_CRC_Op = {2'b00, w_Funct3[1:0]};
                    o_ALU_Op = r_Alu_From_Funct3;
                    o_ALU_SrcB = 1'b0;
                end
                OP_IMM: begin
                    o_RD_We  = 1'b1;
                    o_WB_Sel = 3'd0;
                    o_ALU_Op = r_Alu_From_Funct3;
                    o_ALU_SrcB = 1'b1;
                end
                OP_LOAD: begin
                    o_RD_We    = 1'b1;
                    o_WB_Sel   = 3'd1;        // LSU formatted data
                    o_ALU_SrcB = 1'b1;
                    o_ALU_Op   = ALU_ADD;
                    o_Addr_Src = 1'b1;        // hold the address for the LSU
                    o_Mem_Oe   = 1'b1;        // keep oe asserted while consuming
                end
                OP_STORE: begin
                    o_ALU_SrcB = 1'b1;
                    o_ALU_Op   = ALU_ADD;
                end
                OP_BRANCH: begin
                    o_ALU_SrcA = 1'b1;
                    o_ALU_SrcB = 1'b1;
                    o_ALU_Op   = ALU_ADD;
                    o_PC_Src   = i_Branch_Taken ? 2'd1 : 2'd0;
                end
                OP_JAL: begin
                    o_ALU_SrcA = 1'b1;
                    o_ALU_SrcB = 1'b1;
                    o_ALU_Op   = ALU_ADD;
                    o_RD_We    = 1'b1;
                    o_WB_Sel   = 3'd4;        // rd = PC + 4
                    o_PC_Src   = 2'd1;
                end
                OP_JALR: begin
                    o_ALU_SrcA = 1'b0;
                    o_ALU_SrcB = 1'b1;
                    o_ALU_Op   = ALU_ADD;
                    o_RD_We    = 1'b1;
                    o_WB_Sel   = 3'd4;        // rd = PC + 4
                    o_PC_Src   = 2'd2;        // target with bit 0 cleared
                end
                OP_LUI: begin
                    o_ALU_SrcB = 1'b1;
                    o_ALU_Op   = ALU_PASS_B;
                    o_RD_We    = 1'b1;
                    o_WB_Sel   = 3'd0;
                end
                OP_AUIPC: begin
                    o_ALU_SrcA = 1'b1;
                    o_ALU_SrcB = 1'b1;
                    o_ALU_Op   = ALU_ADD;
                    o_RD_We    = 1'b1;
                    o_WB_Sel   = 3'd0;
                end
                default: begin                // FENCE, ECALL, EBREAK: NOP
                    o_RD_We = 1'b0;
                end
            endcase
        end

        endcase
    end

endmodule



//  ---------- INLCUDED BLOCK: PC_Unit  ---------- 
module PC_Unit (
    input  wire        i_Clk,
    input  wire        i_Rst,
    input  wire        i_PC_Write,
    input  wire [1:0]  i_PC_Src,
    input  wire [31:0] i_ALU_Result,
 
    output wire [31:0] o_PC,
    output wire [31:0] o_PC_Plus4
);
 
    localparam [31:0] c_RESET_VECTOR = 32'h0040_0000;   // IMEM base, Table 13
 
    reg  [31:0] r_PC;
    reg  [31:0] r_Next_PC;
 
    assign o_PC       = r_PC;
    assign o_PC_Plus4 = r_PC + 32'd4;
 
    always @(*) begin
        case (i_PC_Src)
            2'd0    : r_Next_PC = r_PC + 32'd4;
            2'd1    : r_Next_PC = i_ALU_Result;
            2'd2    : r_Next_PC = {i_ALU_Result[31:1], 1'b0};
            default : r_Next_PC = r_PC + 32'd4;
        endcase
    end
 
    always @(posedge i_Clk) begin
        if (i_Rst)           r_PC <= c_RESET_VECTOR;
        else if (i_PC_Write) r_PC <= r_Next_PC;
    end
 
endmodule



//  ---------- INLCUDED BLOCK: Datapath_Mux  ---------- 
module Datapath_Mux (
    input  wire        i_Clk,
    input  wire        i_Rst,
 
    // instruction register
    input  wire        i_IR_Write,
    input  wire [31:0] i_Instruction_In,
    output wire [31:0] o_IR,
 
    // operand sources
    input  wire [31:0] i_PC,
    input  wire [31:0] i_PC_Plus4,
    input  wire [31:0] i_RS1,
    input  wire [31:0] i_RS2,
    input  wire [31:0] i_Immediate,
    input  wire [31:0] i_ALU_Result,
    input  wire [31:0] i_LSU_Data,
    input  wire [31:0] i_Mul_Result,
    input  wire [31:0] i_CRC_Result,
 
    // selects from the Control Unit
    input  wire        i_ALU_SrcA,
    input  wire        i_ALU_SrcB,
    input  wire        i_Addr_Src,
    input  wire [2:0]  i_WB_Sel,
 
    // outputs
    output wire [31:0] o_ALU_A,
    output wire [31:0] o_ALU_B,
    output wire [31:0] o_Address,
  	output reg  [31:0] o_WB_Data,
    output wire [4:0]  o_RS1_Addr,
    output wire [4:0]  o_RS2_Addr,
    output wire [4:0]  o_RD_Addr,
    output wire [2:0]  o_Funct3
);
 
    // ---- instruction register ----------------------------------------
    reg [31:0] r_IR;
    assign o_IR = r_IR;
  
  	assign o_RS1_Addr = r_IR[19:15];
    assign o_RS2_Addr = r_IR[24:20];
    assign o_RD_Addr  = r_IR[11:7];
    assign o_Funct3   = r_IR[14:12];
 
    always @(posedge i_Clk) begin
        if (i_Rst)           r_IR <= 32'h0000_0013;   // addi x0,x0,0 = nop
        else if (i_IR_Write) r_IR <= i_Instruction_In;
    end
 
    // ---- operand muxes -------------------------------------------------
    assign o_ALU_A   = i_ALU_SrcA ? i_PC          : i_RS1;
    assign o_ALU_B   = i_ALU_SrcB ? i_Immediate   : i_RS2;
    assign o_Address = i_Addr_Src ? i_ALU_Result  : i_PC;
 
    // ---- write-back mux --------------------------------------------------
    always @(*) begin
        case (i_WB_Sel)
            3'd0    : o_WB_Data = i_ALU_Result;
            3'd1    : o_WB_Data = i_LSU_Data;
            3'd2    : o_WB_Data = i_Mul_Result;
            3'd3    : o_WB_Data = i_CRC_Result;
            3'd4    : o_WB_Data = i_PC_Plus4;
            default : o_WB_Data = 32'h0000_0000;
        endcase
    end
 
endmodule


// Automatically generated by ChipInventor Cloud EDA Tool - 3.15
// Careful: this file (hdl.v) will be automatically replaced
// when you ask tool to generate top Verilog code by clicking
// at BLOCKS button.

module top (

  input wire clk_i,
  input wire rst_i,
  output wire o_WB_Data,
  output wire [31:0] o_PC,
  output wire [1:0] o_State,
  output wire o_RD_We

);

//Internal Wires
 wire [31:0] w_1;
 wire w_2;
 wire w_3;
 wire w_4;
 wire [1:0] w_5;
 wire [3:0] w_6;
 wire w_7;
 wire w_8;
 wire [3:0] w_9;
 wire [3:0] w_10;
 wire [2:0] w_11;
 wire w_12;
 wire w_14;
 wire w_16;
 wire w_18;
 wire [31:0] w_19;
 wire [31:0] w_20;
 wire [2:0] w_21;
 wire [31:0] w_22;
 wire [31:0] w_23;
 wire [31:0] w_25;
 wire [31:0] w_26;
 wire [31:0] w_27;
 wire [31:0] w_31;
 wire [31:0] w_34;
 wire [4:0] w_35;
 wire [4:0] w_36;
 wire [4:0] w_37;
 wire [31:0] w_38;
 wire [31:0] w_42;
 wire [31:0] w_44;
 wire [31:0] w_45;
 wire [31:0] w_46;
 wire [3:0] w_47;
 wire [31:0] w_48;
 wire [31:0] w_50;
 wire [31:0] w_53;
 wire [31:0] w_54;
 wire [31:0] w_55;
 wire w_56;
 wire [31:0] w_57;
 wire w_58;
 wire w_59;
 wire [3:0] w_60;

//Interface Assigns
assign o_WB_Data = w_38;
assign o_PC[31:0] = w_23;
assign o_RD_We = w_12;

//Instances of Modules
Control_Unit blk3000_35 (
         .i_Clk (clk_i),
         .i_Rst (rst_i),
         .o_State (o_State[1:0]),
         .o_RD_We (w_12),
         .i_Instruction (w_1),
         .i_Branch_Taken (w_2),
         .o_IR_Write (w_3),
         .o_PC_Write (w_4),
         .o_PC_Src (w_5),
         .o_ALU_Op (w_6),
         .o_ALU_SrcA (w_7),
         .o_ALU_SrcB (w_8),
         .o_Mul_Op (w_9),
         .o_CRC_Op (w_10),
         .o_WB_Sel (w_11),
         .o_Mem_We (w_14),
         .o_Mem_Oe (w_16),
         .o_Addr_Src (w_18)
     );

BRANCH_COMPARATOR blk2820_37 (
         .o_Branch_Taken (w_2),
         .i_Reg_A (w_19),
         .i_Reg_B (w_20),
         .i_Branch_Sel (w_21)
     );

PC_Unit blk3324_39 (
         .i_Clk (clk_i),
         .i_Rst (rst_i),
         .o_PC (w_23),
         .i_PC_Write (w_4),
         .i_PC_Src (w_5),
         .i_ALU_Result (w_22),
         .o_PC_Plus4 (w_25)
     );

alu blk2723_40 (
         .sel_i (w_6),
         .q_o (w_22),
         .a_i (w_26),
         .b_i (w_27)
     );

MULT_Unit blk2761_41 (
         .i_Mul_Op (w_9),
         .i_rs1 (w_19),
         .i_rs2 (w_20),
         .o_Result (w_31)
     );

CRC16_Unit blk2756_42 (
         .i_CRC_Op (w_10),
         .i_rs1 (w_19),
         .i_rs2 (w_20),
         .o_Result (w_34)
     );

Register_File blk2832_43 (
         .i_clk (clk_i),
         .i_rst (rst_i),
         .i_we (w_12),
         .o_rs1_data (w_19),
         .o_rs2_data (w_20),
         .i_rs1_addr (w_35),
         .i_rs2_addr (w_36),
         .i_rd_addr (w_37),
         .i_rd_data (w_38)
     );

LSU blk2775_44 (
         .we_i (w_14),
         .oe_i (w_16),
         .core_data_o (w_20),
         .core_address_o (w_42),
         .op_size_o (w_21),
         .mem_data_i (w_44),
         .core_data_i (w_45),
         .mem_address_i (w_46),
         .byte_write_i (w_47),
         .mem_data_o (w_48)
     );

Datapath_Mux blk3326_45 (
         .i_Clk (clk_i),
         .i_Rst (rst_i),
         .o_WB_Data (w_38),
         .o_IR (w_1),
         .i_IR_Write (w_3),
         .i_ALU_SrcA (w_7),
         .i_ALU_SrcB (w_8),
         .i_WB_Sel (w_11),
         .i_Addr_Src (w_18),
         .o_Funct3 (w_21),
         .i_PC (w_23),
         .i_PC_Plus4 (w_25),
         .o_ALU_A (w_26),
         .o_ALU_B (w_27),
         .i_ALU_Result (w_22),
         .i_Mul_Result (w_31),
         .i_CRC_Result (w_34),
         .o_RS1_Addr (w_35),
         .o_RS2_Addr (w_36),
         .o_RD_Addr (w_37),
         .i_RS1 (w_19),
         .i_RS2 (w_20),
         .o_Address (w_42),
         .i_LSU_Data (w_45),
         .i_Instruction_In (w_44),
         .i_Immediate (w_50)
     );

Address_Decoder blk2847_46 (
         .i_core_we (w_14),
         .i_core_oe (w_16),
         .o_core_data (w_44),
         .i_core_address (w_46),
         .i_core_bw (w_47),
         .i_imem_data (w_53),
         .i_dmem_data (w_54),
         .o_imem_address (w_55),
         .o_imem_oe (w_56),
         .o_dmem_address (w_57),
         .o_dmem_we (w_58),
         .o_dmem_oe (w_59),
         .o_dmem_bw (w_60)
     );

IMM_GENERATOR blk2830_47 (
         .o_Immediate (w_50),
         .i_Instruction (w_1)
     );

DMEM blk2976_48 (
         .i_Clk (clk_i),
         .i_Data (w_48),
         .o_Data (w_54),
         .i_Address (w_57),
         .i_We (w_58),
         .i_Oe (w_59),
         .i_Bw (w_60)
     );

IMEM blk2971_49 (
         .o_Data (w_53),
         .i_Address (w_55),
         .i_Oe (w_56)
     );


endmodule
