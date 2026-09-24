#!/usr/bin/env python3
"""Prepare a ChipInventor Stage 3 export for the system testbenches.

    python3 sim/canvas_variants.py ../hdl_stage3.v sim/build/canvas

1. Applies patch_hdl_pins (the canvas drops GPIO_PADS.pins_io).
2. Writes one copy per IMEM ROM -- canvas_echo.v, canvas_isa.v, ... -- with
   the export's IMEM module body replaced by that ROM and everything else,
   the canvas wiring in particular, left untouched. So every system test
   runs against the wiring the canvas actually generated, whichever ROM was
   on the canvas at export time.
3. Also writes raw_<rom>.v: the same but NOT pin-patched -- exactly what the
   ChipInventor platform simulates -- for the testbench/platform/ tests.

Port names are NOT fixed up: if the canvas pins aren't named as the spec
says (rx_i, tx_o, pins_io[7:0]), the testbenches fail to compile, which is
the point -- rename them on the canvas.
"""
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import patch_hdl_pins  # noqa: E402

ROMS = {"echo": "IMEM_ECHO", "isa": "IMEM_ISA", "firmware": "IMEM_FIRMWARE",
        "gpio": "IMEM_GPIO", "gpio_follow": "IMEM_GPIO_FOLLOW",
        "echo_guide": "IMEM_ECHO_GUIDE", "org_gpio": "IMEM_ORG_GPIO", "testfw": "IMEM_TESTFW"}


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    src, outdir = Path(sys.argv[1]), Path(sys.argv[2])
    outdir.mkdir(parents=True, exist_ok=True)
    raw = src.read_text()
    text = patch_hdl_pins.patch(raw)

    # The IMEM is whichever included module feeds the decoder's i_imem_data;
    # simpler and robust enough: the one module whose name starts with IMEM.
    for prefix, t in (("canvas", text), ("raw", raw)):
        imems = list(re.finditer(r"module\s+(IMEM\w*)\b.*?endmodule", t, re.S))
        if len(imems) != 1:
            sys.exit(f"canvas_variants: expected 1 IMEM* module in {src}, found {len(imems)}")
        m, name = imems[0], imems[0].group(1)
        for tag, rom in ROMS.items():
            rom_src = (HERE.parent / "modules/imem" / f"{rom}.v").read_text()
            body = re.search(r"module IMEM\b.*?endmodule", rom_src, re.S).group(0)
            body = body.replace("module IMEM", f"module {name}", 1)
            (outdir / f"{prefix}_{tag}.v").write_text(t[:m.start()] + body + t[m.end():])
    print(f"canvas_variants: 2 x {len(ROMS)} variants of {src.name} (IMEM module {name}) -> {outdir}")


if __name__ == "__main__":
    main()
