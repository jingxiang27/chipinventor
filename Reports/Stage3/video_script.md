# KelantanFloodLink: video script (target 7:30, limit 8:00)

The Submission Guide (topic 7) requires three parts, in this order: **1 Technical**,
**2 Application logic** (the emulator-to-processor connection must be clear), **3 Pitch**.
The narration is about 900 words, which takes roughly 7 minutes at a calm pace. Record the
screen parts first, then the talking-head pitch.

**Before recording**, open these on screen:

- `Reports/Stage3/figures/fig_context.png`, `fig_soc.png`, `fig_flow.png`, `fig_wave.png`
- the ChipInventor canvas (IMEM_FLOOD design)
- a terminal in `CoreX/`, font at least 16 pt
- `CoreX/firmware/flood_terminal.s`
- the platform screenshots in `CoreX/simulation_log/Stage_3/`

---

## 0:00 – 0:25  Opening

**On screen:** title slide showing "KelantanFloodLink · Team CoreX", then `fig_context.png`.

> Every monsoon season, rivers in Kelantan rise past their danger levels. Many river gauges sit
> where there is no reliable mobile signal. We are Team CoreX, and we turned our RVBL-2 RISC-V
> chip into the controller of a remote flood station at Sungai Kelantan di Air Mulih. It raises
> the alarm on the chip itself, then reports over a satellite link.

## Part 1 — Technical (0:25 – 3:00)

**0:25 SoC architecture** (`fig_soc.png`, ~35 s)
> Our Stage 2 core runs RV32I, the Zmmul multiplier and our CRC-16 instruction. For Stage 3 we
> added three blocks: a GPIO controller, a UART, and a pad ring. The address decoder is the only
> block that knows the memory map: GPIO at F000_0000, UART at F100_0000. The firmware reaches
> both with ordinary loads and stores.

**1:00 ChipInventor canvas** (zoom along the peripheral side, ~40 s)
> This is the design as it sits on the ChipInventor canvas. Here the decoder feeds GPIO and
> UART. The GPIO's split output, output-enable and input signals go into GPIO_PADS. We built
> that block because the built-in Inout Pin treats all eight enables as one signal, which would
> drive every input pin to zero. GPIO_PADS gives each pin its own tristate.

**1:40 Peripheral design decisions** (Table 3 of the report, ~30 s)
> The UART is 8-N-1 at 115200 baud, a divisor of 217 at 25 MHz. As the Block Guide specifies,
> only the TRANSMIT bit starts a frame. The receiver synchronises the line, samples each bit at
> its centre, and drops any frame whose stop bit is low. GPIO inputs pass a two-flop
> synchronizer, and a pin in output mode holds its DATAIN value.

**2:10 Official firmware test** (`plat_testfw.png`, then `fig_wave.png`, ~30 s)
> Before writing any application code, we ran the organizer's test firmware unchanged. Its ROM
> matches their firmware.txt word for word. On the ChipInventor platform, P7 to P4 follow P3 to
> P0, and 0x30 comes back on TX. The waveform shows the documented ordering: the new input
> appears only after the next echo.

**2:40 Firmware structure** (`fig_flow.png`, ~20 s)
> The application is one assembly file of 406 instructions. It waits for a four-byte packet,
> checks its CRC, dispatches on the command, replies with one byte or four, and updates the
> lamps.

## Part 2 — Application logic and the emulator (3:00 – 6:00)

**3:00 From ./emu to the processor** (`fig_context.png`, ~35 s)
> In the field, the level comes from the gauge and the commands come from headquarters by
> satellite. In the demo, the organizer's ./emu plays both roles over the UART, and it reads our
> lamp and siren pins. A packet is command, data and a CRC-16. ./emu sends the least significant
> byte first, so today's 3.40-metre reading is -t4 0xC8541C20: command 20, raw value 1C,
> CRC C854.

**3:35 The chip's processing** (`flood_terminal.s`: the `crcb` lines, then the `mul` line, ~40 s)
> Two crcb instructions, our custom Xicrc extension, recompute the CRC. If it does not match,
> the chip replies 5A and executes nothing. The Zmmul multiplier converts the raw value to
> centimetres: 200 plus 5 times raw. The chip then compares it with the station's official
> thresholds: Alert 9.00, Warning 9.82, Danger 10.65 metres.

**4:15 Live runs** (terminal, ~1 min 30 s). Run each line, and pause on its `[ok]` lines:

```
python3 sim/emu_sim.py ./emu -d 0xF0 -t4 0xC8541C20 -r1 0xA5 -o 0x00 -t4 0x13B00050 -r4 0x00001C40
python3 sim/emu_sim.py ./emu -d 0xF0 -t4 0xDC070044 -r1 0xA5 -t4 0x7FAEAD20 -r1 0xA5 -o 0xC0 -i 0x01 -o 0x40 -i 0x00 -t4 0x13B00050 -r4 0x0000AD57
python3 sim/emu_sim.py ./emu -d 0xF0 -t4 0xC8541C20 -r1 0xA5 -o 0x00 -t4 0xFE072C20 -r1 0xA5 -o 0x80 -t4 0xEE262D20 -r1 0xA5 -o 0x00
python3 sim/emu_sim.py ./emu -d 0xF0 -t4 0xC8551C20 -r1 0x5A -o 0x00 -t4 0xC8541C20 -r1 0xA5 -o 0x00 -t4 0x13B00050 -r4 0x00011C40
python3 sim/emu_sim.py ./emu -d 0xF0 -t4 0xAA820B20 -r1 0xA5 -t4 0xDA650C20 -r1 0xA5 -t4 0xCA440D20 -r1 0xA5 -t4 0x4B6D0631 -r1 0xA5 -t4 0x08BB0130 -r4 0x0D0C0B00
```
> **Run 1:** a normal river, so all lamps are off. STATUS reports "reading received, raw 1C".
> **Run 3:** 10.65 metres, so the Danger lamp and the siren come on (C0). An operator presses
> the button on P0; the siren stops (40) but the Danger lamp stays on.
> **Run 4:** a flash flood. The river rises 0.80 metres in one reading. It is still below Alert,
> but the siren sounds (80).
> **Run 5:** one corrupted bit in the CRC is rejected with 5A, and the good packet is accepted.
> **Run 6:** we inject a bit flip into the stored log. The error-correcting code repairs it and
> headquarters receives the correct readings: 0B, 0C, 0D.
> This tool replays each ./emu line on our simulated chip with the same rules as the
> organizer's emulator, and all eight demo lines pass.

**5:45 A timing detail we caught** (~15 s)
> Reading the emulator source, we found that every register access waits 50 milliseconds. So
> the bytes of a packet arrive 100 milliseconds apart. Our firmware waits up to one second for
> the next byte, and the testbench measures that margin.

## Part 3 — Pitch (6:00 – 7:30)

**On camera, standing, with `fig_context.png` behind you.**

> Why does this matter? A flood warning is only useful if it arrives in time and can be
> trusted. KelantanFloodLink decides on the chip, in the station, so a lost satellite pass can
> never delay the siren. It never acts on a corrupted command, because CRC-16 runs in one custom
> instruction per byte. It keeps its log correct between satellite passes with error correction,
> and headquarters can retune the thresholds remotely. The chip refuses any setting that would
> put the levels out of order.
>
> All of this runs on a small open RISC-V chip. It follows JPS's four-level classification and
> the station's own thresholds, so the same design can serve any river station in the network.
> It is verified: 289 checks, nine deliberately planted bugs all caught, and every emulator
> command proven before we ship it.
>
> KelantanFloodLink: the alarm that does not wait for the signal. Thank you.

---

**After recording:** upload to YouTube (unlisted is fine unless the platform says otherwise).
Put the link in `VIDEO` at the top of `build_report.js`, then run `npm run build` in
`Reports/Stage3`.
