# Paste into ChipInventor

Each `hdl_<rom>.v` is a complete Stage 3 design: the canvas wiring, `pins_io` connected,
the UART TRANSMIT-only, every block equal to this repo's RTL, and one ROM.
Paste the file as the design's hdl.v, then paste the matching testbench.

| File | ROM (program) | Testbench to paste | Expected last line |
|---|---|---|---|
| `hdl_echo.v` | organizer's UART echo | `testbench/platform/tb_platform_echo.v` (small waveform) | `tb_platform_echo PASSED` |
| `hdl_testfw.v` | **official** GPIO+UART test firmware | `testbench/soc/tb_official_testfw.v` | `[PASS] GPIO and UART firmware test completed successfully` |
| `hdl_org_gpio.v` | organizer's gpio.s | `testbench/soc/tb_soc_org_gpio.v` | `tb_soc_org_gpio PASSED` |
| `hdl_isa.v` | Stage 2 ISA test | `testbench/top/tb_isa.v` | `ISA TEST PASSED` |
| `hdl_firmware.v` | Stage 2 official firmware | `testbench/top/tb_firmware.v` | `RESULT: PASS` |
| `hdl_flood.v` | **KelantanFloodLink flood terminal** | `testbench/platform/tb_platform_flood.v` (8 verified `./emu` runs) | `tb_platform_flood PASSED` |

Regenerate after any RTL or ROM change: `cd CoreX && python3 sim/make_paste_hdl.py ../hdl_stage3.v chipinventor`.
