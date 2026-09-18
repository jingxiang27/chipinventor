module testbench();
    // Clock and Reset
    reg         i_Clk;
    reg         i_Rst;

    // IR Inputs
    reg         i_IR_Write;
    reg  [31:0] i_Instruction_In;

    // Data Inputs
    reg  [31:0] i_PC;
    reg  [31:0] i_PC_Plus4;
    reg  [31:0] i_RS1;
    reg  [31:0] i_RS2;
    reg  [31:0] i_Immediate;
    reg  [31:0] i_ALU_Result;
    reg  [31:0] i_LSU_Data;
    reg  [31:0] i_Mul_Result;
    reg  [31:0] i_CRC_Result;

    // Control Selects
    reg         i_ALU_SrcA;
    reg         i_ALU_SrcB;
    reg         i_Addr_Src;
    reg  [2:0]  i_WB_Sel;

    // Outputs
    wire [31:0] o_IR;
    wire [31:0] o_ALU_A;
    wire [31:0] o_ALU_B;
    wire [31:0] o_Address;
    wire [31:0] o_WB_Data;
    wire [4:0]  o_RS1_Addr;
    wire [4:0]  o_RS2_Addr;
    wire [4:0]  o_RD_Addr;
    wire [2:0]  o_Funct3;

    // Instantiate UUT with top module name for ChipInventor autograder compatibility
    top ai45 (
        .i_Clk(i_Clk),
        .i_Rst(i_Rst),
        .i_IR_Write(i_IR_Write),
        .i_Instruction_In(i_Instruction_In),
        .o_IR(o_IR),
        .i_PC(i_PC),
        .i_PC_Plus4(i_PC_Plus4),
        .i_RS1(i_RS1),
        .i_RS2(i_RS2),
        .i_Immediate(i_Immediate),
        .i_ALU_Result(i_ALU_Result),
        .i_LSU_Data(i_LSU_Data),
        .i_Mul_Result(i_Mul_Result),
        .i_CRC_Result(i_CRC_Result),
        .i_ALU_SrcA(i_ALU_SrcA),
        .i_ALU_SrcB(i_ALU_SrcB),
        .i_Addr_Src(i_Addr_Src),
        .i_WB_Sel(i_WB_Sel),
        .o_ALU_A(o_ALU_A),
        .o_ALU_B(o_ALU_B),
        .o_Address(o_Address),
        .o_WB_Data(o_WB_Data),
        .o_RS1_Addr(o_RS1_Addr),
        .o_RS2_Addr(o_RS2_Addr),
        .o_RD_Addr(o_RD_Addr),
        .o_Funct3(o_Funct3)
    );

    // Clock generator (10ns period)
    always #5 i_Clk = ~i_Clk;

    integer fails = 0;

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);
        $display("Starting Comprehensive Datapath Mux Per-Case Verification...\n");

        // Initialize all inputs
        i_Clk = 0; i_Rst = 1; i_IR_Write = 0; i_Instruction_In = 32'd0;
        i_PC = 32'h0040_0000; i_PC_Plus4 = 32'h0040_0004;
        i_RS1 = 32'h1111_1111; i_RS2 = 32'h2222_2222; i_Immediate = 32'h3333_3333;
        i_ALU_Result = 32'h4444_4444; i_LSU_Data = 32'h5555_5555; 
        i_Mul_Result = 32'h6666_6666; i_CRC_Result = 32'h7777_7777;
        
        i_ALU_SrcA = 0; i_ALU_SrcB = 0; i_Addr_Src = 0; i_WB_Sel = 0;

        // =========================================================
        // TEST 1: Reset & IR Default (NOP) and Instruction Field Decoders
        // Expected: IR resets to 0x00000013 (addi x0, x0, 0), all fields = 0
        // =========================================================
        #15; i_Rst = 0;
        @(negedge i_Clk);
        if (o_IR !== 32'h0000_0013 || o_RS1_Addr !== 5'd0 || o_RS2_Addr !== 5'd0 ||
            o_RD_Addr !== 5'd0 || o_Funct3 !== 3'd0) begin
            fails = fails + 1;
            $display("FAIL: Test 1 - Reset IR. Got IR = %h, rs1=%0d, rs2=%0d, rd=%0d, funct3=%0d",
                     o_IR, o_RS1_Addr, o_RS2_Addr, o_RD_Addr, o_Funct3);
        end else begin
            $display("PASS: Test 1 - IR Reset Vector (NOP 0x00000013, rs1=0, rs2=0, rd=0, funct3=0)");
        end

        // =========================================================
        // TEST 2: IR Write Enable & Field Decoding (R-Type: ADD x10, x11, x12)
        // Machine code: 0x00C58533
        // funct7 = 0000000, rs2 = 12 (01100), rs1 = 11 (01011), funct3 = 000, rd = 10 (01010), opcode = 0110011
        // =========================================================
        i_Instruction_In = 32'h00C5_8533;
        i_IR_Write = 1'b1;
        @(negedge i_Clk);
        if (o_IR !== 32'h00C5_8533 || o_RS1_Addr !== 5'd11 || o_RS2_Addr !== 5'd12 ||
            o_RD_Addr !== 5'd10 || o_Funct3 !== 3'd0) begin
            fails = fails + 1;
            $display("FAIL: Test 2 - R-Type Field Decode. Got IR=%h, rs1=%0d, rs2=%0d, rd=%0d, funct3=%0d",
                     o_IR, o_RS1_Addr, o_RS2_Addr, o_RD_Addr, o_Funct3);
        end else begin
            $display("PASS: Test 2 - R-Type Decode: ADD x10, x11, x12 (rs1=x11, rs2=x12, rd=x10, funct3=0)");
        end

        // =========================================================
        // TEST 3: IR Field Decoding (I-Type: LW x5, 16(x8))
        // Machine code: 0x01042283
        // imm[11:0] = 16, rs1 = 8 (01000), funct3 = 010 (2), rd = 5 (00101), opcode = 0000011
        // =========================================================
        i_Instruction_In = 32'h0104_2283;
        i_IR_Write = 1'b1;
        @(negedge i_Clk);
        if (o_IR !== 32'h0104_2283 || o_RS1_Addr !== 5'd8 || o_RD_Addr !== 5'd5 || o_Funct3 !== 3'd2) begin
            fails = fails + 1;
            $display("FAIL: Test 3 - I-Type Field Decode. Got IR=%h, rs1=%0d, rd=%0d, funct3=%0d",
                     o_IR, o_RS1_Addr, o_RD_Addr, o_Funct3);
        end else begin
            $display("PASS: Test 3 - I-Type Decode: LW x5, 16(x8) (rs1=x8, rd=x5, funct3=2)");
        end

        // =========================================================
        // TEST 4: IR Hold Protection (Write-Disabled)
        // With i_IR_Write = 0 and input data changing to 0xCAFEF00D,
        // o_IR and decoded fields must hold strictly constant.
        // =========================================================
        i_IR_Write = 1'b0;
        i_Instruction_In = 32'hCAFE_F00D;
        @(negedge i_Clk);
        if (o_IR !== 32'h0104_2283 || o_RS1_Addr !== 5'd8 || o_RD_Addr !== 5'd5 || o_Funct3 !== 3'd2) begin
            fails = fails + 1;
            $display("FAIL: Test 4 - IR Hold. Leaked input data: %h", o_IR);
        end else begin
            $display("PASS: Test 4 - IR Write-Disable Hold (Stable Across Multi-Cycle Execution)");
        end

        // =========================================================
        // TEST 5: ALU Operand Mux Routing (Full 2x2 Combinational Sweep)
        // =========================================================
        // Test 5a: SrcA = 0, SrcB = 0 -> ALU_A = RS1, ALU_B = RS2 (Reg-Reg)
        i_ALU_SrcA = 1'b0; i_ALU_SrcB = 1'b0; #5;
        if (o_ALU_A !== i_RS1 || o_ALU_B !== i_RS2) begin
            fails = fails + 1; $display("FAIL: Test 5a - ALU Mux (SrcA=0, SrcB=0)");
        end else begin
            $display("PASS: Test 5a - ALU Mux Route 0: RS1 / RS2 (0x%08h, 0x%08h)", o_ALU_A, o_ALU_B);
        end

        // Test 5b: SrcA = 1, SrcB = 1 -> ALU_A = PC, ALU_B = Immediate (Branch/JAL target calc)
        i_ALU_SrcA = 1'b1; i_ALU_SrcB = 1'b1; #5;
        if (o_ALU_A !== i_PC || o_ALU_B !== i_Immediate) begin
            fails = fails + 1; $display("FAIL: Test 5b - ALU Mux (SrcA=1, SrcB=1)");
        end else begin
            $display("PASS: Test 5b - ALU Mux Route 1: PC / Immediate (0x%08h, 0x%08h)", o_ALU_A, o_ALU_B);
        end

        // Test 5c: SrcA = 1, SrcB = 0 -> ALU_A = PC, ALU_B = RS2
        i_ALU_SrcA = 1'b1; i_ALU_SrcB = 1'b0; #5;
        if (o_ALU_A !== i_PC || o_ALU_B !== i_RS2) begin
            fails = fails + 1; $display("FAIL: Test 5c - ALU Mux (SrcA=1, SrcB=0)");
        end else begin
            $display("PASS: Test 5c - ALU Mux Route 2: PC / RS2 (0x%08h, 0x%08h)", o_ALU_A, o_ALU_B);
        end

        // Test 5d: SrcA = 0, SrcB = 1 -> ALU_A = RS1, ALU_B = Immediate (Reg-Immediate)
        i_ALU_SrcA = 1'b0; i_ALU_SrcB = 1'b1; #5;
        if (o_ALU_A !== i_RS1 || o_ALU_B !== i_Immediate) begin
            fails = fails + 1; $display("FAIL: Test 5d - ALU Mux (SrcA=0, SrcB=1)");
        end else begin
            $display("PASS: Test 5d - ALU Mux Route 3: RS1 / Immediate (0x%08h, 0x%08h)", o_ALU_A, o_ALU_B);
        end

        // =========================================================
        // TEST 6: Memory Address Mux Routing (Addr_Src)
        // =========================================================
        // Test 6a: Addr_Src = 0 -> Address = PC (Instruction Fetch)
        i_Addr_Src = 1'b0; #5;
        if (o_Address !== i_PC) begin
            fails = fails + 1; $display("FAIL: Test 6a - Address Mux Route 0 (PC)");
        end else begin
            $display("PASS: Test 6a - Address Mux Route 0: PC (0x%08h)", o_Address);
        end

        // Test 6b: Addr_Src = 1 -> Address = ALU_Result (Data Memory Load/Store)
        i_Addr_Src = 1'b1; #5;
        if (o_Address !== i_ALU_Result) begin
            fails = fails + 1; $display("FAIL: Test 6b - Address Mux Route 1 (ALU Result)");
        end else begin
            $display("PASS: Test 6b - Address Mux Route 1: ALU Result (0x%08h)", o_Address);
        end

        // =========================================================
        // TEST 7: Write-Back Multiplexer Exhaustive Sweep (All 8 Selects)
        // =========================================================
        i_WB_Sel = 3'd0; #5;
        if (o_WB_Data !== i_ALU_Result) begin
            fails = fails + 1; $display("FAIL: Test 7a - WB Mux 0 (ALU)");
        end else $display("PASS: Test 7a - WB Mux 0: ALU Result (0x%08h)", o_WB_Data);

        i_WB_Sel = 3'd1; #5;
        if (o_WB_Data !== i_LSU_Data) begin
            fails = fails + 1; $display("FAIL: Test 7b - WB Mux 1 (LSU)");
        end else $display("PASS: Test 7b - WB Mux 1: LSU Data (0x%08h)", o_WB_Data);

        i_WB_Sel = 3'd2; #5;
        if (o_WB_Data !== i_Mul_Result) begin
            fails = fails + 1; $display("FAIL: Test 7c - WB Mux 2 (Mul)");
        end else $display("PASS: Test 7c - WB Mux 2: Multiplier Result (0x%08h)", o_WB_Data);

        i_WB_Sel = 3'd3; #5;
        if (o_WB_Data !== i_CRC_Result) begin
            fails = fails + 1; $display("FAIL: Test 7d - WB Mux 3 (CRC)");
        end else $display("PASS: Test 7d - WB Mux 3: CRC Result (0x%08h)", o_WB_Data);

        i_WB_Sel = 3'd4; #5;
        if (o_WB_Data !== i_PC_Plus4) begin
            fails = fails + 1; $display("FAIL: Test 7e - WB Mux 4 (PC+4)");
        end else $display("PASS: Test 7e - WB Mux 4: Link PC+4 (0x%08h)", o_WB_Data);

        i_WB_Sel = 3'd5; #5; // Reserved select 5
        if (o_WB_Data !== 32'd0) begin
            fails = fails + 1; $display("FAIL: Test 7f - WB Mux Reserved 5");
        end else $display("PASS: Test 7f - WB Mux Reserved 5 (Safely returns 0x00000000)");

        i_WB_Sel = 3'd6; #5; // Reserved select 6
        if (o_WB_Data !== 32'd0) begin
            fails = fails + 1; $display("FAIL: Test 7g - WB Mux Reserved 6");
        end else $display("PASS: Test 7g - WB Mux Reserved 6 (Safely returns 0x00000000)");

        i_WB_Sel = 3'd7; #5; // Default / Reserved select 7
        if (o_WB_Data !== 32'd0) begin
            fails = fails + 1; $display("FAIL: Test 7h - WB Mux Default 7");
        end else $display("PASS: Test 7h - WB Mux Default 7 (Safely returns 0x00000000)");

        // =========================================================
        // TEST 8: Mid-Stream Synchronous Reset Recovery
        // =========================================================
        i_Rst = 1'b1;
        @(negedge i_Clk);
        if (o_IR !== 32'h0000_0013 || o_RS1_Addr !== 5'd0 || o_RS2_Addr !== 5'd0 ||
            o_RD_Addr !== 5'd0 || o_Funct3 !== 3'd0) begin
            fails = fails + 1;
            $display("FAIL: Test 8 - Mid-Stream Reset. Got IR = %h", o_IR);
        end else begin
            $display("PASS: Test 8 - Mid-Stream Synchronous Reset Recovery (Restored NOP 0x00000013)");
        end
        i_Rst = 1'b0;

        $display("\nDatapath Mux Comprehensive Verification Completed.");
        if (fails == 0) $display("tb_Datapath_Mux PASSED: All tests passed with 0 errors!");
        else $display("tb_Datapath_Mux FAILED with %0d errors", fails);
        
        $finish;
    end
endmodule
