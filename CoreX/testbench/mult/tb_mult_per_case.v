`timescale 1ns / 1ps

module testbench();

    reg  [31:0] rs1;
    reg  [31:0] rs2;
    reg  [3:0]  op;
    wire [31:0] result;

    integer fails;

    top ai45 (
        .i_rs1    (rs1),
        .i_rs2    (rs2),
        .i_Mul_Op (op),
        .o_Result (result)
    );

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);

        fails = 0;
        $display("Starting Zmmul Multiplier Comprehensive Verification...");

        // =========================================================
        // Test 1a: MUL (4'h0) - Lower 32 bits (Negative Result)
        // -2 * 3 = -6 (0xFFFFFFFA in 32-bit two's-complement)
        // =========================================================
        rs1 = -32'd2; rs2 = 32'd3; op = 4'h0; #10;
        if (result !== 32'hFFFFFFFA) begin
            $display("FAIL: Test 1a - MUL Negative. Expected FFFFFFFA, got %h", result);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 1a - MUL Lower 32-bit Negative (-2 * 3 = -6 -> 0x%08h)", result);
        end

        // =========================================================
        // Test 1b: MUL (4'h0) - Lower 32 bits (Positive Result)
        // 1000 * 2000 = 2,000,000 (0x001E8480)
        // =========================================================
        rs1 = 32'd1000; rs2 = 32'd2000; op = 4'h0; #10;
        if (result !== 32'd2000000) begin
            $display("FAIL: Test 1b - MUL Positive. Expected 2000000, got %d", result);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 1b - MUL Lower 32-bit Positive (1000 * 2000 = %0d)", result);
        end

        // =========================================================
        // Test 2a: MULH (4'h1) - Upper 32 bits (Signed * Signed Negative)
        // High 32 bits of (-2 * 3 = -6) sign-extended to 64 bits = 0xFFFFFFFF
        // =========================================================
        rs1 = -32'd2; rs2 = 32'd3; op = 4'h1; #10;
        if (result !== 32'hFFFFFFFF) begin
            $display("FAIL: Test 2a - MULH Negative. Expected FFFFFFFF, got %h", result);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 2a - MULH Upper 32-bit Signed Negative (-2 * 3 -> 0x%08h)", result);
        end

        // =========================================================
        // Test 2b: MULH (4'h1) - Upper 32 bits (Signed * Signed Large Positive)
        // 0x40000000 * 4 = 0x1_00000000 -> Upper 32 bits = 0x00000001
        // =========================================================
        rs1 = 32'h40000000; rs2 = 32'd4; op = 4'h1; #10;
        if (result !== 32'h00000001) begin
            $display("FAIL: Test 2b - MULH Large Positive. Expected 00000001, got %h", result);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 2b - MULH Upper 32-bit Large Positive (0x40000000 * 4 -> 0x%08h)", result);
        end

        // =========================================================
        // Test 3: MULHSU (4'h2) - Upper 32 bits (Signed * Unsigned)
        // -1 (signed 0xFFFFFFFF) * 2 (unsigned 0x00000002) = -2 (64-bit 0xFFFFFFFFFFFFFFFE)
        // Upper 32 bits must be 0xFFFFFFFF
        // =========================================================
        rs1 = -32'd1; rs2 = 32'd2; op = 4'h2; #10;
        if (result !== 32'hFFFFFFFF) begin
            $display("FAIL: Test 3 - MULHSU. Expected FFFFFFFF, got %h", result);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 3 - MULHSU Upper 32-bit Signed*Unsigned (-1 * 2 -> 0x%08h)", result);
        end

        // =========================================================
        // Test 4: MULHU (4'h3) - Upper 32 bits (Unsigned * Unsigned)
        // 0xFFFFFFFF * 2 = 0x1_FFFFFFFE -> Upper 32 bits = 0x00000001
        // Demonstrates difference against MULHSU with identical bit pattern
        // =========================================================
        rs1 = 32'hFFFFFFFF; rs2 = 32'h00000002; op = 4'h3; #10;
        if (result !== 32'h00000001) begin
            $display("FAIL: Test 4 - MULHU. Expected 00000001, got %h", result);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 4 - MULHU Upper 32-bit Unsigned*Unsigned (0xFFFFFFFF * 2 -> 0x%08h)", result);
        end

        // =========================================================
        // Test 5: Zero Multiplication
        // Any operand multiplied by 0 must yield 0 for MUL and MULH
        // =========================================================
        rs1 = 32'h12345678; rs2 = 32'd0; op = 4'h0; #10;
        if (result !== 32'd0) begin
            $display("FAIL: Test 5a - MUL Zero. Got %h", result);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 5a - MUL Zero Operand (0x12345678 * 0 = 0x%08h)", result);
        end

        rs1 = 32'h12345678; rs2 = 32'd0; op = 4'h1; #10;
        if (result !== 32'd0) begin
            $display("FAIL: Test 5b - MULH Zero. Got %h", result);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 5b - MULH Zero Operand (Upper bits = 0x%08h)", result);
        end

        // =========================================================
        // Test 6: Default / Reserved Opcode Fallback
        // op = 4'h4 and 4'hF must safely return 32'h0
        // =========================================================
        rs1 = 32'hA5A5A5A5; rs2 = 32'h5A5A5A5A; op = 4'h4; #10;
        if (result !== 32'd0) begin
            $display("FAIL: Test 6 - Default Opcode. Expected 0, got %h", result);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 6 - Default/Reserved Opcode Fallback (op=4'h4 -> 0x%08h)", result);
        end

        // =========================================================
        // Final Summary
        // =========================================================
        if (fails == 0) begin
            $display("\nMultiplier Verification Completed. All 6 test suites (8 conditions) passed with 0 errors!");
        end else begin
            $display("\nMultiplier Verification FAILED with %0d errors!", fails);
        end

        $finish;
    end
endmodule
