`timescale 1ns / 1ps

module testbench;

    // Inputs
    reg  [31:0] i_Address;
    reg         i_Oe;

    // Outputs
    wire [31:0] o_Data;

    // Verification statistics
    integer errors;
    integer total_tests;
    integer k;

    // Instantiate the Unit Under Test (UUT)
    top ai45(
        .i_Address (i_Address),
        .i_Oe      (i_Oe),
        .o_Data    (o_Data)
    );

    // Verification check task with wide string buffer (64 chars)
    task check(input [31:0] addr, input [31:0] expected, input [8*64-1:0] test_name);
        begin
            total_tests = total_tests + 1;
            i_Address = addr;
            #1; // Combinational propagation delay
            if (o_Data !== expected) begin
                $display("[FAIL] %0s | Addr: 0x%08h | Got: 0x%08h | Expected: 0x%08h",
                         test_name, addr, o_Data, expected);
                errors = errors + 1;
            end else begin
                $display("[PASS] %0s | Addr: 0x%08h | Data: 0x%08h",
                         test_name, addr, o_Data);
            end
        end
    endtask

    initial begin
        // Optional VCD waveform dump
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);

        // Initialize signals
        errors      = 0;
        total_tests = 0;
        i_Address   = 32'h0000_0000;
        i_Oe        = 1'b1;

        #5;
        $display("===============================================================");
        $display("          UNIT TESTBENCH: IMEM_ISA (Instruction ROM)           ");
        $display("===============================================================");

        // 1. Initial Program Vector & Header Instructions
        $display("\n--- Test Suite 1: Reset Vector & Initial Instructions ---");
        check(32'h0040_0000, 32'h00000F93, "Reset Vector (Word 0): addi x31, x0, 0");
        check(32'h0040_0004, 32'h100101B7, "Word 1: lui  x3, 0x10010 (DMEM base)");
        check(32'h0040_0008, 32'h06400313, "Word 2: addi x6, x0, 100");
        check(32'h0040_000C, 32'h02500393, "Word 3: addi x7, x0, 37");
        check(32'h0040_0010, 32'h007302B3, "Word 4: add  x5, x6, x7");

        // 2. Word Alignment & Sub-word Addressing (Bits [1:0] ignored)
        $display("\n--- Test Suite 2: Word-Alignment / Byte-Offset Immunity ---");
        check(32'h0040_0000, 32'h00000F93, "Byte 0 (Word 0 Aligned)");
        check(32'h0040_0001, 32'h00000F93, "Byte 1 (Word 0 Unaligned +1)");
        check(32'h0040_0002, 32'h00000F93, "Byte 2 (Word 0 Unaligned +2)");
        check(32'h0040_0003, 32'h00000F93, "Byte 3 (Word 0 Unaligned +3)");

        // 3. Mid-Program Sampled Instructions
        $display("\n--- Test Suite 3: Mid-Program Instruction Sampling ---");
        check(32'h0040_0028, 32'h407302B3, "Word 10: sub x5, x6, x7");
        check(32'h0040_0040, 32'h00100313, "Word 16: addi x6, x0, 1");
        check(32'h0040_0100, 32'h00428463, "Word 64: beq x5, x4, +8");
        check(32'h0040_0104, 32'h001F8F93, "Word 65: addi x31, x31, 1");

        // 4. Final Instructions & Halt Self-Loop (Word 369 and 370)
        $display("\n--- Test Suite 4: Program Termination & Halt Vector ---");
        check(32'h0040_05C4, 32'h05F1A023, "Word 369: sw x31, 0(x3) (Store error count)");
        check(32'h0040_05C8, 32'h0000006F, "Word 370: jal x0, 0 (Halt self-loop)");

        // 5. Uninitialized Region (Zeros past test program up to 4KB)
        $display("\n--- Test Suite 5: Unused Memory Region Zero-Padding ---");
        check(32'h0040_05CC, 32'h00000000, "Word 371: Post-program word 0x00000000");
        check(32'h0040_0800, 32'h00000000, "Word 512: Mid-ROM unmapped 0x00000000");
        check(32'h0040_0FFC, 32'h00000000, "Word 1023: Last 4KB word (Top of IMEM)");

        // 6. Full Sweep of Active Program Space for Unresolved States (X or Z)
        $display("\n--- Test Suite 6: Full Program Integrity Sweep (Words 0 to 370) ---");
        for (k = 0; k <= 370; k = k + 1) begin
            i_Address = 32'h0040_0000 + (k << 2);
            #1;
            if (^o_Data === 1'bX) begin
                $display("[FAIL] Unknown/Floating state at Word %0d (Addr: 0x%08h): Got 0x%08h",
                         k, i_Address, o_Data);
                errors = errors + 1;
            end
        end
        $display("[PASS] Verified all 371 instructions have valid binary levels (no X/Z).");

        // Summary Report
        $display("\n===============================================================");
        if (errors == 0) begin
            $display(">> SUCCESS: ALL %0d CHECKS PASSED FOR IMEM_ISA BLOCK <<", total_tests);
        end else begin
            $display(">> FAILURE: %0d / %0d CHECKS FAILED FOR IMEM_ISA BLOCK <<", errors, total_tests);
        end
        $display("===============================================================\n");

        $finish;
    end

endmodule
