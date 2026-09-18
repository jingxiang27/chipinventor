module testbench();
  localparam BEQ=3'b000, BNE=3'b001, BLT=3'b100, BGE=3'b101, BLTU=3'b110, BGEU=3'b111;
  reg [31:0] a, b; reg [2:0] sel; wire taken;
  integer checks = 0; integer fails = 0; integer i; integer s;
  reg want;
    task chk;
      input [31:0] ta, tb_; input [2:0] ts; input w; input [255:0] name;
      begin
        a=ta; b=tb_; sel=ts; #1; checks=checks+1;
        if (taken !== w) begin fails=fails+1;
          $display("FAIL %0s: sel=%b a=%h b=%h -> got %b want %b",name,ts,ta,tb_,taken,w);
        end
      end
    endtask
  top ai45(.i_Reg_A(a), .i_Reg_B(b), .i_Branch_Sel(sel), .o_Branch_Taken(taken));
    initial begin
      // equality
      chk(32'd7,32'd7,BEQ,1'b1,"beq equal");
      chk(32'd7,32'd8,BEQ,1'b0,"beq unequal");
      chk(32'd7,32'd7,BNE,1'b0,"bne equal");
      chk(32'd7,32'd8,BNE,1'b1,"bne unequal");
      // signed vs unsigned divergence: -1 vs 1
      chk(32'hFFFFFFFF,32'h00000001,BLT, 1'b1,"blt  -1 < 1");
      chk(32'hFFFFFFFF,32'h00000001,BLTU,1'b0,"bltu max !< 1");
      chk(32'hFFFFFFFF,32'h00000001,BGE, 1'b0,"bge  -1 !>= 1");
      chk(32'hFFFFFFFF,32'h00000001,BGEU,1'b1,"bgeu max >= 1");
      // signed vs unsigned divergence: 1 vs -1
      chk(32'h00000001,32'hFFFFFFFF,BLT, 1'b0,"blt  1 !< -1");
      chk(32'h00000001,32'hFFFFFFFF,BLTU,1'b1,"bltu 1 < max");
      chk(32'h00000001,32'hFFFFFFFF,BGE, 1'b1,"bge  1 >= -1");
      chk(32'h00000001,32'hFFFFFFFF,BGEU,1'b0,"bgeu 1 !>= max");
      // MIN_INT boundary
      chk(32'h80000000,32'h00000000,BLT, 1'b1,"blt  min < 0");
      chk(32'h80000000,32'h00000000,BLTU,1'b0,"bltu min !< 0");
      chk(32'h7FFFFFFF,32'h80000000,BLT, 1'b0,"blt  max !< min");
      chk(32'h7FFFFFFF,32'h80000000,BLTU,1'b1,"bltu 7FFF < 8000");
      // equal operands: BGE/BGEU must be taken, BLT/BLTU must not
      chk(32'h80000000,32'h80000000,BGE, 1'b1,"bge  equal");
      chk(32'h80000000,32'h80000000,BGEU,1'b1,"bgeu equal");
      chk(32'h80000000,32'h80000000,BLT, 1'b0,"blt  equal");
      chk(32'h80000000,32'h80000000,BLTU,1'b0,"bltu equal");
      // reserved encodings must never branch
      chk(32'h00000005,32'h00000009,3'b010,1'b0,"reserved 010");
      chk(32'h00000005,32'h00000009,3'b011,1'b0,"reserved 011");
      // randomised cross-check
      for (i=0;i<4000;i=i+1) begin
        a=$random; b=$random;
        if (i%7==0) b=a;                       // force equality sometimes
        for (s=0;s<8;s=s+1) begin
          case (s[2:0])
            BEQ : want = (a==b);
            BNE : want = (a!=b);
            BLT : want = ((a[31]^b[31]) ? a[31] : (a<b));
            BGE : want = !((a[31]^b[31]) ? a[31] : (a<b));
            BLTU: want = (a<b);
            BGEU: want = !(a<b);
            default: want = 1'b0;
          endcase
          chk(a,b,s[2:0],want,"random");
        end
      end
      $display("tb_bc: %0d checks, %0d failures", checks, fails);
      if (fails != 0) begin $display("tb_bc FAILED"); $finish; end
      $display("tb_bc PASSED"); $finish;
    end
  initial begin 

	$dumpfile("testbench.vcd");

	$dumpvars(0,testbench);

  end 
endmodule

