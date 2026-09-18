`timescale 1ns / 1ps

module testbench();
    localparam [3:0] OP_CRCB = 4'h0, OP_CRCH = 4'h1, OP_CRCW = 4'h2;
    reg  [31:0] a;
    reg  [31:0] b;
    reg  [3:0]  sel;
    wire [31:0] q;

    integer fails;

    top ai45( .i_rs1(a), .i_rs2(b), .i_CRC_Op(sel), .o_Result(q));

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);

        fails = 0;
        $display("Starting CRC16 Accelerator Comprehensive Verification...");
        $display("Testing Organizer's Official Reference Vectors (Poly: 0x1021, Seed: 0xFFFF)...");

        // =========================================================
        // Test 1: CRCB (8-bit streaming)
        // Stream bytes: 12, 34, 56, 78, 90, AB, CD, EF
        // Expected final CRC: 0x1E82
        // =========================================================
        sel = OP_CRCB;
        b = 32'hFFFF; // Initial seed
        
        a = 32'h12; #10; b = q;
        a = 32'h34; #10; b = q;
        a = 32'h56; #10; b = q;
        a = 32'h78; #10; b = q;
        a = 32'h90; #10; b = q;
        a = 32'hAB; #10; b = q;
        a = 32'hCD; #10; b = q;
        a = 32'hEF; #10; 
        
        if (q !== 32'h00001E82) begin
            $display("FAIL: Test 1 - CRCB. Expected 1E82, got %h", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 1 - CRCB 8-bit Streaming (Expected 0x1E82, Got 0x%04h)", q[15:0]);
        end

        // =========================================================
        // Test 2: CRCH (16-bit streaming)
        // Stream halfwords: 1234, 5678, 90AB, CDEF
        // Expected final CRC: 0x1E82
        // =========================================================
        sel = OP_CRCH;
        b = 32'hFFFF; // Reset seed
        
        a = 32'h1234; #10; b = q;
        a = 32'h5678; #10; b = q;
        a = 32'h90AB; #10; b = q;
        a = 32'hCDEF; #10; 
        
        if (q !== 32'h00001E82) begin
            $display("FAIL: Test 2 - CRCH. Expected 1E82, got %h", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 2 - CRCH 16-bit Streaming (Expected 0x1E82, Got 0x%04h)", q[15:0]);
        end

        // =========================================================
        // Test 3: CRCW (32-bit streaming)
        // Stream full words: 12345678, 90ABCDEF
        // Expected final CRC: 0x1E82
        // =========================================================
        sel = OP_CRCW;
        b = 32'hFFFF; // Reset seed
        
        a = 32'h12345678; #10; b = q;
        a = 32'h90ABCDEF; #10; 
        
        if (q !== 32'h00001E82) begin
            $display("FAIL: Test 3 - CRCW. Expected 1E82, got %h", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 3 - CRCW 32-bit Streaming (Expected 0x1E82, Got 0x%04h)", q[15:0]);
        end

        // =========================================================
        // Test 4: Default / Reserved Opcode Fallback
        // sel = 4'h3 or 4'hF must safely return 32'h0
        // =========================================================
        sel = 4'h3;
        a = 32'hDEADBEEF;
        b = 32'h12345678;
        #10;
        if (q !== 32'd0) begin
            $display("FAIL: Test 4 - Reserved Opcode Fallback. Expected 0, got %h", q);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 4 - Reserved Opcode Fallback (sel=4'h3 -> 0x%08h)", q);
        end

        // =========================================================
        // Final Summary
        // =========================================================
        if (fails == 0) begin
            $display("\nCRC16 Accelerator Verification Completed. All 4 test cases passed with 0 errors!");
        end else begin
            $display("\nCRC16 Accelerator Verification FAILED with %0d errors!", fails);
        end

        $finish;
    end
endmodule
