`timescale 1ns / 1ps

module testbench;
  reg clk = 0;
  reg rst;
  integer cyc;
  integer done_cyc;
  reg [31:0] last_pc;
  integer stable_run;

  // Instantiate top module exactly as required by ChipInventor
  top DUT (.clk_i(clk), .rst_i(rst));
  always #5 clk = ~clk;

  // Plain mirror wire so x4 gets a clean, bracket-free VCD name
  wire [31:0] w_x0 = DUT.blk2832_43.registers[0];
  wire [31:0] w_x1 = DUT.blk2832_43.registers[1];
  wire [31:0] w_x3 = DUT.blk2832_43.registers[3];
  wire [31:0] w_x4 = DUT.blk2832_43.registers[4];
  wire [31:0] w_x5 = DUT.blk2832_43.registers[5];
  wire [31:0] w_x6 = DUT.blk2832_43.registers[6];
  wire [31:0] w_x7 = DUT.blk2832_43.registers[7];
  wire [31:0] w_x8 = DUT.blk2832_43.registers[8];
  wire [31:0] w_x9 = DUT.blk2832_43.registers[9];
  wire [31:0] w_x10 = DUT.blk2832_43.registers[10];
  wire [31:0] w_x11 = DUT.blk2832_43.registers[11];
  wire [31:0] w_x12 = DUT.blk2832_43.registers[12];
  wire [31:0] w_x13 = DUT.blk2832_43.registers[13];
  wire [31:0] w_x14 = DUT.blk2832_43.registers[14];
  wire [31:0] w_x15 = DUT.blk2832_43.registers[15];
  wire [31:0] w_x16 = DUT.blk2832_43.registers[16];
  
  wire [31:0] w_x17 = DUT.blk2832_43.registers[17];
  wire [31:0] w_x18 = DUT.blk2832_43.registers[18];
  wire [31:0] w_x19 = DUT.blk2832_43.registers[19];
  wire [31:0] w_x20 = DUT.blk2832_43.registers[20];
  wire [31:0] w_x21 = DUT.blk2832_43.registers[21];
  wire [31:0] w_x22 = DUT.blk2832_43.registers[22];
  wire [31:0] w_x23 = DUT.blk2832_43.registers[23];
  wire [31:0] w_x24 = DUT.blk2832_43.registers[24];
  wire [31:0] w_x25 = DUT.blk2832_43.registers[25];
  wire [31:0] w_x26 = DUT.blk2832_43.registers[26];
  wire [31:0] w_x27 = DUT.blk2832_43.registers[27];
  wire [31:0] w_x28 = DUT.blk2832_43.registers[28];
  wire [31:0] w_x29 = DUT.blk2832_43.registers[29];
  wire [31:0] w_x30 = DUT.blk2832_43.registers[30];
  wire [31:0] w_x31 = DUT.blk2832_43.registers[31];
  
  wire [31:0] cur_pc = DUT.blk3324_39.r_PC;
  wire [1:0]  cur_state = DUT.blk3000_35.o_State;

  // Step tracking flags (each step logged exactly once)
  reg s1_start, s1_1, s1_2, s1_3, s1_4, s1_5;
  reg s2_start, s2_1, s2_2;
  reg s3_start, s3_1, s3_2, s3_3, s3_4;
  reg s4_start, s4_1;
  reg s5_start, s5_1, s5_2, s5_3, s5_4;
  reg s6_start, s6_1, s6_2, s6_3;
  reg s7_start, s7_1;
  reg s8_start, s8_1;
  reg s9_start, s9_1;
  reg s10_start;
  reg err_logged;

  initial begin
    $dumpfile("tb_firmware.vcd");
    $dumpvars(0, testbench);

    s1_start = 0; s1_1 = 0; s1_2 = 0; s1_3 = 0; s1_4 = 0; s1_5 = 0;
    s2_start = 0; s2_1 = 0; s2_2 = 0;
    s3_start = 0; s3_1 = 0; s3_2 = 0; s3_3 = 0; s3_4 = 0;
    s4_start = 0; s4_1 = 0;
    s5_start = 0; s5_1 = 0; s5_2 = 0; s5_3 = 0; s5_4 = 0;
    s6_start = 0; s6_1 = 0; s6_2 = 0; s6_3 = 0;
    s7_start = 0; s7_1 = 0;
    s8_start = 0; s8_1 = 0;
    s9_start = 0; s9_1 = 0;
    s10_start = 0;
    err_logged = 0;

    done_cyc   = -1;
    last_pc    = 32'hFFFF_FFFF;
    stable_run = 0;

    $display("================================================================================");
    $display("       CCX MALAYSIA EDITION STAGE 2: FULL INTEGRATION FIRMWARE EXECUTION       ");
    $display("================================================================================");
    $display("Simulating Official Validation Firmware across 10 Architecture Test Suites...\n");

    rst = 1; #12; rst = 0;

    for (cyc = 0; cyc < 20000; cyc = cyc + 1) begin
      @(posedge clk);

      // Inspect PC transitions in FETCH state (cur_state == 2'b00)
      if (cur_state == 2'b00) begin
        case (cur_pc)
          // -----------------------------------------------------------
          // Step 1: RV32I ALU Operations
          // -----------------------------------------------------------
          32'h00400000: if (!s1_start) begin
            s1_start = 1;
            $display("[Cycle %4d] >>> STARTING STEP 1: RV32I ALU Operations Test (_rv32i_alu_test)", cyc);
          end
          32'h00400014: if (!s1_1) begin
            s1_1 = 1;
            $display("[Cycle %4d]   PASS: Step 1.1 - Upper Immediates (LUI, AUIPC)", cyc);
          end
          32'h00400038: if (!s1_2) begin
            s1_2 = 1;
            $display("[Cycle %4d]   PASS: Step 1.2 - 32-bit Arithmetic (ADDI, ADD, SUB)", cyc);
          end
          32'h00400084: if (!s1_3) begin
            s1_3 = 1;
            $display("[Cycle %4d]   PASS: Step 1.3 - Bitwise Logic (XORI, ORI, ANDI, XOR, OR, AND)", cyc);
          end
          32'h004000e4: if (!s1_4) begin
            s1_4 = 1;
            $display("[Cycle %4d]   PASS: Step 1.4 - Barrel Shifts (SLLI, SRLI, SRAI, SLL, SRL, SRA)", cyc);
          end
          32'h0040011c: begin
            if (!s1_5) begin
              s1_5 = 1;
              $display("[Cycle %4d]   PASS: Step 1.5 - Comparisons (SLTI, SLTIU, SLT, SLTU)", cyc);
              $display("[Cycle %4d] [PASS] STEP 1 COMPLETE: All RV32I ALU Instructions Verified\n", cyc);
            end
            if (!s2_start) begin
              s2_start = 1;
              $display("[Cycle %4d] >>> STARTING STEP 2: RV32I LSU Memory Operations Test (_rv32i_lsu_test)", cyc);
            end
          end

          // -----------------------------------------------------------
          // Step 2: RV32I LSU Memory Operations
          // -----------------------------------------------------------
          32'h00400144: if (!s2_1) begin
            s2_1 = 1;
            $display("[Cycle %4d]   PASS: Step 2.1 - Data Memory Stores (SW, SH, SB)", cyc);
          end
          32'h00400184: begin
            if (!s2_2) begin
              s2_2 = 1;
              $display("[Cycle %4d]   PASS: Step 2.2 - Data Memory Loads & Extensions (LW, LH, LHU, LB, LBU)", cyc);
              $display("[Cycle %4d] [PASS] STEP 2 COMPLETE: Load/Store Unit Architecture Verified\n", cyc);
            end
            if (!s3_start) begin
              s3_start = 1;
              $display("[Cycle %4d] >>> STARTING STEP 3: RV32I Control Flow & Branches Test (_rv32i_ctrl_test)", cyc);
            end
          end

          // -----------------------------------------------------------
          // Step 3: RV32I Control Flow & Branches
          // -----------------------------------------------------------
          32'h004001b8: if (!s3_1) begin
            s3_1 = 1;
            $display("[Cycle %4d]   PASS: Step 3.1 - Equality Branches (BEQ, BNE taken/not-taken)", cyc);
          end
          32'h004001d8: if (!s3_2) begin
            s3_2 = 1;
            $display("[Cycle %4d]   PASS: Step 3.2 - Signed Magnitude Branches (BLT, BGE taken/not-taken)", cyc);
          end
          32'h004001f8: if (!s3_3) begin
            s3_3 = 1;
            $display("[Cycle %4d]   PASS: Step 3.3 - Unsigned Magnitude Branches (BLTU, BGEU taken/not-taken)", cyc);
          end
          32'h00400210: begin
            if (!s3_4) begin
              s3_4 = 1;
              $display("[Cycle %4d]   PASS: Step 3.4 - Unconditional Jumps (JAL, JALR)", cyc);
              $display("[Cycle %4d] [PASS] STEP 3 COMPLETE: Control Flow & Branching Logic Verified\n", cyc);
            end
            if (!s4_start) begin
              s4_start = 1;
              $display("[Cycle %4d] >>> STARTING STEP 4: RV32I Register File Integrity Test (_rv32i_reg_test)", cyc);
            end
          end

          // -----------------------------------------------------------
          // Step 4: RV32I Register File Integrity
          // -----------------------------------------------------------
          32'h00400238: begin
            if (!s4_1) begin
              s4_1 = 1;
              $display("[Cycle %4d]   PASS: Step 4.1 - Zero Register x0 Lock & Propagation across x5..x31", cyc);
              $display("[Cycle %4d] [PASS] STEP 4 COMPLETE: Register Bank Hardwiring & Storage Verified\n", cyc);
            end
            if (!s5_start) begin
              s5_start = 1;
              $display("[Cycle %4d] >>> STARTING STEP 5: RV32M / Zmmul Multiplier Extension Test (_rvbl2_mult_test)", cyc);
            end
          end

          // -----------------------------------------------------------
          // Step 5: RV32M / Zmmul Hardware Multiplier
          // -----------------------------------------------------------
          32'h00400270: if (!s5_1) begin
            s5_1 = 1;
            $display("[Cycle %4d]   PASS: Step 5.1 - Lower 32-bit Products (MUL signed & unsigned)", cyc);
          end
          32'h00400280: if (!s5_2) begin
            s5_2 = 1;
            $display("[Cycle %4d]   PASS: Step 5.2 - Signed Upper 32-bit Products (MULH)", cyc);
          end
          32'h00400288: if (!s5_3) begin
            s5_3 = 1;
            $display("[Cycle %4d]   PASS: Step 5.3 - Unsigned Upper 32-bit Products (MULHU)", cyc);
          end
          32'h00400298: begin
            if (!s5_4) begin
              s5_4 = 1;
              $display("[Cycle %4d]   PASS: Step 5.4 - Signed-Unsigned Upper 32-bit Products (MULHSU)", cyc);
              $display("[Cycle %4d] [PASS] STEP 5 COMPLETE: Zmmul 64-bit Hardware Multiplier Verified\n", cyc);
            end
            if (!s6_start) begin
              s6_start = 1;
              $display("[Cycle %4d] >>> STARTING STEP 6: Xicrc Dedicated CRC16 Accelerator Test (_rvbl2_crc_test)", cyc);
            end
          end

          // -----------------------------------------------------------
          // Step 6: Xicrc Dedicated CRC16 Accelerator
          // -----------------------------------------------------------
          32'h004002ec: if (!s6_1) begin
            s6_1 = 1;
            $display("[Cycle %4d]   PASS: Step 6.1 - 8-bit Byte-Stream Accumulation (CRCB -> 0x1E82)", cyc);
          end
          32'h00400328: if (!s6_2) begin
            s6_2 = 1;
            $display("[Cycle %4d]   PASS: Step 6.2 - 16-bit Halfword-Stream Accumulation (CRCH -> 0x1E82)", cyc);
          end
          32'h0040034c: begin
            if (!s6_3) begin
              s6_3 = 1;
              $display("[Cycle %4d]   PASS: Step 6.3 - 32-bit Word-Stream Accumulation (CRCW -> 0x1E82)", cyc);
              $display("[Cycle %4d] [PASS] STEP 6 COMPLETE: Dedicated CRC16 Engine Verified against Golden Vector\n", cyc);
            end
            if (!s7_start) begin
              s7_start = 1;
              $display("[Cycle %4d] >>> STARTING STEP 7: Memory-Streamed CRC16 Processing Test (_rvbl2_crc_mem_test)", cyc);
            end
          end

          // -----------------------------------------------------------
          // Step 7: Memory-Streamed CRC16 Processing
          // -----------------------------------------------------------
          32'h00400378: begin
            if (!s7_1) begin
              s7_1 = 1;
              $display("[Cycle %4d]   PASS: Step 7.1 - Memory (.rodata) to CRC16 Streaming (CRCW -> 0x1E82)", cyc);
              $display("[Cycle %4d] [PASS] STEP 7 COMPLETE: Memory-Mapped CRC Verification Passed\n", cyc);
            end
            if (!s8_start) begin
              s8_start = 1;
              $display("[Cycle %4d] >>> STARTING STEP 8: Integrated Datapath Arithmetic Test (_rvbl2_arith_integ_test)", cyc);
            end
          end

          // -----------------------------------------------------------
          // Step 8: Integrated Datapath Arithmetic
          // -----------------------------------------------------------
          32'h00400394: begin
            if (!s8_1) begin
              s8_1 = 1;
              $display("[Cycle %4d]   PASS: Step 8.1 - Chained Arithmetic Execution: (A + B) * (A - B) = 300", cyc);
              $display("[Cycle %4d] [PASS] STEP 8 COMPLETE: Multi-module Pipeline Integration Passed\n", cyc);
            end
            if (!s9_start) begin
              s9_start = 1;
              $display("[Cycle %4d] >>> STARTING STEP 9: Memory Block Transfer & Integrity Test (_rvbl2_mem_transfer_test)", cyc);
            end
          end

          // -----------------------------------------------------------
          // Step 9: Memory Block Transfer & Integrity
          // -----------------------------------------------------------
          32'h004003e8: begin
            if (!s9_1) begin
              s9_1 = 1;
              $display("[Cycle %4d]   PASS: Step 9.1 - Multi-word Block Copy (.rodata -> .bss) & Readback Verification", cyc);
              $display("[Cycle %4d] [PASS] STEP 9 COMPLETE: System Bus & RAM Block Transfer Passed\n", cyc);
            end
            if (!s10_start) begin
              s10_start = 1;
              $display("[Cycle %4d] >>> STARTING STEP 10: Final Core Self-Check & Settlement (all_good)", cyc);
            end
          end

          // -----------------------------------------------------------
          // Error Handler Reached
          // -----------------------------------------------------------
          32'h004003f0: if (!err_logged) begin
            err_logged = 1;
            $display("================================================================================");
            $display("[Cycle %4d] [ERROR] FIRMWARE BRANCHED TO ERROR HANDLER: _error (PC = 0x004003f0)", cyc);
            $display("================================================================================");
          end
        endcase
      end

      // Stability detection for infinite loop (j .)
      if (cur_pc === last_pc) stable_run = stable_run + 1;
      else                    stable_run = 0;

      if (stable_run == 10 && done_cyc < 0) begin
        done_cyc = cyc - 10;
      end

      last_pc = cur_pc;

      // Settle cleanly once loop is proven stable
      if (stable_run >= 20 && done_cyc >= 0) begin
        cyc = 20000; // Early exit
      end
    end

    $display("================================================================================");
    $display("                 VALIDATION FIRMWARE EXECUTION SCORECARD                        ");
    $display("================================================================================");
    $display("  Settled at Cycle      : %0d", done_cyc);
    $display("  Final Program Counter : 0x%08h (Target: 0x004003ec)", last_pc);
    $display("  Register x4 (Status)  : 0x%08h (Want: 00000000 = PASS, FFFFFFFF = FAIL)", w_x4);
    $display("--------------------------------------------------------------------------------");
    $display("  Step 1: RV32I ALU Operations               : %s", s1_5  ? "PASS [OK]" : "FAIL");
    $display("  Step 2: RV32I Load/Store Unit (LSU)        : %s", s2_2  ? "PASS [OK]" : "FAIL");
    $display("  Step 3: RV32I Control Flow & Branches      : %s", s3_4  ? "PASS [OK]" : "FAIL");
    $display("  Step 4: RV32I Register File Integrity      : %s", s4_1  ? "PASS [OK]" : "FAIL");
    $display("  Step 5: RV32M / Zmmul Hardware Multiplier  : %s", s5_4  ? "PASS [OK]" : "FAIL");
    $display("  Step 6: Xicrc Dedicated CRC16 Accelerator  : %s", s6_3  ? "PASS [OK]" : "FAIL");
    $display("  Step 7: Memory-Streamed CRC16 Processing   : %s", s7_1  ? "PASS [OK]" : "FAIL");
    $display("  Step 8: Integrated Datapath Arithmetic     : %s", s8_1  ? "PASS [OK]" : "FAIL");
    $display("  Step 9: Memory Block Transfer & Integrity  : %s", s9_1  ? "PASS [OK]" : "FAIL");
    $display("  Step 10: Architectural Settlement & Check  : %s", (w_x4 === 32'h0 && last_pc === 32'h004003ec) ? "PASS [OK]" : "FAIL");
    $display("================================================================================");

    $display("--- CCX Malaysia Stage 2 firmware result ---");
    $display("  settled at cycle %0d", done_cyc);
    $display("  final PC = %h", last_pc);
    $display("  x4       = %h  (want 00000000 = PASS, FFFFFFFF = FAIL)", w_x4);
    if (done_cyc < 0) begin
      $display("RESULT: TIMEOUT - never settled within 20000 cycles");
    end else if (w_x4 === 32'h0000_0000 && last_pc === 32'h004003ec) begin
      $display("RESULT: PASS - ALL 10 VALIDATION STEPS PASSED (100%% PASS)!");
    end else if (w_x4 === 32'hFFFF_FFFF || last_pc === 32'h004003f4) begin
      $display("RESULT: FAIL (x4 == FFFFFFFF, error handler reached)");
    end else begin
      $display("RESULT: FAIL (x4 has unexpected value)");
    end
    $display("================================================================================");
    $finish;
  end
endmodule
