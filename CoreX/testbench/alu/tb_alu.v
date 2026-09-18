module testbench(); 

  localparam [3:0] ALU_PASS_B = 4'h0, ALU_ADD = 4'h1, ALU_SUB  = 4'h2,
                   ALU_AND    = 4'h3, ALU_OR  = 4'h4, ALU_XOR  = 4'h5,
                   ALU_SLL    = 4'h6, ALU_SRL = 4'h7, ALU_MRS  = 4'h8,
                   ALU_SLT    = 4'h9, ALU_SLTU= 4'hA;

  reg  [31:0] a;
  reg  [31:0] b;
  reg  [3:0]  sel;
  wire [31:0] q;
  integer checks = 0;
  integer fails  = 0;
  integer i;

        // Independent reference model (written separately from the DUT).
    function [31:0] ref_alu;
        input [31:0] ra, rb;
        input [3:0]  rsel;
          reg   [4:0] sh;
        begin
            sh = {27'b0, rb[4:0]};
            if      (rsel == ALU_PASS_B) ref_alu = rb;
            else if (rsel == ALU_ADD)    ref_alu = ra + rb;
            else if (rsel == ALU_SUB)    ref_alu = ra + (~rb) + 32'd1;
            else if (rsel == ALU_AND)    ref_alu = ra & rb;
            else if (rsel == ALU_OR)     ref_alu = ra | rb;
            else if (rsel == ALU_XOR)    ref_alu = ra ^ rb;
            else if (rsel == ALU_SLL)    ref_alu = ra <<  sh;
            else if (rsel == ALU_SRL)    ref_alu = ra >>  sh;
            else if (rsel == ALU_MRS)    ref_alu = (ra[31] ? ~((~ra) >> sh) : (ra >> sh));
            else if (rsel == ALU_SLT)    ref_alu = ((ra[31] ^ rb[31]) ? ra[31] : (ra < rb)) ? 32'd1 : 32'd0;
            else if (rsel == ALU_SLTU)   ref_alu = (ra < rb) ? 32'd1 : 32'd0;
            else                          ref_alu = 32'h0;
        end
    endfunction

    task check;
            input [31:0] ta, tb_;
            input [3:0]  tsel;
            input [255:0] name;
            reg [31:0] exp;
            begin
                a = ta; b = tb_; sel = tsel;
                #1;
                exp = ref_alu(ta, tb_, tsel);
                checks = checks + 1;
                if (q !== exp) begin
                    fails = fails + 1;
                    $display("FAIL %0s: sel=%h a=%h b=%h -> got %h exp %h",
                         name, tsel, ta, tb_, q, exp);
                end
            end
    endtask
  top ai45( .a(a), .b(b), .sel(sel), .q(q));

    initial begin
        // ---- directed corner cases --------------------------------
        check(32'h0000_0001, 32'hFFFF_FFFF, ALU_ADD,  "add overflow wrap");
        check(32'h0000_0000, 32'h0000_0001, ALU_SUB,  "sub underflow wrap");
        check(32'h8000_0000, 32'h0000_0001, ALU_SUB,  "sub at min int");

        check(32'hDEAD_BEEF, 32'h0000_0000, ALU_SLL,  "sll by 0");
        check(32'hDEAD_BEEF, 32'h0000_001F, ALU_SLL,  "sll by 31");
        check(32'hDEAD_BEEF, 32'h0000_0020, ALU_SLL,  "sll shamt masked to 0");
        check(32'hDEAD_BEEF, 32'h0000_003F, ALU_SRL,  "srl shamt masked to 31");

        check(32'h8000_0000, 32'h0000_0001, ALU_MRS,  "sra negative by 1");
        check(32'h8000_0000, 32'h0000_001F, ALU_MRS,  "sra negative by 31");
        check(32'h7FFF_FFFF, 32'h0000_001F, ALU_MRS,  "sra positive by 31");
        check(32'hFFFF_FFFF, 32'h0000_0000, ALU_MRS,  "sra by 0");

        check(32'h8000_0000, 32'h0000_0000, ALU_SLT,  "slt min < 0 -> 1");
        check(32'h8000_0000, 32'h0000_0000, ALU_SLTU, "sltu min > 0 -> 0");
        check(32'hFFFF_FFFF, 32'h0000_0001, ALU_SLT,  "slt -1 < 1 -> 1");
        check(32'hFFFF_FFFF, 32'h0000_0001, ALU_SLTU, "sltu max > 1 -> 0");
        check(32'h0000_0005, 32'h0000_0005, ALU_SLT,  "slt equal -> 0");

        check(32'h1234_5678, 32'hCAFE_BABE, ALU_PASS_B, "pass_b ignores a");

        // ---- randomized cross-check -------------------------------
        for (i = 0; i < 20000; i = i + 1)
            check($random, $random, i % 11, "random");

        // ---- verdict ----------------------------------------------
        $display("tb_alu: %0d checks, %0d failures", checks, fails);
        if (fails != 0) begin $display("tb_alu FAILED"); $finish; end
        $display("tb_alu PASSED");
        $finish;
    end

      initial begin 
        $dumpfile("testbench.vcd");
          $dumpvars(0,testbench);
    end 
endmodule

