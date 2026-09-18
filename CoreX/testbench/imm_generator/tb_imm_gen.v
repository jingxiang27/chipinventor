module testbench();
  localparam OP_LUI=7'b0110111, OP_AUIPC=7'b0010111, OP_JAL=7'b1101111,
             OP_JALR=7'b1100111, OP_BR=7'b1100011, OP_LD=7'b0000011,
             OP_ST=7'b0100011, OP_IMM=7'b0010011, OP_SYS=7'b1110011;
  reg [31:0] ins; wire [31:0] imm;
  integer checks = 0; integer fails = 0; integer i;
  reg [31:0] want; reg [31:0] v; reg [31:0] enc; reg [6:0] opc;

  top ai45(.i_Instruction(ins), .o_Immediate(imm));

    task chk;
      input [31:0] tins; input [31:0] w; input [255:0] name;
      begin
        ins=tins; #1; checks=checks+1;
        if (imm !== w) begin fails=fails+1;
          $display("FAIL %0s: instr=%h -> got %h want %h", name, tins, imm, w);
        end
      end
    endtask

    // ---- encoders: build an instruction from a chosen immediate ----
    function [31:0] enc_I; input [6:0] op; input [31:0] v;
      begin enc_I = {v[11:0], 5'h5, 3'h0, 5'h1, op}; end
    endfunction
    function [31:0] enc_S; input [31:0] v;
      begin enc_S = {v[11:5], 5'h6, 5'h5, 3'h2, v[4:0], OP_ST}; end
    endfunction
    function [31:0] enc_B; input [31:0] v;
      begin enc_B = {v[12], v[10:5], 5'h6, 5'h5, 3'h0, v[4:1], v[11], OP_BR}; end
    endfunction
    function [31:0] enc_J; input [31:0] v;
      begin enc_J = {v[20], v[10:1], v[11], v[19:12], 5'h1, OP_JAL}; end
    endfunction
    function [31:0] enc_U; input [6:0] op; input [31:0] v;
      begin enc_U = {v[31:12], 5'h1, op}; end
    endfunction

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);

      // ---- real instruction encodings ------------------------------
      chk(32'hFFFFF0B7, 32'hFFFFF000, "lui x1,0xFFFFF");
      chk(32'h12345097, 32'h12345000, "auipc x1,0x12345");
      chk(32'h000010B7, 32'h00001000, "lui x1,0x1");
      chk(32'hFFF00093, 32'hFFFFFFFF, "addi x1,x0,-1");
      chk(32'h7FF00093, 32'h000007FF, "addi x1,x0,2047");
      chk(32'h80000093, 32'hFFFFF800, "addi x1,x0,-2048");

      // ---- I-type applies to every I-shaped opcode ------------------
      chk(enc_I(OP_IMM,  32'hFFFFFFFF), 32'hFFFFFFFF, "I-type OP_IMM  -1");
      chk(enc_I(OP_LD,   32'hFFFFFFFF), 32'hFFFFFFFF, "I-type LOAD    -1");
      chk(enc_I(OP_JALR, 32'hFFFFFFFF), 32'hFFFFFFFF, "I-type JALR    -1");
      chk(enc_I(OP_SYS,  32'h00000001), 32'h00000001, "I-type SYSTEM  ebreak");

      // ---- boundary immediates per type -----------------------------
      chk(enc_S(32'h000007FF), 32'h000007FF, "S max +2047");
      chk(enc_S(32'hFFFFF800), 32'hFFFFF800, "S min -2048");
      chk(enc_B(32'h00000FFE), 32'h00000FFE, "B max +4094");
      chk(enc_B(32'hFFFFF000), 32'hFFFFF000, "B min -4096");
      chk(enc_J(32'h000FFFFE), 32'h000FFFFE, "J max +1048574");
      chk(enc_J(32'hFFF00000), 32'hFFF00000, "J min -1048576");
      chk(enc_U(OP_LUI,   32'h80000000), 32'h80000000, "U sign bit set");
      chk(enc_U(OP_AUIPC, 32'hFFFFF000), 32'hFFFFF000, "U all ones");

      // ---- B and J bit 0 is always zero -----------------------------
      chk(enc_B(32'h00000002), 32'h00000002, "B smallest positive step");
      chk(enc_J(32'h00000002), 32'h00000002, "J smallest positive step");

      // ---- randomised round-trip: encode a value, decode it back ----
      for (i=0;i<4000;i=i+1) begin
        v = $random;
        // I-type
        want = {{20{v[11]}}, v[11:0]};
        chk(enc_I(OP_IMM, v), want, "random I");
        // S-type
        chk(enc_S(v), want, "random S");
        // B-type (13-bit, bit0 = 0)
        want = {{19{v[12]}}, v[12:1], 1'b0};
        chk(enc_B({v[31:1],1'b0}), want, "random B");
        // J-type (21-bit, bit0 = 0)
        want = {{11{v[20]}}, v[20:1], 1'b0};
        chk(enc_J({v[31:1],1'b0}), want, "random J");
        // U-type
        want = {v[31:12], 12'b0};
        chk(enc_U(OP_LUI,   v), want, "random U lui");
        chk(enc_U(OP_AUIPC, v), want, "random U auipc");
      end

      $display("tb_imm: %0d checks, %0d failures", checks, fails);
      if (fails != 0) begin $display("tb_imm FAILED"); $finish; end
      $display("tb_imm PASSED"); $finish;
    end
endmodule

