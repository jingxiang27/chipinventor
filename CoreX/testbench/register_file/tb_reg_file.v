`timescale 1ns / 1ps

module testbench ;

    // Inputs
  reg         i_Clk;
  reg         i_Rst;
  reg  [4:0]  i_RS1_Addr;
  reg  [4:0]  i_RS2_Addr;
  reg  [4:0]  i_RD_Addr;
  reg  [31:0] i_Write_Data;
  reg         i_Write_Enable;
  wire [31:0] o_RS1_Data;
  wire [31:0] o_RS2_Data;


  // Outputs
  wire [31:0] o_rs1_data;
  wire [31:0] o_rs2_data;
  
  integer checks = 0; integer fails = 0; integer i; integer j;
  reg [31:0] model [0:31];          // scoreboard
  reg [31:0] v;


    // Instantiate Unit Under Test (UUT)
    top ai45 (
        .i_clk(i_Clk),
        .i_rst(i_Rst),
        .i_write_enable(i_Write_Enable),
        .i_rs1_addr(i_RS1_Addr),
        .i_rs2_addr(i_RS2_Addr),
        .i_rd_addr(i_RD_Addr),
        .i_rd_data(i_Write_Data),
        .o_rs1_data(o_RS1_Data),
        .o_rs2_data(o_RS2_Data)
    );

    // Generate a 10ns period clock
  initial i_Clk = 1'b0;
  always #5 i_Clk = ~i_Clk;

    task rd_chk;
      input [4:0] a1; input [4:0] a2; input [255:0] name;
      reg [31:0] w1; reg [31:0] w2;
      begin
        i_RS1_Addr = a1; i_RS2_Addr = a2; #1;
        w1 = (a1 == 5'd0) ? 32'h0 : model[a1];
        w2 = (a2 == 5'd0) ? 32'h0 : model[a2];
        checks = checks + 1;
        if (o_RS1_Data !== w1) begin fails = fails + 1;
          $display("FAIL %0s: rs1 x%0d -> got %h want %h", name, a1, o_RS1_Data, w1); end
        checks = checks + 1;
        if (o_RS2_Data !== w2) begin fails = fails + 1;
          $display("FAIL %0s: rs2 x%0d -> got %h want %h", name, a2, o_RS2_Data, w2); end
      end
    endtask

    task wr;
      input [4:0] rd; input [31:0] data; input en;
      begin
        @(negedge i_Clk);
        i_RD_Addr = rd; i_Write_Data = data; i_Write_Enable = en;
        @(posedge i_Clk);
        if (en && rd != 5'd0) model[rd] = data;
        #1 i_Write_Enable = 1'b0;
      end
    endtask

    initial begin
      i_Rst = 1'b0; i_Write_Enable = 1'b0; i_RD_Addr = 5'd0;
      i_Write_Data = 32'h0; i_RS1_Addr = 5'd0; i_RS2_Addr = 5'd0;

      // ---- reset clears the bank -----------------------------------
      @(negedge i_Clk); i_Rst = 1'b1;
      @(posedge i_Clk); #1 i_Rst = 1'b0;
      for (i = 0; i < 32; i = i + 1) model[i] = 32'h0;
      for (i = 0; i < 32; i = i + 1) rd_chk(i[4:0], i[4:0], "after reset");

      // ---- write then read back every register ----------------------
      for (i = 1; i < 32; i = i + 1) wr(i[4:0], 32'hA0000000 + i, 1'b1);
      for (i = 1; i < 32; i = i + 1) rd_chk(i[4:0], i[4:0], "write/readback");

      // ---- x0 must stay zero however hard we push -------------------
      wr(5'd0, 32'hFFFFFFFF, 1'b1);
      rd_chk(5'd0, 5'd0, "x0 after write FFFFFFFF");
      wr(5'd0, 32'h00000001, 1'b1);
      rd_chk(5'd0, 5'd1, "x0 after write 1");
      wr(5'd0, 32'hDEADBEEF, 1'b1);
      rd_chk(5'd0, 5'd31, "x0 after write DEADBEEF");

      // ---- write enable low must not change anything ----------------
      wr(5'd5, 32'hCAFEBABE, 1'b0);
      rd_chk(5'd5, 5'd5, "we=0 leaves x5 untouched");

      // ---- both ports reading the same register ---------------------
      wr(5'd7, 32'h12345678, 1'b1);
      rd_chk(5'd7, 5'd7, "rs1 == rs2 same register");

      // ---- back-to-back writes to the same register -----------------
      wr(5'd9, 32'h11111111, 1'b1);
      wr(5'd9, 32'h22222222, 1'b1);
      rd_chk(5'd9, 5'd9, "back-to-back write same reg");

      // ---- READ-DURING-WRITE: old value before the edge -------------
      wr(5'd12, 32'hAAAAAAAA, 1'b1);
      @(negedge i_Clk);
      i_RD_Addr = 5'd12; i_Write_Data = 32'hBBBBBBBB; i_Write_Enable = 1'b1;
      i_RS1_Addr = 5'd12; i_RS2_Addr = 5'd12; #1;
      checks = checks + 1;
      if (o_RS1_Data !== 32'hAAAAAAAA) begin fails = fails + 1;
        $display("FAIL read-during-write: expected OLD value AAAAAAAA, got %h", o_RS1_Data);
        $display("     (contract is old-data; see header note in the block)"); end
      @(posedge i_Clk); #1;
      i_Write_Enable = 1'b0;
      model[12] = 32'hBBBBBBBB;
      checks = checks + 1;
      if (o_RS1_Data !== 32'hBBBBBBBB) begin fails = fails + 1;
        $display("FAIL after write edge: expected BBBBBBBB, got %h", o_RS1_Data); end

      // ---- writing rd while reading the same index on rs1 -----------
      wr(5'd20, 32'h55555555, 1'b1);
      rd_chk(5'd20, 5'd12, "rd/rs1 alias settled");

      // ---- randomised traffic against the scoreboard ----------------
      for (i = 0; i < 3000; i = i + 1) begin
        v = $random;
        wr(v[4:0], {v[15:0], v[31:16]}, v[16]);
        rd_chk(v[21:17], v[26:22], "random");
        if (i % 50 == 0) rd_chk(5'd0, v[26:22], "random with x0");
      end

      // ---- second reset must clear everything again -----------------
      @(negedge i_Clk); i_Rst = 1'b1;
      @(posedge i_Clk); #1 i_Rst = 1'b0;
      for (i = 0; i < 32; i = i + 1) model[i] = 32'h0;
      for (i = 0; i < 32; i = i + 1) rd_chk(i[4:0], i[4:0], "after second reset");

      $display("tb_regfile: %0d checks, %0d failures", checks, fails);
      if (fails != 0) begin $display("tb_regfile FAILED"); $finish; end
      $display("tb_regfile PASSED"); $finish;
    end

      initial begin
        $dumpfile("testbench.vcd");
          $dumpvars(0,testbench);
    end
endmodule
