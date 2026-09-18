`timescale 1ns / 1ps

module testbench;
  reg clk = 0;
  reg rst;
  integer cyc;
  integer done_cyc;
  integer last_t;
  integer pass_count;
  integer fail_count;

  // Instantiate top-level processor
  top DUT (.clk_i(clk), .rst_i(rst));
  always #5 clk = ~clk;

  // Mirror wires for clean waveform and signal probing
  wire [31:0] cur_pc    = DUT.blk3324_39.r_PC;
  wire [1:0]  cur_state = DUT.blk3000_35.o_State;
  wire [31:0] w_x4      = DUT.blk2832_43.registers[4];   // Expected Value
  wire [31:0] w_x5      = DUT.blk2832_43.registers[5];   // Actual Computed Value
  wire [31:0] w_x30     = DUT.blk2832_43.registers[30];  // Current Test Number
  wire [31:0] w_x31     = DUT.blk2832_43.registers[31];  // Cumulative Error Count
  wire [31:0] w_dmem16  = DUT.blk2976_48.r_Ram[16];      // Memory Error Count

  reg [8*10-1:0] inst_name;
  reg [8*60-1:0] inst_desc;

  initial begin
    $dumpfile("testbench.vcd");
    $dumpvars(0, testbench);

    rst = 1; #12; rst = 0;
    done_cyc   = -1;
    last_t     = 0;
    pass_count = 0;
    fail_count = 0;

    $display("====================================================================================================");
    $display("           CCX MALAYSIA EDITION STAGE 2: FULL INTEGRATION ISA EXECUTION (47 INSTRUCTIONS)           ");
    $display("====================================================================================================");
    $display("Simulating Complete 47-Instruction Hardware Compliance Suite across 45 Verification Tests...\n");

    for (cyc = 0; cyc < 8000; cyc = cyc + 1) begin
      @(posedge clk);

      // Tracing in FETCH state (cur_state == 2'b00) when test index register x30 advances
      if (cur_state == 2'b00) begin
        if (w_x30 != last_t && w_x30 >= 32'd1 && w_x30 <= 32'd45) begin
          case (w_x30)
          1: begin
            inst_name = "ADD";
            inst_desc = "32-bit Integer Addition: 100 + 37 = 137";
          end
          2: begin
            inst_name = "SUB";
            inst_desc = "32-bit Integer Subtraction: 100 - 37 = 63";
          end
          3: begin
            inst_name = "SLL";
            inst_desc = "Shift Left Logical: 1 << 4 = 16";
          end
          4: begin
            inst_name = "SLT";
            inst_desc = "Set Less Than Signed: -5 < 3 = 1";
          end
          5: begin
            inst_name = "SLTU";
            inst_desc = "Set Less Than Unsigned: 0xFFFFFFFB < 3 = 0";
          end
          6: begin
            inst_name = "XOR";
            inst_desc = "Bitwise XOR: 0x0F ^ 0x33 = 0x3C (60)";
          end
          7: begin
            inst_name = "OR";
            inst_desc = "Bitwise OR: 0x0F | 0x33 = 0x3F (63)";
          end
          8: begin
            inst_name = "AND";
            inst_desc = "Bitwise AND: 0x0F & 0x33 = 0x03 (3)";
          end
          9: begin
            inst_name = "SRL";
            inst_desc = "Shift Right Logical: 0xFFFFFFF0 >> 2 = 0x3FFFFFFC";
          end
          10: begin
            inst_name = "SRA";
            inst_desc = "Shift Right Arithmetic: 0xFFFFFFF0 >>> 2 = 0xFFFFFFFC (-4)";
          end
          11: begin
            inst_name = "ADDI";
            inst_desc = "Add Immediate: 50 + (-20) = 30";
          end
          12: begin
            inst_name = "SLTI";
            inst_desc = "Set Less Than Immediate Signed: 50 < 100 = 1";
          end
          13: begin
            inst_name = "SLTIU";
            inst_desc = "Set Less Than Immediate Unsigned: 50 < 100 = 1";
          end
          14: begin
            inst_name = "XORI";
            inst_desc = "Bitwise XOR Immediate: 50 ^ 15 = 61";
          end
          15: begin
            inst_name = "ORI";
            inst_desc = "Bitwise OR Immediate: 50 | 15 = 63";
          end
          16: begin
            inst_name = "ANDI";
            inst_desc = "Bitwise AND Immediate: 50 & 15 = 2";
          end
          17: begin
            inst_name = "SLLI";
            inst_desc = "Shift Left Logical Immediate: 50 << 3 = 400";
          end
          18: begin
            inst_name = "SRLI";
            inst_desc = "Shift Right Logical Immediate: 50 >> 2 = 12";
          end
          19: begin
            inst_name = "SRAI";
            inst_desc = "Shift Right Arithmetic Immediate: -64 >>> 2 = -16";
          end
          20: begin
            inst_name = "SW/LW";
            inst_desc = "Store Word & Load Word: DMEM[0] = 0xF4F3F2F1";
          end
          21: begin
            inst_name = "LBU";
            inst_desc = "Load Byte Unsigned (Offset 0): 0x000000F1 (241)";
          end
          22: begin
            inst_name = "LB";
            inst_desc = "Load Byte Signed (Offset 0): 0xFFFFFFF1 (-15)";
          end
          23: begin
            inst_name = "LHU";
            inst_desc = "Load Halfword Unsigned (Offset 0): 0x0000F2F1 (62193)";
          end
          24: begin
            inst_name = "LH";
            inst_desc = "Load Halfword Signed (Offset 0): 0xFFFFF2F1 (-3343)";
          end
          25: begin
            inst_name = "LBU+2";
            inst_desc = "Load Byte Unsigned (Offset 2): 0x000000F3 (243)";
          end
          26: begin
            inst_name = "SB";
            inst_desc = "Store Byte (Offset 2): Insert 0x12 -> 0xF412F2F1";
          end
          27: begin
            inst_name = "SH";
            inst_desc = "Store Halfword (Offset 4): Insert 0x5678 -> 0x00005678";
          end
          28: begin
            inst_name = "BEQ";
            inst_desc = "Branch Equal Taken: Skip error increment (x5 = 0)";
          end
          29: begin
            inst_name = "BNE";
            inst_desc = "Branch Not Equal Taken: Skip error increment (x5 = 0)";
          end
          30: begin
            inst_name = "BLT";
            inst_desc = "Branch Less Than Signed Taken: Skip error (x5 = 0)";
          end
          31: begin
            inst_name = "BGE";
            inst_desc = "Branch Greater or Equal Signed Taken: Skip error (x5 = 0)";
          end
          32: begin
            inst_name = "BLTU";
            inst_desc = "Branch Less Than Unsigned Taken: Skip error (x5 = 0)";
          end
          33: begin
            inst_name = "BGEU";
            inst_desc = "Branch Greater/Equal Unsigned Taken: Skip error (x5 = 0)";
          end
          34: begin
            inst_name = "LUI";
            inst_desc = "Load Upper Immediate: 0xABCDE -> 0xABCDE000";
          end
          35: begin
            inst_name = "AUIPC";
            inst_desc = "Add Upper Imm to PC: PC + 0 -> 0x004003D0";
          end
          36: begin
            inst_name = "JAL";
            inst_desc = "Jump and Link: Target taken, skip error (x5 = 0)";
          end
          37: begin
            inst_name = "JALR";
            inst_desc = "Jump and Link Register: Target taken, skip error (x5 = 0)";
          end
          38: begin
            inst_name = "SYSTEM";
            inst_desc = "System NOP Instructions: ECALL, EBREAK, FENCE -> x5 = 77";
          end
          39: begin
            inst_name = "MUL";
            inst_desc = "Zmmul Lower 32-bit Product: 1 * (-1) = -1 (0xFFFFFFFF)";
          end
          40: begin
            inst_name = "MULH";
            inst_desc = "Zmmul Signed Upper 32-bit Product: 1 * (-1) = 0";
          end
          41: begin
            inst_name = "MULHU";
            inst_desc = "Zmmul Unsigned Upper 32-bit Product: 2 * Max = 0xFFFFFFFE";
          end
          42: begin
            inst_name = "MULHSU";
            inst_desc = "Zmmul Signed/Unsigned Upper 32-bit Product = 0xFFFFFFFF";
          end
          43: begin
            inst_name = "CRCB";
            inst_desc = "Xicrc 8-bit Byte Stream CRC16 Accumulation -> 0x1E82";
          end
          44: begin
            inst_name = "CRCH";
            inst_desc = "Xicrc 16-bit Halfword Stream CRC16 Accumulation -> 0x1E82";
          end
          45: begin
            inst_name = "CRCW";
            inst_desc = "Xicrc 32-bit Word Stream CRC16 Accumulation -> 0x1E82";
          end
            default: begin
              inst_name = "UNKNOWN";
              inst_desc = "Reserved Test";
            end
          endcase

          if (w_x5 === w_x4) begin
            pass_count = pass_count + 1;
            $display("[Cycle %4d] PASS: Test %2d [%-6s] | Actual: 0x%08h (%11d) | Expected: 0x%08h | %0s",
                     cyc, w_x30, inst_name, w_x5, $signed(w_x5), w_x4, inst_desc);
          end else begin
            fail_count = fail_count + 1;
            $display("[Cycle %4d] FAIL: Test %2d [%-6s] | Actual: 0x%08h (%11d) | Expected: 0x%08h | MISMATCH! %0s",
                     cyc, w_x30, inst_name, w_x5, $signed(w_x5), w_x4, inst_desc);
          end
          last_t = w_x30;
        end
      end

      // Settle detection at halt PC (0x004005C8: jal x0, 0)
      if (cur_pc === 32'h004005C8 && done_cyc < 0) begin
        done_cyc = cyc;
      end

      // Early exit once settled
      if (done_cyc >= 0 && cyc > done_cyc + 20) begin
        cyc = 8000;
      end
    end

    $display("\n====================================================================================================");
    $display("                        FULL INTEGRATION ISA VERIFICATION SCORECARD                                ");
    $display("====================================================================================================");
    $display("  Halt Cycle Reached    : %0d", done_cyc);
    $display("  Final Program Counter : 0x%08h (Target: 0x004005C8)", cur_pc);
    $display("  Register x31 (Errors) : %0d (Expected: 0)", w_x31);
    $display("  Register x30 (Last T) : %0d (Expected: 45)", w_x30);
    $display("  DMEM[16] (Mem Error)  : %0d (Expected: 0)", w_dmem16);
    $display("  Tests Passed          : %0d / 45", pass_count);
    $display("  Tests Failed          : %0d / 45", fail_count);
    $display("----------------------------------------------------------------------------------------------------");
    $display("  Instruction Coverage  : 47 / 47 Instructions (RV32I Base + Zmmul + Xicrc + System)");
    $display("  Execution Status      : %s", (w_x31 === 32'd0 && cur_pc === 32'h004005C8 && w_x30 === 32'd45 && w_dmem16 === 32'd0) ? "100% PASS [OK]" : "FAIL");
    $display("====================================================================================================");

    $display("--- ISA test program ---");
    $display("  halt PC reached at cycle %0d", done_cyc);
    $display("  final PC       = %h  (want 004005C8)", cur_pc);
    $display("  x31 errors     = %0d  (want 0)", w_x31);
    $display("  x30 last test  = %0d", w_x30);
    $display("  DMEM[16]       = %0d  (error count stored)", w_dmem16);
    if (w_x31 === 32'd0 && cur_pc === 32'h004005C8 && w_x30 === 32'd45 && w_dmem16 === 32'd0)
      $display("ISA TEST PASSED - all 47 instructions");
    else
      $display("ISA TEST FAILED");
    $display("====================================================================================================");
    $finish;
  end
endmodule
