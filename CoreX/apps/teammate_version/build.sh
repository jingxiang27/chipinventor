#!/usr/bin/env bash
# Build the modified DC teammate firmware and check it, all bit-exact:
#   1. dc_teammate_orig.s (recovered) reassembles to IMEM_DATA_CENTER_teammate.v;
#   2. dc_teammate.s -> IMEM_DC_TEAMMATE.v (sim/rv32_asm.py) equals the GNU build.
set -eu
cd "$(dirname "$0")"
TC=${TOOLCHAIN:-$HOME/opt/riscv/bin/riscv64-unknown-elf-}
mkdir -p build
gnu() { # src out-stem
  "${TC}as" -march=rv32i_zmmul -mabi=ilp32 -o "build/$2.o" "$1"
  "${TC}ld" -m elf32lriscv -Ttext=0x00400000 -e _start -o "build/$2.elf" "build/$2.o"
  "${TC}objcopy" -O binary "build/$2.elf" "build/$2.bin"
  "${TC}objdump" -d "build/$2.elf" > "build/$2.dump"
}
gnu dc_teammate_orig.s orig
gnu dc_teammate.s dc_teammate
python3 ../../sim/rv32_asm.py dc_teammate.s IMEM_DC_TEAMMATE.v
sed -i 's/^module IMEM (/module IMEM_DC_TEAMMATE (/' IMEM_DC_TEAMMATE.v
python3 - <<'PY'
import re, struct, sys
sys.path.insert(0, "../../sim")
from check_rom import rom_words
def binw(p):
    b = open(p, "rb").read(); return [struct.unpack("<I", b[i:i+4])[0] for i in range(0, len(b), 4)]
team = [int(w, 16) for w in re.findall(r"32'h[0-9A-Fa-f]{8}:\s*o_Data\s*=\s*32'h([0-9A-Fa-f]{8});",
                                         open("IMEM_DATA_CENTER_teammate.v").read())]
ok1 = binw("build/orig.bin") == team
ok2 = binw("build/dc_teammate.bin") == rom_words(open("IMEM_DC_TEAMMATE.v").read())
print(f"recovered source -> teammate ROM   {len(team)} words  {'IDENTICAL' if ok1 else 'DIFFERENT'}")
print(f"dc_teammate.s    -> IMEM_DC_TEAMMATE {len(binw('build/dc_teammate.bin'))} words  {'IDENTICAL' if ok2 else 'DIFFERENT'}")
sys.exit(0 if ok1 and ok2 else 1)
PY
