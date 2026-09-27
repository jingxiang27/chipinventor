# RackSentinel (data-centre application), isolated from the flood terminal

This folder holds everything for the data-centre app. The flood terminal's files
(`CoreX/firmware/flood_terminal.s`, `modules/imem/IMEM_FLOOD.v`, `chipinventor/hdl_flood.v`, ...)
are not touched by anything here. Read `IDEA.md` for the team vote and `SPEC.md` for the
behaviour.

| File | What it is |
|---|---|
| `rack_sentinel.s` | Firmware source (RV32I + Zmmul + `crcb`), 476 instructions |
| `IMEM_DATA_CENTER.v` | ROM generated from it (`build.sh`); module `IMEM_DATA_CENTER`, the canvas block name |
| `hdl_rack.v` | **Paste into ChipInventor**: the canvas design with the `IMEM_DATA_CENTER` ROM |
| `tb_soc_rack.v` | Team testbench: 14 scenarios and 8 `./emu` runs, 380 checks |
| `tb_platform_rack.v` | **Paste into ChipInventor**: the 8 runs, one batch at a time (generated) |
| `emu_runs.txt` | The 8 verified `./emu` command lines |
| `release/` | Submission firmware from the organizer's Makefile: `.bin`, `.txt`, `.dmp`, `.elf`, `main.s` |
| `build.sh` | Rebuild the ROM and check it against the GNU toolchain (bit-identical) |
| `gen_platform_tb.py` | Regenerate `tb_platform_rack.v` after editing `tb_soc_rack.v` |
| `mutate.sh` | 15 planted firmware bugs; each must make `tb_soc_rack` fail |
| `SPEC.md`, `IDEA.md` | Specification; one-page comparison for the vote |
| `imem_shim.v` | Local simulation only: maps `IMEM` (instantiated by `stage3_top.v`) to `IMEM_DATA_CENTER` |
| `emu.sh` | `./emu` on the simulated rack chip: `apps/rack_sentinel/emu.sh -d 0xF0 ...` or `--all` |
| `evidence/` | ChipInventor screenshots: `canvas_rack.png`, `platform_rack_R1..R8.png` (8/8 passed, 94 checks) |
| `report/` | RackSentinel report (`python3 make_rack_report.py && npm run build`) and `video_script.md` |

## Commands (from `CoreX/`)

    ./run_all_tests.sh rack                          # tb_rack_soc, tb_rack_canvas, tb_rack_platform
    apps/rack_sentinel/build.sh                      # after editing rack_sentinel.s
    python3 sim/emu_sim.py --design apps/rack_sentinel/hdl_rack.v --file apps/rack_sentinel/emu_runs.txt
    apps/rack_sentinel/mutate.sh                     # slow (~10 min)

After changing the firmware, rebuild everything that depends on it:

    apps/rack_sentinel/build.sh
    python3 sim/make_paste_hdl.py ../hdl_stage3.v apps/rack_sentinel rack
    ./run_all_tests.sh rack

Then copy the new `./emu` lines from `sim/build/tb_rack_soc/run.log` into `emu_runs.txt`, and
rebuild `release/` with the organizer's Makefile.

## If RackSentinel wins the vote

Already done: the platform runs (8 of 8, `evidence/`), the canvas screenshot, the report
(`report/Stage3_Report.pdf`, 7 pages) and the video script (`report/video_script.md`).
Still to do:

1. **Canvas:** set the UART parameter `TX_ON_TXDATA_WRITE` to **0** (the rack canvas shows 1),
   close the chat bubble, retake `evidence/canvas_rack.png`, and re-export. Then either rerun the 8
   platform batches (preferred), or keep residual issue (4) in the report.
2. **Report:** put the links in `Reports/Stage3/build_report.js`, then in `report/` run
   `python3 make_rack_report.py && npm run build`. Re-crop `figures/canvas_rack_peripherals.png`
   from the new canvas (the box in the plan, Task 4R-2).
