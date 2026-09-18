`timescale 1ns / 1ps

module testbench(); 

    reg  [31:0] core_data_o;
    reg  [31:0] core_address_o;
    reg  [2:0]  op_size_o;
    reg         we_i;
    reg         oe_i;
    reg  [31:0] mem_data_i;

    wire [31:0] core_data_i;
    wire [31:0] mem_address_i;
    wire [3:0]  byte_write_i;
    wire [31:0] mem_data_o;

    integer fails;

    top ai45 (
        .core_data_o    (core_data_o),
        .core_address_o (core_address_o),
        .op_size_o      (op_size_o),
        .we_i           (we_i),
        .oe_i           (oe_i),
        .mem_data_i     (mem_data_i),
        .core_data_i    (core_data_i),
        .mem_address_i  (mem_address_i),
        .byte_write_i   (byte_write_i),
        .mem_data_o     (mem_data_o)
    ); 

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);

        fails = 0;
        $display("Starting LSU Comprehensive Verification...");

        // =========================================================
        // Test 1: Store Byte (sb) across all 4 byte offsets (0, 1, 2, 3)
        // Verifies address word-alignment and exact 4-bit byte-enable mask
        // =========================================================
        op_size_o = 3'b000; // sb
        we_i = 1'b1; oe_i = 1'b0;

        // Offset 0
        core_address_o = 32'h10010000; core_data_o = 32'h00000012; #10;
        if (mem_address_i !== 32'h10010000 || byte_write_i !== 4'b0001 || mem_data_o !== 32'h00000012) begin
            $display("FAIL: Test 1a - SB offset 0. Addr=%h, mask=%b, data=%h", mem_address_i, byte_write_i, mem_data_o);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 1a - SB Offset 0 (Addr: 0x%08h, Mask: %b, Data: 0x%08h)", mem_address_i, byte_write_i, mem_data_o);
        end

        // Offset 1
        core_address_o = 32'h10010001; core_data_o = 32'h00000034; #10;
        if (mem_address_i !== 32'h10010000 || byte_write_i !== 4'b0010 || mem_data_o !== 32'h00003400) begin
            $display("FAIL: Test 1b - SB offset 1. Addr=%h, mask=%b, data=%h", mem_address_i, byte_write_i, mem_data_o);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 1b - SB Offset 1 (Addr: 0x%08h, Mask: %b, Data: 0x%08h)", mem_address_i, byte_write_i, mem_data_o);
        end

        // Offset 2
        core_address_o = 32'h10010002; core_data_o = 32'h00000056; #10;
        if (mem_address_i !== 32'h10010000 || byte_write_i !== 4'b0100 || mem_data_o !== 32'h00560000) begin
            $display("FAIL: Test 1c - SB offset 2. Addr=%h, mask=%b, data=%h", mem_address_i, byte_write_i, mem_data_o);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 1c - SB Offset 2 (Addr: 0x%08h, Mask: %b, Data: 0x%08h)", mem_address_i, byte_write_i, mem_data_o);
        end

        // Offset 3
        core_address_o = 32'h10010003; core_data_o = 32'h00000078; #10;
        if (mem_address_i !== 32'h10010000 || byte_write_i !== 4'b1000 || mem_data_o !== 32'h78000000) begin
            $display("FAIL: Test 1d - SB offset 3. Addr=%h, mask=%b, data=%h", mem_address_i, byte_write_i, mem_data_o);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 1d - SB Offset 3 (Addr: 0x%08h, Mask: %b, Data: 0x%08h)", mem_address_i, byte_write_i, mem_data_o);
        end

        // =========================================================
        // Test 2: Store Halfword (sh) across Lower and Upper offsets
        // =========================================================
        op_size_o = 3'b001; // sh

        // Lower halfword (offset 0)
        core_address_o = 32'h10010004; core_data_o = 32'h0000ABCD; #10;
        if (mem_address_i !== 32'h10010004 || byte_write_i !== 4'b0011 || mem_data_o !== 32'h0000ABCD) begin
            $display("FAIL: Test 2a - SH offset 0. Addr=%h, mask=%b, data=%h", mem_address_i, byte_write_i, mem_data_o);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 2a - SH Lower Halfword (Addr: 0x%08h, Mask: %b, Data: 0x%08h)", mem_address_i, byte_write_i, mem_data_o);
        end

        // Upper halfword (offset 2)
        core_address_o = 32'h10010006; core_data_o = 32'h0000ABCD; #10;
        if (mem_address_i !== 32'h10010004 || byte_write_i !== 4'b1100 || mem_data_o !== 32'hABCD0000) begin
            $display("FAIL: Test 2b - SH offset 2. Addr=%h, mask=%b, data=%h", mem_address_i, byte_write_i, mem_data_o);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 2b - SH Upper Halfword (Addr: 0x%08h, Mask: %b, Data: 0x%08h)", mem_address_i, byte_write_i, mem_data_o);
        end

        // =========================================================
        // Test 3: Store Word (sw)
        // =========================================================
        op_size_o = 3'b010; // sw
        core_address_o = 32'h10010008; core_data_o = 32'h12345678; #10;
        if (mem_address_i !== 32'h10010008 || byte_write_i !== 4'b1111 || mem_data_o !== 32'h12345678) begin
            $display("FAIL: Test 3 - SW. Addr=%h, mask=%b, data=%h", mem_address_i, byte_write_i, mem_data_o);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 3 - SW Full Word (Addr: 0x%08h, Mask: %b, Data: 0x%08h)", mem_address_i, byte_write_i, mem_data_o);
        end

        // =========================================================
        // Test 4: Write Disabled (we_i = 0)
        // When we_i is 0, byte_write_i must be 4'b0000 and mem_data_o must be 0
        // =========================================================
        we_i = 1'b0; #10;
        if (byte_write_i !== 4'b0000 || mem_data_o !== 32'd0) begin
            $display("FAIL: Test 4 - Write Disable. Mask=%b, data=%h", byte_write_i, mem_data_o);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 4 - Write Disable Hold (we_i=0 -> Mask: %b, Data: 0x%08h)", byte_write_i, mem_data_o);
        end

        // =========================================================
        // Test 5: Load Byte Signed (lb) - Sign Extension check
        // Simulating memory word 0xF4F3F2F1 at address 0x10010000
        // Byte 0: 0xF1 (MSB=1 -> 0xFFFFFFF1)
        // Byte 1: 0xF2 (MSB=1 -> 0xFFFFFFF2)
        // =========================================================
        oe_i = 1'b1; we_i = 1'b0; op_size_o = 3'b000; // lb
        mem_data_i = 32'hF4F3F2F1;
        core_address_o = 32'h10010000; #10;
        if (core_data_i !== 32'hFFFFFFF1) begin
            $display("FAIL: Test 5a - LB offset 0. Got %h", core_data_i);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 5a - LB Signed Offset 0 (0xF1 -> 0x%08h)", core_data_i);
        end

        core_address_o = 32'h10010001; #10;
        if (core_data_i !== 32'hFFFFFFF2) begin
            $display("FAIL: Test 5b - LB offset 1. Got %h", core_data_i);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 5b - LB Signed Offset 1 (0xF2 -> 0x%08h)", core_data_i);
        end

        // =========================================================
        // Test 6: Load Byte Unsigned (lbu) - Zero Extension check
        // Same memory word 0xF4F3F2F1: 0xF1 -> 0x000000F1
        // =========================================================
        op_size_o = 3'b100; // lbu
        core_address_o = 32'h10010000; #10;
        if (core_data_i !== 32'h000000F1) begin
            $display("FAIL: Test 6 - LBU offset 0. Got %h", core_data_i);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 6 - LBU Unsigned Offset 0 (0xF1 -> 0x%08h)", core_data_i);
        end

        // =========================================================
        // Test 7: Load Halfword Signed (lh) - Lower and Upper Half
        // Simulating memory word 0x1234ABCD
        // Lower half: 0xABCD (MSB=1 -> 0xFFFFABCD)
        // Upper half: 0x1234 (MSB=0 -> 0x00001234)
        // =========================================================
        op_size_o = 3'b001; // lh
        mem_data_i = 32'h1234ABCD;
        core_address_o = 32'h10010000; #10; // Lower half
        if (core_data_i !== 32'hFFFFABCD) begin
            $display("FAIL: Test 7a - LH lower. Got %h", core_data_i);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 7a - LH Signed Lower (0xABCD -> 0x%08h)", core_data_i);
        end

        core_address_o = 32'h10010002; #10; // Upper half
        if (core_data_i !== 32'h00001234) begin
            $display("FAIL: Test 7b - LH upper. Got %h", core_data_i);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 7b - LH Signed Upper (0x1234 -> 0x%08h)", core_data_i);
        end

        // =========================================================
        // Test 8: Load Halfword Unsigned (lhu)
        // Same lower half 0xABCD: zero-extends to 0x0000ABCD
        // =========================================================
        op_size_o = 3'b101; // lhu
        core_address_o = 32'h10010000; #10;
        if (core_data_i !== 32'h0000ABCD) begin
            $display("FAIL: Test 8 - LHU. Got %h", core_data_i);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 8 - LHU Unsigned Lower (0xABCD -> 0x%08h)", core_data_i);
        end

        // =========================================================
        // Test 9: Load Word (lw)
        // Full word passthrough
        // =========================================================
        op_size_o = 3'b010; // lw
        mem_data_i = 32'hDEADBEEF;
        core_address_o = 32'h10010000; #10;
        if (core_data_i !== 32'hDEADBEEF) begin
            $display("FAIL: Test 9 - LW. Got %h", core_data_i);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 9 - LW Full Word Passthrough (0x%08h)", core_data_i);
        end

        // =========================================================
        // Final Summary
        // =========================================================
        if (fails == 0) begin
            $display("\nLSU Verification Completed. All 9 test suites (13 conditions) passed with 0 errors!");
        end else begin
            $display("\nLSU Verification FAILED with %0d errors!", fails);
        end

        $finish;
    end

endmodule
