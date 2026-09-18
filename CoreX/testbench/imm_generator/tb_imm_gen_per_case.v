`timescale 1ns / 1ps

module testbench();

    reg  [31:0] i_Instruction;
    wire [31:0] o_Immediate;

    integer fails;

    top ai45 (
        .i_Instruction(i_Instruction),
        .o_Immediate(o_Immediate)
    );

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);

        fails = 0;
        $display("Starting Immediate Extension Comprehensive Verification...");

        // =========================================================
        // Test 1a: I-Type Negative Immediate (addi x5, x0, -15)
        // Machine Code: 0xFF100293 -> Expected Immediate: 0xFFFFFFF1
        // =========================================================
        i_Instruction = 32'hFF100293; #10;
        if (o_Immediate !== 32'hFFFFFFF1) begin
            $display("FAIL: Test 1a - I-Type Negative. Expected FFFFFFF1, got %h", o_Immediate);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 1a - I-Type Negative: addi x5, x0, -15 (Imm: 0x%08h)", o_Immediate);
        end

        // =========================================================
        // Test 1b: I-Type Positive Immediate (addi x5, x0, +100)
        // Machine Code: 0x06400293 -> Expected Immediate: 0x00000064
        // =========================================================
        i_Instruction = 32'h06400293; #10;
        if (o_Immediate !== 32'h00000064) begin
            $display("FAIL: Test 1b - I-Type Positive. Expected 00000064, got %h", o_Immediate);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 1b - I-Type Positive: addi x5, x0, +100 (Imm: 0x%08h)", o_Immediate);
        end

        // =========================================================
        // Test 2a: S-Type Positive Immediate (sw x5, 12(x6))
        // Machine Code: 0x00532623 -> Expected Immediate: 0x0000000C
        // =========================================================
        i_Instruction = 32'h00532623; #10;
        if (o_Immediate !== 32'h0000000C) begin
            $display("FAIL: Test 2a - S-Type Positive. Expected 0000000C, got %h", o_Immediate);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 2a - S-Type Positive: sw x5, +12(x6) (Imm: 0x%08h)", o_Immediate);
        end

        // =========================================================
        // Test 2b: S-Type Negative Immediate (sw x5, -12(x6))
        // imm[11:5]=7'b1111111, imm[4:0]=5'b10100 -> 0xFE532A23
        // Expected Immediate: 0xFFFFFFF4
        // =========================================================
        i_Instruction = 32'hFE532A23; #10;
        if (o_Immediate !== 32'hFFFFFFF4) begin
            $display("FAIL: Test 2b - S-Type Negative. Expected FFFFFFF4, got %h", o_Immediate);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 2b - S-Type Negative: sw x5, -12(x6) (Imm: 0x%08h)", o_Immediate);
        end

        // =========================================================
        // Test 3a: B-Type Negative Immediate (beq x5, x6, -16)
        // Machine Code: 0xFE6288E3 -> Expected Immediate: 0xFFFFFFF0
        // =========================================================
        i_Instruction = 32'hFE6288E3; #10;
        if (o_Immediate !== 32'hFFFFFFF0) begin
            $display("FAIL: Test 3a - B-Type Negative. Expected FFFFFFF0, got %h", o_Immediate);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 3a - B-Type Negative: beq x5, x6, -16 (Imm: 0x%08h)", o_Immediate);
        end

        // =========================================================
        // Test 3b: B-Type Positive Immediate (bne x5, x6, +32)
        // imm[12]=0, imm[11]=0, imm[10:5]=000001, imm[4:1]=0000
        // Machine Code: 0x02629063 -> Expected Immediate: 0x00000020
        // =========================================================
        i_Instruction = 32'h02629063; #10;
        if (o_Immediate !== 32'h00000020) begin
            $display("FAIL: Test 3b - B-Type Positive. Expected 00000020, got %h", o_Immediate);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 3b - B-Type Positive: bne x5, x6, +32 (Imm: 0x%08h)", o_Immediate);
        end

        // =========================================================
        // Test 4a: U-Type LUI (lui x5, 0x12345)
        // Machine Code: 0x123452B7 -> Expected Immediate: 0x12345000
        // =========================================================
        i_Instruction = 32'h123452B7; #10;
        if (o_Immediate !== 32'h12345000) begin
            $display("FAIL: Test 4a - U-Type LUI. Expected 12345000, got %h", o_Immediate);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 4a - U-Type LUI: lui x5, 0x12345 (Imm: 0x%08h)", o_Immediate);
        end

        // =========================================================
        // Test 4b: U-Type AUIPC (auipc x5, 0x89ABC)
        // Machine Code: 0x89ABC297 -> Expected Immediate: 0x89ABC000
        // =========================================================
        i_Instruction = 32'h89ABC297; #10;
        if (o_Immediate !== 32'h89ABC000) begin
            $display("FAIL: Test 4b - U-Type AUIPC. Expected 89ABC000, got %h", o_Immediate);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 4b - U-Type AUIPC: auipc x5, 0x89ABC (Imm: 0x%08h)", o_Immediate);
        end

        // =========================================================
        // Test 5a: J-Type Forward Jump (jal x5, +2046)
        // Machine Code: 0x7FE002EF -> Expected Immediate: 0x000007FE
        // =========================================================
        i_Instruction = 32'h7FE002EF; #10;
        if (o_Immediate !== 32'h000007FE) begin
            $display("FAIL: Test 5a - J-Type Forward. Expected 000007FE, got %h", o_Immediate);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 5a - J-Type Forward: jal x5, +2046 (Imm: 0x%08h)", o_Immediate);
        end

        // =========================================================
        // Test 5b: J-Type Backward Jump (jal x5, -16)
        // Machine Code: 0xFF1FF2EF -> Expected Immediate: 0xFFFFFFF0
        // =========================================================
        i_Instruction = 32'hFF1FF2EF; #10;
        if (o_Immediate !== 32'hFFFFFFF0) begin
            $display("FAIL: Test 5b - J-Type Backward. Expected FFFFFFF0, got %h", o_Immediate);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 5b - J-Type Backward: jal x5, -16 (Imm: 0x%08h)", o_Immediate);
        end

        // =========================================================
        // Test 6: Default Fallback I-Type (LOAD and JALR)
        // lw x5, -4(x6) -> Machine code: 0xFFC32283 -> Imm: 0xFFFFFFFC
        // =========================================================
        i_Instruction = 32'hFFC32283; #10;
        if (o_Immediate !== 32'hFFFFFFFC) begin
            $display("FAIL: Test 6 - Default I-Type LOAD. Expected FFFFFFFC, got %h", o_Immediate);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 6 - Default I-Type Routing: lw x5, -4(x6) (Imm: 0x%08h)", o_Immediate);
        end

        // =========================================================
        // Final Summary
        // =========================================================
        if (fails == 0) begin
            $display("\nImmediate Generator Verification Completed. All 11 test cases passed with 0 errors!");
        end else begin
            $display("\nImmediate Generator Verification FAILED with %0d errors!", fails);
        end

        $finish;
    end
endmodule
