# Team vote: KelantanFloodLink or RackSentinel?

Both run on **the same chip**, the RVBL-2 SoC with GPIO and UART; only the firmware ROM differs.
Both are **finished and verified**, so the vote is about the idea and the story.

## Option 1: KelantanFloodLink (flood station)

**The idea:** the controller of a river station at Sg. Kelantan di Air Mulih. It reads the river
level, raises the flood siren itself using JPS's official thresholds, and reports to
headquarters over a satellite link.

- **Strengths:** strong social impact and local relevance (Kelantan floods every monsoon), and
  real, official numbers.
- **Weaknesses:** the organizer listed a "river application" among their own examples, so other
  teams may pick the same theme, and some judges may find it less exciting.

## Option 2: RackSentinel (data-centre rack guardian)

**The idea:** the controller inside one rack of a Johor data hall. It watches the inlet
temperature and the power drawn. It speeds up the fans as the rack heats up, and cuts power (the
emergency power-off, EPO) if the rack overheats, the cooling fails, or water leaks onto the
floor. It also meters the energy used and reports to the data-centre management system.

- **Why it's relevant:** Johor is one of the fastest-growing data-centre hubs in the region.
  Cooling and power are the two things that take a data centre down.
- **What the chip does:** the temperature classes follow the ASHRAE data-centre guideline (27, 32
  and 35 °C). Power is computed as volts × amps with the multiply instruction. Energy in Wh uses a
  fast divide-by-multiply trick (`mulhu`), because the chip has no divide instruction. Commands
  are protected by our CRC instruction, the temperature log by error-correcting code, and
  thresholds can be changed remotely.
- **Safety behaviour:** like a real EPO, it latches. The operator can reset it only once the cause
  is gone, and a stuck button can never reset it.
- **Weaknesses:** less of a "save lives" story than floods; the numbers are industry guidelines,
  not one specific site.

## Demo comparison

| | Flood | Rack |
|---|---|---|
| `./emu` demo runs | 8 | 8 |
| Testbench checks | 289 | 380 |
| Planted bugs caught | 9 of 9 | 15 of 15 (target) |
| GPIO inputs used | 1 (acknowledge) | 2 (reset, leak sensor) |
| Zmmul used for | calibration (`mul`) | calibration, V × I (`mul`), Wh (`mulhu`) |
| Report ready | yes (7 pages) | needs sections 1, 4, 5, 6 rewritten (about half a day) |
| Canvas | IMEM_FLOOD | swap in IMEM_DATA_CENTER |

**Vote before recording the video.** Whichever wins, the other stays in the repository unused.
