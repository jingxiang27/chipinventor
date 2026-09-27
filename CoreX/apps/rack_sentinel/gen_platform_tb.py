#!/usr/bin/env python3
"""Derive tb_platform_rack.v (ChipInventor platform, one pasteable file) from
tb_soc_rack.v: same framework and the same 8 ./emu runs, scenarios removed,
each run guarded by FIRST_RUN/LAST_RUN so the platform's ~3 ms simulation limit
can be met in batches. Run after editing tb_soc_rack.v; the regression checks
the committed file is up to date."""
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
src = (HERE / "tb_soc_rack.v").read_text()

header = """`timescale 1ns / 1ps

// ChipInventor platform test: RackSentinel. Paste apps/rack_sentinel/hdl_rack.v
// as the design and this file as the testbench. Runs the 8 self-contained ./emu
// demonstrations (each from reset, <= 8 reply bytes) and prints the verified
// ./emu command line for each ("EMU RUN"). GENERATED from tb_soc_rack.v by
// gen_platform_tb.py -- edit that file instead.
"""
body = src[src.index("// Canvas instance names"):]
body = body.replace("module testbench();\n", """module testbench();

    // ---- Which emulator runs to execute (1..8) --------------------------
    // The ChipInventor platform stops simulations after ~3 ms of simulated
    // time: run the demos in batches by editing these two lines.
    // Simulated time per run (ms): @RUN_TIMES@
    localparam integer FIRST_RUN = 1;
    localparam integer LAST_RUN  = 8;
""", 1)
# drop the scenarios
a = body.index("        // ==== scenarios begin ====")
b = body.index("        // ==== scenarios end ====\n") + len("        // ==== scenarios end ====\n")
body = body[:a] + body[b:]
body = body.replace("        do_reset;\n\n        // ==== emu runs begin", "\n        // ==== emu runs begin")
# guard each run
runs = re.split(r"(?m)^        // ---- EMU-R(\d) ----\n", body[body.index("        // ---- EMU-R1"):body.index("        // ==== emu runs end ====")])
out = []
for k, blk in zip(runs[1::2], runs[2::2]):
    inner = "".join("    " + l if l.strip() else l for l in blk.splitlines(True))
    out.append(f"        if (FIRST_RUN <= {k} && {k} <= LAST_RUN) begin\n{inner}        end\n")
s = body.index("        // ---- EMU-R1")
e = body.index("        // ==== emu runs end ====")
body = body[:s] + "".join(out) + body[e:]
body = body.replace('$display("tb_soc_rack: %0d checks, %0d failures", checks, errors);',
                    '$display("tb_platform_rack: runs R%0d..R%0d, %0d checks, %0d failures", FIRST_RUN, LAST_RUN, checks, errors);')
body = body.replace("tb_soc_rack", "tb_platform_rack")
times = (HERE / "run_times.txt").read_text().strip() if (HERE / "run_times.txt").exists() else "(not measured)"
body = body.replace("@RUN_TIMES@", times)
out_path = HERE / "tb_platform_rack.v"
text = header + "\n" + body
if "--check" in sys.argv:
    sys.exit(0 if out_path.read_text() == text else 1)
out_path.write_text(text)
print("wrote", out_path.name)
