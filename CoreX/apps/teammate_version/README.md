# DC teammate app (data-centre rack monitor): modified version

The teammate's design, with two changes requested on 2026-09-29. It is isolated in this folder:
the flood terminal and RackSentinel are not touched.

## What the application does

Each reading is one 6-byte **sample packet** `[0x5A][volts][amps][temp][CRC_LO][CRC_HI]`
(CRC-16 over the first 4 bytes, computed with `crcb`). In `./emu` form it is `-t4` followed by
`-t2`, for example `-t4 0x417FE65A -t2 0xCB43`. Current is in 0.2 A units and temperature in
0.5 °C units.

- **Temperature:** Normal below 27 °C; Warm from 27 °C (P4 fan boost); Critical above 32 °C
  (P5 fans at maximum, and the EPO).
- **Current:** Warning at 25.6 A or more (P6); a trip above 32 A sets the EPO.
- **EPO (P7):** trips on Critical temperature or a current trip.
- **Energy:** energy += V × I × 3 per sample; ENERGY returns Wh = energy / 18000.
- **Commands:** set thresholds, STATUS, ENERGY and COUNTERS.

## Changes made (2026-09-29)

1. **P0 = operator reset, latching EPO.** Before, the EPO cleared itself as soon as temperature
   and current were normal. Now it stays latched. A **new** press of P0 clears it only when the
   temperature is Normal and the current is below the warning level (the old recovery
   condition). The button is edge-triggered, so a held or stuck button never clears it.
   P1–P3 remain unused.
2. **Division by `mulhu` reciprocal instead of the 32-step software divider** (`udiv32`, now
   removed): `Wh = energy / 18000 = mulhu(energy, 0xE90452D5) >> 14`. `div_recip_check.c` checks
   it against real division for all 2^32 inputs: 0 mismatches.
3. **Power factor removed:** command 0x47 (SET_POWER_FACTOR) now replies 0x3C (invalid), and
   its state word and the × PF / 100 step are gone. With the old default PF of 100 % the energy
   values are unchanged.

## Files

| File | What it is |
|---|---|
| `IMEM_DATA_CENTER_teammate.v`, `tb_IMEM_DATA_CENTER_teammate.v`, `testcase.xlsx` | The teammate's original files (unchanged) |
| `rebuild_source.py` → `dc_teammate_orig.s` | Assembly recovered from the original ROM; reassembles **bit-identical** (312 words) |
| `dc_teammate.s` | The modified firmware (300 instructions) |
| `IMEM_DC_TEAMMATE.v` | Its ROM (`build.sh`; GNU and `rv32_asm.py` builds are identical) |
| `canvas_top_8pin.v` | Snapshot of the 8-pin canvas `top` (8 Inout Pins + GPIO_PIN_SPLIT) |
| `make_design.py` → `hdl_dc_teammate.v` | **Paste into ChipInventor**: that top, repo RTL blocks and this ROM |
| `tb_dc_teammate.v` | **Testbench**: the teammate's 10 cases (C07–C09 updated for the latch) plus C11–C14 |
| `TESTCASES.md` | **Test case table** for `tb_dc_teammate.v`: summary, step-by-step expected replies and pins, verified `./emu` lines |
| `emu_runs.txt`, `emu.sh` | The 13 verified `./emu` lines; `emu.sh --all` replays them in simulation |
| `mutate.sh` | 6 planted bugs in the new code; each must make the testbench fail |
| `release/` | Organizer Makefile build: `main.s`, `firmware.bin/.txt/.dmp/.elf` |

## Verified (2026-09-29)

- `tb_dc_teammate.v`: **14 cases, 150 checks, 0 failures**. Each case runs in 2.6 ms or less,
  so on the platform set `FIRST_RUN = LAST_RUN = k`.
- `mutate.sh`: **6 of 6** planted bugs caught (auto-clear put back, reset while Warm, reset at
  warning current, level-triggered reset, wrong energy formula, wrong Wh reciprocal).
- `emu.sh --all`: **13 of 13** `./emu` runs pass under the emulator's rules.
- `release/firmware.bin` equals the GNU build, and `firmware.txt` equals `IMEM_DC_TEAMMATE.v`.
- The teammate's original testbench on the (pre-PF-removal) firmware: 94 of 97 checks pass. The 3
  that fail are exactly the auto-clear expectations that change 1 replaces.

## Commands (from this folder)

    ./build.sh                       # after editing dc_teammate.s
    python3 make_design.py           # regenerate hdl_dc_teammate.v
    iverilog -g2012 -o build/tb tb_dc_teammate.v hdl_dc_teammate.v && vvp -n build/tb
    ./mutate.sh
    ./emu.sh --all
