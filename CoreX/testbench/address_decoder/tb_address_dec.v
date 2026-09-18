module testbench();
  reg  [31:0] i_core_address; 
  reg i_core_we; 
  reg i_core_oe; 
  reg [3:0] i_core_bw;
  reg  [31:0] i_imem_data; 
  reg [31:0] i_dmem_data;
  wire [31:0] o_imem_address; 
  wire o_imem_oe;
  wire [31:0] o_dmem_address; 
  wire o_dmem_we; 
  wire o_dmem_oe; 
  wire [3:0] o_dmem_bw;
  wire [31:0] o_core_data;
  integer checks = 0; 
  integer fails = 0; 
  integer i;
  reg [31:0] v; 
  reg wsel_i; 
  reg wsel_d; 
  reg [31:0] want_rd;
 
  top ai45(.i_core_address(i_core_address), .i_core_we(i_core_we),
           .i_core_oe(i_core_oe), .i_core_bw(i_core_bw),
           .o_imem_address(o_imem_address), .o_imem_oe(o_imem_oe), .i_imem_data(i_imem_data),
           .o_dmem_address(o_dmem_address), .o_dmem_we(o_dmem_we), .o_dmem_oe(o_dmem_oe),
           .o_dmem_bw(o_dmem_bw), .i_dmem_data(i_dmem_data), .o_core_data(o_core_data));
 
  task chk1; input got; input want; input [255:0] n;
    begin checks=checks+1; if (got!==want) begin fails=fails+1;
      $display("FAIL %0s @%h: got %b want %b",n,i_core_address,got,want); end end
  endtask
  task chk4; input [3:0] got; input [3:0] want; input [255:0] n;
    begin checks=checks+1; if (got!==want) begin fails=fails+1;
      $display("FAIL %0s @%h: got %b want %b",n,i_core_address,got,want); end end
  endtask
  task chk32; input [31:0] got; input [31:0] want; input [255:0] n;
    begin checks=checks+1; if (got!==want) begin fails=fails+1;
      $display("FAIL %0s @%h: got %h want %h",n,i_core_address,got,want); end end
  endtask
 
  initial begin
    i_imem_data=32'h11111111; i_dmem_data=32'hDDDDDDDD;
    i_core_we=1'b1; i_core_oe=1'b1; i_core_bw=4'b1111;
 
    // ---- IMEM full 4 MB span (Table 13) ----------------------------
    i_core_address=32'h003FFFFC; #1; chk1(o_imem_oe,1'b0,"below IMEM base");
    i_core_address=32'h00400000; #1; chk1(o_imem_oe,1'b1,"IMEM base");
    i_core_address=32'h0040FFFC; #1; chk1(o_imem_oe,1'b1,"IMEM +64k");
    i_core_address=32'h00410000; #1; chk1(o_imem_oe,1'b1,"IMEM +64k boundary");
    i_core_address=32'h005FFFFC; #1; chk1(o_imem_oe,1'b1,"IMEM mid 4MB");
    i_core_address=32'h007FFFFC; #1; chk1(o_imem_oe,1'b1,"IMEM top of 4MB");
    i_core_address=32'h00800000; #1; chk1(o_imem_oe,1'b0,"above IMEM top");
 
    // ---- DMEM exactly 8 kB -----------------------------------------
    i_core_address=32'h1000FFFC; #1; chk1(o_dmem_oe,1'b0,"below DMEM base");
    i_core_address=32'h10010000; #1; chk1(o_dmem_oe,1'b1,"DMEM base");
    i_core_address=32'h10011FFC; #1; chk1(o_dmem_oe,1'b1,"DMEM top of 8kB");
    i_core_address=32'h10012000; #1; chk1(o_dmem_oe,1'b0,"past 8kB must not alias");
    i_core_address=32'h1001FFFC; #1; chk1(o_dmem_oe,1'b0,"8x past 8kB must not alias");
    i_core_address=32'h10012000; #1; chk1(o_dmem_we,1'b0,"past 8kB no write");
 
    // ---- IMEM never gets we or bw ----------------------------------
    i_core_address=32'h00400000; #1;
    chk1(o_dmem_we,1'b0,"IMEM access must not assert DMEM we");
    chk4(o_dmem_bw,4'b0000,"IMEM access must not leak bw");
 
    // ---- DMEM routing ----------------------------------------------
    i_core_address=32'h10010000; i_core_bw=4'b0100; #1;
    chk1(o_dmem_we,1'b1,"DMEM we"); chk4(o_dmem_bw,4'b0100,"DMEM bw");
    chk1(o_imem_oe,1'b0,"IMEM oe low during DMEM access");
    i_core_bw=4'b1111;
 
    // ---- return mux --------------------------------------------------
    i_core_address=32'h00400000; #1; chk32(o_core_data,32'h11111111,"mux IMEM");
    i_core_address=32'h10010004; #1; chk32(o_core_data,32'hDDDDDDDD,"mux DMEM");
    i_core_address=32'hDEADBEE0; #1; chk32(o_core_data,32'h00000000,"mux unmapped -> 0");
    chk1(o_dmem_we,1'b0,"unmapped no write"); chk4(o_dmem_bw,4'b0000,"unmapped bw cleared");
 
    // ---- alignment ---------------------------------------------------
    i_core_address=32'h10010002; #1; chk32(o_dmem_address,32'h10010000,"bottom 2 bits cleared");
    i_core_address=32'h004000A3; #1; chk32(o_imem_address,32'h004000A0,"imem addr aligned");
 
    // ---- enables low --------------------------------------------------
    i_core_address=32'h10010000; i_core_we=1'b0; i_core_oe=1'b0; #1;
    chk1(o_dmem_we,1'b0,"we low"); chk1(o_dmem_oe,1'b0,"oe low");
 
    // ---- randomised sweep ---------------------------------------------
    for (i=0;i<4000;i=i+1) begin
      v=$random;
      case (i%4)
        0: i_core_address = 32'h00400000 + (v & 32'h003FFFFF);
        1: i_core_address = 32'h10010000 + (v & 32'h00001FFF);
        2: i_core_address = 32'h10010000 + (v & 32'h0000FFFF); // straddles the 8kB edge
        default: i_core_address = v;
      endcase
      i_core_we=v[30]; i_core_oe=v[29]; i_core_bw=v[28:25];
      i_dmem_data=~v; i_imem_data={v[7:0],v[31:8]};
      #1;
      wsel_i = (i_core_address >= 32'h00400000) && (i_core_address <= 32'h007FFFFF);
      wsel_d = (i_core_address >= 32'h10010000) && (i_core_address <= 32'h10011FFF);
      chk1(o_imem_oe, i_core_oe && wsel_i, "rand imem oe");
      chk1(o_dmem_oe, i_core_oe && wsel_d, "rand dmem oe");
      chk1(o_dmem_we, i_core_we && wsel_d, "rand dmem we");
      chk4(o_dmem_bw, wsel_d ? i_core_bw : 4'b0000, "rand dmem bw");
      if (wsel_d) want_rd=i_dmem_data; else if (wsel_i) want_rd=i_imem_data; else want_rd=32'h0;
      chk32(o_core_data, want_rd, "rand return mux");
      chk32(o_dmem_address, {i_core_address[31:2],2'b00}, "rand dmem addr aligned");
    end
 
    $display("tb_decoder: %0d checks, %0d failures", checks, fails);
    if (fails != 0) begin $display("tb_decoder FAILED"); $finish; end
    $display("tb_decoder PASSED"); $finish;
  end
  initial begin $dumpfile("testbench.vcd"); $dumpvars(0,testbench); end
endmodule

