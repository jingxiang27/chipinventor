#!/usr/bin/env bash
# Each mutant (a plausible bug in the 2026-09-29 changes) must make tb_dc_teammate FAIL.
set -u
cd "$(dirname "$0")"
W=build/mutants; rm -rf "$W"; mkdir -p "$W"
mut() { # name  sed-expression
  sed "$2" dc_teammate.s > "$W/$1.s"
  if cmp -s dc_teammate.s "$W/$1.s"; then echo "$1: PATTERN NOT FOUND"; return; fi
  python3 ../../sim/rv32_asm.py "$W/$1.s" "$W/$1_rom.v" > /dev/null
  sed -i 's/^module IMEM (/module IMEM_DC_TEAMMATE (/' "$W/$1_rom.v"
  python3 - "$W/$1_rom.v" "$W/$1_design.v" <<'PY'
import re, sys
d = open("hdl_dc_teammate.v").read()
rom = open(sys.argv[1]).read()
rom = re.search(r"(?ms)^module IMEM_DC_TEAMMATE.*?^endmodule", rom).group(0)
d = re.sub(r"(?ms)^module IMEM_DC_TEAMMATE.*?^endmodule", lambda m: rom, d)
open(sys.argv[2], "w").write(d)
PY
  iverilog -g2012 -o "$W/$1.out" tb_dc_teammate.v "$W/$1_design.v"
  (cd "$W" && timeout 900 vvp -n "$1.out" > "$1.log" 2>&1)
  if grep -q "tb_dc_teammate PASSED" "$W/$1.log"; then echo "$1: SURVIVED"; else echo "$1: killed"; fi
}
mut auto_clear_back   's/^    j    _sm_update_outputs          # the EPO latches.*$/    lw t0, ST_CLASS(s11)\n    bnez t0, _sm_update_outputs\n    lw t0, ST_WARN_CURRENT(s11)\n    bgeu s4, t0, _sm_update_outputs\n    sw zero, ST_EPO(s11)\n    j _sm_update_outputs/'
mut reset_while_warm  's/^    bnez t0, _cr_ret                 # temperature not Normal/    nop/'
mut reset_on_warning  's/^    bgeu t0, t1, _cr_ret             # current at or above.*$/    nop/'
mut level_reset       's/^    bnez t1, _cr_ret                 # still held.*$/    nop/'
mut div100_shift      's/^\.equ DIV100_SHIFT,            5/.equ DIV100_SHIFT,            6/'
mut wh_recip_off      's/^\.equ WH_RECIP,                0xE90452D5/.equ WH_RECIP,                0xE9000000/'
