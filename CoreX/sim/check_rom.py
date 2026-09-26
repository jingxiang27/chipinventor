#!/usr/bin/env python3
"""Check every firmware ROM against the GNU toolchain's binary (bit-exact).

    python3 sim/check_rom.py firmware/build     (run by `make check`)
"""
import re
import struct
import sys
from pathlib import Path

ROMS = {"organizer_uart": "IMEM_ECHO", "organizer_gpio": "IMEM_ORG_GPIO",
        "organizer_main": "IMEM_TESTFW", "uart_echo_guide": "IMEM_ECHO_GUIDE",
        "gpio_example": "IMEM_GPIO", "gpio_follow": "IMEM_GPIO_FOLLOW",
        "flood_terminal": "IMEM_FLOOD"}
IMEM = Path(__file__).resolve().parent.parent / "modules" / "imem"
# The organizer's official build of their test firmware (Stage 3 repo)
OFFICIAL = {"IMEM_TESTFW": Path(__file__).resolve().parents[2]
            / "CCX_Malaysia_Edition_Stage_3/RVBL-GPIO-UART-Test-Firmware/src/firmware.txt"}
WORD_RE = re.compile(r"r_Rom\[\d+\] = 32'h([0-9A-F]{8})|32'h[0-9A-F]{8}: r_Instruction = 32'h([0-9A-F]{8})")


def rom_words(text):
    return [int(a or b, 16) for a, b in WORD_RE.findall(text)]


def main():
    build = Path(sys.argv[1] if len(sys.argv) > 1 else "firmware/build")
    bad = 0
    for src, rom in ROMS.items():
        b = (build / f"{src}.bin").read_bytes()
        gnu = [struct.unpack("<I", b[i:i + 4])[0] for i in range(0, len(b), 4)]
        mine = rom_words((IMEM / f"{rom}.v").read_text())
        ok = gnu == mine
        bad += not ok
        print(f"{src:16s} -> {rom:17s} {len(gnu):4d} words  {'IDENTICAL' if ok else 'DIFFERENT'}")
    for rom, txt in OFFICIAL.items():
        if not txt.exists():
            print(f"(official {txt.name} not found -- skipped)")
            continue
        ok = rom_words(txt.read_text()) == rom_words((IMEM / f"{rom}.v").read_text())
        bad += not ok
        print(f"official firmware.txt -> {rom:17s}        {'IDENTICAL' if ok else 'DIFFERENT'}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
