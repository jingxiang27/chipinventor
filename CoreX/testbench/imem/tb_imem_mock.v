module testbench();
  reg  [31:0] i_Address;
  reg         i_Oe;
  wire [31:0] o_Data;
  integer     errors;

  top ai45 (
      .i_Address (i_Address),
      .i_Oe      (i_Oe),
      .o_Data    (o_Data)
  );

  task check(input [31:0] addr, input [31:0] expected);
    begin
      i_Address = addr;
      #1;
      if (o_Data !== expected) begin
        $display("FAIL: addr=%h  got=%h  want=%h", addr, o_Data, expected);
        errors = errors + 1;
      end else begin
        $display("PASS: addr=%h  data=%h", addr, o_Data);
      end
    end
  endtask

  initial begin
    errors  = 0;
    i_Oe    = 1'b1;

    check(32'h0040_0000, 32'h00A0_0293); // addi x5, x0, 10
    check(32'h0040_0004, 32'h0050_0313); // addi x6, x0, 5
    check(32'h0040_0008, 32'h0062_83B3); // add  x7, x5, x6
    check(32'h0040_000C, 32'h0000_0013); // unmapped -> NOP (default)
    check(32'h00FF_FFFC, 32'h0000_0013); // out-of-program address -> NOP (default)

    if (errors == 0) $display("IMEM_MOCK: ALL CHECKS PASSED");
    else              $display("IMEM_MOCK: %0d CHECK(S) FAILED", errors);

    $finish;
  end
endmodule
