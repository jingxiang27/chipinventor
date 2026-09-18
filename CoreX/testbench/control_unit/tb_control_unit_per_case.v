`timescale 1ns / 1ps

module testbench();

    reg         i_Clk = 0;
    reg         i_Rst = 0;
    reg [31:0]  i_Instruction = 0;
    reg         i_Branch_Taken = 0;

    wire [1:0]  o_State;
    wire        o_IR_Write;
    wire        o_PC_Write;
    wire [1:0]  o_PC_Src;
    wire [3:0]  o_ALU_Op;
    wire        o_ALU_SrcA;
    wire        o_ALU_SrcB;
    wire [3:0]  o_Mul_Op;
    wire [3:0]  o_CRC_Op;
    wire [2:0]  o_WB_Sel;
    wire        o_RD_We;
    wire        o_Mem_We;
    wire        o_Mem_Oe;
    wire        o_Addr_Src;

    integer checks = 0;
    integer fails  = 0;

    localparam [1:0]
        S_FETCH     = 2'd0,
        S_DECODE    = 2'd1,
        S_EXECUTE   = 2'd2,
        S_WRITEBACK = 2'd3;

    localparam [3:0]
        ALU_PASS_B = 4'h0,
        ALU_ADD    = 4'h1,
        ALU_SUB    = 4'h2,
        ALU_AND    = 4'h3,
        ALU_OR     = 4'h4,
        ALU_XOR    = 4'h5,
        ALU_SLL    = 4'h6,
        ALU_SRL    = 4'h7,
        ALU_MRS    = 4'h8,
        ALU_SLT    = 4'h9,
        ALU_SLTU   = 4'hA;

    top ai45(
        .i_Clk(i_Clk),
        .i_Rst(i_Rst),
        .i_Instruction(i_Instruction),
        .i_Branch_Taken(i_Branch_Taken),

        .o_State(o_State),
        .o_IR_Write(o_IR_Write),
        .o_PC_Write(o_PC_Write),
        .o_PC_Src(o_PC_Src),
        .o_ALU_Op(o_ALU_Op),
        .o_ALU_SrcA(o_ALU_SrcA),
        .o_ALU_SrcB(o_ALU_SrcB),
        .o_Mul_Op(o_Mul_Op),
        .o_CRC_Op(o_CRC_Op),
        .o_WB_Sel(o_WB_Sel),
        .o_RD_We(o_RD_We),
        .o_Mem_We(o_Mem_We),
        .o_Mem_Oe(o_Mem_Oe),
        .o_Addr_Src(o_Addr_Src)
    );

    always #5 i_Clk = ~i_Clk;


    // ================================================================
    // SELF-CHECKING TASK
    // ================================================================
    task check_cond;
        input condition;
        input [255:0] name;
        begin
            checks = checks + 1;

            if (!condition) begin
                fails = fails + 1;
                $display("FAIL: %0s", name);
            end
            else begin
                $display("PASS: %0s", name);
            end
        end
    endtask


    // ================================================================
    // WAIT FOR FETCH
    // ================================================================
    task wait_fetch;
        begin
            @(negedge i_Clk);
            while (o_State !== S_FETCH)
                @(negedge i_Clk);
        end
    endtask


    // ================================================================
    // MOVE FROM FETCH TO EXECUTE
    // ================================================================
    task step_to_execute;
        begin
            @(negedge i_Clk);   // DECODE
            @(negedge i_Clk);   // EXECUTE
        end
    endtask


    // ================================================================
    // MOVE FROM EXECUTE TO WRITEBACK
    // ================================================================
    task step_to_writeback;
        begin
            @(negedge i_Clk);   // WRITEBACK
        end
    endtask


    initial begin

        // ============================================================
        // RESET
        // ============================================================
        i_Rst = 1'b1;
        i_Instruction = 32'd0;
        i_Branch_Taken = 1'b0;

        #12;

        check_cond(
            o_State === S_FETCH,
            "RESET -> FETCH"
        );

        i_Rst = 1'b0;
        wait_fetch();


        // ============================================================
        // FETCH
        // ============================================================
        check_cond(
            (o_State === S_FETCH) &&
            (o_IR_Write === 1'b1) &&
            (o_Mem_Oe === 1'b1) &&
            (o_Addr_Src === 1'b0),
            "FETCH control signals"
        );


        // ============================================================
        // ADD
        // ============================================================
        $display("\n--- ADD ---");

        i_Instruction = {
            7'b0000000,
            5'd7,
            5'd6,
            3'b000,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            (o_State === S_EXECUTE) &&
            (o_ALU_SrcA === 1'b0) &&
            (o_ALU_SrcB === 1'b0) &&
            (o_ALU_Op === ALU_ADD),
            "ADD EXECUTE"
        );

        step_to_writeback();

        check_cond(
            (o_RD_We === 1'b1) &&
            (o_WB_Sel === 3'd0) &&
            (o_PC_Write === 1'b1),
            "ADD WRITEBACK"
        );


        // ============================================================
        // SUB
        // ============================================================
        $display("\n--- SUB ---");

        wait_fetch();

        i_Instruction = {
            7'b0100000,
            5'd7,
            5'd6,
            3'b000,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            (o_ALU_Op === ALU_SUB) &&
            (o_ALU_SrcA === 1'b0) &&
            (o_ALU_SrcB === 1'b0),
            "SUB EXECUTE"
        );


        // ============================================================
        // SRA
        // ============================================================
        $display("\n--- SRA ---");

        wait_fetch();

        i_Instruction = {
            7'b0100000,
            5'd7,
            5'd6,
            3'b101,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_ALU_Op === ALU_MRS,
            "SRA selects arithmetic right shift"
        );


        // ============================================================
        // SRL (funct3=101, funct7=0000000) - contrast with SRA above,
        // which uses the identical funct3 but funct7=0100000
        // ============================================================
        $display("\n--- SRL ---");

        wait_fetch();

        i_Instruction = {
            7'b0000000,
            5'd7,
            5'd6,
            3'b101,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_ALU_Op === ALU_SRL,
            "SRL (funct7=0) selects logical right shift, not SRA"
        );


        // ============================================================
        // AND
        // ============================================================
        $display("\n--- AND ---");

        wait_fetch();

        i_Instruction = {
            7'b0000000,
            5'd7,
            5'd6,
            3'b111,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_ALU_Op === ALU_AND,
            "AND selects ALU_AND"
        );


        // ============================================================
        // OR
        // ============================================================
        $display("\n--- OR ---");

        wait_fetch();

        i_Instruction = {
            7'b0000000,
            5'd7,
            5'd6,
            3'b110,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_ALU_Op === ALU_OR,
            "OR selects ALU_OR"
        );


        // ============================================================
        // XOR
        // ============================================================
        $display("\n--- XOR ---");

        wait_fetch();

        i_Instruction = {
            7'b0000000,
            5'd7,
            5'd6,
            3'b100,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_ALU_Op === ALU_XOR,
            "XOR selects ALU_XOR"
        );


        // ============================================================
        // SLL
        // ============================================================
        $display("\n--- SLL ---");

        wait_fetch();

        i_Instruction = {
            7'b0000000,
            5'd7,
            5'd6,
            3'b001,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_ALU_Op === ALU_SLL,
            "SLL selects ALU_SLL"
        );


        // ============================================================
        // SLT
        // ============================================================
        $display("\n--- SLT ---");

        wait_fetch();

        i_Instruction = {
            7'b0000000,
            5'd7,
            5'd6,
            3'b010,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_ALU_Op === ALU_SLT,
            "SLT selects ALU_SLT"
        );


        // ============================================================
        // SLTU
        // ============================================================
        $display("\n--- SLTU ---");

        wait_fetch();

        i_Instruction = {
            7'b0000000,
            5'd7,
            5'd6,
            3'b011,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_ALU_Op === ALU_SLTU,
            "SLTU selects ALU_SLTU"
        );


        // ============================================================
        // ADDI
        // ============================================================
        $display("\n--- ADDI ---");

        wait_fetch();

        i_Instruction = {
            12'd10,
            5'd6,
            3'b000,
            5'd5,
            7'b0010011
        };

        step_to_execute();

        check_cond(
            (o_ALU_SrcA === 1'b0) &&
            (o_ALU_SrcB === 1'b1) &&
            (o_ALU_Op === ALU_ADD),
            "ADDI EXECUTE"
        );

        step_to_writeback();

        check_cond(
            (o_RD_We === 1'b1) &&
            (o_WB_Sel === 3'd0),
            "ADDI WRITEBACK"
        );


        // ============================================================
        // SRAI
        // ============================================================
        $display("\n--- SRAI ---");

        wait_fetch();

        i_Instruction = {
            7'b0100000,
            5'd2,
            5'd6,
            3'b101,
            5'd5,
            7'b0010011
        };

        step_to_execute();

        check_cond(
            (o_ALU_SrcB === 1'b1) &&
            (o_ALU_Op === ALU_MRS),
            "SRAI selects arithmetic right shift"
        );


        // ============================================================
        // ANDI (funct3=111, OP_IMM) - confirms the immediate-form decode
        // reuses the same r_Alu_From_Funct3 table as the register form
        // (already exercised by AND above), just with SrcB switched to
        // the immediate.
        // ============================================================
        $display("\n--- ANDI ---");

        wait_fetch();

        i_Instruction = {
            12'd255,
            5'd6,
            3'b111,
            5'd5,
            7'b0010011
        };

        step_to_execute();

        check_cond(
            (o_ALU_SrcB === 1'b1) &&
            (o_ALU_Op === ALU_AND),
            "ANDI selects ALU_AND with immediate operand"
        );


        // ============================================================
        // LW
        // ============================================================
        $display("\n--- LW ---");

        wait_fetch();

        i_Instruction = 32'h0001A503;

        step_to_execute();

        check_cond(
            (o_ALU_SrcA === 1'b0) &&
            (o_ALU_SrcB === 1'b1) &&
            (o_ALU_Op === ALU_ADD) &&
            (o_Addr_Src === 1'b1) &&
            (o_Mem_Oe === 1'b1),
            "LW EXECUTE"
        );

        step_to_writeback();

        check_cond(
            (o_RD_We === 1'b1) &&
            (o_WB_Sel === 3'd1) &&
            (o_Mem_Oe === 1'b1),
            "LW WRITEBACK"
        );


        // ============================================================
        // SW
        // ============================================================
        $display("\n--- SW ---");

        wait_fetch();

        i_Instruction = {
            7'b0000000,
            5'd10,
            5'd3,
            3'b010,
            5'b00000,
            7'b0100011
        };

        step_to_execute();

        check_cond(
            (o_ALU_SrcA === 1'b0) &&
            (o_ALU_SrcB === 1'b1) &&
            (o_ALU_Op === ALU_ADD) &&
            (o_Addr_Src === 1'b1) &&
            (o_Mem_We === 1'b1),
            "SW EXECUTE"
        );

        step_to_writeback();

        check_cond(
            (o_RD_We === 1'b0) &&
            (o_Mem_We === 1'b0),
            "SW WRITEBACK has no register write"
        );


        // ============================================================
        // BRANCH NOT TAKEN
        // ============================================================
        $display("\n--- BRANCH NOT TAKEN ---");

        wait_fetch();

        i_Instruction = {
            7'b0000000,
            5'd2,
            5'd1,
            3'b000,
            5'b00000,
            7'b1100011
        };

        i_Branch_Taken = 1'b0;

        step_to_execute();

        check_cond(
            (o_ALU_SrcA === 1'b1) &&
            (o_ALU_SrcB === 1'b1) &&
            (o_ALU_Op === ALU_ADD),
            "BRANCH target calculation"
        );

        step_to_writeback();

        check_cond(
            (o_PC_Write === 1'b1) &&
            (o_PC_Src === 2'd0),
            "BRANCH NOT TAKEN"
        );


        // ============================================================
        // BRANCH TAKEN
        // ============================================================
        $display("\n--- BRANCH TAKEN ---");

        wait_fetch();

        i_Branch_Taken = 1'b1;

        i_Instruction = {
            7'b0000000,
            5'd2,
            5'd1,
            3'b001,
            5'b00000,
            7'b1100011
        };

        step_to_execute();
        step_to_writeback();

        check_cond(
            (o_PC_Write === 1'b1) &&
            (o_PC_Src === 2'd1),
            "BRANCH TAKEN selects target"
        );

        i_Branch_Taken = 1'b0;


        // ============================================================
        // JAL
        // ============================================================
        $display("\n--- JAL ---");

        wait_fetch();

        i_Instruction = {
            20'd0,
            5'd1,
            7'b1101111
        };

        step_to_execute();

        check_cond(
            (o_ALU_SrcA === 1'b1) &&
            (o_ALU_SrcB === 1'b1) &&
            (o_ALU_Op === ALU_ADD),
            "JAL target calculation"
        );

        step_to_writeback();

        check_cond(
            (o_PC_Src === 2'd1) &&
            (o_RD_We === 1'b1) &&
            (o_WB_Sel === 3'd4),
            "JAL WRITEBACK"
        );


        // ============================================================
        // JALR
        // ============================================================
        $display("\n--- JALR ---");

        wait_fetch();

        i_Instruction = {
            12'd0,
            5'd1,
            3'b000,
            5'd5,
            7'b1100111
        };

        step_to_execute();

        check_cond(
            (o_ALU_SrcA === 1'b0) &&
            (o_ALU_SrcB === 1'b1) &&
            (o_ALU_Op === ALU_ADD),
            "JALR target calculation"
        );

        step_to_writeback();

        check_cond(
            (o_PC_Src === 2'd2) &&
            (o_RD_We === 1'b1) &&
            (o_WB_Sel === 3'd4),
            "JALR WRITEBACK"
        );


        // ============================================================
        // LUI
        // ============================================================
        $display("\n--- LUI ---");

        wait_fetch();

        i_Instruction = {
            20'h12345,
            5'd5,
            7'b0110111
        };

        step_to_execute();

        check_cond(
            (o_ALU_SrcB === 1'b1) &&
            (o_ALU_Op === ALU_PASS_B),
            "LUI EXECUTE"
        );

        step_to_writeback();

        check_cond(
            (o_RD_We === 1'b1) &&
            (o_WB_Sel === 3'd0),
            "LUI WRITEBACK"
        );


        // ============================================================
        // AUIPC
        // ============================================================
        $display("\n--- AUIPC ---");

        wait_fetch();

        i_Instruction = {
            20'h12345,
            5'd5,
            7'b0010111
        };

        step_to_execute();

        check_cond(
            (o_ALU_SrcA === 1'b1) &&
            (o_ALU_SrcB === 1'b1) &&
            (o_ALU_Op === ALU_ADD),
            "AUIPC EXECUTE"
        );

        step_to_writeback();

        check_cond(
            (o_RD_We === 1'b1) &&
            (o_WB_Sel === 3'd0),
            "AUIPC WRITEBACK"
        );


        // ============================================================
        // MUL
        // ============================================================
        $display("\n--- MUL ---");

        wait_fetch();

        i_Instruction = {
            7'b0000001,
            5'd7,
            5'd6,
            3'b000,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_Mul_Op === 4'h0,
            "MUL selector"
        );

        step_to_writeback();

        check_cond(
            (o_RD_We === 1'b1) &&
            (o_WB_Sel === 3'd2),
            "MUL WRITEBACK"
        );


        // ============================================================
        // MULH
        // ============================================================
        $display("\n--- MULH ---");

        wait_fetch();

        i_Instruction = {
            7'b0000001,
            5'd7,
            5'd6,
            3'b001,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_Mul_Op === 4'h1,
            "MULH selector"
        );


        // ============================================================
        // MULHSU
        // ============================================================
        $display("\n--- MULHSU ---");

        wait_fetch();

        i_Instruction = {
            7'b0000001,
            5'd7,
            5'd6,
            3'b010,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_Mul_Op === 4'h2,
            "MULHSU selector"
        );


        // ============================================================
        // MULHU
        // ============================================================
        $display("\n--- MULHU ---");

        wait_fetch();

        i_Instruction = {
            7'b0000001,
            5'd7,
            5'd6,
            3'b011,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_Mul_Op === 4'h3,
            "MULHU selector"
        );


        // ============================================================
        // CRCB
        // ============================================================
        $display("\n--- CRCB ---");

        wait_fetch();

        i_Instruction = {
            7'b1000000,
            5'd7,
            5'd6,
            3'b000,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_CRC_Op === 4'h0,
            "CRCB selector"
        );

        step_to_writeback();

        check_cond(
            (o_RD_We === 1'b1) &&
            (o_WB_Sel === 3'd3),
            "CRCB WRITEBACK"
        );


        // ============================================================
        // CRCH
        // ============================================================
        $display("\n--- CRCH ---");

        wait_fetch();

        i_Instruction = {
            7'b1000000,
            5'd7,
            5'd6,
            3'b001,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_CRC_Op === 4'h1,
            "CRCH selector"
        );


        // ============================================================
        // CRCW
        // ============================================================
        $display("\n--- CRCW ---");

        wait_fetch();

        i_Instruction = {
            7'b1000000,
            5'd7,
            5'd6,
            3'b010,
            5'd5,
            7'b0110011
        };

        step_to_execute();

        check_cond(
            o_CRC_Op === 4'h2,
            "CRCW selector"
        );

        step_to_writeback();

        check_cond(
            (o_RD_We === 1'b1) &&
            (o_WB_Sel === 3'd3),
            "CRCW WRITEBACK"
        );


        // ============================================================
        // DECODE SAFE-SIGNAL CHECK
        // ============================================================
        $display("\n--- SAFE CONTROL CHECK ---");

        wait_fetch();

        i_Instruction = 32'h007302B3;

        @(negedge i_Clk); // DECODE

        check_cond(
            (o_State === S_DECODE) &&
            (o_RD_We === 1'b0) &&
            (o_Mem_We === 1'b0) &&
            (o_PC_Write === 1'b0),
            "DECODE has no unintended write side effects"
        );


        // ============================================================
        // FINAL VERDICT
        // ============================================================
        $display("\n========================================");
        $display("tb_control: %0d checks, %0d failures",
                 checks, fails);

        if (fails != 0) begin
            $display("tb_control FAILED");
            $display("========================================");
            $finish;
        end

        $display("tb_control PASSED");
        $display("========================================");

        $finish;
    end


    // ================================================================
    // VCD
    // ================================================================
    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);
    end

endmodule
