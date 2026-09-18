module testbench();
  reg i_Clk = 0; 
  reg i_Rst; 
  reg i_PC_Write; 
  reg [1:0] i_PC_Src; 
  reg [31:0] i_ALU_Result;
  wire [31:0] o_PC, o_PC_Plus4;
  integer checks = 0; 
  integer fails = 0; 
  integer i;
  reg [31:0] model; 
  reg [31:0] v;

  always #5 i_Clk = ~i_Clk;
  top ai45(.i_Clk(i_Clk), .i_Rst(i_Rst), .i_PC_Write(i_PC_Write),
           .i_PC_Src(i_PC_Src), .i_ALU_Result(i_ALU_Result),
           .o_PC(o_PC), .o_PC_Plus4(o_PC_Plus4));

  task step;                       // one clock with the given controls
    input write; input [1:0] src; input [31:0] alu;
    begin
      @(negedge i_Clk);
      i_PC_Write = write; i_PC_Src = src; i_ALU_Result = alu;
      @(posedge i_Clk); #1;
      if (write) begin
        case (src)
          2'd0: model = model + 32'd4;
          2'd1: model = alu;
          2'd2: model = {alu[31:1], 1'b0};
          default: model = model + 32'd4;
        endcase
      end
      checks = checks + 1;
      if (o_PC !== model) begin fails=fails+1;
        $display("FAIL step write=%b src=%0d alu=%h -> PC=%h want %h",
                 write, src, alu, o_PC, model); end
      checks = checks + 1;
      if (o_PC_Plus4 !== model + 32'd4) begin fails=fails+1;
        $display("FAIL PC_Plus4: got %h want %h", o_PC_Plus4, model + 32'd4); end
    end
  endtask

  initial begin
    i_Rst = 1; i_PC_Write = 0; i_PC_Src = 0; i_ALU_Result = 0;
    @(negedge i_Clk); @(posedge i_Clk); #1;
    model = 32'h00400000;
    checks = checks + 1;
    if (o_PC !== 32'h00400000) begin fails=fails+1;
      $display("FAIL reset vector: got %h want 00400000", o_PC); end
    @(negedge i_Clk); i_Rst = 0;

    // sequential
    step(1'b1, 2'd0, 32'h0);        // 00400004
    step(1'b1, 2'd0, 32'h0);        // 00400008

    // PC must hold when write is low - this is what keeps the PC stable
    // through FETCH / DECODE / EXECUTE
    step(1'b0, 2'd0, 32'h0);
    step(1'b0, 2'd1, 32'hDEADBEEF);
    step(1'b0, 2'd2, 32'hDEADBEEF);

    // branch / JAL target straight from the ALU
    step(1'b1, 2'd1, 32'h00400100);
    step(1'b1, 2'd0, 32'h0);        // 00400104

    // JALR: bit 0 must be cleared
    step(1'b1, 2'd2, 32'h00400201);
    checks = checks + 1;
    if (o_PC !== 32'h00400200) begin fails=fails+1;
      $display("FAIL JALR bit0: got %h want 00400200", o_PC); end
    step(1'b1, 2'd2, 32'hFFFFFFFF);
    checks = checks + 1;
    if (o_PC !== 32'hFFFFFFFE) begin fails=fails+1;
      $display("FAIL JALR bit0 on all-ones: got %h want FFFFFFFE", o_PC); end

    // src 1 must NOT clear bit 0 (only JALR does)
    step(1'b1, 2'd1, 32'h00400333);
    checks = checks + 1;
    if (o_PC !== 32'h00400333) begin fails=fails+1;
      $display("FAIL src=1 wrongly masked: got %h want 00400333", o_PC); end

    // reserved select behaves as PC+4
    step(1'b1, 2'd3, 32'hAAAAAAAA);

    // randomised
    for (i=0;i<2000;i=i+1) begin
      v = $random;
      step(v[0], v[2:1], {v[31:8], v[7:0]});
    end

    // reset mid-stream returns to the vector
    @(negedge i_Clk); i_Rst = 1; @(posedge i_Clk); #1;
    model = 32'h00400000;
    checks = checks + 1;
    if (o_PC !== 32'h00400000) begin fails=fails+1;
      $display("FAIL second reset: got %h", o_PC); end
    @(negedge i_Clk); i_Rst = 0;

    $display("tb_pc: %0d checks, %0d failures", checks, fails);
    if (fails != 0) begin $display("tb_pc FAILED"); $finish; end
    $display("tb_pc PASSED"); $finish;
  end
  initial begin $dumpfile("testbench.vcd"); $dumpvars(0,testbench); end
endmodule
