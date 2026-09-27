#!/usr/bin/env bash
# Build RackSentinel: the ROM IMEM_DATA_CENTER.v (sim/rv32_asm.py) and the GNU
# binary, and check that they are bit-identical. Run from anywhere.
set -eu
cd "$(dirname "$0")"
TC=${TOOLCHAIN:-$HOME/opt/riscv/bin/riscv64-unknown-elf-}
mkdir -p build
python3 ../../sim/rv32_asm.py rack_sentinel.s IMEM_DATA_CENTER.v
# Name the module after the canvas block (imem_shim.v maps IMEM to it for local runs)
sed -i 's/^module IMEM (/module IMEM_DATA_CENTER (/' IMEM_DATA_CENTER.v
"${TC}as" -march=rv32i_zmmul -mabi=ilp32 -o build/rack_sentinel.o rack_sentinel.s
"${TC}ld" -m elf32lriscv -Ttext=0x00400000 -e _start -o build/rack_sentinel.elf build/rack_sentinel.o
"${TC}objcopy" -O binary build/rack_sentinel.elf build/rack_sentinel.bin
"${TC}objdump" -d build/rack_sentinel.elf > build/rack_sentinel.dump
python3 - <<'PY'
import struct, sys
sys.path.insert(0, "../../sim")
from check_rom import rom_words
b = open("build/rack_sentinel.bin", "rb").read()
gnu = [struct.unpack("<I", b[i:i + 4])[0] for i in range(0, len(b), 4)]
mine = rom_words(open("IMEM_DATA_CENTER.v").read())
ok = gnu == mine
print(f"rack_sentinel -> IMEM_DATA_CENTER {len(gnu)} words  {'IDENTICAL' if ok else 'DIFFERENT'}")
sys.exit(0 if ok else 1)
PY
