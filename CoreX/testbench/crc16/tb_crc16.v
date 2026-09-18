module testbench();
  localparam [3:0] OP_CRCB = 4'h0, OP_CRCH = 4'h1, OP_CRCW = 4'h2;
 
  // OPERAND CONTRACT (confirmed by the organizers' reference firmware):
  //   i_rs1 = DATA   (crcb uses [7:0], crch uses [15:0], crcw uses [31:0])
  //   i_rs2 = SEED   (running 16-bit CRC state, in [15:0])
  //   result is always 16 bits, zero extended
  //   crcb s0, s1, s0  ->  rd=s0, rs1=s1(data), rs2=s0(seed)
  reg  [31:0] data;
  reg  [31:0] seed;
  reg  [3:0]  op;
  wire [31:0] result;
 
  integer checks = 0;
  integer fails  = 0;
  integer i;
  reg [31:0] c;
  reg [15:0] g;
 
        // Golden reference: byte-wise CRC-16/CCITT-FALSE.
        // Deliberately a different algorithm shape from the DUT's
        // bit-serial loop, so the two cannot fail in the same way.
    function [15:0] gold_byte;
        input [15:0] crc_in;
        input [7:0]  d;
        reg   [15:0] x;
        integer k;
        begin
            x = crc_in ^ {d, 8'h00};
            for (k = 0; k < 8; k = k + 1)
                x = x[15] ? ((x << 1) ^ 16'h1021) : (x << 1);
            gold_byte = x;
        end
    endfunction
    function [15:0] gold_half;
        input [15:0] crc_in;
        input [15:0] d;
        begin
            gold_half = gold_byte(gold_byte(crc_in, d[15:8]), d[7:0]);
        end
    endfunction
    function [15:0] gold_word;
        input [15:0] crc_in;
        input [31:0] d;
        begin
            gold_word = gold_half(gold_half(crc_in, d[31:16]), d[15:0]);
        end
    endfunction
 
    task check;
            input [31:0] t_data, t_seed;
            input [3:0]  t_op;
            input [31:0] want;
            input [255:0] name;
            begin
                data = t_data; seed = t_seed; op = t_op;
                #1;
                checks = checks + 1;
                if (result !== want) begin
                    fails = fails + 1;
                    $display("FAIL %0s: op=%h rs1(data)=%h rs2(seed)=%h -> got %h want %h",
                         name, t_op, t_data, t_seed, result, want);
                end
            end
    endtask
 
    // fold one operand into c, mirroring the firmware's
    //   crc<op> rd, data, crc   pattern
    task fold;
            input [31:0] t_data;
            input [3:0]  t_op;
            begin
                data = t_data; seed = c; op = t_op;
                #1;
                c = result;
            end
    endtask
 
  top ai45( .i_rs1(data), .i_rs2(seed), .i_CRC_Op(op), .o_Result(result));
 
    initial begin
        // ==============================================================
        // ORGANIZER REFERENCE FIRMWARE - _rvbl2_crc_test
        // All three chains must land on 0x1E82.
        // ==============================================================
 
        // ---- 8 x crcb, seed 0xFFFF -----------------------------------
        c = 32'h0000_FFFF;
        fold(32'h12, OP_CRCB); fold(32'h34, OP_CRCB);
        fold(32'h56, OP_CRCB); fold(32'h78, OP_CRCB);
        fold(32'h90, OP_CRCB); fold(32'hAB, OP_CRCB);
        fold(32'hCD, OP_CRCB); fold(32'hEF, OP_CRCB);
        checks = checks + 1;
        if (c !== 32'h0000_1E82) begin
            fails = fails + 1;
            $display("FAIL firmware crcb chain: got %h want 00001E82", c);
        end
 
        // ---- 4 x crch, seed 0xFFFF -----------------------------------
        c = 32'h0000_FFFF;
        fold(32'h1234, OP_CRCH); fold(32'h5678, OP_CRCH);
        fold(32'h90AB, OP_CRCH); fold(32'hCDEF, OP_CRCH);
        checks = checks + 1;
        if (c !== 32'h0000_1E82) begin
            fails = fails + 1;
            $display("FAIL firmware crch chain: got %h want 00001E82", c);
        end
 
        // ---- 2 x crcw, seed 0xFFFF -----------------------------------
        c = 32'h0000_FFFF;
        fold(32'h12345678, OP_CRCW); fold(32'h90ABCDEF, OP_CRCW);
        checks = checks + 1;
        if (c !== 32'h0000_1E82) begin
            fails = fails + 1;
            $display("FAIL firmware crcw chain: got %h want 00001E82", c);
        end
 
        // ---- first step of each chain, pinned individually -----------
        check(32'h12,       32'h0000_FFFF, OP_CRCB, {16'h0, gold_byte(16'hFFFF, 8'h12)}, "crcb first step");
        check(32'h1234,     32'h0000_FFFF, OP_CRCH, {16'h0, gold_half(16'hFFFF, 16'h1234)}, "crch first step");
        check(32'h12345678, 32'h0000_FFFF, OP_CRCW, {16'h0, gold_word(16'hFFFF, 32'h12345678)}, "crcw first step");
 
        // ==============================================================
        // OPERAND ROLE AND MASKING
        // ==============================================================
 
        // seed comes from rs2, NOT rs1: swapping the operands must change
        // the result, otherwise the roles are still crossed
        check(32'h0000_FFFF, 32'h12, OP_CRCB,
              {16'h0, gold_byte(16'h0012, 8'hFF)}, "operands are not interchangeable");
 
        // only rs2[15:0] is the seed
        check(32'h00, 32'hAAAA_FFFF, OP_CRCB,
              {16'h0, gold_byte(16'hFFFF, 8'h00)}, "rs2[31:16] ignored");
 
        // crcb consumes only rs1[7:0]
        check(32'hFFFF_FF12, 32'h0000_FFFF, OP_CRCB,
              {16'h0, gold_byte(16'hFFFF, 8'h12)}, "crcb ignores rs1[31:8]");
 
        // crch consumes only rs1[15:0]
        check(32'hFFFF_1234, 32'h0000_FFFF, OP_CRCH,
              {16'h0, gold_half(16'hFFFF, 16'h1234)}, "crch ignores rs1[31:16]");
 
        // result upper half always zero
        data = 32'hFFFFFFFF; seed = 32'hFFFFFFFF; op = OP_CRCW; #1;
        checks = checks + 1;
        if (result[31:16] !== 16'h0000) begin
            fails = fails + 1;
            $display("FAIL result[31:16] not zeroed: got %h", result[31:16]);
        end
 
        // ---- illegal opcodes must return zero ------------------------
        for (i = 3; i < 16; i = i + 1)
            check(32'h12345678, 32'h0000_FFFF, i[3:0], 32'h0000_0000, "illegal op -> 0");
 
        // ==============================================================
        // COMPOSITIONAL IDENTITIES - these are what pin the byte order
        // ==============================================================
        // crch(0xABCD) must equal crcb(0xAB) then crcb(0xCD)
        c = 32'h0000_FFFF;
        fold(32'hAB, OP_CRCB); fold(32'hCD, OP_CRCB);
        check(32'h0000_ABCD, 32'h0000_FFFF, OP_CRCH, c, "crch == crcb;crcb (MSB first)");
 
        // crcw(0x12345678) must equal crch(0x1234) then crch(0x5678)
        c = 32'h0000_FFFF;
        fold(32'h1234, OP_CRCH); fold(32'h5678, OP_CRCH);
        check(32'h1234_5678, 32'h0000_FFFF, OP_CRCW, c, "crcw == crch;crch (MSB first)");
 
        // crcw must equal four crcb
        c = 32'h0000_FFFF;
        fold(32'h90, OP_CRCB); fold(32'hAB, OP_CRCB);
        fold(32'hCD, OP_CRCB); fold(32'hEF, OP_CRCB);
        check(32'h90AB_CDEF, 32'h0000_FFFF, OP_CRCW, c, "crcw == 4x crcb (MSB first)");
 
        // ==============================================================
        // RANDOMISED CROSS-CHECK AGAINST THE GOLDEN MODEL
        // ==============================================================
        for (i = 0; i < 2000; i = i + 1) begin
            data = $random; seed = $random;
            g = gold_byte(seed[15:0], data[7:0]);
            check(data, seed, OP_CRCB, {16'h0000, g}, "random crcb");
            g = gold_half(seed[15:0], data[15:0]);
            check(data, seed, OP_CRCH, {16'h0000, g}, "random crch");
            g = gold_word(seed[15:0], data);
            check(data, seed, OP_CRCW, {16'h0000, g}, "random crcw");
        end
 
        // ---- verdict ----------------------------------------------
        $display("tb_crc: %0d checks, %0d failures", checks, fails);
        if (fails != 0) begin $display("tb_crc FAILED"); $finish; end
        $display("tb_crc PASSED");
        $finish;
    end
 
      initial begin
        $dumpfile("testbench.vcd");
          $dumpvars(0,testbench);
    end
endmodule
