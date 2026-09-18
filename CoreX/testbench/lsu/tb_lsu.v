module testbench();
localparam [2:0] F3_B=3'b000, F3_H=3'b001, F3_W=3'b010, F3_BU=3'b100, F3_HU=3'b101;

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


integer checks = 0; 	integer fails = 0; 	integer i;
reg [31:0] gold; 	reg [7:0] gbyte; 	reg [15:0] ghalf;
reg [31:0] gwd;  	reg [3:0]  gbw;

task ld;
	input [31:0] taddr; input [2:0] tsize; input [31:0] tmrd;
	input [31:0] want; input [255:0] name;
	begin
	core_address_o=taddr; op_size_o=tsize; mem_data_i=tmrd; we_i=1'b0; oe_i=1'b1; core_data_o=32'h0; #1;
	checks=checks+1;
	if (core_data_i !== want) begin fails=fails+1;
	$display("FAIL LD %0s: core_address_o=%h f3=%b mem=%h -> got %h want %h",
		name,taddr,tsize,tmrd,core_data_i,want); end
	if (byte_write_i !== 4'b0000) begin fails=fails+1;
	$display("FAIL LD %0s: byte_write asserted on a load: %b", name, byte_write_i); end
	end
endtask

task st;
	input [31:0] taddr; input [2:0] tsize; input [31:0] tw;
	input [31:0] want_d; input [3:0] want_bw; input [255:0] name;
	begin
	core_address_o=taddr; op_size_o=tsize; core_data_o=tw; we_i=1'b1; oe_i=1'b0; mem_data_i=32'h0; #1;
	checks=checks+1;
	if (mem_data_o !== want_d || byte_write_i !== want_bw) begin fails=fails+1;
	$display("FAIL ST %0s: core_address_o=%h f3=%b wd=%h -> got d=%h byte_write_i=%b want d=%h byte_write_i=%b",
		name,taddr,tsize,tw,mem_data_o,byte_write_i,want_d,want_bw); end
	end
endtask

top ai45(
	.core_data_o(core_data_o),
	.core_address_o(core_address_o),
	.op_size_o(op_size_o),
	.we_i(we_i),
	.oe_i(oe_i),
	.core_data_i(core_data_i),
	.mem_data_i(mem_data_i),
	.mem_address_i(mem_address_i),
	.byte_write_i(byte_write_i),
	.mem_data_o(mem_data_o)
);


    initial begin
      // ---- Block Guide 4.1.1, DMEM word = 0xF4F3F2F1 -------------------
      ld(32'h10010000, F3_BU, 32'hF4F3F2F1, 32'h000000F1, "lbu off0");
      ld(32'h10010000, F3_B,  32'hF4F3F2F1, 32'hFFFFFFF1, "lb  off0");
      ld(32'h10010000, F3_HU, 32'hF4F3F2F1, 32'h0000F2F1, "lhu off0");
      ld(32'h10010000, F3_H,  32'hF4F3F2F1, 32'hFFFFF2F1, "lh  off0");
      ld(32'h10010000, F3_W,  32'hF4F3F2F1, 32'hF4F3F2F1, "lw  off0");
      ld(32'h10010002, F3_BU, 32'hF4F3F2F1, 32'h000000F3, "lbu off2 (guide example)");
      ld(32'h10010001, F3_BU, 32'hF4F3F2F1, 32'h000000F2, "lbu off1");
      ld(32'h10010003, F3_BU, 32'hF4F3F2F1, 32'h000000F4, "lbu off3");
      ld(32'h10010002, F3_HU, 32'hF4F3F2F1, 32'h0000F4F3, "lhu off2");
      ld(32'h10010002, F3_H,  32'hF4F3F2F1, 32'hFFFFF4F3, "lh  off2");
      ld(32'h10010000, F3_B,  32'h0000007F, 32'h0000007F, "lb  positive");
      ld(32'h10010000, F3_H,  32'h00007FFF, 32'h00007FFF, "lh  positive");
      ld(32'h10010000, F3_B,  32'h00000080, 32'hFFFFFF80, "lb  boundary 0x80");
      ld(32'h10010000, F3_H,  32'h00008000, 32'hFFFF8000, "lh  boundary 0x8000");
 
      // ---- Block Guide 3.3.2 store example -----------------------------
      st(32'h10010002, F3_B, 32'hAAAAAA12, 32'h00120000, 4'b0100, "sb off2 (guide example)");
      st(32'h10010000, F3_B, 32'hAAAAAA12, 32'h00000012, 4'b0001, "sb off0");
      st(32'h10010001, F3_B, 32'hAAAAAA12, 32'h00001200, 4'b0010, "sb off1");
      st(32'h10010003, F3_B, 32'hAAAAAA12, 32'h12000000, 4'b1000, "sb off3");
      st(32'h10010000, F3_H, 32'hAAAA1234, 32'h00001234, 4'b0011, "sh off0");
      st(32'h10010002, F3_H, 32'hAAAA1234, 32'h12340000, 4'b1100, "sh off2");
      st(32'h10010000, F3_W, 32'hDEADBEEF, 32'hDEADBEEF, 4'b1111, "sw off0");
 
      // ---- illegal store funct3 must never write -----------------------
      st(32'h10010001, 3'b011, 32'hAABBCCDD, 32'h0, 4'b0000, "illegal store f3=011");
      st(32'h10010001, 3'b100, 32'hAABBCCDD, 32'h0, 4'b0000, "illegal store f3=100");
      st(32'h10010001, 3'b101, 32'hAABBCCDD, 32'h0, 4'b0000, "illegal store f3=101");
      st(32'h10010001, 3'b110, 32'hAABBCCDD, 32'h0, 4'b0000, "illegal store f3=110");
      st(32'h10010001, 3'b111, 32'hAABBCCDD, 32'h0, 4'b0000, "illegal store f3=111");
 
      // ---- we_i low must never assert byte_write -----------------------
      core_address_o=32'h10010000; op_size_o=F3_W; core_data_o=32'hDEADBEEF; we_i=1'b0; oe_i=1'b0; #1;
      checks=checks+1;
      if (byte_write_i !== 4'b0000) begin fails=fails+1;
        $display("FAIL: byte_write %b asserted while we_i=0", byte_write_i); end
 
      // ---- load path must be valid regardless of oe_i ------------------
      core_address_o=32'h10010000; op_size_o=F3_W; mem_data_i=32'hCAFEBABE; we_i=1'b0; oe_i=1'b0; #1;
      checks=checks+1;
      if (core_data_i !== 32'hCAFEBABE) begin fails=fails+1;
        $display("FAIL: load path gated by oe_i, got %h want CAFEBABE", core_data_i); end
 
      // ---- address must be 4-byte aligned on the way out ---------------
      core_address_o=32'h1001_0DEF; #1; checks=checks+1;
      if (mem_address_i !== 32'h1001_0DEC) begin fails=fails+1;
        $display("FAIL: mem_address_i %h not aligned (want 10010DEC)", mem_address_i); end
 
      // ---- randomised LOAD cross-check ---------------------------------
      for (i=0;i<3000;i=i+1) begin
        mem_data_i=$random; core_address_o={$random} & 32'h3;
        case (core_address_o[1:0])
          2'b00: gbyte = mem_data_i[7:0];
          2'b01: gbyte = mem_data_i[15:8];
          2'b10: gbyte = mem_data_i[23:16];
          2'b11: gbyte = mem_data_i[31:24];
        endcase
        if (core_address_o[1]) ghalf = mem_data_i[31:16]; else ghalf = mem_data_i[15:0];
        case (i%5)
          0: begin op_size_o=F3_B;  gold={{24{gbyte[7]}},  gbyte}; end
          1: begin op_size_o=F3_BU; gold={24'h000000,      gbyte}; end
          2: begin op_size_o=F3_H;  gold={{16{ghalf[15]}}, ghalf}; end
          3: begin op_size_o=F3_HU; gold={16'h0000,        ghalf}; end
          4: begin op_size_o=F3_W;  gold=mem_data_i; end
        endcase
        ld(core_address_o,op_size_o,mem_data_i,gold,"random load");
      end
 
      // ---- randomised STORE cross-check --------------------------------
      for (i=0;i<3000;i=i+1) begin
        core_data_o=$random; core_address_o={$random} & 32'h3;
        case (i%3)
          0: begin // sb
            op_size_o=F3_B;
            gbw = 4'b0001 << core_address_o[1:0];
            gwd = {24'd0, core_data_o[7:0]} << (8*core_address_o[1:0]);
          end
          1: begin // sh
            op_size_o=F3_H;
            if (core_address_o[1]) begin gbw = 4'b1100; gwd = {core_data_o[15:0], 16'd0}; end
            else         begin gbw = 4'b0011; gwd = {16'd0, core_data_o[15:0]}; end
          end
          2: begin // sw
            op_size_o=F3_W; gbw = 4'b1111; gwd = core_data_o;
          end
        endcase
        st(core_address_o,op_size_o,core_data_o,gwd,gbw,"random store");
      end
 
      $display("tb_lsu: %0d checks, %0d failures", checks, fails);
      if (fails != 0) begin $display("tb_lsu FAILED"); $finish; end
      $display("tb_lsu PASSED"); $finish;
    end
 
      initial begin
        $dumpfile("testbench.vcd");
          $dumpvars(0,testbench);
    end
endmodule

