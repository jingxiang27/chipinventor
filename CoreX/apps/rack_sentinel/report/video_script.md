# RackSentinel: video script (target 7:30, limit 8:00)

The Submission Guide (topic 7) requires three parts, in this order: **1 Technical**,
**2 Application logic** (the emulator-to-processor connection must be clear), **3 Pitch**.
The narration is about 950 words, which takes roughly 7 minutes at a calm pace. Record the
screen parts first, then the talking-head pitch.

**Before recording**, open these on screen:

- `report/figures/fig_context.png`, `fig_soc.png`, `fig_flow.png` and `fig_wave.png`
- the ChipInventor canvas (IMEM_DATA_CENTER design)
- a terminal in `CoreX/`, font at least 16 pt
- `apps/rack_sentinel/rack_sentinel.s`
- the screenshots in `apps/rack_sentinel/evidence/`

---

## 0:00 – 0:25  Opening

**On screen:** title slide showing "RackSentinel · Team CoreX", then `fig_context.png`.

> Every server rack in a data centre lives inside two limits: how hot its air may get, and how
> much power its feed can carry. Cross either one and servers throttle, shut down, or burn out.
> We are Team CoreX, and we turned our RVBL-2 RISC-V chip into RackSentinel: a guardian that
> sits in the rack itself and protects it on its own.

## Part 1 — Technical (0:25 – 3:00)

**0:25 SoC architecture** (`fig_soc.png`, ~35 s)
> Our Stage 2 core runs RV32I, the Zmmul multiplier and our CRC-16 instruction. For Stage 3 we
> added three blocks: a GPIO controller, a UART, and a pad ring. The address decoder is the only
> block that knows the memory map: GPIO at F000_0000, UART at F100_0000. The firmware reaches
> both with ordinary loads and stores.

**1:00 ChipInventor canvas** (zoom along the peripheral side, ~40 s)
> This is the design as it sits on the ChipInventor canvas, with our IMEM_DATA_CENTER ROM. The
> decoder feeds GPIO and UART. GPIO's split output, output-enable and input signals go into
> GPIO_PADS. We built that block because the built-in Inout Pin treats all eight enables as one
> signal, which would drive every input pin to zero. GPIO_PADS gives each pin its own tristate.

**1:40 Peripheral design decisions** (Table 3 of the report, ~30 s)
> The UART is 8-N-1 at 115200 baud, a divisor of 217 at 25 MHz. As the Block Guide specifies,
> only the TRANSMIT bit starts a frame. The receiver synchronises the line, samples each bit at
> its centre, and drops any frame whose stop bit is low. GPIO inputs pass a two-flop
> synchronizer, and a pin in output mode holds its DATAIN value.

**2:10 Official firmware test** (`plat_testfw.png`, then `fig_wave.png`, ~30 s)
> Before writing any application code, we ran the organizer's test firmware unchanged. Its ROM
> matches their firmware.txt word for word. On the ChipInventor platform, P7 to P4 follow P3 to
> P0, and 0x30 comes back on TX.

**2:40 Firmware structure** (`fig_flow.png`, ~20 s)
> RackSentinel is one assembly file of 476 instructions. It waits for a four-byte packet,
> checks its CRC, dispatches on one of fourteen commands, replies, and updates the fans and the
> EPO. Between packets it keeps watching the reset button and the leak sensor.

## Part 2 — Application logic and the emulator (3:00 – 6:00)

**3:00 From ./emu to the processor** (`fig_context.png`, ~35 s)
> In a real rack, the inlet sensor and the power meter report every minute, and the data-centre
> management system sends commands. In the demo, the organizer's ./emu plays all of them over the
> UART. It also presses our reset button and floods our leak sensor through the input pins, and
> reads the fan, overload and emergency power-off pins. A packet is command, data and a CRC-16,
> sent least significant byte first.

**3:35 The chip's processing** (`rack_sentinel.s`: the `crcb` lines, the `mul` for V × I, then the `mulhu` block, ~40 s)
> Two crcb instructions check every packet; a corrupted one is rejected with 5A. The multiplier
> computes temperature, and power as volts times amps: a true variable product. For energy, the
> chip needs to divide by 300, but Zmmul has no divider. So we multiply by a reciprocal with
> mulhu and shift by 8. We checked that trick against real division for all four billion
> possible inputs, and it is exact for every one.

**4:15 Live runs** (terminal, ~1 min 30 s). Run each line from `CoreX/`, and pause on its `[ok]` lines:

```
apps/rack_sentinel/emu.sh -d 0xF0 -t4 0x33EB4620 -r1 0xA5 -o 0xA0 -i 0x01 -o 0xA0 -i 0x00 -t4 0xEC363C20 -r1 0xA5 -o 0x90 -i 0x01 -o 0x10 -i 0x00 -t4 0x13B00050 -r4 0x01003C41
apps/rack_sentinel/emu.sh -d 0xF0 -t4 0x2DBA3020 -r1 0xA5 -o 0x00 -t4 0x7D1F3520 -r1 0xA5 -o 0x80 -t4 0x4D7C3620 -r1 0xA5 -o 0x90 -i 0x01 -o 0x10 -i 0x00 -t4 0x13B00050 -r4 0x01003641
apps/rack_sentinel/emu.sh -d 0xF0 -i 0x02 -o 0x80 -i 0x00 -o 0x80 -i 0x01 -o 0x00 -i 0x00 -t4 0x13B00050 -r4 0x01000000
apps/rack_sentinel/emu.sh -d 0xF0 -t4 0x04FA6421 -r1 0xA5 -o 0x00 -t4 0x99128221 -r1 0xA5 -o 0x40 -t4 0x87E27D21 -r1 0xA5 -o 0x00 -t4 0x0029F045 -r1 0xA5 -t4 0x87E27D21 -r1 0xA5 -o 0x40
apps/rack_sentinel/emu.sh -d 0xF0 -t4 0x04FA6421 -r1 0xA5 -t4 0x04FA6421 -r1 0xA5 -t4 0x04FA6421 -r1 0xA5 -t4 0x20810051 -r4 0x000000E6
```
> **Run 3:** the rack reaches 35 °C, which is Critical. Fans go to maximum and the emergency
> power-off trips (A0). The operator presses reset, but the chip refuses (still A0) because the
> rack is still critical. At 30 °C the EPO is still latched (90); now the reset is accepted
> (10).
> **Run 4:** a cooling failure. The temperature jumps 2.5 °C in one minute, still in the normal
> range, but that rate means the cooling has failed, so the EPO trips at once (80).
> **Run 5:** water on the floor. With no command at all, the leak sensor trips the EPO (80). The
> floor dries, but the EPO stays latched until someone presses reset.
> **Run 6:** power. 20 A at 230 V is 4.6 kW, fine. 26 A is 6.0 kW, which is over 80% of the
> feed, so the overload alarm comes on (40). 25 A is fine at 230 V, but after the voltage rises
> to 240 V the same 25 A is an overload.
> **Run 7:** energy. Three minutes at 4.6 kW is 230 Wh, and the chip reports exactly E6, which
> is 230.
> This tool replays each ./emu line on our simulated chip with the same rules as the
> organizer's emulator. All eight demo lines pass, and all eight also passed on the ChipInventor
> platform.

**5:45 A timing detail we caught** (~15 s)
> Reading the emulator source, we found that every register access waits 50 milliseconds, so the
> bytes of a packet arrive 100 milliseconds apart. Our firmware waits up to one second for the
> next byte, and the testbench measures that margin.

## Part 3 — Pitch (6:00 – 7:30)

**On camera, standing, with `fig_context.png` behind you.**

> A data centre is only as reliable as its worst rack. When cooling fails, a rack goes from
> normal to critical in minutes, faster than a person watching a dashboard can react.
> RackSentinel reacts in the rack itself. It speeds up the fans as heat rises. It cuts power the
> moment the rack turns critical, the cooling fails, or water reaches the floor. It never lets a
> stuck button or a careless reset switch the power back on while the danger is still there.
>
> It also meters power and energy exactly, on a tiny chip with no divider, and it never acts on
> a corrupted command. Its thresholds come straight from the ASHRAE data-centre guideline, and
> the operator can tune them remotely; the chip refuses any setting that would put them out of
> order.
>
> Johor is one of the fastest-growing data-centre hubs in the region. Every one of those racks
> needs a guardian like this: small, open RISC-V, and verified. That means 380 checks, fifteen
> deliberately planted bugs all caught, and every emulator command proven before we ship it.
>
> RackSentinel: the rack that protects itself. Thank you.

---

**After recording:** upload to YouTube (unlisted is fine unless the platform says otherwise).
The rack report takes `VIDEO` and `GITHUB` from `Reports/Stage3/build_report.js`, because
`make_rack_report.py` builds from that file. Set the links there, then run
`python3 make_rack_report.py && npm run build` in `report/`.
