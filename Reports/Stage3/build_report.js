// Builds the Stage 3 report (greyscale) as .docx; convert to PDF with LibreOffice.
//   node build_report.js && soffice --headless --convert-to pdf Stage3_Report.docx
// Fill in VIDEO and GITHUB below. The canvas screenshot is figures/canvas.png (overwrite it to update).
const fs = require('fs');
const path = require('path');
const {
  Document, Packer, Paragraph, TextRun, ImageRun, Table, TableRow, TableCell,
  AlignmentType, WidthType, BorderStyle, ShadingType, Header, Footer, PageNumber,
  LevelFormat, HeadingLevel, TabStopType, VerticalAlign,
} = require('docx');

// ------------------------------------------------------------ placeholders
const TEAM   = 'Team CoreX';
const AUTHOR = 'Law Hui Tan, Chia Jing Xiang, Ooi Chin Ming, Lee Wen Yi, Leow Jia Jun';
const VIDEO  = '[YouTube link]';
const GITHUB = '[GitHub link]';
const CI_DIAGRAM = 'canvas.png';

// ------------------------------------------------------------ greyscale palette
const INK = '000000', CHAR = '262626', SLATE = '595959', MID = '808080',
      LIGHT = 'D9D9D9', PALE = 'F2F2F2';
const FONT = 'Arial', MONO = 'Courier New';
const BODY = 19;        // half-points (9.5 pt)
const SMALL = 16;       // 8 pt
const PAGE_W = 11906, MARGIN = 907, CONTENT = PAGE_W - 2 * MARGIN;   // A4, 1.6 cm

const FIG = path.join(__dirname, 'figures');
let figNo = 0, tabNo = 0;

// **bold** and `code` inline markup
function runs(text, o = {}) {
  const out = [];
  for (const part of text.split(/(\*\*[^*]+\*\*|`[^`]+`)/)) {
    if (!part) continue;
    const base = { font: FONT, size: o.size || BODY, color: o.color || INK, bold: o.bold, italics: o.italics };
    if (part.startsWith('**')) out.push(new TextRun({ ...base, text: part.slice(2, -2), bold: true }));
    else if (part.startsWith('`')) out.push(new TextRun({ ...base, text: part.slice(1, -1), font: MONO, size: (o.size || BODY) - 1 }));
    else out.push(new TextRun({ ...base, text: part }));
  }
  return out;
}
const P = (t, o = {}) => new Paragraph({
  children: runs(t, o), alignment: o.align || AlignmentType.JUSTIFIED,
  spacing: { before: o.before ?? 0, after: o.after ?? 80, line: 252 }, keepNext: o.keepNext,
});
const lead = (t) => new Paragraph({
  children: [new TextRun({ text: 'In one paragraph. ', bold: true, font: FONT, size: BODY, color: CHAR }), ...runs(t)],
  alignment: AlignmentType.JUSTIFIED, spacing: { after: 80, line: 252 },
  shading: { type: ShadingType.CLEAR, fill: PALE, color: 'auto' },
  border: { left: { style: BorderStyle.SINGLE, size: 18, color: SLATE, space: 6 } },
  indent: { left: 120 },
});
const H1 = (t) => new Paragraph({
  heading: HeadingLevel.HEADING_1, keepNext: true,
  children: [new TextRun({ text: t, font: FONT, size: 26, bold: true, color: CHAR })],
  spacing: { before: 200, after: 80 },
  border: { bottom: { style: BorderStyle.SINGLE, size: 8, color: MID, space: 2 } },
});
const H2 = (t) => new Paragraph({
  heading: HeadingLevel.HEADING_2, keepNext: true,
  children: [new TextRun({ text: t, font: FONT, size: 21, bold: true, color: CHAR })],
  spacing: { before: 110, after: 50 },
});
const bullet = (t) => new Paragraph({
  children: runs(t), numbering: { reference: 'dots', level: 0 },
  alignment: AlignmentType.JUSTIFIED, spacing: { after: 30, line: 252 },
});
const code = (lines) => new Table({
  columnWidths: [CONTENT], width: { size: CONTENT, type: WidthType.DXA },
  borders: allBorders(LIGHT),
  rows: [new TableRow({ cantSplit: true, children: [new TableCell({
    width: { size: CONTENT, type: WidthType.DXA },
    shading: { type: ShadingType.CLEAR, fill: PALE, color: 'auto' },
    margins: { top: 50, bottom: 50, left: 110, right: 110 },
    children: lines.map((l) => new Paragraph({ spacing: { after: 0, line: 220 },
      children: [new TextRun({ text: l, font: MONO, size: 15, color: INK })] })),
  })] })],
});
function allBorders(c) {
  const b = { style: BorderStyle.SINGLE, size: 4, color: c };
  return { top: b, bottom: b, left: b, right: b, insideHorizontal: b, insideVertical: b };
}
function pngSize(file) {
  const b = fs.readFileSync(file);
  return { w: b.readUInt32BE(16), h: b.readUInt32BE(20) };
}
function figure(file, widthFrac, caption) {
  const f = path.join(FIG, file), { w, h } = pngSize(f);
  const wpx = Math.round((CONTENT / 1440) * 96 * widthFrac);
  figNo += 1;
  return [
    new Paragraph({ alignment: AlignmentType.CENTER, keepNext: true, spacing: { before: 60, after: 30 },
      children: [new ImageRun({ type: 'png', data: fs.readFileSync(f),
        transformation: { width: wpx, height: Math.round((wpx * h) / w) } })] }),
    new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 100 },
      children: [new TextRun({ text: `Figure ${figNo}. `, bold: true, font: FONT, size: SMALL, color: CHAR }),
        ...runs(caption, { size: SMALL, color: CHAR })] }),
  ];
}
function sideBySide(files, caption) {          // two images in one row, one caption
  figNo += 1;
  const half = Math.floor(CONTENT / 2);
  const cell = (file) => {
    const f = path.join(FIG, file), { w, h } = pngSize(f);
    const wpx = Math.round((half / 1440) * 96 * 0.97);
    return new TableCell({ width: { size: half, type: WidthType.DXA }, borders: noBorders(),
      verticalAlign: VerticalAlign.CENTER,
      children: [new Paragraph({ alignment: AlignmentType.CENTER, children: [new ImageRun({ type: 'png',
        data: fs.readFileSync(f), transformation: { width: wpx, height: Math.round((wpx * h) / w) } })] })] });
  };
  return [
    new Table({ columnWidths: [half, half], width: { size: half * 2, type: WidthType.DXA }, borders: noBorders(),
      rows: [new TableRow({ children: files.map(cell) })] }),
    new Paragraph({ alignment: AlignmentType.CENTER, spacing: { before: 30, after: 100 },
      children: [new TextRun({ text: `Figure ${figNo}. `, bold: true, font: FONT, size: SMALL, color: CHAR }),
        ...runs(caption, { size: SMALL, color: CHAR })] }),
  ];
}
function noBorders() {
  const n = { style: BorderStyle.NONE, size: 0, color: 'FFFFFF' };
  return { top: n, bottom: n, left: n, right: n, insideHorizontal: n, insideVertical: n };
}
// rows[0] is the header row; widths are fractions of the content width
function table(rows, widths, caption, o = {}) {
  tabNo += 1;
  const cols = widths.map((f) => Math.round(f * CONTENT));
  cols[cols.length - 1] = CONTENT - cols.slice(0, -1).reduce((a, b) => a + b, 0);
  const size = o.size || SMALL;
  const t = new Table({
    columnWidths: cols, width: { size: CONTENT, type: WidthType.DXA }, borders: allBorders(MID),
    rows: rows.map((r, i) => new TableRow({ tableHeader: i === 0, cantSplit: true, children: r.map((c, j) =>
      new TableCell({ width: { size: cols[j], type: WidthType.DXA },
        shading: { type: ShadingType.CLEAR, fill: i === 0 ? LIGHT : (o.firstColShade && j === 0 ? PALE : 'FFFFFF'), color: 'auto' },
        margins: { top: 25, bottom: 25, left: 70, right: 70 },
        children: String(c).split('\n').map((line) => new Paragraph({ spacing: { after: 0, line: 228 },
          children: (o.mono && o.mono.includes(j) && i > 0)
            ? [new TextRun({ text: line, font: MONO, size: size - 2, color: INK })]
            : runs(line, { size, bold: i === 0 }) })) })) })),
  });
  const cap = new Paragraph({ keepNext: true, spacing: { before: 60, after: 40 },
    children: [new TextRun({ text: `Table ${tabNo}. `, bold: true, font: FONT, size: SMALL, color: CHAR }),
      ...runs(caption, { size: SMALL, color: CHAR })] });
  return [cap, t, new Paragraph({ spacing: { after: 60 }, children: [] })];
}

// ============================================================ content
const body = [];
const add = (...xs) => xs.flat().forEach((x) => body.push(x));

// ---------------- title block
add(
  new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 0 },
    children: [new TextRun({ text: 'KelantanFloodLink', font: FONT, size: 40, bold: true, color: INK })] }),
  new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 40 },
    children: [new TextRun({ text: 'A flood-telemetry terminal on the RVBL-2 RISC-V SoC with GPIO and UART', font: FONT, size: 24, color: CHAR })] }),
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
  ['Application firmware', '`flood_terminal.s`: 406 instructions (1,624 B), 9 commands, CRC-16 with `crcb`, calibration with `mul`, ECC-protected log',
   'Emulator (./emu)', '8 self-contained runs, each verified in simulation; platform re-run: 86 checks, 0 failures (§4.5)'],
  ['Team testbench', '`tb_soc_flood.v`: 13 scenarios, 289 checks, 0 failures; 9 of 9 deliberate firmware bugs caught (§6)',
   'Reproducibility', '`run_all_tests.sh`: 60 of 60 testbenches pass; firmware builds bit-identical with the organizer Makefile'],
], [0.14, 0.36, 0.14, 0.36], 'Key facts. Every number is produced by a script or testbench in the repository.', { firstColShade: true }));
add(table([
  ['Guide topic', 'Where it is answered', 'Evidence'],
  ['1 Project Overview', '§1, Figure 1', 'Goal, architecture, operation, workflow'],
  ['2 GPIO & UART Integration', '§2, Figures 2 to 4, Table 3', 'Integration design; ChipInventor block diagram (mandatory)'],
  ['3 Official Firmware Testbench', '§3, Figures 5 and 6', 'Platform log and waveform of the organizer firmware'],
  ['4 Application Definition', '§4, Tables 4 and 5', 'Context, input, processing, output, ./emu values'],
  ['5 Firmware Development', '§5, Figure 7', 'UART handling, CRC and Zmmul, GPIO control, ECC'],
  ['6, 7, 9 Validation, video, files', '§6, Figure 8; title; repository', 'Team testbench summary; links; binary + assembly'],
], [0.28, 0.30, 0.42], 'Where each Submission Guide requirement is answered (report: topics 1 to 5, PDF, at most 7 pages).', { firstColShade: true }));

// ---------------- 1
add(H1('1  Project Overview'));
add(lead('KelantanFloodLink turns the RVBL-2 SoC into the controller of a remote river station at **Sungai Kelantan di Air Mulih** (Pasir Mas, Kelantan). The chip receives river-level readings and headquarters commands over the UART, rejects any corrupted packet with the custom CRC-16 instruction, converts the reading to centimetres with the Zmmul multiplier, classifies it against the station\'s official JPS thresholds, and drives the Alert, Warning and Danger lamps and a siren on the GPIO pins. It keeps an error-corrected log for headquarters to collect later. The alarm is decided on the chip, because a flood cannot wait for the next satellite pass.'));
add(P('**Architecture.** The Stage 2 multicycle core is reused; on the ChipInventor canvas it is joined by three new blocks: GPIO, UART and GPIO_PADS (a per-pin tristate ring). The only changed core block is the address decoder, which maps the two peripherals into the RVBL-2 memory map, so the firmware controls the pins and the serial line with ordinary `lw`/`sw` instructions. The hardware is the same for the official test firmware and for the application; only the instruction ROM changes (IMEM_TESTFW or IMEM_FLOOD).'));
add(P('**General operation.** In the field, the level comes from the station gauge and the commands from a satellite modem. In the demonstration, the organizer\'s `./emu` plays both roles over the same UART, as a hardware-in-the-loop bench does, and reads the lamp and siren pins (Figure 1). We followed the Phase 3 workflow in order: GPIO and UART integration (§2), official firmware testbench (§3), application definition (§4), application firmware (§5), application testbench and emulator preview (§6 and §4.5).'));
add(figure('fig_context.png', 0.98, 'System context. `./emu` stands in for headquarters and the gauge; the letters in brackets are the `./emu` options that drive or check each connection.'));

// ---------------- 2
add(H1('2  GPIO & UART Integration (System Architecture)'));
add(P('Both peripherals are bus slaves behind the address decoder (Figure 2). The decoder selects a peripheral from the upper address bits and passes the bus signals to it; each peripheral decodes only its word offset (address bits 11:2), as the Block Guide requires, so the two lower address bits are ignored. Read data from IMEM, DMEM, GPIO and UART is steered back to the core by the same decoder.'));
add(figure('fig_soc.png', 0.92, 'SoC integration. The tristate lives only in GPIO_PADS at the top level; GPIO itself has split output, output-enable and input signals.'));
add(table([
  ['Block', 'Base address', 'Registers (offset)', 'Design decisions'],
  ['GPIO', '0xF000_0000', 'DATAOUT (0x0), DATAIN (0x4), DATADIR (0x8)', 'Reset: all pins inputs, nothing driven. Pins pass a 2-flop synchronizer before DATAIN. In output mode a pin\'s DATAIN bit holds its last input value (Guide §1.3.1: the input buffer is isolated).'],
  ['GPIO_PADS', 'none (top level)', 'none', 'One enable per pin: `pins_io[i] = oe[i] ? out[i] : 1\'bz`. The built-in Inout Pin block treats an 8-bit enable as one condition and would drive every input pin to 0.'],
  ['UART', '0xF100_0000', 'TXDATA (0x0), RXDATA (0x4), CONTROL (0x8): TRANSMIT bit 0, RXDONE bit 1, TXDONE bit 2', '8-N-1, divisor 25 MHz / 115200 = 217 (0.01 % baud error). Only TRANSMIT starts a frame (writing TXDATA only loads it); TRANSMIT self-clears. TXDONE reads 1 when idle. RX: synchronized, start bit re-checked at half a bit, each bit sampled once at its centre (no oversampling), frame dropped if the stop bit is low. RXDONE is cleared by writing 0; a byte arriving in the same cycle wins.'],
], [0.11, 0.13, 0.25, 0.51], 'Peripheral integration, from the Block Guide Stage 3 register maps.'));
add(P('**Block diagram generated in ChipInventor (mandatory).** Figure 3 is the final design as entered on the canvas, and Figure 4 enlarges its peripheral side: 16 blocks in all: the core, IMEM_FLOOD, DMEM, GPIO, GPIO_PADS and UART, with coloured wires per bus. The canvas is exported as `hdl.v`; the files the platform testbenches in §3 and §6 ran on are generated from that export by `make_paste_hdl.py` (the dropped `pins_io` connection restored, UART parameter checked, every block identical to the repository RTL).'));
add(figure(CI_DIAGRAM, 1.0, 'Block diagram generated in ChipInventor: the integrated SoC with the IMEM_FLOOD ROM, one colour per bus.'));
add(figure('canvas_peripherals.png', 0.9, 'Close-up of Figure 3: GPIO drives GPIO_PADS (per-pin tristate) and the `pins_io[7:0]` pins; the UART, with `TX_ON_TXDATA_WRITE = 0`, connects to `rx_i` and `tx_o`.'));

// ---------------- 3
add(H1('3  Official Firmware Testbench'));
add(P('We ran the organizer\'s **RVBL-GPIO-UART-Test-Firmware** unchanged. It sets P7 to P4 as outputs, copies P3 to P0 to P7 to P4, waits for a UART byte and echoes it. Its ROM (IMEM_TESTFW) was compared word by word with the organizer\'s `firmware.txt`: all 21 words are identical (`check_rom.py`). The testbench `tb_official_testfw.v` follows the firmware README\'s testbench requirements: 0xA is applied to P3 to P0 from reset, P7 to P4 must show 0xA, 0x30 is sent on RX and 0x30 must return on TX, and every wait has a timeout that fails with a message. A second round (0x5, then 0x55) shows the documented ordering: the new GPIO value is read only after the next echo.'));
add(P('**Result on the ChipInventor platform (Figure 5): every check passes**, and the run finishes at 0.77 ms of simulated time. The equivalent emulator line is `./emu -d 0xF0 -i 0x0A -o 0xA0 -t1 0x30 -r1 0x30`.'));
add(figure('plat_testfw.png', 0.62, 'Simulation log of `tb_official_testfw.v` on the integrated design, run on the ChipInventor platform.'));
add(figure('fig_wave.png', 1.0, 'Waveform of the same testbench (VCD from the identical design, drawn by `figures/wave.py`). P7-P4 follows P3-P0 = 0xA; byte 0x30 on rx is echoed on tx; P3-P0 = 0x5 reaches P7-P4 only after the 0x55 echo.'));

// ---------------- 4
add(H1('4  Application Definition'));
add(lead('The processor is the controller of an unattended river-level station. **Input:** 4-byte commands on the UART and an acknowledge button on P0. **Processing:** CRC check, calibration, flood classification, rapid-rise detection, siren logic, ECC logging and validated threshold updates. **Output:** one-hot class lamps on P4 to P6, a siren on P7, and one reply per packet on the UART.'));
add(H2('4.1  System context'));
add(P('JPS Malaysia\'s Public InfoBanjir network publishes real-time levels from about 200 telemetry stations and classifies each river station as Normal, Alert, Warning or Danger. Many river sites have no reliable cellular coverage; satellite IoT terminals are the established alternative. Our terminal uses the official thresholds of the Air Mulih station (read from InfoBanjir on 25 September 2026): **Normal 4.00 m, Alert 9.00 m, Warning 9.82 m, Danger 10.65 m**; the level that day was 3.40 m.'));
add(H2('4.2  System input'));
add(P('Every command is one packet `[CMD][DATA][CRC_LO][CRC_HI]`. The CRC is CRC-16-CCITT (polynomial 0x1021, seed 0xFFFF, the CCSDS telecommand frame check) over CMD and DATA. The acknowledge button on P0 is polled while the terminal waits for a packet.'));
add(table([
  ['CMD', 'Name', 'DATA', 'Reply', 'Effect'],
  ['0x20', 'READING', 'raw level 1 to 254', 'A5 (3C if 0 or 255)', 'level_cm = 200 + 5 x raw (2.05 m to 14.70 m in 5 cm steps); classify, log, drive pins'],
  ['0x30', 'FETCH_LOG', '0 oldest 4, 1 newest 4', '4 bytes', 'ECC-decode four log entries, repair single errors, flag double errors as 0xFF'],
  ['0x31', 'FLIP_TEST', 'entry, 1 or 2 flips', 'A5', 'Fault injection into a stored log word (validates the ECC)'],
  ['0x40 to 0x43', 'STAGE_HIGH, SET_ALERT, SET_WARNING, SET_DANGER', 'high byte, then low byte', 'A5 / 3C', 'Remote threshold update, committed only if Alert < Warning < Danger'],
  ['0x44', 'SET_RISE', 'raw units, 0 = off', 'A5', 'Rapid-rise limit (default 10 = 0.50 m per reading)'],
  ['0x50', 'STATUS', '0', '4 bytes', 'Flags (class, above normal, siren, silenced, rapid, stage pending), last raw, CRC rejects, ECC counters'],
], [0.09, 0.19, 0.16, 0.13, 0.43], 'Command set. Replies: 0xA5 accepted, 0x5A bad CRC (nothing executed), 0x3C invalid.'));
add(H2('4.3  System processing and 4.4  system output'));
add(P('The firmware decides locally (details in §5): it verifies the CRC, calibrates the reading, and classifies it as the highest threshold reached (a reading exactly on a threshold takes the higher class). The siren sounds in Danger, or on a rapid rise even below Alert (a flash flood). The first press of P0 silences it; the siren re-arms if the class rises again, and clears when the danger passes. The lamps are one-hot on **P4 Alert, P5 Warning, P6 Danger**, and **P7 is the siren**, so the `./emu -o` values are 0x00, 0x10, 0x20, 0x40, plus 0x80 while the siren sounds. Every complete packet gets exactly one UART reply.'));
add(H2('4.5  Emulator values (./emu)'));
add(P('From the organizer\'s emulator source: `-d 0xF0` marks P7 to P4 as chip outputs (the emulator checks them with `-o`) and P3 to P0 as chip inputs (driven with `-i`); `-t4 V` sends four bytes **least-significant byte first**; `-rN V` expects N reply bytes, the first one being the least significant. Each run resets the FPGA and returns at most 8 bytes. Every register access of `./emu` waits 50 ms, so the four bytes of one `-t4` reach the chip at least 100 ms apart; the firmware therefore waits up to 1.0 s for the next byte of a packet (§5.1). A packet therefore reads `-t4 0x{CRC}{DATA}{CMD}`: the 3.40 m reading (raw 28 = 0x1C, CRC 0xC854) is `-t4 0xC8541C20`. Table 5 lists the eight demonstration runs; each line was printed by the testbench only after it verified that run on the design (§6).'));
add(table([
  ['Run', 'Scenario', './emu command line (verified)'],
  ['R1', 'Normal river 3.40 m, then STATUS', './emu -d 0xF0 -t4 0xC8541C20 -r1 0xA5 -o 0x00 -t4 0x13B00050 -r4 0x00001C40'],
  ['R2', 'Rising river: Normal, Alert, Warning', './emu -d 0xF0 -t4 0xDC070044 -r1 0xA5 -t4 0x3B0A8B20 -r1 0xA5 -o 0x00 -t4 0x4BED8C20 -r1 0xA5 -o 0x10 -t4 0x49FD9D20 -r1 0xA5 -o 0x20'],
  ['R3', 'Danger 10.65 m, siren, acknowledge on P0', './emu -d 0xF0 -t4 0xDC070044 -r1 0xA5 -t4 0x7FAEAD20 -r1 0xA5 -o 0xC0 -i 0x01 -o 0x40 -i 0x00 -t4 0x13B00050 -r4 0x0000AD57'],
  ['R4', 'Flash flood: siren on a rapid rise, before Alert', './emu -d 0xF0 -t4 0xC8541C20 -r1 0xA5 -o 0x00 -t4 0xFE072C20 -r1 0xA5 -o 0x80 -t4 0xEE262D20 -r1 0xA5 -o 0x00'],
  ['R5', 'Corrupted command rejected, good one accepted', './emu -d 0xF0 -t4 0xC8551C20 -r1 0x5A -o 0x00 -t4 0xC8541C20 -r1 0xA5 -o 0x00 -t4 0x13B00050 -r4 0x00011C40'],
  ['R6', 'ECC: single bit flip corrected', './emu -d 0xF0 -t4 0xAA820B20 -r1 0xA5 -t4 0xDA650C20 -r1 0xA5 -t4 0xCA440D20 -r1 0xA5 -t4 0x4B6D0631 -r1 0xA5 -t4 0x08BB0130 -r4 0x0D0C0B00'],
  ['R7', 'ECC: double bit flip detected (0xFF)', './emu -d 0xF0 -t4 0xAA820B20 -r1 0xA5 -t4 0xDA650C20 -r1 0xA5 -t4 0xCA440D20 -r1 0xA5 -t4 0xCA650E31 -r1 0xA5 -t4 0x08BB0130 -r4 0x0DFF0B00'],
  ['R8', 'Remote threshold update from HQ', './emu -d 0xF0 -t4 0x20A00340 -r1 0xA5 -t4 0x07902041 -r1 0xA5 -t4 0xE4767820 -r1 0xA5 -o 0x10 -t4 0x50470440 -r1 0xA5 -t4 0xAABA4C41 -r1 0x3C'],
], [0.05, 0.25, 0.70], 'Emulator runs. Example readings: R3 STATUS 0x0000AD57 = flags 0x57 (Danger, above normal, silenced, reading received) and raw 0xAD (10.65 m). R8 sets Alert to 0x0320 = 8.00 m, then refuses Alert 11.00 m because it would exceed Warning.', { mono: [2] }));

// ---------------- 5
add(H1('5  Firmware Development and Processing'));
add(P('The firmware is one RV32I assembly file, `CoreX/firmware/flood_terminal.s` (572 lines, 406 instructions), built with the organizer\'s RVBL-Firmware-Builder (`-march=rv32i_zmmul`); `crcb` is emitted with `.insn` because the assembler does not know the custom opcode. The organizer Makefile, our GNU Makefile and our own assembler produce the same 406 words. All state (thresholds, class, siren flags, counters, 8-entry log) lives in 25 words of DMEM at 0x1001_0000, cleared at boot. Figure 7 shows the control flow.'));
add(figure('fig_flow.png', 0.98, 'Firmware control flow. Every complete packet produces exactly one reply; a timed-out fragment produces none.'));
add(H2('5.1  UART handling'));
add(P('`rx_byte_wait` polls CONTROL.RXDONE for the command byte with no time limit, checking the P0 button between polls. `rx_byte_timeout` reads DATA, CRC_LO and CRC_HI with a limit of 12,500,992 polling loops of 20 cycles, which is 1.0 s on the 250 MHz FPGA, ten times the 100 ms that `./emu` leaves between bytes (measured by the testbench from the live loop counter); if a byte does not arrive, the fragment is dropped silently and the next byte starts a new packet, so a lost byte can never shift the packet boundary for good. Each byte clears RXDONE by writing 0 before reading RXDATA. `tx_byte` waits for TXDONE, writes TXDATA, then sets TRANSMIT by read-modify-write, exactly as the organizer\'s firmware does.'));
add(code([
  'rx_byte_timeout:  li t1, RX_TIMEOUT_LOOPS          tx_byte: lw   t0, UART_CONTROL(s1)',
  '_rxt_loop:        lw t0, UART_CONTROL(s1)                   andi t0, t0, UART_TXDONE',
  '                  andi t0, t0, UART_RXDONE                  beqz t0, tx_byte',
  '                  bnez t0, _rxt_got                         sw   a0, UART_TXDATA(s1)',
  '                  addi t1, t1, -1                           lw   t0, UART_CONTROL(s1)',
  '                  bnez t1, _rxt_loop                        ori  t0, t0, UART_TRANSMIT',
  '                  li a1, 0          # timeout               sw   t0, UART_CONTROL(s1)',
  '                  ret                                       ret',
]));
add(H2('5.2  CRC with the Xicrc instruction'));
add(P('The received CRC is assembled from CRC_LO and CRC_HI (`slli`/`or`), and the chip recomputes it with two `crcb` instructions, one per byte, starting from 0xFFFF. A mismatch replies 0x5A, increments a saturating reject counter and executes nothing. We checked `crcb` against the standard check value (0x29B1 over "123456789"). A CRC was chosen over a simple checksum by exhaustive test over every 1-, 2- and 3-bit error in a packet (5,488 cases): the CRC misses none, an 8-bit XOR checksum misses 48.'));
add(code([
  'li   t0, 0xFFFF',
  'crcb t0, s2, t0          # s2 = CMD      (.insn r 0x33, 0, 0x40, rd, rs1, rs2)',
  'crcb t0, s3, t0          # s3 = DATA',
  'bne  t0, s4, cmd_badcrc  # s4 = CRC_HI:CRC_LO received',
]));
add(H2('5.3  Calibration with Zmmul, classification and GPIO control'));
add(P('A reading is converted with the multiplier: `li t0, 5`, `mul t1, s3, t0`, `addi t1, t1, 200` gives the level in centimetres (raw 140 = 9.00 m, raw 173 = 10.65 m). Raw 0 and 255 are reserved and rejected. Classification compares the level with the three thresholds held in DMEM (`blt` chain, so a reading on a threshold takes the higher class). Rapid rise is `raw - previous raw >= limit`; a falling river never counts. `update_outputs` builds the pin word and writes it with one `sw` to DATAOUT: the lamp bit is `1 << (3 + class)` (none for Normal) and bit 7 is set when the siren is requested (Danger or rapid rise) and not silenced. `check_button` acts only on a new press of P0 (edge-triggered), so a stuck button cannot silence future alarms.'));
add(H2('5.4  Error-corrected log and validated threshold updates'));
add(P('Each reading is stored as a 13-bit Hamming(12,8) codeword plus overall parity (SECDED) in its own DMEM word, in an 8-entry circular log. FETCH_LOG decodes each word: a single error is corrected, returned and written back corrected (scrubbing, counted once); a double error returns 0xFF and is counted as uncorrectable. FLIP_TEST injects one or two bit flips so this path can be demonstrated (runs R6 and R7). Threshold updates need two commands (STAGE_HIGH, then SET_x with the low byte); the candidate is committed only if Alert < Warning < Danger still holds, otherwise the reply is 0x3C and nothing changes.'));

// ---------------- 6
add(H1('6  Custom Firmware Validation (summary)'));
add(P('`tb_soc_flood.v` drives only the chip pins, as `./emu` does, and checks every reply byte and pin value: 13 scenarios (boot, boundaries at every threshold, siren acknowledge and re-arm, bad CRC, invalid commands, log order, ECC single and double errors, threshold rules, rapid rise, timeout resynchronisation), **289 checks, 0 failures**. To show the testbench can fail, `mutate_flood.sh` plants nine realistic bugs (CRC check skipped, `>` instead of `>=`, no scrubbing, wrong calibration, no timeout, the original 1,000-loop timeout, and three more); the testbench catches **all 9**. `tb_platform_flood.v` replays the eight emulator runs on the ChipInventor platform in six batches, because the platform stops simulations after about 3 ms; all six logs report 0 failures (86 checks), and the screenshots are in `CoreX/simulation_log/Stage_3/`. `sim/emu_sim.py` replays any `./emu` command line on the simulated chip with the option semantics of the organizer\'s `emu.c` (at most 8 captured reply bytes, stop at the first error); all eight lines of `emu_runs.txt` pass. `CoreX/run_all_tests.sh` re-runs all 60 testbenches, both assemblers and the ROM comparisons, and checks that `emu_runs.txt` holds exactly the lines the testbench verified.'));
add(figure('plat_flood_R1R2_R6.png', 0.78, 'Two of the six `tb_platform_flood.v` batches on the ChipInventor platform (runs R1 and R2; run R6). Every batch ends with `0 failures`.'));
add(P('**Residual issues, reported rather than hidden.** (1) The ChipInventor export drops the connection from a custom block to an inout pin, so `patch_hdl_pins.py` restores `pins_io` in the exported `hdl.v`; the regression checks that the committed files match. (2) The timeout is sized for the 250 MHz FPGA, so in the 25 MHz simulation it lasts 10 s; the fragment test shortens the live loop counter instead of waiting, and the drop-and-resync code runs unchanged. The UART divisor must also be set for the FPGA clock (parameter `CLK_HZ`). (3) Readings are assumed to arrive at a fixed interval; the terminal does not time-stamp them.'));

// ============================================================ document
const doc = new Document({
  creator: AUTHOR, title: 'KelantanFloodLink: Phase 3 Report',
  styles: { default: { document: { run: { font: FONT, size: BODY, color: INK } } } },
  numbering: { config: [{ reference: 'dots', levels: [{ level: 0, format: LevelFormat.BULLET, text: '•',
    alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 300, hanging: 200 } } } }] }] },
  sections: [{
    properties: { page: { size: { width: PAGE_W, height: 16838 },
      margin: { top: 850, bottom: 800, left: MARGIN, right: MARGIN, header: 400, footer: 400 } } },
    headers: { default: new Header({ children: [new Paragraph({
      tabStops: [{ type: TabStopType.RIGHT, position: CONTENT }],
      border: { bottom: { style: BorderStyle.SINGLE, size: 4, color: MID, space: 2 } },
      children: [new TextRun({ text: 'KelantanFloodLink  |  RVBL-2 SoC with GPIO and UART', font: FONT, size: 15, color: SLATE }),
        new TextRun({ text: '\tChampionCHIP eXperience Malaysia, Phase 3', font: FONT, size: 15, color: SLATE })] })] }) },
    footers: { default: new Footer({ children: [new Paragraph({ alignment: AlignmentType.CENTER,
      children: [new TextRun({ children: ['Page ', PageNumber.CURRENT, ' of ', PageNumber.TOTAL_PAGES], font: FONT, size: 15, color: SLATE })] })] }) },
    children: body,
  }],
});
Packer.toBuffer(doc).then((b) => {
  fs.writeFileSync(path.join(__dirname, 'Stage3_Report.docx'), b);
  console.log('wrote Stage3_Report.docx');
});
