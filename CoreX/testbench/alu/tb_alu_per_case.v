`timescale 1ns / 1ps

module testbench(); 

    reg  [31:0] a;
    reg  [31:0] b;
    reg  [3:0]  sel;
    wire [31:0] q;

    integer fails;

    top ai45( .a(a), .b(b), .sel(sel), .q(q));

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);

        fails = 0;
        $display("Starting ALU Comprehensive Verification...");

        // =========================================================
        // Test 1: ADD (4'h1)
        // 25 + 15 = 40
        // =========================================================
        a = 32'd25; b = 32'd15; sel = 4'h1; #10;
        if (q !== 32'd40) begin
            $display("FAIL: Test 1 - ADD. Expected 40, got %d", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 1 - ADD (25 + 15 = %0d)", q);
        end

        // =========================================================
        // Test 2: SUB (4'h2)
        // 25 - 15 = 10
        // =========================================================
        a = 32'd25; b = 32'd15; sel = 4'h2; #10;
        if (q !== 32'd10) begin
            $display("FAIL: Test 2 - SUB. Expected 10, got %d", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 2 - SUB (25 - 15 = %0d)", q);
        end

        // =========================================================
        // Test 3: AND (4'h3)
        // 0xF0F0F0F0 & 0x0F0F0F0F = 0x00000000 (Bitwise complements)
        // =========================================================
        a = 32'hF0F0F0F0; b = 32'h0F0F0F0F; sel = 4'h3; #10;
        if (q !== 32'h00000000) begin
            $display("FAIL: Test 3 - AND. Expected 00000000, got %h", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 3 - AND (0x%08h & 0x%08h = 0x%08h)", a, b, q);
        end

        // =========================================================
        // Test 4: SRA / MRS (4'h8) - Arithmetic Shift Right (Sign Preservation)
        // 0xF0000000 >>> 4 = 0xFF000000
        // =========================================================
        a = 32'hF0000000; b = 32'd4; sel = 4'h8; #10;
        if (q !== 32'hFF000000) begin
            $display("FAIL: Test 4 - SRA/MRS. Expected FF000000, got %h", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 4 - SRA/MRS (Arithmetic Shift Right with Sign Extension: 0x%08h)", q);
        end

        // =========================================================
        // Test 5: SLT Signed Comparison (4'h9)
        // -5 < 10 is true -> 1
        // =========================================================
        a = -32'd5; b = 32'd10; sel = 4'h9; #10;
        if (q !== 32'd1) begin
            $display("FAIL: Test 5 - SLT. Expected 1, got %d", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 5 - SLT Signed (-5 < 10 -> %0d)", q);
        end

        // =========================================================
        // Test 6: SLTU Unsigned Comparison (4'hA)
        // -5 as unsigned = 0xFFFFFFFB > 10 -> 0
        // =========================================================
        a = -32'd5; b = 32'd10; sel = 4'hA; #10;
        if (q !== 32'd0) begin
            $display("FAIL: Test 6 - SLTU. Expected 0, got %d", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 6 - SLTU Unsigned (0xFFFFFFFB < 10 -> %0d)", q);
        end

        // =========================================================
        // Test 7: OR (4'h4)
        // 0xF0F0F0F0 | 0x0F0F0F0F = 0xFFFFFFFF
        // =========================================================
        a = 32'hF0F0F0F0; b = 32'h0F0F0F0F; sel = 4'h4; #10;
        if (q !== 32'hFFFFFFFF) begin
            $display("FAIL: Test 7 - OR. Expected FFFFFFFF, got %h", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 7 - OR (0x%08h | 0x%08h = 0x%08h)", a, b, q);
        end

        // =========================================================
        // Test 8: XOR (4'h5)
        // 0xAAAAAAAA ^ 0x55555555 = 0xFFFFFFFF
        // =========================================================
        a = 32'hAAAAAAAA; b = 32'h55555555; sel = 4'h5; #10;
        if (q !== 32'hFFFFFFFF) begin
            $display("FAIL: Test 8 - XOR. Expected FFFFFFFF, got %h", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 8 - XOR (0x%08h ^ 0x%08h = 0x%08h)", a, b, q);
        end

        // =========================================================
        // Test 9: SLL (4'h6)
        // 1 << 4 = 16 (0x00000010)
        // =========================================================
        a = 32'h00000001; b = 32'd4; sel = 4'h6; #10;
        if (q !== 32'h00000010) begin
            $display("FAIL: Test 9 - SLL. Expected 00000010, got %h", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 9 - SLL (1 << 4 = 0x%08h)", q);
        end

        // =========================================================
        // Test 10: SRL (4'h7) - Logical Shift Right (Zero-fill)
        // 0xF0000000 >> 4 = 0x0F000000 (Contrast against Test 4 SRA)
        // =========================================================
        a = 32'hF0000000; b = 32'd4; sel = 4'h7; #10;
        if (q !== 32'h0F000000) begin
            $display("FAIL: Test 10 - SRL. Expected 0F000000, got %h", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 10 - SRL Logical Shift Right (0x%08h >> 4 = 0x%08h)", a, q);
        end

        // =========================================================
        // Test 11: PASS_B (4'h0) - Pass input b directly to output
        // =========================================================
        a = 32'h12345678; b = 32'h87654321; sel = 4'h0; #10;
        if (q !== 32'h87654321) begin
            $display("FAIL: Test 11 - PASS_B. Expected 87654321, got %h", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 11 - PASS_B (Pass Input B = 0x%08h)", q);
        end

        // =========================================================
        // Test 12: Default / Reserved ALU Opcode Fallback
        // sel = 4'hB..4'hF must safely return 32'h00000000
        // =========================================================
        a = 32'hDEADBEEF; b = 32'hCAFEBABE; sel = 4'hF; #10;
        if (q !== 32'h00000000) begin
            $display("FAIL: Test 12 - Default Opcode. Expected 00000000, got %h", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 12 - Default Fallback Opcode (sel=4'hF -> 0x%08h)", q);
        end

        // =========================================================
        // Test 13: Shift Amount 5-Bit Masking Check (shamt = b[4:0])
        // Shift amount = 36 (0x24) -> lower 5 bits = 4. 1 << 36 == 1 << 4 = 0x10
        // =========================================================
        a = 32'h00000001; b = 32'd36; sel = 4'h6; #10;
        if (q !== 32'h00000010) begin
            $display("FAIL: Test 13 - Shift Masking. Expected 00000010, got %h", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 13 - Shift Amount Masking (1 << 36 masked to 1 << 4 = 0x%08h)", q);
        end

        // =========================================================
        // Final Summary
        // =========================================================
        if (fails == 0) begin
            $display("\nALU Verification Completed. All 13 test cases passed with 0 errors!");
        end else begin
            $display("\nALU Verification FAILED with %0d errors!", fails);
        end

        $finish;
    end
endmodule
