module testbench();
  localparam [3:0] OP_MUL=4'h0, OP_MULH=4'h1, OP_MULHSU=4'h2, OP_MULHU=4'h3;
  reg [31:0] rs1; reg [31:0] rs2; reg [3:0] op; wire [31:0] result;
  integer checks = 0; integer fails = 0; integer i;
  reg signed [63:0] gs; reg [63:0] gu; reg [63:0] gsu;
    task check;
        input [31:0] ta, tb_; input [3:0] top_; input [31:0] want; input [255:0] name;
        begin
          rs1=ta; rs2=tb_; op=top_; #1; checks=checks+1;
          if (result !== want) begin fails=fails+1;
            $display("FAIL %0s: op=%h rs1=%h rs2=%h -> got %h want %h",name,top_,ta,tb_,result,want);
          end
        end
    endtask
  top ai45(.i_rs1(rs1), .i_rs2(rs2), .i_Mul_Op(op), .o_Result(result));
    initial begin
      $dumpfile("testbench.vcd");
      $dumpvars(0,testbench );
      check(32'd3,32'd4,OP_MUL,32'd12,"3*4");
      check(32'hFFFFFFFF,32'hFFFFFFFF,OP_MUL,32'h00000001,"-1*-1 low");
      check(32'hFFFFFFFF,32'hFFFFFFFF,OP_MULH,32'h00000000,"-1*-1 high");
      check(32'hFFFFFFFF,32'hFFFFFFFF,OP_MULHU,32'hFFFFFFFE,"max*max high unsigned");
      check(32'h80000000,32'h80000000,OP_MULH,32'h40000000,"min*min high");
      check(32'h80000000,32'h00000002,OP_MULH,32'hFFFFFFFF,"min*2 high");
      check(32'hFFFFFFFF,32'h00000002,OP_MULHSU,32'hFFFFFFFF,"-1 *u 2 high");
      check(32'hFFFFFFFF,32'h00000002,OP_MULHU,32'h00000001,"maxu*2 high");
      check(32'h00000000,32'hDEADBEEF,OP_MULH,32'h00000000,"zero high");
      for (i=4;i<16;i=i+1) check(32'hDEADBEEF,32'hCAFEBABE,i[3:0],32'h0,"illegal op -> 0");
      for (i=0;i<4000;i=i+1) begin
        rs1=$random; rs2=$random;
        gs  = $signed(rs1) * $signed(rs2);
        gu  = rs1 * rs2;
        gsu = $signed({{32{rs1[31]}},rs1}) * $signed({32'h0,rs2});
        check(rs1,rs2,OP_MUL,   gs[31:0],  "rand mul");
        check(rs1,rs2,OP_MULH,  gs[63:32], "rand mulh");
        check(rs1,rs2,OP_MULHSU,gsu[63:32],"rand mulhsu");
        check(rs1,rs2,OP_MULHU, gu[63:32], "rand mulhu");
      end
      $display("tb_mult: %0d checks, %0d failures", checks, fails);
      if (fails != 0) begin $display("tb_mult FAILED"); $finish; end
      $display("tb_mult PASSED"); $finish;
    end
endmodule
