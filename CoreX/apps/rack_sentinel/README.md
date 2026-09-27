# RackSentinel (data-centre application), isolated from the flood terminal

This folder holds everything for the data-centre app. The flood terminal's files
(`CoreX/firmware/flood_terminal.s`, `modules/imem/IMEM_FLOOD.v`, `chipinventor/hdl_flood.v`, ...)
are not touched by anything here. Read `IDEA.md` for the team vote and `SPEC.md` for the
behaviour.

| File | What it is |
|---|---|
| `rack_sentinel.s` | Firmware source (RV32I + Zmmul + `crcb`), 476 instructions |
| `IMEM_DATA_CENTER.v` | ROM generated from it (`build.sh`); the local module is named `IMEM` |
| `hdl_rack.v` | **Paste into ChipInventor**: the canvas design with the `IMEM_DATA_CENTER` ROM |
| `tb_soc_rack.v` | Team testbench: 14 scenarios and 8 `./emu` runs, 380 checks |
| `tb_platform_rack.v` | **Paste into ChipInventor**: the 8 runs, one batch at a time (generated) |
| `emu_runs.txt` | The 8 verified `./emu` command lines |
| `release/` | Submission firmware from the organizer's Makefile: `.bin`, `.txt`, `.dmp`, `.elf`, `main.s` |
| `build.sh` | Rebuild the ROM and check it against the GNU toolchain (bit-identical) |
| `gen_platform_tb.py` | Regenerate `tb_platform_rack.v` after editing `tb_soc_rack.v` |
| `mutate.sh` | 15 planted firmware bugs; each must make `tb_soc_rack` fail |
| `SPEC.md`, `IDEA.md` | Specification; one-page comparison for the vote |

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

1. **ChipInventor platform:** paste `hdl_rack.v` as the design and `tb_platform_rack.v` as the
   testbench. Set `FIRST_RUN`/`LAST_RUN` to 1/1, then 2/2, up to 8/8, and screenshot each log.
2. **Canvas:** replace the IMEM block's contents with the case lines in `release/firmware.txt`,
   name the block `IMEM_DATA_CENTER`, and take the block-diagram screenshot.
3. **Report:** rewrite sections 1, 4, 5 and 6 and the pitch for RackSentinel. Sections 2 and 3
   (hardware and official test) stay as they are.
