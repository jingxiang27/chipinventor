#!/usr/bin/env python3
"""Derive build_report.js (RackSentinel) from the flood report generator.

Sections 2 and 3 (hardware, official test) are shared with Reports/Stage3 word
for word; the title, key facts, sections 1, 4, 5.3-5.4 and 6 are replaced here,
and Table 5 is filled from ../emu_runs.txt so it always equals the verified
lines. Run, then `npm run build`:

    python3 make_rack_report.py && npm run build
"""
import json
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
FLOOD = HERE.parents[3] / "Reports" / "Stage3" / "build_report.js"
s = FLOOD.read_text()


def cut(start, end):
    a = s.index(start)
    b = s.index(end, a)
    return a, b


def replace_between(start, end, new):
    global s
    a, b = cut(start, end)
    s = s[:a] + new + s[b:]


def sub(old, new):
    global s
    assert old in s, old[:70]
    s = s.replace(old, new, 1)


def js(t):
    """A single-quoted JS string literal."""
    return json.dumps(t)[1:-1].replace("'", "\\'").join("''")


# ---------------------------------------------------------------- emu table
runs = []
name = None
for line in (HERE.parent / "emu_runs.txt").read_text().splitlines():
    if line.startswith("# R"):
        name = line[2:]
    elif line.startswith("./emu"):
        runs.append((name.split(" ", 1)[0], name.split(" ", 1)[1], line))
assert len(runs) == 8, runs
emu_rows = "\n".join(f"  [{js(r)}, {js(n)}, {js(l)}]," for r, n, l in runs)

# ---------------------------------------------------------------- title .. section 1
replace_between("// ---------------- title block", "// ---------------- 2", """// ---------------- title block
add(
  new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 0 },
    children: [new TextRun({ text: 'RackSentinel', font: FONT, size: 40, bold: true, color: INK })] }),
  new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 40 },
    children: [new TextRun({ text: 'A data-centre rack thermal and power guardian on the RVBL-2 RISC-V SoC with GPIO and UART', font: FONT, size: 24, color: CHAR })] }),
  new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 20 },
    children: runs(`ChampionCHIP eXperience Malaysia, Phase 3: Design Submission Report  |  **${TEAM}**`, { size: SMALL, color: SLATE }) }),
  new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 20 },
    children: runs(AUTHOR, { size: SMALL, color: SLATE }) }),
  new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 100 },
    border: { bottom: { style: BorderStyle.SINGLE, size: 8, color: MID, space: 4 } },
    children: runs(`Video: ${VIDEO}   |   Source, firmware and testbenches: ${GITHUB}`, { size: SMALL, color: CHAR }) }),
);
add(table([
  ['Item', 'Result', 'Item', 'Result'],
  ['SoC', 'RVBL-2 core (RV32I + Zmmul + Xicrc) with GPIO (8 pins) and UART (115200 8-N-1), 25 MHz',
   'Official test firmware', 'PASS on the ChipInventor platform: GPIO 0xA to 0xA, UART 0x30 to 0x30 (§3)'],
  ['Application firmware', '`rack_sentinel.s`: 476 instructions (1,904 B), 14 commands; CRC-16 with `crcb`; V x I with `mul`; Wh with `mulhu`; ECC-protected log',
   'Emulator (./emu)', '8 self-contained runs, each verified in simulation; platform: 8 batches, 94 checks, 0 failures (§4.5, §6)'],
  ['Team testbench', '`tb_soc_rack.v`: 14 scenarios, 380 checks, 0 failures; 15 of 15 deliberate firmware bugs caught (§6)',
   'Reproducibility', '`run_all_tests.sh`: 63 of 63 testbenches pass; firmware builds bit-identical with the organizer Makefile'],
], [0.14, 0.36, 0.14, 0.36], 'Key facts. Every number is produced by a script or testbench in the repository.', { firstColShade: true }));
add(table([
  ['Guide topic', 'Where it is answered', 'Evidence'],
  ['1 Project Overview', '§1, Figure 1', 'Goal, architecture, operation, workflow'],
  ['2 GPIO & UART Integration', '§2, Figures 2 to 4, Table 3', 'Integration design; ChipInventor block diagram (mandatory)'],
  ['3 Official Firmware Testbench', '§3, Figures 5 and 6', 'Platform log and waveform of the organizer firmware'],
  ['4 Application Definition', '§4, Tables 4 and 5', 'Context, input, processing, output, ./emu values'],
  ['5 Firmware Development', '§5, Figure 7', 'UART handling, CRC and Zmmul, GPIO control, EPO, ECC'],
  ['6, 7, 9 Validation, video, files', '§6, Figure 8; title; repository', 'Team testbench summary; links; binary + assembly'],
], [0.28, 0.30, 0.42], 'Where each Submission Guide requirement is answered (report: topics 1 to 5, PDF, at most 7 pages).', { firstColShade: true }));

// ---------------- 1
add(H1('1  Project Overview'));
add(lead('RackSentinel turns the RVBL-2 SoC into the guardian of one server rack in a **Johor data hall**. The chip receives the rack inlet temperature, the feed current and management commands over the UART, rejects any corrupted packet with the custom CRC-16 instruction, and computes temperature, power (V x I) and energy with the Zmmul multiplier. It speeds up the fans as the rack heats, raises an overload alarm, and cuts power with a latching **emergency power-off (EPO)** when the rack overheats, the cooling fails, or water reaches the floor. Cooling and power are the two failures that take a data centre down, and this chip reacts to both locally, without waiting for the management system.'));
add(P('**Architecture.** The Stage 2 multicycle core is reused; on the ChipInventor canvas it is joined by three new blocks: GPIO, UART and GPIO_PADS (a per-pin tristate ring). The only changed core block is the address decoder, which maps the two peripherals into the RVBL-2 memory map, so the firmware controls the pins and the serial line with ordinary `lw`/`sw` instructions. The hardware is the same for the official test firmware and for the application; only the instruction ROM changes (IMEM_TESTFW or IMEM_DATA_CENTER).'));
add(P('**General operation.** In the rack, the readings come from the inlet sensor and the PDU current transformer and the commands from the data-centre management system (DCIM). In the demonstration the organizer\\'s `./emu` plays both roles over the same UART, as a hardware-in-the-loop bench does, drives the reset button and leak sensor, and reads the fan, overload and EPO pins (Figure 1). We followed the Phase 3 workflow in order: GPIO and UART integration (§2), official firmware testbench (§3), application definition (§4), application firmware (§5), application testbench and emulator preview (§6 and §4.5).'));
add(figure('fig_context.png', 0.98, 'System context. `./emu` stands in for the DCIM and the rack sensors; the letters in brackets are the `./emu` options that drive or check each connection.'));

""")

# ---------------------------------------------------------------- canvas figures (section 2)
sub("const CI_DIAGRAM = 'canvas.png';", "const CI_DIAGRAM = 'canvas_rack.png';")
sub("the integrated SoC with the IMEM_FLOOD ROM, one colour per bus.", "the integrated SoC with the IMEM_DATA_CENTER ROM, one colour per bus.")
sub("16 blocks in all: the core, IMEM_FLOOD, DMEM,", "16 blocks in all: the core, IMEM_DATA_CENTER, DMEM,")
sub("add(figure('canvas_peripherals.png',", "add(figure('canvas_rack_peripherals.png',")
a = s.index("add(figure('canvas_rack_peripherals.png',")
b = s.index("\n", a)
s = s[:a] + "add(figure('canvas_rack_peripherals.png', 0.9, 'Close-up of Figure 3: GPIO drives GPIO_PADS (per-pin tristate) and the `pins_io[7:0]` pins; the UART connects to `rx_i` and `tx_o`.'));" + s[b:]
sub("The canvas is exported as `hdl.v`; the files the platform testbenches in §3 and §6 ran on are generated from that export by `make_paste_hdl.py` (the dropped `pins_io` connection restored, UART parameter checked, every block identical to the repository RTL).",
    "The canvas is exported as `hdl.v`. The platform tests in §3 and §6 ran on that export with the dropped `pins_io` connection restored (§6, residual issues); every block is identical to the repository RTL.")

# ---------------------------------------------------------------- section 4
replace_between("// ---------------- 4", "// ---------------- 5", f"""// ---------------- 4
add(H1('4  Application Definition'));
add(lead('The processor is the controller of one data-centre rack. **Input:** 4-byte commands and readings on the UART, an operator reset on P0 and a water-leak sensor on P1. **Processing:** CRC check, temperature class, thermal-runaway detection, power and energy metering, EPO latch logic, ECC logging and validated threshold updates. **Output:** fan boost on P4, fans at maximum on P5, an overload alarm on P6, the EPO on P7, and one reply per packet on the UART.'));
add(H2('4.1  System context'));
add(P('Johor has become one of the fastest-growing data-centre locations in the region, and every rack there must stay inside its thermal and electrical envelope. We use the ASHRAE thermal guideline for data-processing environments for the rack inlet: the recommended range ends at **27 °C**, the class A1 allowable maximum is **32 °C** and the class A2 allowable maximum is **35 °C**. These become the Warm, Hot and Critical classes. For power, the rack is fed by a 32 A, 230 V circuit and, following the common practice of loading a breaker to at most 80 % for a continuous load, the overload limit is **5.9 kW**.'));
add(H2('4.2  System input'));
add(P('Every command is one packet `[CMD][DATA][CRC_LO][CRC_HI]`. The CRC is CRC-16-CCITT (polynomial 0x1021, seed 0xFFFF, the CCSDS telecommand frame check) over CMD and DATA. P0 (operator reset) and P1 (leak sensor, 1 = water) are polled while the controller waits for a packet, so a leak trips the EPO even when the UART is silent.'));
add(table([
  ['CMD', 'Name', 'DATA', 'Reply', 'Effect'],
  ['0x20', 'TEMP', 'raw 1 to 254 (0.5 °C)', 'A5 / 3C', 'temperature x10 = 5 x raw (`mul`); class; runaway; EPO; ECC log'],
  ['0x21', 'CURRENT', 'raw 0 to 254 (0.2 A)', 'A5 / 3C', 'P = V x I (`mul`, 0.2 W units); overload; energy += P (one reading per minute)'],
  ['0x30 / 0x31', 'FETCH_LOG / FLIP_TEST', '0 oldest 4, 1 newest 4 / entry, 1 or 2 flips', '4 bytes / A5', 'ECC-decode the temperature log (correct, scrub, flag 0xFF) / fault injection'],
  ['0x40 to 0x43', 'STAGE_HIGH, SET_WARM, SET_HOT, SET_CRIT', 'high byte, then low byte', 'A5 / 3C', 'Remote threshold update, committed only if Warm < Hot < Critical'],
  ['0x44 to 0x46', 'SET_RISE, SET_VOLTAGE, SET_POWER_LIMIT', 'raw (0 = off) / 180 to 254 V / 1 to 254 x 100 W', 'A5 / 3C', 'Runaway limit (default 2.0 °C per reading), phase voltage (230 V), overload limit (5.9 kW)'],
  ['0x50 to 0x52', 'STATUS, ENERGY, COUNTERS', '0', '4 bytes', 'Flags, temperature, current, EPO trips / energy in Wh / CRC rejects and ECC counts'],
], [0.11, 0.21, 0.19, 0.10, 0.39], 'Command set. Replies: 0xA5 accepted, 0x5A bad CRC (nothing executed), 0x3C invalid.'));
add(H2('4.3  System processing and 4.4  system output'));
add(P('The firmware decides locally (details in §5). It verifies the CRC, converts the reading, and classifies it as the highest threshold reached (a reading exactly on a threshold takes the higher class). A rise of 2.0 °C or more in one reading is a **thermal runaway** (a cooling failure), even while the rack is still cool. The **EPO** trips on Critical, on a runaway, or on a leak, and it **latches**: an operator press on P0 clears it only when every cause is gone, and a held or stuck button never does. Power is V x I; the overload alarm follows the latest current reading. The outputs are **P4 fan boost (Warm), P5 fans at maximum (Hot or Critical), P6 overload and P7 EPO**, so the `./emu -o` values are 0x00, 0x10, 0x20 and 0xA0 (Critical: fans at maximum plus EPO), plus 0x40 for an overload and 0x80 while the EPO is latched. Every complete packet gets exactly one UART reply.'));
add(H2('4.5  Emulator values (./emu)'));
add(P('From the organizer\\'s emulator source: `-d 0xF0` marks P7 to P4 as chip outputs (the emulator checks them with `-o`) and P3 to P0 as chip inputs (driven with `-i`: 0x01 presses the reset button, 0x02 is a leak); `-t4 V` sends four bytes **least-significant byte first**; `-rN V` expects N reply bytes, the first one being the least significant. Each run resets the FPGA and returns at most 8 bytes. Every register access of `./emu` waits 50 ms, so the four bytes of one `-t4` reach the chip at least 100 ms apart; the firmware therefore waits up to 1.0 s for the next byte of a packet (§5.1). A packet reads `-t4 0x{{CRC}}{{DATA}}{{CMD}}`: 22.0 °C (raw 44 = 0x2C, CRC 0xFE07) is `-t4 0xFE072C20`. Table 5 lists the eight demonstration runs; each line was printed by the testbench only after it verified that run on the design (§6).'));
add(table([
  ['Run', 'Scenario', './emu command line (verified)'],
{emu_rows}
], [0.05, 0.25, 0.70], 'Emulator runs. Example readings: R3 STATUS 0x01003C41 = flags 0x41 (Warm, temperature received), raw 0x3C (30.0 °C), current 0, 1 EPO trip. R7 ENERGY 0x000000E6 = 230 Wh = 3 minutes at 4.6 kW.', {{ mono: [2] }}));

""")

# ---------------------------------------------------------------- section 5
sub("The firmware is one RV32I assembly file, `CoreX/firmware/flood_terminal.s` (572 lines, 406 instructions)",
    "The firmware is one RV32I assembly file, `CoreX/apps/rack_sentinel/rack_sentinel.s` (476 instructions)")
sub("produce the same 406 words. All state (thresholds, class, siren flags, counters, 8-entry log) lives in 25 words of DMEM at 0x1001_0000",
    "produce the same 476 words. All state (thresholds, class, EPO, voltage, limits, energy, counters, 8-entry log) lives in 30 words of DMEM at 0x1001_0000")
sub("checking the P0 button between polls.", "checking the P0 reset button and the P1 leak sensor between polls.")
a = s.index("add(H2('5.3  ")
b = s.index("// ---------------- 6")
s = s[:a] + """add(H2('5.3  Temperature, power and energy with Zmmul, and GPIO control'));
add(P('Three multiplications carry the application: `mul` converts a reading to 0.1 °C (5 x raw), computes **power = V x I** in 0.2 W units (a true variable-by-variable product, so the same 25 A is fine at 230 V but an overload at 240 V, run R6), and scales the limit (100 W units x 500). Energy grows by P at each one-minute CURRENT reading (0.2 W·min units, saturating at 0xFFFFFFFF). Zmmul has no divider, so **Wh = E / 300** is computed with `mulhu` by the reciprocal 0xDA740DA8 = ceil(2^40 / 300) and a shift of 8. We proved it exact for every 32-bit E by checking all 2^32 inputs. `update_outputs` builds the pin word and writes it to DATAOUT with one `sw`: P4 for Warm, P5 for Hot or Critical, P6 for an overload, P7 while the EPO is latched.'));
add(code([
  'lw    t0, ST_ENERGY(s11)   # E, 0.2 W-minutes',
  'li    t1, WH_RECIP         # 0xDA740DA8 = ceil(2^40 / 300)',
  'mulhu t0, t0, t1           # upper 32 bits of E x recip',
  'srli  s5, t0, WH_SHIFT     # >> 8  ->  Wh = floor(E / 300)',
]));
add(H2('5.4  Latching EPO, leak sensor, error-corrected log and thresholds'));
add(P('`check_inputs` runs between UART polls. A leak on P1 trips the EPO at once. A **new** press of P0 (edge-triggered) clears the EPO only if the class is below Critical, the latest reading was not a runaway and no leak is present; otherwise the press is ignored, exactly as a real EPO reset must behave. Each EPO trip is counted. The last 8 temperatures are stored as Hamming(12,8) codewords plus overall parity (SECDED) in DMEM; FETCH_LOG corrects and rewrites (scrubs) a single error and flags a double error as 0xFF, and FLIP_TEST injects faults to demonstrate it (run R8). Threshold updates need two commands (STAGE_HIGH, then SET_x) and are committed only if Warm < Hot < Critical still holds.'));

""" + s[b:]

# ---------------------------------------------------------------- section 6
a = s.index("// ---------------- 6")
b = s.index("// ============================================================ document")
s = s[:a] + """// ---------------- 6
add(H1('6  Custom Firmware Validation (summary)'));
add(P('`tb_soc_rack.v` drives only the chip pins, as `./emu` does, and checks every reply byte and pin value: 14 scenarios (boot, invalid commands, every ASHRAE boundary, EPO latch and reset rules, a held button, the leak sensor, thermal runaway, V x I overload at three voltages, energy including saturation, ECC single and double errors, threshold rules, framing and the inter-byte timeout), **380 checks, 0 failures**. To show the testbench can fail, `mutate.sh` plants 15 realistic bugs (for example: CRC check skipped, `>` instead of `>=`, reset accepted while Critical or while wet, a level-triggered reset, the leak ignored, the voltage ignored, no energy saturation, a wrong `mulhu` shift, the original 1,000-loop timeout); the testbench catches **all 15**. `tb_platform_rack.v` replays the eight emulator runs on the ChipInventor platform, one run per batch because the platform stops simulations after about 3 ms: all eight logs report 0 failures (94 checks; two are shown in Figure 8). `sim/emu_sim.py` replays any `./emu` line on the simulated chip with the option semantics of the organizer\\'s `emu.c`; all eight lines of `emu_runs.txt` pass. `CoreX/run_all_tests.sh` re-runs all 63 testbenches and checks that the ROM, the paste file, the platform testbench and `emu_runs.txt` are up to date.'));
add(figure('plat_rack_R3_R7.png', 0.78, 'Two of the eight `tb_platform_rack.v` batches on the ChipInventor platform: R3 (Critical, EPO latched, reset refused until it cools) and R7 (230 Wh by `mulhu`). Every batch ends with `0 failures`.'));
add(P('**Residual issues, reported rather than hidden.** (1) The ChipInventor export drops the connection from a custom block to an inout pin, so `patch_hdl_pins.py` restores `pins_io` in the exported `hdl.v`; the regression checks that the committed files match. (2) The timeout is sized for the 250 MHz FPGA, so in the 25 MHz simulation it lasts 10 s; the fragment test shortens the live loop counter instead of waiting, and the drop-and-resync code runs unchanged. The UART divisor must also be set for the FPGA clock (parameter `CLK_HZ`). (3) Energy assumes one CURRENT reading per minute; the controller does not time-stamp readings. (4) The RackSentinel canvas and the eight platform runs in Figure 8 still used the UART parameter `TX_ON_TXDATA_WRITE = 1` (a transmission also starts on a TXDATA write); the firmware always sets TRANSMIT after writing TXDATA, and the same eight runs pass locally with the specified value 0.'));

""" + s[b:]

s = s.replace("KelantanFloodLink", "RackSentinel")
leftover = [w for w in ("flood", "river", "Kelantan", "siren", "IMEM_FLOOD") if re.search(w, s, re.I)]
assert not leftover, leftover
(HERE / "build_report.js").write_text(s)
print("wrote build_report.js")
