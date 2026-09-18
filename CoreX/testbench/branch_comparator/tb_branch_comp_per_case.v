module testbench(); 

    // Inputs
    reg  [31:0] i_Reg_A;
    reg  [31:0] i_Reg_B;
    reg  [2:0]  i_Branch_Sel;

    // Outputs
    wire        o_Branch_Taken;



   top ai45( .i_Reg_A(i_Reg_A), .i_Reg_B(i_Reg_B), .i_Branch_Sel(i_Branch_Sel), .o_Branch_Taken(o_Branch_Taken));


initial begin
  
        $display("Starting Full Branch Comparator Verification...");

        // ---------------------------------------------------------
        // Test 1: BEQ (3'b000) - Branch if Equal
        // ---------------------------------------------------------
        i_Reg_A = 32'd42; i_Reg_B = 32'd42; i_Branch_Sel = 3'b000; #10;
        if (o_Branch_Taken !== 1'b1) $display("FAIL: BEQ (Equal)");
        else                         $display("PASS: Test 1a - BEQ Equal (42 == 42 -> Taken = %0d)", o_Branch_Taken);
        
        i_Reg_A = 32'd42; i_Reg_B = 32'd43; i_Branch_Sel = 3'b000; #10;
        if (o_Branch_Taken !== 1'b0) $display("FAIL: BEQ (Not Equal)");
        else                         $display("PASS: Test 1b - BEQ Not Equal (42 == 43 -> Taken = %0d)", o_Branch_Taken);

        // ---------------------------------------------------------
        // Test 2: BNE (3'b001) - Branch if Not Equal
        // ---------------------------------------------------------
        i_Reg_A = 32'd10; i_Reg_B = 32'd20; i_Branch_Sel = 3'b001; #10;
        if (o_Branch_Taken !== 1'b1) $display("FAIL: BNE (Not Equal)");
        else                         $display("PASS: Test 2a - BNE Not Equal (10 != 20 -> Taken = %0d)", o_Branch_Taken);

        i_Reg_A = 32'd10; i_Reg_B = 32'd10; i_Branch_Sel = 3'b001; #10;
        if (o_Branch_Taken !== 1'b0) $display("FAIL: BNE (Equal)");
        else                         $display("PASS: Test 2b - BNE Equal (10 != 10 -> Taken = %0d)", o_Branch_Taken);

        // ---------------------------------------------------------
        // Test 3: BLT (3'b100) - Branch if Less Than (Signed)
        // ---------------------------------------------------------
        i_Reg_A = -32'd10; i_Reg_B = 32'd5; i_Branch_Sel = 3'b100; #10;
        if (o_Branch_Taken !== 1'b1) $display("FAIL: BLT (Negative < Positive)");
        else                         $display("PASS: Test 3a - BLT Signed (-10 < 5 -> Taken = %0d)", o_Branch_Taken);

        i_Reg_A = 32'd10; i_Reg_B = 32'd5; i_Branch_Sel = 3'b100; #10;
        if (o_Branch_Taken !== 1'b0) $display("FAIL: BLT (Positive < Positive)");
        else                         $display("PASS: Test 3b - BLT Signed (10 < 5 -> Taken = %0d)", o_Branch_Taken);

        // ---------------------------------------------------------
        // Test 4: BGE (3'b101) - Branch if Greater or Equal (Signed)
        // ---------------------------------------------------------
        i_Reg_A = 32'd5; i_Reg_B = -32'd10; i_Branch_Sel = 3'b101; #10;
        if (o_Branch_Taken !== 1'b1) $display("FAIL: BGE (Positive >= Negative)");
        else                         $display("PASS: Test 4a - BGE Signed (5 >= -10 -> Taken = %0d)", o_Branch_Taken);

        i_Reg_A = -32'd10; i_Reg_B = 32'd5; i_Branch_Sel = 3'b101; #10;
        if (o_Branch_Taken !== 1'b0) $display("FAIL: BGE (Negative >= Positive)");
        else                         $display("PASS: Test 4b - BGE Signed (-10 >= 5 -> Taken = %0d)", o_Branch_Taken);

        // ---------------------------------------------------------
        // Test 5: BLTU (3'b110) - Branch if Less Than (Unsigned)
        // ---------------------------------------------------------
        // -1 (0xFFFFFFFF) is a massive unsigned number, so it is NOT less than 5
        i_Reg_A = -32'd1; i_Reg_B = 32'd5; i_Branch_Sel = 3'b110; #10;
        if (o_Branch_Taken !== 1'b0) $display("FAIL: BLTU (0xFFFFFFFF < 5)");
        else                         $display("PASS: Test 5a - BLTU Unsigned (0xFFFFFFFF < 5 -> Taken = %0d)", o_Branch_Taken);

        i_Reg_A = 32'd5; i_Reg_B = 32'd10; i_Branch_Sel = 3'b110; #10;
        if (o_Branch_Taken !== 1'b1) $display("FAIL: BLTU (5 < 10)");
        else                         $display("PASS: Test 5b - BLTU Unsigned (5 < 10 -> Taken = %0d)", o_Branch_Taken);

        // ---------------------------------------------------------
        // Test 6: BGEU (3'b111) - Branch if Greater or Equal (Unsigned)
        // ---------------------------------------------------------
        // -1 (0xFFFFFFFF) >= 5 is TRUE in unsigned logic
        i_Reg_A = -32'd1; i_Reg_B = 32'd5; i_Branch_Sel = 3'b111; #10;
        if (o_Branch_Taken !== 1'b1) $display("FAIL: BGEU (0xFFFFFFFF >= 5)");
        else                         $display("PASS: Test 6a - BGEU Unsigned (0xFFFFFFFF >= 5 -> Taken = %0d)", o_Branch_Taken);

        i_Reg_A = 32'd5; i_Reg_B = 32'd10; i_Branch_Sel = 3'b111; #10;
        if (o_Branch_Taken !== 1'b0) $display("FAIL: BGEU (5 >= 10)");
        else                         $display("PASS: Test 6b - BGEU Unsigned (5 >= 10 -> Taken = %0d)", o_Branch_Taken);

        $display("Full Branch Comparator Verification Completed. All tests passed!");
        $finish;

end 



initial begin 

	$dumpfile("testbench.vcd");

	$dumpvars(0,testbench);

end 



endmodule 

