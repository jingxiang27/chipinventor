#!/usr/bin/env bash
# Each mutant must make tb_soc_flood FAIL. Run from CoreX/.
set -u
cd "$(dirname "$0")/.."
W=sim/build/mutants; rm -rf "$W"; mkdir -p "$W"
S3="modules/top/stage3_top.v modules/Address_Decoder.v modules/alu.v modules/BRANCH_COMPARATOR.v \
modules/Control_Unit.v modules/CRC16_Unit.v modules/Datapath_Mux.v modules/dmem/DMEM.v \
modules/GPIO.v modules/GPIO_PADS.v modules/IMM_GENERATOR.v modules/LSU.v modules/MULT_Unit.v \
modules/PC_Unit.v modules/Register_File.v modules/UART.v"
mut() { # name  sed-expression
  sed "$2" firmware/flood_terminal.s > "$W/$1.s"
  if cmp -s firmware/flood_terminal.s "$W/$1.s"; then echo "$1: PATTERN NOT FOUND"; return; fi
  python3 sim/rv32_asm.py "$W/$1.s" "$W/$1_rom.v" > /dev/null
  iverilog -g2012 -o "$W/$1.out" $S3 "$W/$1_rom.v" testbench/soc/tb_soc_flood.v
  (cd "$W" && timeout 600 vvp -n "$1.out" > "$1.log" 2>&1)
  if grep -q "tb_soc_flood PASSED" "$W/$1.log"; then echo "$1: SURVIVED"; else echo "$1: killed"; fi
}
mut skip_crc        's/^    bne  t0, s4, cmd_badcrc/    nop/'
mut gt_not_ge       's/^    blt  t1, t0, _rd_class_done/    bge  t0, t1, _rd_class_done/'
mut no_scrub        's/^    sw   a0, ST_LOG(s7)/    nop/'
mut short_timeout   's/^\.equ RX_TIMEOUT_LOOPS,   0x00BEC000/.equ RX_TIMEOUT_LOOPS,   20/'
mut old_timeout     's/^\.equ RX_TIMEOUT_LOOPS,   0x00BEC000/.equ RX_TIMEOUT_LOOPS,   1000/'
mut level_button    's/^    bnez t1, _cb_ret .*# still held.*$/    nop/'
mut no_order_check  's/^    bge  t2, t3, reply_invalid/    nop/'
mut wrong_calib     's/^    addi t1, t1, 200/    addi t1, t1, 195/'
mut no_timeout        's/^    bnez t1, _rxt_loop$/    j    _rxt_loop/'
