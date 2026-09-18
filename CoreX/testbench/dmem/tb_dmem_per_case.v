`timescale 1ns / 1ps

module testbench();
    reg         i_Clk;
    reg  [31:0] i_Address;
    reg         i_We;
    reg         i_Oe;
    reg  [3:0]  i_Bw;
    reg  [31:0] i_Data;
    wire [31:0] o_Data;

    integer fails;

    top ai45 (
        .i_Clk     (i_Clk),
        .i_Address (i_Address),
        .i_We      (i_We),
        .i_Oe      (i_Oe),
        .i_Bw      (i_Bw),
        .i_Data    (i_Data),
        .o_Data    (o_Data)
    );

    // 10ns clock period (100 MHz)
    always #5 i_Clk = ~i_Clk;

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);

        fails = 0;
        $display("Starting DMEM Comprehensive Verification...");

        // Initialize signals
        i_Clk = 0;
        i_We  = 0;
        i_Oe  = 0;
        i_Bw  = 4'b0000;
        i_Address = 32'h0;
        i_Data    = 32'h0;

        #15; // Wait past first clock edge

        // =========================================================
        // Test 1: Synchronous Full Word Write and Readback
        // Address: 0x00000008, Data: 0xDEADBEEF, Mask: 4'b1111
        // =========================================================
        @(negedge i_Clk);
        i_Address = 32'h00000008;
        i_Data    = 32'hDEADBEEF;
        i_Bw      = 4'b1111;
        i_We      = 1;
        i_Oe      = 0;
        @(posedge i_Clk); // Write edge
        #1;
        i_We      = 0;
        i_Oe      = 1;
        @(posedge i_Clk); // Read edge
        #1;
        if (o_Data !== 32'hDEADBEEF) begin
            $display("FAIL: Test 1 - Full Word Write/Read. Got %h, expected DEADBEEF", o_Data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 1 - Full Word Write & Readback (0x%08h at Addr 0x08)", o_Data);
        end

        // =========================================================
        // Test 2: Individual Byte-Lane Writes (All 4 Byte Positions)
        // Address: 0x00000020
        // Write byte 0 (0x11), byte 1 (0x22), byte 2 (0x33), byte 3 (0x44)
        // =========================================================
        @(negedge i_Clk);
        i_Address = 32'h00000020;
        i_Data    = 32'h00000000;
        i_Bw      = 4'b1111;
        i_We      = 1; // Clear word first
        @(posedge i_Clk);
        #1;

        // Byte 0
        @(negedge i_Clk);
        i_Data = 32'h00000011; i_Bw = 4'b0001;
        @(posedge i_Clk); #1;
        // Byte 1
        @(negedge i_Clk);
        i_Data = 32'h00002200; i_Bw = 4'b0010;
        @(posedge i_Clk); #1;
        // Byte 2
        @(negedge i_Clk);
        i_Data = 32'h00330000; i_Bw = 4'b0100;
        @(posedge i_Clk); #1;
        // Byte 3
        @(negedge i_Clk);
        i_Data = 32'h44000000; i_Bw = 4'b1000;
        @(posedge i_Clk); #1;

        i_We = 0;
        i_Oe = 1;
        @(posedge i_Clk); #1;
        if (o_Data !== 32'h44332211) begin
            $display("FAIL: Test 2 - Byte Lane Writes. Got %h, expected 44332211", o_Data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 2 - Individual Byte Lane Writes (Assembled 0x%08h via 4'b0001..4'b1000)", o_Data);
        end

        // =========================================================
        // Test 3: Halfword Writes (Lower and Upper Halfwords)
        // Address: 0x00000030
        // Lower halfword (4'b0011): 0xAAAA, Upper halfword (4'b1100): 0xBBBB
        // =========================================================
        @(negedge i_Clk);
        i_Address = 32'h00000030;
        i_Data    = 32'h0000AAAA;
        i_Bw      = 4'b0011;
        i_We      = 1;
        @(posedge i_Clk); #1;

        @(negedge i_Clk);
        i_Data    = 32'hBBBB0000;
        i_Bw      = 4'b1100;
        @(posedge i_Clk); #1;

        i_We = 0;
        i_Oe = 1;
        @(posedge i_Clk); #1;
        if (o_Data !== 32'hBBBBAAAA) begin
            $display("FAIL: Test 3 - Halfword Writes. Got %h, expected BBBBAAAA", o_Data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 3 - Halfword Writes (Lower 4'b0011 + Upper 4'b1100 = 0x%08h)", o_Data);
        end

        // =========================================================
        // Test 4: Write-Enable Deassertion Hold
        // Attempt to write 0xFFFFFFFF with i_We = 0 to Addr 0x00000008
        // Data must stay 0xDEADBEEF
        // =========================================================
        @(negedge i_Clk);
        i_Address = 32'h00000008;
        i_Data    = 32'hFFFFFFFF;
        i_Bw      = 4'b1111;
        i_We      = 0; // Disabled
        i_Oe      = 0;
        @(posedge i_Clk); #1;

        i_Oe = 1;
        @(posedge i_Clk); #1;
        if (o_Data !== 32'hDEADBEEF) begin
            $display("FAIL: Test 4 - Write Enable Hold. Corrupted to %h", o_Data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 4 - Write-Enable Hold (i_We=0 preserves 0x%08h)", o_Data);
        end

        // =========================================================
        // Test 5: Output-Enable Deassertion Hold
        // With i_Oe = 0, change address to 0x00000020; o_Data must HOLD previous value
        // =========================================================
        @(negedge i_Clk);
        i_Address = 32'h00000020;
        i_Oe      = 0; // Read disabled
        i_We      = 0;
        @(posedge i_Clk); #1;
        if (o_Data !== 32'hDEADBEEF) begin
            $display("FAIL: Test 5 - Output Enable Hold. Output changed to %h", o_Data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 5 - Output-Enable Hold (i_Oe=0 retains latched 0x%08h)", o_Data);
        end

        // Re-enable Oe and verify new address is now read
        @(negedge i_Clk);
        i_Oe = 1;
        @(posedge i_Clk); #1;
        if (o_Data !== 32'h44332211) begin
            $display("FAIL: Test 5b - Output Enable Resume. Got %h", o_Data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 5b - Output-Enable Resume (Correctly loads 0x%08h)", o_Data);
        end

        // =========================================================
        // Test 6: Memory Boundary Addresses (Full 8KB Span)
        // Base address 0x00000000, Middle 0x00000800, Top 0x00001FFC
        // =========================================================
        @(negedge i_Clk);
        i_Address = 32'h00000000; i_Data = 32'h11110000; i_Bw = 4'b1111; i_We = 1; i_Oe = 0;
        @(posedge i_Clk); #1;
        @(negedge i_Clk);
        i_Address = 32'h00000800; i_Data = 32'h22220800; i_Bw = 4'b1111; i_We = 1; i_Oe = 0;
        @(posedge i_Clk); #1;
        @(negedge i_Clk);
        i_Address = 32'h00001FFC; i_Data = 32'h33331FFC; i_Bw = 4'b1111; i_We = 1; i_Oe = 0;
        @(posedge i_Clk); #1;

        i_We = 0; i_Oe = 1;
        // Verify Base
        @(negedge i_Clk); i_Address = 32'h00000000;
        @(posedge i_Clk); #1;
        if (o_Data !== 32'h11110000) begin
            $display("FAIL: Test 6a - Base Addr 0x00000000. Got %h", o_Data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 6a - Base Boundary Addr 0x00000000 (0x%08h)", o_Data);
        end

        // Verify Middle
        @(negedge i_Clk); i_Address = 32'h00000800;
        @(posedge i_Clk); #1;
        if (o_Data !== 32'h22220800) begin
            $display("FAIL: Test 6b - Mid Addr 0x00000800. Got %h", o_Data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 6b - Mid Boundary Addr 0x00000800 (0x%08h)", o_Data);
        end

        // Verify Max (Top of 8KB)
        @(negedge i_Clk); i_Address = 32'h00001FFC;
        @(posedge i_Clk); #1;
        if (o_Data !== 32'h33331FFC) begin
            $display("FAIL: Test 6c - Max Addr 0x00001FFC. Got %h", o_Data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 6c - Max Boundary Addr 0x00001FFC (0x%08h at Top of 8KB)", o_Data);
        end

        // =========================================================
        // Test 7: Read-Before-Write Synchronous Timing
        // In DMEM, read captures old value on the edge before write commits
        // Address 0x00000008 has 0xDEADBEEF. We write 0x99999999 while i_Oe=1.
        // =========================================================
        @(negedge i_Clk);
        i_Address = 32'h00000008;
        i_Data    = 32'h99999999;
        i_Bw      = 4'b1111;
        i_We      = 1;
        i_Oe      = 1;
        @(posedge i_Clk); #1;
        // On this edge, o_Data must capture previous value (0xDEADBEEF)
        if (o_Data !== 32'hDEADBEEF) begin
            $display("FAIL: Test 7a - Read-Before-Write capture. Got %h", o_Data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 7a - Read-Before-Write (Captured pre-write value 0x%08h)", o_Data);
        end

        // On the next cycle with only Oe=1, the newly written value must appear
        @(negedge i_Clk);
        i_We = 0;
        @(posedge i_Clk); #1;
        if (o_Data !== 32'h99999999) begin
            $display("FAIL: Test 7b - Committed Write Readback. Got %h", o_Data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 7b - Committed Write Readback (0x%08h on next cycle)", o_Data);
        end

        // =========================================================
        // Final Summary
        // =========================================================
        if (fails == 0) begin
            $display("\nDMEM Verification Completed. All 7 test suites (10 conditions) passed with 0 errors!");
        end else begin
            $display("\nDMEM Verification FAILED with %0d errors!", fails);
        end

        $finish;
    end

endmodule
