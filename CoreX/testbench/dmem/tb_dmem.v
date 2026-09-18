module testbench();
  reg i_Clk; 
  reg [31:0] i_Address; 
  reg i_We; reg i_Oe; 
  reg [3:0] i_Bw; 
  reg [31:0] i_Data;
  wire [31:0] o_Data;
  integer checks = 0; 
  integer fails = 0; 
  integer i;
  reg [31:0] model [0:2047];
  reg [31:0] v; reg [10:0] idx; reg [31:0] expw;

  top ai45(.i_Clk(i_Clk), .i_Address(i_Address), .i_We(i_We), .i_Oe(i_Oe),
           .i_Bw(i_Bw), .i_Data(i_Data), .o_Data(o_Data));

  initial i_Clk = 1'b0;
  always #5 i_Clk = ~i_Clk;

  // one clocked access; updates the scoreboard
  task acc;
    input [31:0] addr; input we; input oe; input [3:0] bw; input [31:0] data;
    reg [10:0] ix;
    begin
      @(negedge i_Clk);
      i_Address=addr; i_We=we; i_Oe=oe; i_Bw=bw; i_Data=data;
      ix = addr[12:2];
      @(posedge i_Clk);
      if (we) begin
        if (bw[0]) model[ix][7:0]   = data[7:0];
        if (bw[1]) model[ix][15:8]  = data[15:8];
        if (bw[2]) model[ix][23:16] = data[23:16];
        if (bw[3]) model[ix][31:24] = data[31:24];
      end
      #1 i_We=1'b0; i_Oe=1'b0;
    end
  endtask

  // read: present address, then check the value that appears one edge later
  task rd_chk;
    input [31:0] addr; input [255:0] name;
    reg [10:0] ix;
    begin
      ix = addr[12:2];
      @(negedge i_Clk);
      i_Address=addr; i_We=1'b0; i_Oe=1'b1; i_Bw=4'b0000;
      @(posedge i_Clk); #1;
      i_Oe=1'b0;
      checks = checks + 1;
      if (o_Data !== model[ix]) begin fails=fails+1;
        $display("FAIL %0s: addr=%h -> got %h want %h", name, addr, o_Data, model[ix]); end
    end
  endtask

  initial begin
    i_We=0; i_Oe=0; i_Bw=0; i_Address=0; i_Data=0;
    for (i=0;i<2048;i=i+1) model[i] = 32'h0;
    // SRAM powers up undefined. Zero every word first so partial-byte
    // writes later have a defined background to merge into - this is
    // what firmware .bss clearing does on real hardware.
    for (i=0;i<2048;i=i+1) acc(32'h10010000 + i*4, 1'b1, 1'b0, 4'b1111, 32'h0);
    // seed the array so reads have known content
    for (i=0;i<64;i=i+1) acc(32'h10010000 + i*4, 1'b1, 1'b0, 4'b1111, 32'hB0000000 + i);

    // ---- word write / read back ---------------------------------
    for (i=0;i<64;i=i+1) rd_chk(32'h10010000 + i*4, "word readback");

    // ---- Table 12 base maps to word index 0 ----------------------
    acc(32'h10010000, 1'b1, 1'b0, 4'b1111, 32'hF4F3F2F1);
    rd_chk(32'h10010000, "base -> index 0");

    // ---- guide 3.3.2: sb 0x12 at 0x10010002 ----------------------
    // only byte 2 may change; word must become 0xF412F2F1
    acc(32'h10010002, 1'b1, 1'b0, 4'b0100, 32'h00120000);
    rd_chk(32'h10010000, "sb off2 leaves other bytes intact");
    checks = checks + 1;
    if (model[0] !== 32'hF412F2F1) begin fails=fails+1;
      $display("FAIL scoreboard sanity: model=%h want F412F2F1", model[0]); end

    // ---- each byte lane independently ----------------------------
    acc(32'h10010010, 1'b1, 1'b0, 4'b1111, 32'h00000000);
    acc(32'h10010010, 1'b1, 1'b0, 4'b0001, 32'hAABBCCDD);
    rd_chk(32'h10010010, "bw 0001 writes byte0 only");
    acc(32'h10010010, 1'b1, 1'b0, 4'b1000, 32'h11223344);
    rd_chk(32'h10010010, "bw 1000 writes byte3 only");
    acc(32'h10010010, 1'b1, 1'b0, 4'b0110, 32'h55667788);
    rd_chk(32'h10010010, "bw 0110 writes middle two bytes");

    // ---- sh both halves ------------------------------------------
    acc(32'h10010014, 1'b1, 1'b0, 4'b1111, 32'h00000000);
    acc(32'h10010014, 1'b1, 1'b0, 4'b0011, 32'h00001234);
    rd_chk(32'h10010014, "sh low half");
    acc(32'h10010016, 1'b1, 1'b0, 4'b1100, 32'h56780000);
    rd_chk(32'h10010014, "sh high half");

    // ---- bw all zero must not write ------------------------------
    acc(32'h10010018, 1'b1, 1'b0, 4'b1111, 32'hCAFEBABE);
    acc(32'h10010018, 1'b1, 1'b0, 4'b0000, 32'hFFFFFFFF);
    rd_chk(32'h10010018, "bw 0000 writes nothing");

    // ---- we low must not write -----------------------------------
    acc(32'h1001001C, 1'b1, 1'b0, 4'b1111, 32'h12345678);
    acc(32'h1001001C, 1'b0, 1'b0, 4'b1111, 32'hFFFFFFFF);
    rd_chk(32'h1001001C, "we low writes nothing");

    // ---- bottom two address bits ignored -------------------------
    acc(32'h10010020, 1'b1, 1'b0, 4'b1111, 32'hA5A5A5A5);
    rd_chk(32'h10010022, "addr +2 hits the same word");
    rd_chk(32'h10010023, "addr +3 hits the same word");

    // ---- randomised traffic --------------------------------------
    for (i=0;i<3000;i=i+1) begin
      v = $random;
      idx = v[10:0];
      acc(32'h10010000 + {idx,2'b00}, 1'b1, 1'b0, v[15:12], {v[7:0],v[31:8]});
      rd_chk(32'h10010000 + {idx,2'b00}, "random");
    end

    $display("tb_dmem: %0d checks, %0d failures", checks, fails);
    if (fails != 0) begin $display("tb_dmem FAILED"); $finish; end
    $display("tb_dmem PASSED"); $finish;
  end
  initial begin $dumpfile("testbench.vcd"); $dumpvars(0,testbench); end
endmodule
