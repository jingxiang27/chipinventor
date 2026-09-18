module testbench();
  reg i_Clk = 0; 
  reg i_Rst; 
  reg i_IR_Write; 
  reg [31:0] i_Instruction_In;
  reg [31:0] i_PC, i_PC_Plus4, i_RS1, i_RS2, i_Immediate;
  reg [31:0] i_ALU_Result, i_LSU_Data, i_Mul_Result, i_CRC_Result;
  reg i_ALU_SrcA, i_ALU_SrcB, i_Addr_Src; 
  reg [2:0] i_WB_Sel;
  wire [31:0] o_IR, o_ALU_A, o_ALU_B, o_Address, o_WB_Data;
  integer checks = 0; 
  integer fails = 0; 
  integer i;
  reg [31:0] ir_model; 
  reg [31:0] v; 
  reg [31:0] want;

  always #5 i_Clk = ~i_Clk;
  top ai45(.i_Clk(i_Clk), .i_Rst(i_Rst), .i_IR_Write(i_IR_Write),
    .i_Instruction_In(i_Instruction_In), .o_IR(o_IR), .i_PC(i_PC),
    .i_PC_Plus4(i_PC_Plus4), .i_RS1(i_RS1), .i_RS2(i_RS2),
    .i_Immediate(i_Immediate), .i_ALU_Result(i_ALU_Result),
    .i_LSU_Data(i_LSU_Data), .i_Mul_Result(i_Mul_Result),
    .i_CRC_Result(i_CRC_Result), .i_ALU_SrcA(i_ALU_SrcA),
    .i_ALU_SrcB(i_ALU_SrcB), .i_Addr_Src(i_Addr_Src), .i_WB_Sel(i_WB_Sel),
    .o_ALU_A(o_ALU_A), .o_ALU_B(o_ALU_B), .o_Address(o_Address),
    .o_WB_Data(o_WB_Data));

  task chk; input [31:0] got; input [31:0] w; input [255:0] name;
    begin checks=checks+1; if (got!==w) begin fails=fails+1;
      $display("FAIL %0s: got %h want %h", name, got, w); end end
  endtask

  initial begin
    i_Rst=1; i_IR_Write=0; i_Instruction_In=0;
    i_PC=32'h00400000; i_PC_Plus4=32'h00400004;
    i_RS1=32'h11111111; i_RS2=32'h22222222; i_Immediate=32'h33333333;
    i_ALU_Result=32'h44444444; i_LSU_Data=32'h55555555;
    i_Mul_Result=32'h66666666; i_CRC_Result=32'h77777777;
    i_ALU_SrcA=0; i_ALU_SrcB=0; i_Addr_Src=0; i_WB_Sel=0;
    @(negedge i_Clk); @(posedge i_Clk); #1;
    chk(o_IR, 32'h00000013, "IR resets to nop");
    @(negedge i_Clk); i_Rst=0;

    // ---- IR loads only when enabled ------------------------------
    @(negedge i_Clk); i_Instruction_In=32'hDEADBEEF; i_IR_Write=1'b0;
    @(posedge i_Clk); #1; chk(o_IR, 32'h00000013, "IR holds when write low");
    @(negedge i_Clk); i_IR_Write=1'b1;
    @(posedge i_Clk); #1; chk(o_IR, 32'hDEADBEEF, "IR loads when write high");
    @(negedge i_Clk); i_Instruction_In=32'hCAFEBABE; i_IR_Write=1'b0;
    @(posedge i_Clk); #1; chk(o_IR, 32'hDEADBEEF, "IR stable through DECODE/EXECUTE/WB");
    ir_model = 32'hDEADBEEF;

    // ---- ALU A mux -----------------------------------------------
    i_ALU_SrcA=1'b0; #1; chk(o_ALU_A, 32'h11111111, "ALU A = rs1");
    i_ALU_SrcA=1'b1; #1; chk(o_ALU_A, 32'h00400000, "ALU A = PC");

    // ---- ALU B mux -----------------------------------------------
    i_ALU_SrcB=1'b0; #1; chk(o_ALU_B, 32'h22222222, "ALU B = rs2");
    i_ALU_SrcB=1'b1; #1; chk(o_ALU_B, 32'h33333333, "ALU B = immediate");

    // ---- address mux ----------------------------------------------
    i_Addr_Src=1'b0; #1; chk(o_Address, 32'h00400000, "address = PC (fetch)");
    i_Addr_Src=1'b1; #1; chk(o_Address, 32'h44444444, "address = ALU (load/store)");

    // ---- write-back mux, all five sources ------------------------
    i_WB_Sel=3'd0; #1; chk(o_WB_Data, 32'h44444444, "WB = ALU");
    i_WB_Sel=3'd1; #1; chk(o_WB_Data, 32'h55555555, "WB = LSU");
    i_WB_Sel=3'd2; #1; chk(o_WB_Data, 32'h66666666, "WB = MULT");
    i_WB_Sel=3'd3; #1; chk(o_WB_Data, 32'h77777777, "WB = CRC");
    i_WB_Sel=3'd4; #1; chk(o_WB_Data, 32'h00400004, "WB = PC+4");
    i_WB_Sel=3'd5; #1; chk(o_WB_Data, 32'h00000000, "WB reserved 5 -> 0");
    i_WB_Sel=3'd7; #1; chk(o_WB_Data, 32'h00000000, "WB reserved 7 -> 0");

    // ---- randomised: all muxes at once ---------------------------
    for (i=0;i<3000;i=i+1) begin
      v = $random;
      i_PC={v[15:0],v[31:16]}; i_PC_Plus4=i_PC+4; i_RS1=~v; i_RS2={v[7:0],v[31:8]};
      i_Immediate={v[23:0],v[31:24]}; i_ALU_Result=v^32'hA5A5A5A5;
      i_LSU_Data=v+1; i_Mul_Result=v+2; i_CRC_Result=v+3;
      i_ALU_SrcA=v[0]; i_ALU_SrcB=v[1]; i_Addr_Src=v[2]; i_WB_Sel=v[5:3];
      #1;
      chk(o_ALU_A, i_ALU_SrcA ? i_PC : i_RS1, "rand ALU A");
      chk(o_ALU_B, i_ALU_SrcB ? i_Immediate : i_RS2, "rand ALU B");
      chk(o_Address, i_Addr_Src ? i_ALU_Result : i_PC, "rand address");
      case (i_WB_Sel)
        3'd0: want=i_ALU_Result; 3'd1: want=i_LSU_Data; 3'd2: want=i_Mul_Result;
        3'd3: want=i_CRC_Result; 3'd4: want=i_PC_Plus4; default: want=32'h0;
      endcase
      chk(o_WB_Data, want, "rand write-back");
      chk(o_IR, ir_model, "IR undisturbed by combinational traffic");
    end

    $display("tb_dm: %0d checks, %0d failures", checks, fails);
    if (fails != 0) begin $display("tb_dm FAILED"); $finish; end
    $display("tb_dm PASSED"); $finish;
  end
  initial begin $dumpfile("testbench.vcd"); $dumpvars(0,testbench); end
endmodule
