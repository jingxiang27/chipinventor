# flood_terminal: submission firmware (binary + assembly)

| File | What it is |
|---|---|
| `main.s` | Assembly source (copy of `CoreX/firmware/flood_terminal.s`) |
| `firmware.bin` | Raw binary, 1,624 bytes = 406 instructions, loaded at 0x0040_0000 |
| `firmware.txt` | ROM lines for the IMEM `case` (`32'h00400000: r_Instruction = 32'h...;`) |
| `firmware.dmp` | `objdump -D` disassembly |
| `firmware.elf` | Linked ELF |

Built on 2026-09-27 with the organizer's RVBL-Firmware-Builder (put `main.s` in `src/`, run
`make`; riscv64-unknown-elf GCC 16.1.0, `-march=rv32i_zmmul -mabi=ilp32`).

Checked: `firmware.bin` is identical to `CoreX/firmware/build/flood_terminal.bin` (our Makefile),
and `firmware.txt` is identical to the case lines of `CoreX/modules/imem/IMEM_FLOOD.v`.
Rebuild these files if `flood_terminal.s` changes.
