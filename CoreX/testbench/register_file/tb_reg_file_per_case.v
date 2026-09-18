`timescale 1ns / 1ps

module testbench;

    // Inputs
    reg        i_clk;
    reg        i_rst;
    reg        i_we;
    reg [4:0]  i_rs1_addr;
    reg [4:0]  i_rs2_addr;
    reg [4:0]  i_rd_addr;
    reg [31:0] i_rd_data;

    // Outputs
    wire [31:0] o_rs1_data;
    wire [31:0] o_rs2_data;

    integer fails;

    // Instantiate Unit Under Test (UUT)
    // Matches ChipInventor isolated top wrapper for Register_File
    top ai45 (
        .i_clk          (i_clk),
        .i_rst          (i_rst),
        .i_write_enable (i_we),
        .i_rs1_addr     (i_rs1_addr),
        .i_rs2_addr     (i_rs2_addr),
        .i_rd_addr      (i_rd_addr),
        .i_rd_data      (i_rd_data),
        .o_rs1_data     (o_rs1_data),
        .o_rs2_data     (o_rs2_data)
    );
    
      wire [31:0] w_x0  = ai45.blk2832_16.registers[0];
      wire [31:0] w_x1  = ai45.blk2832_16.registers[1];
      wire [31:0] w_x5  = ai45.blk2832_16.registers[5];
      wire [31:0] w_x10 = ai45.blk2832_16.registers[10];
      wire [31:0] w_x31 = ai45.blk2832_16.registers[31];

    // Generate a 10ns period clock (100 MHz)
    always #5 i_clk = ~i_clk;

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);

        fails = 0;
        $display("Starting Register File Comprehensive Verification...");

        // Initialize signals
        i_clk = 0;
        i_rst = 1; // Assert reset
        i_we  = 0;
        i_rs1_addr = 0;
        i_rs2_addr = 0;
        i_rd_addr  = 0;
        i_rd_data  = 0;

        // =========================================================
        // Test 1: Synchronous Reset Vector
        // Under active reset, registers must output 0
        // =========================================================
        #15; // Past first posedge with i_rst = 1
        i_rs1_addr = 5'd5;
        i_rs2_addr = 5'd10;
        #1;
        if (o_rs1_data !== 32'd0 || o_rs2_data !== 32'd0) begin
            $display("FAIL: Test 1 - Reset Clear. rs1=%h, rs2=%h", o_rs1_data, o_rs2_data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 1 - Synchronous Reset (All registers cleared to 0x00000000)");
        end

        // Release reset
        @(negedge i_clk);
        i_rst = 0;
        #5;

        // =========================================================
        // Test 2: Standard Synchronous Write and Asynchronous Read
        // Write 0xDEADBEEF to general-purpose register x5
        // =========================================================
        @(negedge i_clk);
        i_we      = 1;
        i_rd_addr = 5'd5;
        i_rd_data = 32'hDEADBEEF;
        @(posedge i_clk); // Clock edge latches the data
        #1;
        i_we = 0;

        i_rs1_addr = 5'd5;
        #1; // Asynchronous combinational read
        if (o_rs1_data !== 32'hDEADBEEF) begin
            $display("FAIL: Test 2 - Write/Read x5. Expected DEADBEEF, got %h", o_rs1_data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 2 - Standard Write & Readback (x5 = 0x%08h)", o_rs1_data);
        end

        // =========================================================
        // Test 3: Hardwired x0 Protection
        // Attempt to overwrite x0 with 0xFFFFFFFF and 0x12345678
        // =========================================================
        @(negedge i_clk);
        i_we      = 1;
        i_rd_addr = 5'd0;
        i_rd_data = 32'hFFFFFFFF;
        @(posedge i_clk);
        #1;
        i_rd_data = 32'h12345678;
        @(posedge i_clk);
        #1;
        i_we = 0;

        i_rs1_addr = 5'd0;
        i_rs2_addr = 5'd0;
        #1;
        if (o_rs1_data !== 32'd0 || o_rs2_data !== 32'd0) begin
            $display("FAIL: Test 3 - x0 Overwritten! rs1=%h, rs2=%h", o_rs1_data, o_rs2_data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 3 - Hardwired x0 Protection (Immutable zero on both read ports)");
        end

        // =========================================================
        // Test 4: Write-Enable Deassertion Hold
        // Attempt to write 0xCAFEBABE to x5 with i_we = 0
        // =========================================================
        @(negedge i_clk);
        i_we      = 0; // Write disable
        i_rd_addr = 5'd5;
        i_rd_data = 32'hCAFEBABE;
        @(posedge i_clk);
        #1;

        i_rs1_addr = 5'd5;
        #1;
        if (o_rs1_data !== 32'hDEADBEEF) begin
            $display("FAIL: Test 4 - Write Enable Hold. x5 corrupted to %h", o_rs1_data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 4 - Write-Enable Hold (i_we=0 preserves x5 = 0x%08h)", o_rs1_data);
        end

        // =========================================================
        // Test 5: Boundary Registers Access (x1 and x31)
        // Tests full 5-bit address decoder span (5'b00001 to 5'b11111)
        // =========================================================
        @(negedge i_clk);
        i_we      = 1;
        i_rd_addr = 5'd1;
        i_rd_data = 32'h11111111;
        @(posedge i_clk);
        #1;
        i_rd_addr = 5'd31;
        i_rd_data = 32'h31313131;
        @(posedge i_clk);
        #1;
        i_we = 0;

        i_rs1_addr = 5'd1;
        i_rs2_addr = 5'd31;
        #1;
        if (o_rs1_data !== 32'h11111111 || o_rs2_data !== 32'h31313131) begin
            $display("FAIL: Test 5 - Boundary registers. rs1(x1)=%h, rs2(x31)=%h", o_rs1_data, o_rs2_data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 5 - Boundary Registers (x1=0x%08h, x31=0x%08h)", o_rs1_data, o_rs2_data);
        end

        // =========================================================
        // Test 6: Dual Independent Asynchronous Read Ports
        // Read x5 (0xDEADBEEF) on RS1 and x31 (0x31313131) on RS2
        // =========================================================
        i_rs1_addr = 5'd5;
        i_rs2_addr = 5'd31;
        #1;
        if (o_rs1_data !== 32'hDEADBEEF || o_rs2_data !== 32'h31313131) begin
            $display("FAIL: Test 6 - Dual read. rs1=%h, rs2=%h", o_rs1_data, o_rs2_data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 6 - Independent Dual Read Ports (RS1: x5=0x%08h, RS2: x31=0x%08h)", o_rs1_data, o_rs2_data);
        end

        // =========================================================
        // Test 7: Simultaneous Same-Register Read
        // Both RS1 and RS2 read x5 concurrently
        // =========================================================
        i_rs1_addr = 5'd5;
        i_rs2_addr = 5'd5;
        #1;
        if (o_rs1_data !== 32'hDEADBEEF || o_rs2_data !== 32'hDEADBEEF) begin
            $display("FAIL: Test 7 - Same-register read. rs1=%h, rs2=%h", o_rs1_data, o_rs2_data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 7 - Simultaneous Same-Register Read (RS1=RS2=x5 -> 0x%08h)", o_rs1_data);
        end

        // =========================================================
        // Test 8: Read-During-Write Timing & Mid-Stream Reset
        // Write x10 = 0xCAFEBABE, observe asynchronous latching
        // Then assert reset and confirm complete bank clear
        // =========================================================
        @(negedge i_clk);
        i_we      = 1;
        i_rd_addr = 5'd10;
        i_rd_data = 32'hCAFEBABE;
        i_rs1_addr = 5'd10;
        #1;
        // Prior to clock edge, x10 is still unwritten (0x0)
        if (o_rs1_data !== 32'd0) begin
            $display("FAIL: Test 8a - Pre-edge read. Got %h", o_rs1_data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 8a - Read-Before-Write (Pre-edge unwritten value = 0x00000000)");
        end

        @(posedge i_clk);
        #1;
        i_we = 0;
        if (o_rs1_data !== 32'hCAFEBABE) begin
            $display("FAIL: Test 8b - Post-edge read. Got %h", o_rs1_data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 8b - Post-Edge Latch (x10 committed = 0x%08h)", o_rs1_data);
        end

        // Mid-stream reset recovery
        @(negedge i_clk);
        i_rst = 1;
        @(posedge i_clk);
        #1;
        i_rst = 0;
        i_rs1_addr = 5'd5;
        i_rs2_addr = 5'd10;
        #1;
        if (o_rs1_data !== 32'd0 || o_rs2_data !== 32'd0) begin
            $display("FAIL: Test 8c - Mid-stream reset clear. rs1=%h, rs2=%h", o_rs1_data, o_rs2_data);
            fails = fails + 1;
        end else begin
            $display("PASS: Test 8c - Mid-Stream Reset Recovery (All registers cleared to 0)");
        end

        // =========================================================
        // Final Summary
        // =========================================================
        if (fails == 0) begin
            $display("\nRegister File Verification Completed. All 8 test cases passed with 0 errors!");
        end else begin
            $display("\nRegister File Verification FAILED with %0d errors!", fails);
        end

        $finish;
    end

endmodule
