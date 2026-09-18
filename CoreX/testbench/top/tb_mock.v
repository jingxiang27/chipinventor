module testbench;
  reg clk = 0;
  reg rst;
  integer cyc;

  top DUT (
      .clk_i (clk),
      .rst_i (rst)
      // o_PC, o_State, o_RD_We left unconnected: outputs only, not needed here
  );

  always #5 clk = ~clk;

  wire [31:0] w_x5 = DUT.blk2832_43.registers[5];
  wire [31:0] w_x6 = DUT.blk2832_43.registers[6];
  wire [31:0] w_x7 = DUT.blk2832_43.registers[7];

  initial begin
    rst = 1; #12; rst = 0;

    // 3 instructions * 4-cycle FSM + margin
    for (cyc = 0; cyc < 40; cyc = cyc + 1) @(posedge clk);

    $display("--- OpenLane mock build (hdl_mock.v) result ---");
    $display("  final PC = %h", DUT.blk3324_39.r_PC);
    $display("  x5 = %0d  (want 10)", DUT.blk2832_43.registers[5]);
    $display("  x6 = %0d  (want 5)",  DUT.blk2832_43.registers[6]);
    $display("  x7 = %0d  (want 15)", DUT.blk2832_43.registers[7]);

    if (DUT.blk2832_43.registers[5] === 32'd10 &&
        DUT.blk2832_43.registers[6] === 32'd5  &&
        DUT.blk2832_43.registers[7] === 32'd15)
      $display("MOCK BUILD PASSED");
    else
      $display("MOCK BUILD FAILED");

    $finish;
  end



initial begin 

	$dumpfile("testbench.vcd");

	$dumpvars(0,testbench);

end 



endmodule 


