// Stage 3 SoC top level -- local reference for the ChipInventor canvas.
//
// Flat, like the canvas-generated top, and the Stage 2 blocks keep their
// canvas instance names (blk2832_43 = Register_File, ...) so the Stage 2
// testbenches, which probe DUT.blk2832_43.registers[...], run unchanged.
// Every connection of the Stage 2 blocks is copied from the Stage 2 export
// (modules/top/hdl_firmware.v); only the lines marked "Stage 3" are new.
//
// Canvas checklist (what to add to the Stage 2 canvas):
//   * Address_Decoder: re-upload (new gpio/uart ports).
//   * GPIO, GPIO_PIN_SPLIT, UART blocks, wired as below.
//   * New pins: rx_i (input), tx_o (output), and eight Inout Pins
//     pins_io_0..7 (one physical pin each; pin = D ? C : Z).
//   * After export: python3 CoreX/sim/patch_hdl_pins.py hdl.v
//
// The IMEM is instantiated as `IMEM`; the build picks the ROM variant
// (IMEM_ECHO.v, IMEM_GPIO.v, IMEM_FIRMWARE.v, IMEM_ISA.v).
module top (
    input  wire        clk_i,
    input  wire        rst_i,
    input  wire        rx_i,          // Stage 3: UART receive
    output wire        tx_o,          // Stage 3: UART transmit
    inout  wire        pins_io_0, pins_io_1, pins_io_2, pins_io_3,   // Stage 3: GPIO pins
    inout  wire        pins_io_4, pins_io_5, pins_io_6, pins_io_7,

    // debug / observability (kept from Stage 2)
    output wire [31:0] o_PC,
    output wire [1:0]  o_State,
    output wire        o_RD_We
);
    // ---- control ----
    wire [31:0] w_IR;
    wire        w_Branch_Taken;
    wire        w_IR_Write, w_PC_Write, w_ALU_SrcA, w_ALU_SrcB, w_RD_We;
    wire        w_Mem_We, w_Mem_Oe, w_Addr_Src;
    wire [1:0]  w_PC_Src;
    wire [3:0]  w_ALU_Op, w_Mul_Op, w_CRC_Op;
    wire [2:0]  w_WB_Sel, w_Funct3;

    // ---- datapath ----
    wire [31:0] w_PC, w_PC_Plus4;
    wire [31:0] w_RS1, w_RS2;
    wire [4:0]  w_RS1_Addr, w_RS2_Addr, w_RD_Addr;
    wire [31:0] w_ALU_A, w_ALU_B, w_ALU_Result, w_Mul_Result, w_CRC_Result;
    wire [31:0] w_Imm, w_WB_Data;

    // ---- memory bus ----
    wire [31:0] w_Core_Address;   // Datapath_Mux -> LSU
    wire [31:0] w_Bus_Address;    // LSU -> Address_Decoder
    wire [31:0] w_Bus_RData;      // Address_Decoder -> LSU / Datapath_Mux (instruction)
    wire [31:0] w_LSU_RData;      // LSU (load-aligned) -> Datapath_Mux
    wire [31:0] w_Bus_WData;      // LSU store data -> DMEM, GPIO, UART
    wire [3:0]  w_Bus_BW;

    wire [31:0] w_IMEM_Addr, w_IMEM_Data;
    wire        w_IMEM_Oe;
    wire [31:0] w_DMEM_Addr, w_DMEM_Data;
    wire        w_DMEM_We, w_DMEM_Oe;
    wire [3:0]  w_DMEM_BW;

    // ---- Stage 3 peripherals ----
    wire [31:0] w_GPIO_Addr, w_GPIO_Data;
    wire        w_GPIO_We, w_GPIO_Oe;
    wire [31:0] w_UART_Addr, w_UART_Data;
    wire        w_UART_We, w_UART_Oe;
    wire [7:0]  w_Pins_Out, w_Pins_Oe, w_Pins_In;

    assign o_PC    = w_PC;
    assign o_RD_We = w_RD_We;

    Control_Unit blk3000_35 (
        .i_Clk (clk_i),
        .i_Rst (rst_i),
        .o_State (o_State),
        .o_RD_We (w_RD_We),
        .i_Instruction (w_IR),
        .i_Branch_Taken (w_Branch_Taken),
        .o_IR_Write (w_IR_Write),
        .o_PC_Write (w_PC_Write),
        .o_PC_Src (w_PC_Src),
        .o_ALU_Op (w_ALU_Op),
        .o_ALU_SrcA (w_ALU_SrcA),
        .o_ALU_SrcB (w_ALU_SrcB),
        .o_Mul_Op (w_Mul_Op),
        .o_CRC_Op (w_CRC_Op),
        .o_WB_Sel (w_WB_Sel),
        .o_Mem_We (w_Mem_We),
        .o_Mem_Oe (w_Mem_Oe),
        .o_Addr_Src (w_Addr_Src)
    );

    BRANCH_COMPARATOR blk2820_37 (
        .o_Branch_Taken (w_Branch_Taken),
        .i_Reg_A (w_RS1),
        .i_Reg_B (w_RS2),
        .i_Branch_Sel (w_Funct3)
    );

    PC_Unit blk3324_39 (
        .i_Clk (clk_i),
        .i_Rst (rst_i),
        .o_PC (w_PC),
        .i_PC_Write (w_PC_Write),
        .i_PC_Src (w_PC_Src),
        .i_ALU_Result (w_ALU_Result),
        .o_PC_Plus4 (w_PC_Plus4)
    );

    alu blk2723_40 (
        .sel_i (w_ALU_Op),
        .q_o (w_ALU_Result),
        .a_i (w_ALU_A),
        .b_i (w_ALU_B)
    );

    MULT_Unit blk2761_41 (
        .i_Mul_Op (w_Mul_Op),
        .i_rs1 (w_RS1),
        .i_rs2 (w_RS2),
        .o_Result (w_Mul_Result)
    );

    CRC16_Unit blk2756_42 (
        .i_CRC_Op (w_CRC_Op),
        .i_rs1 (w_RS1),
        .i_rs2 (w_RS2),
        .o_Result (w_CRC_Result)
    );

    Register_File blk2832_43 (
        .i_clk (clk_i),
        .i_rst (rst_i),
        .i_we (w_RD_We),
        .o_rs1_data (w_RS1),
        .o_rs2_data (w_RS2),
        .i_rs1_addr (w_RS1_Addr),
        .i_rs2_addr (w_RS2_Addr),
        .i_rd_addr (w_RD_Addr),
        .i_rd_data (w_WB_Data)
    );

    LSU blk2775_44 (
        .we_i (w_Mem_We),
        .oe_i (w_Mem_Oe),
        .core_data_o (w_RS2),
        .core_address_o (w_Core_Address),
        .op_size_o (w_Funct3),
        .mem_data_i (w_Bus_RData),
        .core_data_i (w_LSU_RData),
        .mem_address_i (w_Bus_Address),
        .byte_write_i (w_Bus_BW),
        .mem_data_o (w_Bus_WData)
    );

    Datapath_Mux blk3326_45 (
        .i_Clk (clk_i),
        .i_Rst (rst_i),
        .o_IR (w_IR),
        .i_IR_Write (w_IR_Write),
        .i_ALU_SrcA (w_ALU_SrcA),
        .i_ALU_SrcB (w_ALU_SrcB),
        .i_WB_Sel (w_WB_Sel),
        .i_Addr_Src (w_Addr_Src),
        .o_Funct3 (w_Funct3),
        .i_PC (w_PC),
        .i_PC_Plus4 (w_PC_Plus4),
        .o_ALU_A (w_ALU_A),
        .o_ALU_B (w_ALU_B),
        .i_ALU_Result (w_ALU_Result),
        .i_Mul_Result (w_Mul_Result),
        .i_CRC_Result (w_CRC_Result),
        .o_RS1_Addr (w_RS1_Addr),
        .o_RS2_Addr (w_RS2_Addr),
        .o_RD_Addr (w_RD_Addr),
        .o_WB_Data (w_WB_Data),
        .i_RS1 (w_RS1),
        .i_RS2 (w_RS2),
        .o_Address (w_Core_Address),
        .i_LSU_Data (w_LSU_RData),
        .i_Instruction_In (w_Bus_RData),
        .i_Immediate (w_Imm)
    );

    Address_Decoder blk2847_46 (
        .i_core_we (w_Mem_We),
        .i_core_oe (w_Mem_Oe),
        .o_core_data (w_Bus_RData),
        .i_core_address (w_Bus_Address),
        .i_core_bw (w_Bus_BW),
        .i_imem_data (w_IMEM_Data),
        .i_dmem_data (w_DMEM_Data),
        .o_imem_address (w_IMEM_Addr),
        .o_imem_oe (w_IMEM_Oe),
        .o_dmem_address (w_DMEM_Addr),
        .o_dmem_we (w_DMEM_We),
        .o_dmem_oe (w_DMEM_Oe),
        .o_dmem_bw (w_DMEM_BW),
        // Stage 3
        .o_gpio_address (w_GPIO_Addr),
        .o_gpio_we (w_GPIO_We),
        .o_gpio_oe (w_GPIO_Oe),
        .i_gpio_data (w_GPIO_Data),
        .o_uart_address (w_UART_Addr),
        .o_uart_we (w_UART_We),
        .o_uart_oe (w_UART_Oe),
        .i_uart_data (w_UART_Data)
    );

    IMM_GENERATOR blk2830_47 (
        .o_Immediate (w_Imm),
        .i_Instruction (w_IR)
    );

    DMEM blk2976_48 (
        .i_Clk (clk_i),
        .i_Data (w_Bus_WData),
        .o_Data (w_DMEM_Data),
        .i_Address (w_DMEM_Addr),
        .i_We (w_DMEM_We),
        .i_Oe (w_DMEM_Oe),
        .i_Bw (w_DMEM_BW)
    );

    IMEM blk3583_57 (
        .o_Data (w_IMEM_Data),
        .i_Address (w_IMEM_Addr),
        .i_Oe (w_IMEM_Oe)
    );

    // ---------------- Stage 3 ----------------
    // Peripherals take the same store data as DMEM (the decoder routes
    // control, not write data) and ignore byte enables: word access only.
    GPIO u_gpio (
        .i_Clk (clk_i),
        .i_Rst (rst_i),
        .i_Address (w_GPIO_Addr),
        .i_We (w_GPIO_We),
        .i_Oe (w_GPIO_Oe),
        .i_Data (w_Bus_WData),
        .o_Data (w_GPIO_Data),
        .o_Pins_Out (w_Pins_Out),
        .o_Pins_Oe (w_Pins_Oe),
        .i_Pins_In (w_Pins_In)
    );

    // Eight ChipInventor Inout Pins (pin = D ? C : 1'bZ) behind the splitter
    wire [7:0] w_Pin_C, w_Pin_D;
    wire [7:0] pins_io = {pins_io_7, pins_io_6, pins_io_5, pins_io_4, pins_io_3, pins_io_2, pins_io_1, pins_io_0};
    assign pins_io_0 = w_Pin_D[0] ? w_Pin_C[0] : 1'bZ;
    assign pins_io_1 = w_Pin_D[1] ? w_Pin_C[1] : 1'bZ;
    assign pins_io_2 = w_Pin_D[2] ? w_Pin_C[2] : 1'bZ;
    assign pins_io_3 = w_Pin_D[3] ? w_Pin_C[3] : 1'bZ;
    assign pins_io_4 = w_Pin_D[4] ? w_Pin_C[4] : 1'bZ;
    assign pins_io_5 = w_Pin_D[5] ? w_Pin_C[5] : 1'bZ;
    assign pins_io_6 = w_Pin_D[6] ? w_Pin_C[6] : 1'bZ;
    assign pins_io_7 = w_Pin_D[7] ? w_Pin_C[7] : 1'bZ;

    GPIO_PIN_SPLIT u_gpio_pin_split (
        .i_Pins_Out (w_Pins_Out),
        .i_Pins_Oe (w_Pins_Oe),
        .o_Pins_In (w_Pins_In),
        .o_C0 (w_Pin_C[0]), .o_D0 (w_Pin_D[0]), .i_P0 (pins_io[0]),
        .o_C1 (w_Pin_C[1]), .o_D1 (w_Pin_D[1]), .i_P1 (pins_io[1]),
        .o_C2 (w_Pin_C[2]), .o_D2 (w_Pin_D[2]), .i_P2 (pins_io[2]),
        .o_C3 (w_Pin_C[3]), .o_D3 (w_Pin_D[3]), .i_P3 (pins_io[3]),
        .o_C4 (w_Pin_C[4]), .o_D4 (w_Pin_D[4]), .i_P4 (pins_io[4]),
        .o_C5 (w_Pin_C[5]), .o_D5 (w_Pin_D[5]), .i_P5 (pins_io[5]),
        .o_C6 (w_Pin_C[6]), .o_D6 (w_Pin_D[6]), .i_P6 (pins_io[6]),
        .o_C7 (w_Pin_C[7]), .o_D7 (w_Pin_D[7]), .i_P7 (pins_io[7])
    );

    UART u_uart (
        .i_Clk (clk_i),
        .i_Rst (rst_i),
        .i_Address (w_UART_Addr),
        .i_We (w_UART_We),
        .i_Oe (w_UART_Oe),
        .i_Data (w_Bus_WData),
        .o_Data (w_UART_Data),
        .o_Tx (tx_o),
        .i_Rx (rx_i)
    );
endmodule
