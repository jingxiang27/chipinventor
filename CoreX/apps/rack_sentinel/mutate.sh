#!/usr/bin/env bash
# Each mutant (a realistic firmware bug) must make tb_soc_rack FAIL.
set -u
cd "$(dirname "$0")"
C=../..
W=build/mutants; rm -rf "$W"; mkdir -p "$W"
S3="$C/modules/top/stage3_top.v $C/modules/Address_Decoder.v $C/modules/alu.v $C/modules/BRANCH_COMPARATOR.v \
$C/modules/Control_Unit.v $C/modules/CRC16_Unit.v $C/modules/Datapath_Mux.v $C/modules/dmem/DMEM.v \
$C/modules/GPIO.v $C/modules/GPIO_PIN_SPLIT.v $C/modules/IMM_GENERATOR.v $C/modules/LSU.v $C/modules/MULT_Unit.v \
$C/modules/PC_Unit.v $C/modules/Register_File.v $C/modules/UART.v"
mut() { # name  sed-expression
  sed "$2" rack_sentinel.s > "$W/$1.s"
  if cmp -s rack_sentinel.s "$W/$1.s"; then echo "$1: PATTERN NOT FOUND"; return; fi
  python3 $C/sim/rv32_asm.py "$W/$1.s" "$W/$1_rom.v" > /dev/null
  iverilog -g2012 -o "$W/$1.out" $S3 "$W/$1_rom.v" tb_soc_rack.v
  (cd "$W" && timeout 900 vvp -n "$1.out" > "$1.log" 2>&1)
  if grep -q "tb_soc_rack PASSED" "$W/$1.log"; then echo "$1: SURVIVED"; else echo "$1: killed"; fi
}
mut skip_crc          's/^    bne  t0, s4, cmd_badcrc/    nop/'
mut gt_not_ge         's/^    bltu s3, \(s5\|a6\|a7\), _tp_class_done/    bgeu \1, s3, _tp_class_done/'
mut runaway_gt        's/^    blt  t0, t3, _tp_rapid_done .*$/    bge  t3, t0, _tp_rapid_done/'
mut reset_while_crit  's/^    beq  t0, t1, _ci_ret             # still Critical/    nop/'
mut reset_while_wet   's/^    bnez t0, _ci_ret                 # leak still present/    nop/'
mut reset_while_fault 's/^    bnez t0, _ci_ret                 # a setting is still in fault/    nop/'
mut level_reset       's/^    bnez t1, _ci_ret                 # still held.*$/    nop/'
mut leak_ignored      's/^    beqz t0, _ci_button$/    j    _ci_button/'
mut voltage_ignored   's/^    mul  t1, s3, s5 .*$/    li   s5, 230\n    mul  t1, s3, s5/'
mut overload_gt       's/^    sltu t0, t1, t4$/    sltu t0, t4, t1/'
mut energy_no_sat     's/^    li   t3, -1 .*$/    nop/'
mut wrong_wh_shift    's/^\.equ WH_SHIFT,           8/.equ WH_SHIFT,           9/'
mut no_order_check    's/^    bgeu a7, t3, reply_invalid/    nop/'
mut old_timeout       's/^\.equ RX_TIMEOUT_LOOPS,   0x00BEC000/.equ RX_TIMEOUT_LOOPS,   1000/'
mut no_timeout        's/^    bnez t1, _rxt_loop$/    j    _rxt_loop/'
mut no_scrub          '/^_cg_scrub:/,/^_cg_bad:/s/^    sw   a0, ST_CFG(t0)/    nop/'
mut counted_twice     's/^    bnez t4, _cg_ret .*$/    nop/'
mut no_failsafe       's/^    ori  a0, a0, CAUSE_CONFIG/    nop/'
mut no_failsafe_cur   's/^    li   a0, CAUSE_CONFIG$/    j    _cu_out/'
mut latch_is_one      '/^epo_trip:/,/^_et_record:/s/^    li   t0, -1/    li   t0, 1/'
mut record_overwritten '/^epo_trip:/,/^_et_record:/s/^    bnez t0, _et_ret/    nop/'
mut record_blocks     's/^\.equ CFG_SETTINGS_MASK,  0x3F/.equ CFG_SETTINGS_MASK,  0x1FF/'
mut flip_range        '/^cmd_flip:/,/^_fl_apply:/s/^    bltu t0, t1, reply_invalid/    nop/'
