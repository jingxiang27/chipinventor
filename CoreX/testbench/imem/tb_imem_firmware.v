`timescale 1ns / 1ps

module testbench();

    // Inputs
    reg  [31:0] i_Address;
    reg         i_Oe;

    // Outputs
    wire [31:0] o_Data;

    // Verification statistics
    integer errors;
    integer total_tests;
    integer k;


    top ai45 (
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
        // Initialize signals
	$dumpfile("testbench.vcd");
        $dumpvars(0,testbench);
        errors      = 0;
        total_tests = 0;
        i_Address   = 32'h0000_0000;
        i_Oe        = 1'b1;

        #5;
        $display("===============================================================");
        $display("     UNIT TESTBENCH: IMEM_FIRMWARE (Stage 2 Validation ROM)    ");
        $display("===============================================================");

        // 1. Initial Program Vector & Header Instructions
        $display("\n--- Test Suite 1: Reset Vector & Initial Instructions ---");
        check(32'h0040_0000, 32'h123452B7, "Reset Vector (Word 0): lui  x5, 0x12345");
        check(32'h0040_0004, 32'h12345337, "Word 1: lui  x6, 0x12345");
        check(32'h0040_0008, 32'h3E629463, "Word 2: bne  x5, x6, error_handler");
        check(32'h0040_000C, 32'h00001297, "Word 3: auipc x5, 1");
        check(32'h0040_0014, 32'h00A00293, "Word 5: addi x5, x0, 10");

        // 2. Word Alignment & Sub-word Addressing (Bits [1:0] ignored)
        $display("\n--- Test Suite 2: Word-Alignment / Byte-Offset Immunity ---");
        check(32'h0040_0000, 32'h123452B7, "Byte 0 (Word 0 Aligned)");
        check(32'h0040_0001, 32'h123452B7, "Byte 1 (Word 0 Unaligned +1)");
        check(32'h0040_0002, 32'h123452B7, "Byte 2 (Word 0 Unaligned +2)");
        check(32'h0040_0003, 32'h123452B7, "Byte 3 (Word 0 Unaligned +3)");

        // 3. Mid-Program Sampled Instructions
        $display("\n--- Test Suite 3: Mid-Program Instruction Sampling ---");
        check(32'h0040_0060, 32'h0AA00293, "Word 24: addi x5, x0, 170");
        check(32'h0040_0064, 32'h05500313, "Word 25: addi x6, x0, 85");
        check(32'h0040_00C8, 32'h006E53B3, "Word 50: srl x7, x28, x6");

        // 4. Program Termination & Halt Vectors (Success & Fail Handlers)
        $display("\n--- Test Suite 4: Program Termination & Halt Vectors ---");
        check(32'h0040_03E8, 32'h00000213, "Word 250: addi x4, x0, 0 (PASS code)");
        check(32'h0040_03EC, 32'h0000006F, "Word 251: jal  x0, 0 (Success infinite loop)");
        check(32'h0040_03F0, 32'hFFF00213, "Word 252: addi x4, x0, -1 (FAIL code)");
        check(32'h0040_03F4, 32'h0000006F, "Word 253: jal  x0, 0 (Error infinite loop)");

        // 5. Embedded Test Data Payloads
        $display("\n--- Test Suite 5: Embedded Verification Payloads ---");
        check(32'h0040_03F8, 32'h12345678, "Word 254: CRC Test Vector 0x12345678");
        check(32'h0040_03FC, 32'h90ABCDEF, "Word 255: CRC Test Vector 0x90ABCDEF");
        check(32'h0040_0400, 32'h11111111, "Word 256: Payload Data 0x11111111");
        check(32'h0040_0404, 32'h22222222, "Word 257: Payload Data 0x22222222");
        check(32'h0040_0408, 32'h33333333, "Word 258: Payload Data 0x33333333");

        // 6. Unused Memory Region Default NOP-Padding
        $display("\n--- Test Suite 6: Default NOP-Padding for Unused Space ---");
        check(32'h0040_040C, 32'h00000013, "Word 259: Post-program word (NOP)");
        check(32'h0040_0800, 32'h00000013, "Word 512: Mid-ROM unmapped (NOP)");
        check(32'h0040_0FFC, 32'h00000013, "Word 1023: Last 4KB word (Top of IMEM, NOP)");

        // 7. Full Sweep of Active Program Space for Unresolved States (X or Z)
        $display("\n--- Test Suite 7: Full Program Integrity Sweep (Words 0 to 258) ---");
        for (k = 0; k <= 258; k = k + 1) begin
            i_Address = 32'h0040_0000 + (k << 2);
            #1;
            if (^o_Data === 1'bX) begin
                $display("[FAIL] Unknown/Floating state at Word %0d (Addr: 0x%08h): Got 0x%08h",
                         k, i_Address, o_Data);
                errors = errors + 1;
            end
        end
        $display("[PASS] Verified all 259 firmware words have valid binary levels (no X/Z).");

        // Summary Report
        $display("\n===============================================================");
        if (errors == 0) begin
            $display(">> SUCCESS: ALL %0d CHECKS PASSED FOR IMEM_FIRMWARE BLOCK <<", total_tests);
        end else begin
            $display(">> FAILURE: %0d / %0d CHECKS FAILED FOR IMEM_FIRMWARE BLOCK <<", errors, total_tests);
        end
        $display("===============================================================\n");

        $finish;
    end

endmodule
