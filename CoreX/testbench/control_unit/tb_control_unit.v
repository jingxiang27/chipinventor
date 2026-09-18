module testbench(); 

reg i_Clk = 0;
reg i_Rst = 0;
reg [31:0] i_Instruction = 0;
reg i_Branch_Taken = 0;
wire [1:0] o_State;
wire o_IR_Write;
wire o_PC_Write;
wire [1:0] o_PC_Src;
wire [3:0] o_ALU_Op;
wire o_ALU_SrcA;
wire o_ALU_SrcB;
wire [3:0] o_Mul_Op;
wire [3:0] o_CRC_Op;
wire [2:0] o_WB_Sel;
wire o_RD_We;
wire o_Mem_We;
wire o_Mem_Oe;
wire o_Addr_Src;



 top ai45( .i_Clk(i_Clk), .i_Rst(i_Rst), .i_Instruction(i_Instruction), .i_Branch_Taken(i_Branch_Taken), .o_State(o_State), .o_IR_Write(o_IR_Write), .o_PC_Write(o_PC_Write), .o_PC_Src(o_PC_Src), .o_ALU_Op(o_ALU_Op), .o_ALU_SrcA(o_ALU_SrcA), .o_ALU_SrcB(o_ALU_SrcB), .o_Mul_Op(o_Mul_Op), .o_CRC_Op(o_CRC_Op), .o_WB_Sel(o_WB_Sel), .o_RD_We(o_RD_We), .o_Mem_We(o_Mem_We), .o_Mem_Oe(o_Mem_Oe), .o_Addr_Src(o_Addr_Src)); 
always #5 i_Clk = ~i_Clk;

initial begin 
// Initialize
        i_Clk = 0;
        i_Rst = 1;
        i_Instruction = 32'd0;
        i_Branch_Taken = 0;

        // Hold reset, then release
        #15; 
        i_Rst = 0;

        // Sync to the first FETCH state
        @(negedge i_Clk);
        while (o_State !== 2'd0) @(negedge i_Clk);

        // =========================================================
        // TEST 1: R-Type ADD (add x5, x6, x7)
        // Instruction: 0x007302B3
        // =========================================================
        $display("--- Testing R-Type ADD ---");
        i_Instruction = 32'h007302B3; 
        
        // Cycle 1: FETCH (We are currently in the middle of FETCH)
        if (o_State !== 2'd0 || o_IR_Write !== 1'b1 || o_Mem_Oe !== 1'b1) $display("FAIL: FETCH State signals");
        else $display("PASS: FETCH State");
        
        // Cycle 2: DECODE
        @(negedge i_Clk);
        if (o_State !== 2'd1) $display("FAIL: DECODE State mismatch");
        else $display("PASS: DECODE State");
        
        // Cycle 3: EXECUTE
        @(negedge i_Clk);
        if (o_State !== 2'd2 || o_ALU_SrcA !== 1'b0 || o_ALU_SrcB !== 1'b0 || o_ALU_Op !== 4'h1) 
            $display("FAIL: EXECUTE R-Type ALU Routing");
        else 
            $display("PASS: EXECUTE R-Type (rs1 + rs2, ALU_ADD)");
        
        // Cycle 4: WRITEBACK
        @(negedge i_Clk);
        if (o_State !== 2'd3 || o_RD_We !== 1'b1 || o_WB_Sel !== 3'd0 || o_PC_Write !== 1'b1) 
            $display("FAIL: WRITEBACK R-Type Register/PC Write");
        else 
            $display("PASS: WRITEBACK R-Type (ALU -> Reg, PC Write)");
        

        // =========================================================
        // TEST 2: LOAD Instruction (lw x10, 0(x3))
        // Instruction: 0x0001A503
        // =========================================================
        $display("\n--- Testing LOAD (lw) ---");
        @(negedge i_Clk); // Step into the new FETCH state
        i_Instruction = 32'h0001A503; 

        // FETCH & DECODE (Skip checks, just step the clock)
        @(negedge i_Clk); // Steps into DECODE

        // Cycle 3: EXECUTE
        @(negedge i_Clk);
        if (o_State !== 2'd2 || o_ALU_SrcB !== 1'b1 || o_Mem_Oe !== 1'b1 || o_Addr_Src !== 1'b1) 
            $display("FAIL: EXECUTE Load Address Calc & Mem Setup");
        else 
            $display("PASS: EXECUTE Load (rs1 + imm, Addr=ALU, Mem_Oe=1)");

        // Cycle 4: WRITEBACK
        @(negedge i_Clk);
        if (o_State !== 2'd3 || o_RD_We !== 1'b1 || o_WB_Sel !== 3'd1) 
            $display("FAIL: WRITEBACK Load Routing");
        else 
            $display("PASS: WRITEBACK Load (LSU -> Reg)");


        // =========================================================
        // TEST 3: CUSTOM CRC EXTENSION (crcb)
        // Instruction: 0x80638333 (Opcode: 0110011, Funct7: 1000000, Funct3: 000)
        // =========================================================
        $display("\n--- Testing CUSTOM Xicrc (CRCB) ---");
        @(negedge i_Clk); // Step into the new FETCH state
        i_Instruction = 32'h80638333; 

        // FETCH & DECODE
        @(negedge i_Clk); // Steps into DECODE

        // Cycle 3: EXECUTE
        @(negedge i_Clk);
        if (o_State !== 2'd2 || o_CRC_Op !== 4'h0) 
            $display("FAIL: EXECUTE CRC Decoding");
        else 
            $display("PASS: EXECUTE CRC (CRC_Op = 0 for CRCB)");

        // Cycle 4: WRITEBACK
        @(negedge i_Clk);
        if (o_State !== 2'd3 || o_RD_We !== 1'b1 || o_WB_Sel !== 3'd3) 
            $display("FAIL: WRITEBACK CRC Multiplexer Routing");
        else 
            $display("PASS: WRITEBACK CRC (WB_Sel = 3 [CRC], RD_We = 1)");

        $display("\nControl Unit DV Completed.");
        $finish;
    end


initial begin 

	$dumpfile("testbench.vcd");

	$dumpvars(0,testbench);

end 



endmodule 

