# KelantanFloodLink Flood Terminal — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the flood-telemetry-terminal firmware for the RVBL-2 SoC with a self-checking testbench that prints the proven `./emu` lines, and ship ready-to-paste ChipInventor `hdl.v` files so the user never rewires the canvas.

**Architecture:** One RV32I+Zmmul+Xicrc assembly program (`CoreX/firmware/flood_terminal.s`) assembled by `sim/rv32_asm.py` into the ROM `modules/imem/IMEM_FLOOD.v`, cross-checked bit-for-bit against the GNU RISC-V toolchain. Behaviour is verified end-to-end on the whole SoC through its pins only (`testbench/soc/tb_soc_flood.v`). A generator (`sim/make_paste_hdl.py`) turns the canvas export into complete, correct `hdl.v` files (pins patched, UART parameter fixed, blocks synced to local RTL, chosen ROM).

**Tech Stack:** Verilog (Icarus `iverilog -g2012`), RISC-V assembly, Python 3, bash (`run_all_tests.sh`), GNU RISC-V toolchain at `~/opt/riscv`.

**Spec:** `docs/superpowers/specs/2026-09-25-flood-terminal-design.md`

## Global Constraints

- **No hardware changes** to the graded SoC (`CoreX/modules/**` RTL stays as is). Firmware only.
- Clock 25 MHz, UART 115200 8-N-1, divisor 217; IMEM base `0x0040_0000`; DMEM base `0x1001_0000`.
- UART is **TRANSMIT-only**: send = write TXDATA, then `CONTROL |= TRANSMIT` (read-modify-write).
- `DATADIR |= 0xF0` (P3–P0 inputs, P7–P4 outputs).
- Packet `[CMD][DATA][CRC_HI][CRC_LO]`, CRC-16-CCITT poly `0x1021`, init `0xFFFF` over `[CMD, DATA]`, computed with `CRCB` (`crcb rd, data, state`).
- Replies: `0xA5` accepted, `0x5A` bad CRC, `0x3C` invalid; FETCH_LOG/STATUS reply with data.
- Thresholds default Alert 900 / Warning 982 / Danger 1065 cm; `level_cm = 200 + raw × 5`; raw valid 1–254.
- Every task ends with `cd CoreX && ./run_all_tests.sh` green (except where a step says a test is expected red) and a commit ending with the session's attribution lines.
- Assembler constraint: `rv32_asm.py` has no numeric local labels and no expressions in operands — use named labels and literal/`.equ` values.

## Review Focus

- **A stuck or held acknowledge button must not silence future alarms.** Expected: acknowledge is **edge-triggered** (a new press), so a held button cannot swallow a re-armed siren. (Clarifies spec §8.5 "when P0 = 1".) Test: Task 5, S5c.
- **Equal thresholds** (e.g. Warning set equal to Danger) must be rejected — the order is strict `<`. Test: Task 7, S11.
- **A falling river** (negative rise) must never count as a rapid rise. Test: Task 4, S12.
- **Range edges**: raw 1 (2.05 m) and raw 254 (14.70 m) must be accepted and classified; 0 and 255 rejected. Test: Task 4, S3/S7.
- **A byte gap inside a packet shorter than 4 byte-times** must not trigger the resync timeout. Test: Task 3, S13b.

---

## File Structure

| File | Responsibility |
|---|---|
| `.gitignore` (repo root) | Keep the 700 MB class videos out of git |
| `CoreX/sim/make_paste_hdl.py` (new) | Canvas export → ready-to-paste `hdl.v` per ROM (replaces `canvas_variants.py`) |
| `CoreX/chipinventor/hdl_<rom>.v` + `README.md` (new) | Files the user pastes into ChipInventor, and which testbench goes with each |
| `hdl_stage3.v` (modified) | Becomes the corrected, pasteable design (echo ROM) |
| `CoreX/sim/rv32_asm.py` (modified) | + `mul*`, `crcb/crch/crcw`, `sll/srl/sra/slt/sltu`, `ret/beqz/bnez`, `.macro` skipping |
| `CoreX/firmware/flood_terminal.s` (new) | The application |
| `CoreX/modules/imem/IMEM_FLOOD.v` (generated) | Its ROM |
| `CoreX/testbench/soc/tb_soc_flood.v` (new) | Self-checking system test, prints `./emu` lines |
| `CoreX/testbench/platform/tb_platform_flood.v` (new) | Same behaviour, small waveform, for the ChipInventor platform |
| `CoreX/firmware/Makefile`, `CoreX/sim/check_rom.py` (new) | Official GNU build (assembly → .bin/.dump) + bit-exact check against the ROMs |
| `CoreX/run_all_tests.sh` (modified) | Runs everything, incl. paste files |
| `STAGE3_PLAN.md` (modified) | Progress log |

---

### Task 0: Commit the plan; keep videos out of git

**Files:** Create/modify `.gitignore` (repo root); add this plan.

- [ ] **Step 1: Ignore the class videos**

```bash
cd /home/chiajingxiang/Documents/ChipInventor/core_top_reference
printf '# Class recordings (hundreds of MB) -- transcripts are tracked instead\nClass/*.mp4\n' >> .gitignore
git status --short | grep -c mp4   # expect 0
```

- [ ] **Step 2: Commit and push the plan**

```bash
git add .gitignore docs/superpowers/plans/2026-09-25-flood-terminal.md
git commit -m "Add implementation plan for the flood telemetry terminal"   # + attribution lines
git push
```

---

### Task 1: Ready-to-paste ChipInventor files; fix `hdl_stage3.v`

**Files:**
- Create: `CoreX/sim/make_paste_hdl.py`, `CoreX/chipinventor/README.md`, `CoreX/chipinventor/hdl_*.v` (generated)
- Modify: `hdl_stage3.v`, `CoreX/run_all_tests.sh` (canvas section)
- Delete: `CoreX/sim/canvas_variants.py`

**Interfaces:**
- Consumes: `patch_hdl_pins.patch(text) -> text` (existing).
- Produces: `make_paste_hdl.py EXPORT OUTDIR [tag ...]` writing `OUTDIR/hdl_<tag>.v`; `ROMS` dict tag → ROM file stem (Task 9 adds `"flood": "IMEM_FLOOD"`).

- [ ] **Step 1: Confirm today's red test** — `cd CoreX && ./run_all_tests.sh echo_guide`. Expected: `tb_canvas_echo_guide FAIL` (the export still passes `#(.TX_ON_TXDATA_WRITE(1))`).

- [ ] **Step 2: Write the generator** `CoreX/sim/make_paste_hdl.py`:

```python
#!/usr/bin/env python3
"""Ready-to-paste ChipInventor hdl.v files from the canvas export.

    python3 sim/make_paste_hdl.py ../hdl_stage3.v OUTDIR [tag ...]

For each IMEM ROM tag (default: all of ROMS) writes OUTDIR/hdl_<tag>.v:
  1. the export's generated `module top`, with GPIO_PADS.pins_io connected
     (patch_hdl_pins) and the UART instance forced to TX_ON_TXDATA_WRITE(0);
  2. every included block module replaced by the current local RTL, keeping
     the canvas's module name -- so the pasted file matches this repo;
  3. the IMEM module body replaced by the chosen ROM.
The canvas wiring inside `module top` is otherwise left exactly as exported.
Idempotent: running it on its own output gives the same file.
"""
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
MOD = HERE.parent / "modules"
sys.path.insert(0, str(HERE))
import patch_hdl_pins  # noqa: E402

# canvas module name -> local RTL file (relative to modules/)
BLOCK_FILES = {
    "alu": "alu.v", "CRC16_Unit": "CRC16_Unit.v", "MULT_Unit": "MULT_Unit.v",
    "LSU": "LSU.v", "BRANCH_COMPARATOR": "BRANCH_COMPARATOR.v",
    "IMM_GENERATOR": "IMM_GENERATOR.v", "Register_File": "Register_File.v",
    "Addr_dec": "Address_Decoder.v", "Address_Decoder": "Address_Decoder.v",
    "DMEM": "dmem/DMEM.v", "Control_Unit": "Control_Unit.v", "PC_Unit": "PC_Unit.v",
    "Datapath_Mux": "Datapath_Mux.v", "GPIO": "GPIO.v", "GPIO_PADS": "GPIO_PADS.v",
    "UART": "UART.v",
}
# tag -> ROM file stem in modules/imem/
ROMS = {
    "echo": "IMEM_ECHO", "testfw": "IMEM_TESTFW", "org_gpio": "IMEM_ORG_GPIO",
    "echo_guide": "IMEM_ECHO_GUIDE", "gpio": "IMEM_GPIO", "gpio_follow": "IMEM_GPIO_FOLLOW",
    "isa": "IMEM_ISA", "firmware": "IMEM_FIRMWARE",
}
MODULE_RE = re.compile(r"module\s+(\w+)\b.*?endmodule", re.S)


def local_module(relpath, name):
    src = (MOD / relpath).read_text()
    m = MODULE_RE.search(src)
    return re.sub(r"module\s+\w+", f"module {name}", m.group(0), count=1)


def build(export_text, rom_stem):
    text = patch_hdl_pins.patch(export_text)
    text, n = re.subn(r"(UART\s*#\s*\(\s*\.TX_ON_TXDATA_WRITE\s*\()\s*\d+\s*\)",
                      r"\g<1>0)", text)
    imems = []

    def repl(m):
        name = m.group(1)
        if name == "top":
            return m.group(0)
        if name.startswith("IMEM"):
            imems.append(name)
            return local_module(f"imem/{rom_stem}.v", name)
        if name not in BLOCK_FILES:
            sys.exit(f"make_paste_hdl: no local RTL mapped for canvas block {name!r}")
        return local_module(BLOCK_FILES[name], name)

    text = MODULE_RE.sub(repl, text)
    if len(imems) != 1:
        sys.exit(f"make_paste_hdl: expected 1 IMEM* module, found {imems}")
    text = re.sub(r"\A// Ready-to-paste ChipInventor hdl\.v.*?\n\n", "", text, flags=re.S)
    head = (f"// Ready-to-paste ChipInventor hdl.v -- ROM {rom_stem} (as canvas module {imems[0]}).\n"
            f"// GENERATED by CoreX/sim/make_paste_hdl.py from the canvas export: pins_io\n"
            f"// connected, UART TX_ON_TXDATA_WRITE(0), blocks = repo RTL. Do not edit.\n\n")
    return head + text


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    src, outdir = Path(sys.argv[1]), Path(sys.argv[2])
    tags = sys.argv[3:] or list(ROMS)
    outdir.mkdir(parents=True, exist_ok=True)
    export = src.read_text()
    for tag in tags:
        (outdir / f"hdl_{tag}.v").write_text(build(export, ROMS[tag]))
    print(f"make_paste_hdl: {len(tags)} file(s) from {src.name} -> {outdir}")


if __name__ == "__main__":
    main()
```

- [ ] **Step 3: Point the runner at it** — in `CoreX/run_all_tests.sh` replace the whole `CANVAS_SRC=...` `if ... fi` block with:

```bash
# Canvas export (../hdl_stage3.v): the system tests on the files the user pastes
# into ChipInventor (sim/make_paste_hdl.py: canvas wiring, pins patched, UART
# fixed, blocks = repo RTL, one file per ROM). `./run_all_tests.sh canvas`
CANVAS_SRC=../hdl_stage3.v
if [ -f "$CANVAS_SRC" ]; then
  PASTE=$BUILD/paste
  python3 sim/make_paste_hdl.py "$CANVAS_SRC" "$PASTE" > "$BUILD/paste.log" 2>&1 \
    || { echo "paste generation failed:"; cat "$BUILD/paste.log"; exit 2; }
  add tb_canvas_isa         testbench/top/tb_isa.v                "$PASTE/hdl_isa.v"
  add tb_canvas_firmware    testbench/top/tb_firmware.v           "$PASTE/hdl_firmware.v"
  add tb_canvas_echo        testbench/soc/tb_soc_echo.v           "$PASTE/hdl_echo.v"
  add tb_canvas_gpio        testbench/soc/tb_soc_gpio.v           "$PASTE/hdl_gpio.v"
  add tb_canvas_gpio_follow testbench/soc/tb_soc_gpio_follow.v    "$PASTE/hdl_gpio_follow.v"
  add tb_canvas_echo_guide  testbench/soc/tb_soc_echo_guide.v     "$PASTE/hdl_echo_guide.v"
  add tb_canvas_org_gpio    testbench/soc/tb_soc_org_gpio.v       "$PASTE/hdl_org_gpio.v"
  add tb_canvas_testfw      testbench/soc/tb_soc_testfw.v         "$PASTE/hdl_testfw.v"
  add tb_platform_echo      testbench/platform/tb_platform_echo.v   "$PASTE/hdl_echo.v"
  add tb_platform_gpio      testbench/platform/tb_platform_gpio.v   "$PASTE/hdl_gpio_follow.v"
  add tb_platform_testfw    testbench/platform/tb_platform_testfw.v "$PASTE/hdl_testfw.v"
fi
```

Then `git rm CoreX/sim/canvas_variants.py`.

- [ ] **Step 4: Run** — `cd CoreX && ./run_all_tests.sh canvas platform`. Expected: all PASS, **`tb_canvas_echo_guide` now PASS** (the pasted design is TRANSMIT-only).

- [ ] **Step 5: Produce the user-facing files and fix `hdl_stage3.v`**

```bash
cd CoreX
python3 sim/make_paste_hdl.py ../hdl_stage3.v chipinventor
cp chipinventor/hdl_echo.v ../hdl_stage3.v
python3 sim/make_paste_hdl.py ../hdl_stage3.v /tmp/idem echo && cmp /tmp/idem/hdl_echo.v ../hdl_stage3.v && echo IDEMPOTENT
./run_all_tests.sh   # expect all green
```

- [ ] **Step 6: Write `CoreX/chipinventor/README.md`**

```markdown
# Paste into ChipInventor

Each `hdl_<rom>.v` is a complete Stage 3 design: the canvas wiring, `pins_io` connected,
the UART TRANSMIT-only, every block equal to this repo's RTL, and one ROM.
Paste the file as the design's hdl.v, then paste the matching testbench.

| File | ROM (program) | Testbench to paste | Expected last line |
|---|---|---|---|
| `hdl_echo.v` | organizer's UART echo | `testbench/platform/tb_platform_echo.v` (small waveform) | `tb_platform_echo PASSED` |
| `hdl_testfw.v` | organizer's test firmware | `testbench/soc/tb_soc_testfw.v` | `tb_soc_testfw PASSED` |
| `hdl_org_gpio.v` | organizer's gpio.s | `testbench/soc/tb_soc_org_gpio.v` | `tb_soc_org_gpio PASSED` |
| `hdl_isa.v` | Stage 2 ISA test | `testbench/top/tb_isa.v` | `ISA TEST PASSED` |
| `hdl_firmware.v` | Stage 2 official firmware | `testbench/top/tb_firmware.v` | `RESULT: PASS` |

Regenerate after any RTL or ROM change: `cd CoreX && python3 sim/make_paste_hdl.py ../hdl_stage3.v chipinventor`.
```

- [ ] **Step 7: Commit** — `git add -A CoreX/sim CoreX/chipinventor CoreX/run_all_tests.sh hdl_stage3.v` then commit "Generate ready-to-paste ChipInventor hdl.v files" + push.

---

### Task 2: Teach `rv32_asm.py` the instructions the firmware needs

**Files:** Modify `CoreX/sim/rv32_asm.py`. Test with `CoreX/sim/check_asm.py` (organizer's Stage 2 hex = ground truth; it contains `mul*`, `crcb/crch/crcw`, `sll/srl/sra/slt/sltu`, `bnez`).

**Interfaces:** Produces mnemonics `mul mulh mulhsu mulhu crcb crch crcw sll srl sra slt sltu ret beqz bnez`; `.macro … .endm` blocks are skipped. `crcb rd, rs1, rs2` = `.insn r 0x33, 0, 0x40, rd, rs1, rs2` (rs1 = data, rs2 = CRC state).

- [ ] **Step 1: Baseline** — `cd CoreX && python3 sim/check_asm.py | tail -2`. Expected: `216 match, 0 mismatch` with placeholders listing `sll, srl, sra, slt, sltu, mul*, crc*, bnez`.

- [ ] **Step 2: Add the encodings** — in `rv32_asm.py` replace the `R = {...}` line with:

```python
R = {"add": (0, 0), "sub": (0, 0x20), "and": (7, 0), "or": (6, 0), "xor": (4, 0),
     "sll": (1, 0), "slt": (2, 0), "sltu": (3, 0), "srl": (5, 0), "sra": (5, 0x20),
     # Zmmul
     "mul": (0, 0x01), "mulh": (1, 0x01), "mulhsu": (2, 0x01), "mulhu": (3, 0x01),
     # Xicrc custom-0 R-type: .insn r 0x33, f3, 0x40 (rs1 = data, rs2 = CRC state)
     "crcb": (0, 0x40), "crch": (1, 0x40), "crcw": (2, 0x40)}
```

and in `encode()` before `raise AsmError(...)` add:

```python
    if mn == "ret":
        return [enc_i(0x67, 0, 0, 1, 0)]
    if mn in ("beqz", "bnez"):
        return [enc_b(0 if mn == "beqz" else 1, reg(ops[0]), 0, value(ops[1], syms) - pc)]
```

and in `assemble()` right after the `/* */` comment stripping line add:

```python
    # GNU .macro blocks (e.g. `.macro crcb` wrapping .insn): the mnemonics are native here
    src = re.sub(r"^\s*\.macro\b.*?^\s*\.endm\b[^\n]*", lambda m: "\n" * m.group(0).count("\n"),
                 src, flags=re.S | re.M)
```

Update the docstring's instruction list to include the new mnemonics.

- [ ] **Step 3: Verify against the organizer's hex** — `python3 sim/check_asm.py | tail -2`. Expected: **0 mismatch**, words checked rises above 216 (the mul/crc/shift/bnez words are now checked), placeholders only `sh sb lh lhu lb lbu slti sltiu dataword`.

- [ ] **Step 4: No regression** — `./run_all_tests.sh` all green; regenerate the six existing ROMs and confirm `git diff --stat modules/imem` is empty.

- [ ] **Step 5: Commit** "rv32_asm: add Zmmul, Xicrc CRC, R-type shifts and branch pseudos" + push.

---

### Task 3: Firmware skeleton — packets, CRC, replies, STATUS, timeout

**Files:**
- Create: `CoreX/firmware/flood_terminal.s`, `CoreX/testbench/soc/tb_soc_flood.v`
- Generate: `CoreX/modules/imem/IMEM_FLOOD.v`
- Modify: `CoreX/run_all_tests.sh` (add `tb_soc_flood`)

**Interfaces (used by all later tasks):**
- Registers: `s0` = GPIO base, `s1` = UART base, `s11` = DMEM base (state), `s2` CMD, `s3` DATA after dispatch. `s8` = ra save of `ecc_encode/ecc_decode`, `s9` of `check_button`, `s10` of `rx_byte_wait`.
- Subroutines: `rx_byte_wait` → `a0`; `rx_byte_timeout` → `a0`, `a1` (1 ok / 0 timeout); `tx_byte(a0)`; `update_outputs`; `check_button`.
- Labels later tasks replace: `cmd_reading cmd_fetch cmd_flip cmd_stage cmd_set_alert cmd_set_warning cmd_set_danger cmd_set_rise` (stubs → `reply_invalid`), `check_button` (stub → `ret`).
- Testbench tasks: `do_reset`, `step(c, d, bad_crc, n, want, check_o, want_o, what)`, `send_byte`, `recv_reply`, `expect_silence(ns, what)`, `press_button`, `hold_button(level)`. Scenarios are inserted above the line `// ==== end of scenarios ====`.

- [ ] **Step 1: Write the testbench** `CoreX/testbench/soc/tb_soc_flood.v` (framework + S1, S6, S7 partial, S13):

```verilog
`timescale 1ns / 1ps

// System test: flood telemetry terminal (firmware/flood_terminal.s) on the
// whole SoC, chip pins only -- spec docs/superpowers/specs/2026-09-25-flood-
// terminal-design.md. Drives the chip exactly as ./emu would and prints the
// equivalent ./emu line ("VERIFIED ./emu ...") for every step that passed.
// Wire order is [CMD][DATA][CRC_HI][CRC_LO]; the printed -t4 value assumes
// the first byte is the most significant (to confirm with the organizer).
module testbench();

    localparam integer CLK_NS  = 40;                       // 25 MHz
    localparam integer DIVISOR = 25_000_000 / 115_200;     // 217
    localparam real    BIT_NS  = DIVISOR * CLK_NS;         // 8680 ns
    localparam real    BYTE_NS = BIT_NS * 10;

    reg clk = 0, rst = 1;
    always #(CLK_NS / 2) clk = ~clk;

    reg  rx = 1'b1;
    wire tx;
    wire [7:0] pins_io;
    reg  button = 1'b0;                                    // P0: siren acknowledge
    assign pins_io[3:0] = {3'b000, button};

    top DUT (.clk_i(clk), .rst_i(rst), .rx_i(rx), .tx_o(tx), .pins_io(pins_io));

    integer checks = 0, errors = 0;

    task check(input cond, input [8*64-1:0] what, input [31:0] got, input [31:0] want);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("  [FAIL] t=%0t %0s: got 0x%0h, expected 0x%0h", $time, what, got, want);
            end
        end
    endtask

    // CCSDS CRC-16 (poly 0x1021, init 0xFFFF) over [c, d] -- the reference model
    function [15:0] crc16(input [7:0] c, input [7:0] d);
        integer i;
        reg [15:0] r;
        begin
            r = 16'hFFFF ^ {c, 8'h00};
            for (i = 0; i < 8; i = i + 1) r = r[15] ? ((r << 1) ^ 16'h1021) : (r << 1);
            r = r ^ {d, 8'h00};
            for (i = 0; i < 8; i = i + 1) r = r[15] ? ((r << 1) ^ 16'h1021) : (r << 1);
            crc16 = r;
        end
    endfunction

    task send_byte(input [7:0] b);
        integer k;
        begin
            rx = 1'b0; #(BIT_NS);
            for (k = 0; k < 8; k = k + 1) begin rx = b[k]; #(BIT_NS); end
            rx = 1'b1; #(BIT_NS);
        end
    endtask

    // One byte from tx_o; ok = 0 if no valid frame starts within wait_ns.
    task recv_byte(input real wait_ns, output [7:0] b, output ok);
        integer m;
        realtime t_end;
        reg st, sp;
        begin
            ok = 1'b0; b = 8'h00; t_end = $realtime + wait_ns;
            while (tx !== 1'b0 && $realtime < t_end) @(posedge clk);
            if (tx === 1'b0) begin
                #(BIT_NS / 2.0) st = tx;
                for (m = 0; m < 8; m = m + 1) begin #(BIT_NS) b[m] = tx; end
                #(BIT_NS) sp = tx;
                ok = (st === 1'b0) && (sp === 1'b1);
                #(BIT_NS / 2.0);
            end
        end
    endtask

    // n reply bytes, first byte most significant.
    task recv_reply(input integer n, output [31:0] v, output ok);
        integer i;
        reg [7:0] b;
        reg o;
        begin
            v = 0; ok = 1'b1;
            for (i = 0; i < n; i = i + 1) begin
                recv_byte(BYTE_NS * 40, b, o);
                ok = ok & o;
                v = (v << 8) | b;
            end
        end
    endtask

    // One ./emu step: send [c][d][CRC] (CRC's low bit flipped if bad_crc),
    // expect n reply bytes == want and, if check_o, P7-P4 == want_o[7:4].
    task step(input [7:0] c, input [7:0] d, input bad_crc, input integer n,
              input [31:0] want, input check_o, input [7:0] want_o, input [8*48-1:0] what);
        reg [15:0] crc;
        reg [31:0] v;
        reg ok;
        integer e0;
        begin
            e0 = errors;
            crc = crc16(c, d) ^ (bad_crc ? 16'h0001 : 16'h0000);
            fork
                begin send_byte(c); send_byte(d); send_byte(crc[15:8]); send_byte(crc[7:0]); end
                recv_reply(n, v, ok);
            join
            check(ok, what, ok, 1);
            check(v === want, what, v, want);
            repeat (200) @(posedge clk);
            if (check_o) check(pins_io[7:4] === want_o[7:4], what, pins_io[7:4], want_o[7:4]);
            if (errors == e0) begin
                if (n == 1 && check_o)
                    $display("VERIFIED ./emu -t4 0x%02X%02X%04X -r1 0x%02X -o 0x%02X   # %0s", c, d, crc, want[7:0], want_o, what);
                else if (n == 1)
                    $display("VERIFIED ./emu -t4 0x%02X%02X%04X -r1 0x%02X   # %0s", c, d, crc, want[7:0], what);
                else
                    $display("VERIFIED ./emu -t4 0x%02X%02X%04X -r4 0x%08X   # %0s", c, d, crc, want, what);
            end
        end
    endtask

    task expect_silence(input real ns, input [8*48-1:0] what);
        reg [7:0] b;
        reg ok;
        begin
            recv_byte(ns, b, ok);
            check(ok == 1'b0, what, b, 0);
        end
    endtask

    task do_reset;
        begin
            rst = 1'b1; button = 1'b0; rx = 1'b1;
            repeat (4) @(posedge clk);
            @(negedge clk) rst = 1'b0;
            repeat (DIVISOR * 2) @(posedge clk);    // boot: DATADIR + state init
        end
    endtask

    // Acknowledge: press, hold ~3000 cycles, release (edge-triggered in firmware)
    task press_button;
        begin
            button = 1'b1; repeat (3000) @(posedge clk);
            button = 1'b0; repeat (3000) @(posedge clk);
        end
    endtask

    task hold_button(input level);
        begin
            button = level; repeat (3000) @(posedge clk);
        end
    endtask

    reg [15:0] c16;
    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench.rx, testbench.tx, testbench.pins_io, testbench.button);
        $display("./emu -d 0xF0   # P3-P0 inputs, P7-P4 outputs (set once)");
        check(crc16(8'h20, 8'h1C) === 16'hC854, "reference CRC model (spec table)", crc16(8'h20, 8'h1C), 16'hC854);

        // ---- S1: boot status ----
        do_reset;
        step(8'h50, 8'h00, 0, 4, 32'h00000000, 1, 8'h00, "S1 boot STATUS");

        // ---- S6: bad CRC is rejected and counted ----
        step(8'h50, 8'h00, 1, 1, 32'h5A, 0, 8'h00, "S6 bad CRC -> 5A");
        step(8'h50, 8'h00, 0, 4, 32'h00000100, 0, 8'h00, "S6 STATUS: CRC reject count = 1");

        // ---- S7: invalid commands / reserved data ----
        step(8'h77, 8'h00, 0, 1, 32'h3C, 0, 8'h00, "S7 unknown command 0x77");
        step(8'h50, 8'h01, 0, 1, 32'h3C, 0, 8'h00, "S7 STATUS with data 1");

        // ---- S13a: fragment, then silence, then a whole packet is accepted ----
        c16 = crc16(8'h50, 8'h00);
        send_byte(8'h50); send_byte(8'h00);
        expect_silence(BYTE_NS * 30, "S13a no reply to a 2-byte fragment");
        step(8'h50, 8'h00, 0, 4, 32'h00000100, 0, 8'h00, "S13a STATUS after resync");

        // ---- S13b: a 4-byte-time gap inside a packet is NOT a timeout ----
        begin : s13b
            reg [31:0] v; reg ok;
            fork
                begin send_byte(8'h50); send_byte(8'h00); #(BYTE_NS * 4);
                      send_byte(c16[15:8]); send_byte(c16[7:0]); end
                recv_reply(4, v, ok);
            join
            check(ok && v === 32'h00000100, "S13b packet with a 4-byte-time gap accepted", v, 32'h100);
        end

        // ==== end of scenarios ====
        $display("tb_soc_flood: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_soc_flood PASSED");
        else             $display("tb_soc_flood FAILED");
        $finish;
    end

    initial begin
        #(BYTE_NS * 3000);
        $display("tb_soc_flood: watchdog expired");
        $display("tb_soc_flood FAILED");
        $finish;
    end
endmodule
```

- [ ] **Step 2: Register it and see it fail** — add to `run_all_tests.sh` after the `tb_soc_testfw` line:

```bash
add tb_soc_flood       testbench/soc/tb_soc_flood.v       "$S3 modules/imem/IMEM_FLOOD.v"
```

Run `./run_all_tests.sh tb_soc_flood`. Expected: `COMPILE` (no `IMEM_FLOOD.v` yet).

- [ ] **Step 3: Write the firmware skeleton** `CoreX/firmware/flood_terminal.s`:

```asm
# KelantanFloodLink -- flood telemetry terminal (RVBL-2: RV32I + Zmmul + Xicrc)
# Spec: docs/superpowers/specs/2026-09-25-flood-terminal-design.md
# Station: Sg. Kelantan di Air Mulih (Pasir Mas); JPS thresholds 9.00/9.82/10.65 m.

.macro crcb rd, rs1, rs2
    .insn r 0x33, 0, 0x40, \rd, \rs1, \rs2
.endm

.equ GPIO_BASE,          0xF0000000
.equ GPIO_DATAOUT,       0x0
.equ GPIO_DATAIN,        0x4
.equ GPIO_DATADIR,       0x8
.equ UART_BASE,          0xF1000000
.equ UART_TXDATA,        0x0
.equ UART_RXDATA,        0x4
.equ UART_CONTROL,       0x8
.equ UART_TRANSMIT,      0x01
.equ UART_RXDONE,        0x02
.equ UART_TXDONE,        0x04
.equ DMEM_BASE,          0x10010000

# State in DMEM (offsets from s11); all cleared at boot
.equ ST_THR_ALERT,       0x00
.equ ST_THR_WARNING,     0x04
.equ ST_THR_DANGER,      0x08
.equ ST_RISE_LIMIT,      0x0C
.equ ST_STAGE,           0x10
.equ ST_STAGE_PENDING,   0x14
.equ ST_LATEST_RAW,      0x18
.equ ST_CLASS,           0x1C
.equ ST_RAPID,           0x20
.equ ST_SILENCED,        0x24
.equ ST_CLASS_AT_SIL,    0x28
.equ ST_GOT_READING,     0x2C
.equ ST_CRC_REJECTS,     0x30
.equ ST_ECC_CORR,        0x34
.equ ST_ECC_UNCORR,      0x38
.equ ST_LOG_HEAD,        0x3C
.equ ST_LOG,             0x40
.equ ST_BTN_PREV,        0x60
.equ ST_WORDS,           25

.equ DEF_ALERT,          900
.equ DEF_WARNING,        982
.equ DEF_DANGER,         1065
.equ DEF_RISE,           10
# >= 4 byte-times at 25 MHz (8,680 clocks); x10 for the FPGA's 250 MHz
.equ RX_TIMEOUT_LOOPS,   1000

.equ CMD_READING,        0x20
.equ CMD_FETCH_LOG,      0x30
.equ CMD_FLIP_TEST,      0x31
.equ CMD_STAGE_HIGH,     0x40
.equ CMD_SET_ALERT,      0x41
.equ CMD_SET_WARNING,    0x42
.equ CMD_SET_DANGER,     0x43
.equ CMD_SET_RISE,       0x44
.equ CMD_STATUS,         0x50
.equ REPLY_OK,           0xA5
.equ REPLY_BADCRC,       0x5A
.equ REPLY_INVALID,      0x3C

.globl _start
_start:
    la   s0, GPIO_BASE
    la   s1, UART_BASE
    li   s11, DMEM_BASE

    /* P3-P0 inputs, P7-P4 outputs (read-modify-write) */
    lw   t0, GPIO_DATADIR(s0)
    ori  t0, t0, 0xF0
    sw   t0, GPIO_DATADIR(s0)
    sw   zero, GPIO_DATAOUT(s0)

    /* Clear all state; an all-zero log word is encode(0x00) = "no reading" */
    mv   t0, s11
    li   t1, ST_WORDS
_boot_clear:
    sw   zero, 0(t0)
    addi t0, t0, 4
    addi t1, t1, -1
    bnez t1, _boot_clear

    li   t0, DEF_ALERT
    sw   t0, ST_THR_ALERT(s11)
    li   t0, DEF_WARNING
    sw   t0, ST_THR_WARNING(s11)
    li   t0, DEF_DANGER
    sw   t0, ST_THR_DANGER(s11)
    li   t0, DEF_RISE
    sw   t0, ST_RISE_LIMIT(s11)

/* ---------------------------------------------------------------- packets */
main_loop:
    jal  ra, rx_byte_wait            # CMD (no time limit; button polled)
    mv   s2, a0
    jal  ra, rx_byte_timeout         # DATA
    beqz a1, main_loop
    mv   s3, a0
    jal  ra, rx_byte_timeout         # CRC_HI
    beqz a1, main_loop
    mv   s4, a0
    jal  ra, rx_byte_timeout         # CRC_LO
    beqz a1, main_loop
    slli s4, s4, 8
    or   s4, s4, a0

    /* CCSDS CRC-16 over [CMD, DATA] with the Xicrc instruction */
    li   t0, 0xFFFF
    crcb t0, s2, t0
    crcb t0, s3, t0
    bne  t0, s4, cmd_badcrc

    li   t0, CMD_READING
    beq  s2, t0, cmd_reading
    li   t0, CMD_FETCH_LOG
    beq  s2, t0, cmd_fetch
    li   t0, CMD_FLIP_TEST
    beq  s2, t0, cmd_flip
    li   t0, CMD_STAGE_HIGH
    beq  s2, t0, cmd_stage
    li   t0, CMD_SET_ALERT
    beq  s2, t0, cmd_set_alert
    li   t0, CMD_SET_WARNING
    beq  s2, t0, cmd_set_warning
    li   t0, CMD_SET_DANGER
    beq  s2, t0, cmd_set_danger
    li   t0, CMD_SET_RISE
    beq  s2, t0, cmd_set_rise
    li   t0, CMD_STATUS
    beq  s2, t0, cmd_status
    j    reply_invalid

reply_ok:
    li   a0, REPLY_OK
    jal  ra, tx_byte
    j    main_loop

reply_invalid:
    li   a0, REPLY_INVALID
    jal  ra, tx_byte
    j    main_loop

cmd_badcrc:
    lw   t0, ST_CRC_REJECTS(s11)
    li   t1, 255
    bgeu t0, t1, _badcrc_reply       # saturate
    addi t0, t0, 1
    sw   t0, ST_CRC_REJECTS(s11)
_badcrc_reply:
    li   a0, REPLY_BADCRC
    jal  ra, tx_byte
    j    main_loop

/* Not implemented yet -- replaced by Tasks 4-7 */
cmd_reading:
cmd_fetch:
cmd_flip:
cmd_stage:
cmd_set_alert:
cmd_set_warning:
cmd_set_danger:
cmd_set_rise:
    j    reply_invalid

/* ---------------------------------------------------------------- STATUS */
cmd_status:
    bnez s3, reply_invalid
    lw   t0, ST_CLASS(s11)           # bits 1:0 class
    lw   s5, ST_LATEST_RAW(s11)
    li   t1, 40                      # raw 40 = 4.00 m = normal level
    bgeu t1, s5, _st_bit3
    ori  t0, t0, 0x04                # bit 2 above normal
_st_bit3:
    lw   t1, GPIO_DATAOUT(s0)
    andi t1, t1, 0x80
    srli t1, t1, 4
    or   t0, t0, t1                  # bit 3 siren sounding (P7)
    lw   t1, ST_SILENCED(s11)
    slli t1, t1, 4
    or   t0, t0, t1                  # bit 4 silenced
    lw   t1, ST_RAPID(s11)
    slli t1, t1, 5
    or   t0, t0, t1                  # bit 5 rapid_latest
    lw   t1, ST_GOT_READING(s11)
    slli t1, t1, 6
    or   t0, t0, t1                  # bit 6 reading received
    lw   t1, ST_STAGE_PENDING(s11)
    slli t1, t1, 7
    or   a0, t0, t1                  # bit 7 stage pending
    jal  ra, tx_byte
    mv   a0, s5
    jal  ra, tx_byte
    lw   a0, ST_CRC_REJECTS(s11)
    jal  ra, tx_byte
    lw   t0, ST_ECC_UNCORR(s11)
    slli t0, t0, 4
    lw   t1, ST_ECC_CORR(s11)
    or   a0, t0, t1
    jal  ra, tx_byte
    j    main_loop

/* ---------------------------------------------------------------- UART */
# rx_byte_wait: a0 = next byte; waits forever, polling the acknowledge button
rx_byte_wait:
    mv   s10, ra
_rxw_loop:
    lw   t0, UART_CONTROL(s1)
    andi t0, t0, UART_RXDONE
    bnez t0, _rxw_got
    jal  ra, check_button
    j    _rxw_loop
_rxw_got:
    sw   zero, UART_CONTROL(s1)      # clear RXDONE
    lw   a0, UART_RXDATA(s1)
    mv   ra, s10
    ret

# rx_byte_timeout: a0 = byte, a1 = 1; or a1 = 0 after RX_TIMEOUT_LOOPS polls
rx_byte_timeout:
    li   t1, RX_TIMEOUT_LOOPS
_rxt_loop:
    lw   t0, UART_CONTROL(s1)
    andi t0, t0, UART_RXDONE
    bnez t0, _rxt_got
    addi t1, t1, -1
    bnez t1, _rxt_loop
    li   a1, 0
    ret
_rxt_got:
    sw   zero, UART_CONTROL(s1)
    lw   a0, UART_RXDATA(s1)
    li   a1, 1
    ret

# tx_byte: send a0 (TXDATA, then CONTROL |= TRANSMIT like the organizer's uart.s)
tx_byte:
    lw   t0, UART_CONTROL(s1)
    andi t0, t0, UART_TXDONE
    beqz t0, tx_byte
    sw   a0, UART_TXDATA(s1)
    lw   t0, UART_CONTROL(s1)
    ori  t0, t0, UART_TRANSMIT
    sw   t0, UART_CONTROL(s1)
    ret

/* ---------------------------------------------------------------- outputs */
# update_outputs: P6-P4 one-hot class LED, P7 siren = request AND NOT silenced
update_outputs:
    lw   t0, ST_CLASS(s11)
    li   t2, 0
    beqz t0, _uo_siren
    addi t1, t0, 3
    li   t2, 1
    sll  t2, t2, t1                  # 1 << (3 + class)
_uo_siren:
    li   t1, 3
    beq  t0, t1, _uo_request
    lw   t1, ST_RAPID(s11)
    beqz t1, _uo_write
_uo_request:
    lw   t1, ST_SILENCED(s11)
    bnez t1, _uo_write
    ori  t2, t2, 0x80
_uo_write:
    sw   t2, GPIO_DATAOUT(s0)
    ret

# check_button: replaced in Task 5
check_button:
    ret
```

- [ ] **Step 4: Assemble and run** — `python3 sim/rv32_asm.py firmware/flood_terminal.s modules/imem/IMEM_FLOOD.v && ./run_all_tests.sh tb_soc_flood`. Expected: PASS, with `VERIFIED ./emu` lines. If S13b fails, raise `RX_TIMEOUT_LOOPS`; if S13a fails, lower it.

- [ ] **Step 5: Full regression green, commit** "Flood terminal: packets, CRC check, replies, STATUS, resync timeout" + push.

---

### Task 4: READING — calibration, classification, rapid rise, log write, LEDs

**Files:** Modify `CoreX/firmware/flood_terminal.s`, `CoreX/testbench/soc/tb_soc_flood.v`; regenerate `IMEM_FLOOD.v`.

**Interfaces:** Produces `parity` (a2 → a2, uses t5), `ecc_encode` (a0 byte → a0 codeword; uses t0 t5 t6 a2 a3 s8), `cmd_reading`, `cmd_set_rise`.

- [ ] **Step 1: Add the scenarios** (above `// ==== end of scenarios ====`):

```verilog
        // ---- S2: today's level 3.40 m ----
        do_reset;
        step(8'h20, 8'd28, 0, 1, 32'hA5, 1, 8'h00, "S2 READING 3.40 m -> Normal");
        step(8'h50, 8'h00, 0, 4, 32'h401C0000, 0, 8'h00, "S2 STATUS: reading received, raw 0x1C");

        // ---- S3: official thresholds, boundaries (rapid rise off) ----
        do_reset;
        step(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "S3 SET_RISE 0 (rapid rise off)");
        step(8'h20, 8'd1,   0, 1, 32'hA5, 1, 8'h00, "S3 2.05 m (raw 1) -> Normal");
        step(8'h20, 8'd139, 0, 1, 32'hA5, 1, 8'h00, "S3 8.95 m -> Normal");
        step(8'h20, 8'd140, 0, 1, 32'hA5, 1, 8'h10, "S3 9.00 m -> Alert");
        step(8'h20, 8'd156, 0, 1, 32'hA5, 1, 8'h10, "S3 9.80 m -> Alert");
        step(8'h20, 8'd157, 0, 1, 32'hA5, 1, 8'h20, "S3 9.85 m -> Warning");
        step(8'h20, 8'd172, 0, 1, 32'hA5, 1, 8'h20, "S3 10.60 m -> Warning");
        step(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'hC0, "S3 10.65 m -> Danger + siren");
        step(8'h20, 8'd254, 0, 1, 32'hA5, 1, 8'hC0, "S3 14.70 m (raw 254) -> Danger");
        step(8'h50, 8'h00,  0, 4, 32'h4FFE0000, 0, 8'h00, "S3 STATUS: Danger, above normal, siren");

        // ---- S7: out-of-range readings ----
        step(8'h20, 8'd0,   0, 1, 32'h3C, 1, 8'hC0, "S7 raw 0 rejected, outputs unchanged");
        step(8'h20, 8'd255, 0, 1, 32'h3C, 1, 8'hC0, "S7 raw 255 rejected");

        // ---- S12: rapid rise (default limit 10 = 0.50 m per reading) ----
        do_reset;
        step(8'h20, 8'd28, 0, 1, 32'hA5, 1, 8'h00, "S12 3.40 m (first reading: no rise)");
        step(8'h20, 8'd32, 0, 1, 32'hA5, 1, 8'h00, "S12 +0.20 m: slow rise, no siren");
        step(8'h20, 8'd48, 0, 1, 32'hA5, 1, 8'h80, "S12 +0.80 m: rapid rise -> siren while Normal");
        step(8'h20, 8'd50, 0, 1, 32'hA5, 1, 8'h00, "S12 +0.10 m: rapid over, siren off");
        step(8'h20, 8'd30, 0, 1, 32'hA5, 1, 8'h00, "S12 falling -1.00 m: never rapid");
        step(8'h44, 8'd0,  0, 1, 32'hA5, 0, 8'h00, "S12 SET_RISE 0 disables");
        step(8'h20, 8'd60, 0, 1, 32'hA5, 1, 8'h00, "S12 +1.50 m with rapid rise off");
```

(S3 STATUS: flags = class 3 | above normal 0x04 | siren 0x08 | got 0x40 = `0x4F`, latest raw `0xFE`.)

- [ ] **Step 2: Run** — `./run_all_tests.sh tb_soc_flood`. Expected: FAIL at "S2 READING" (stub replies `3C`).

- [ ] **Step 3: Implement** — delete the lines `cmd_reading:` and `cmd_set_rise:` from the stub block, and add before `/* ---- STATUS */`:

```asm
/* ---------------------------------------------------------------- READING */
cmd_reading:
    beqz s3, reply_invalid           # raw 0 reserved ("no reading")
    li   t0, 255
    beq  s3, t0, reply_invalid       # raw 255 reserved ("unreadable")

    /* F2 calibration: level_cm = 200 + raw * 5 (multiplier) */
    li   t0, 5
    mul  t1, s3, t0
    addi t1, t1, 200

    /* F1 class: highest threshold with level >= threshold */
    li   t2, 0
    lw   t0, ST_THR_ALERT(s11)
    blt  t1, t0, _rd_class_done
    li   t2, 1
    lw   t0, ST_THR_WARNING(s11)
    blt  t1, t0, _rd_class_done
    li   t2, 2
    lw   t0, ST_THR_DANGER(s11)
    blt  t1, t0, _rd_class_done
    li   t2, 3
_rd_class_done:
    sw   t2, ST_CLASS(s11)

    /* F6 rapid rise: rise = raw - previous raw >= limit (limit 0 = off) */
    li   t3, 0
    lw   t0, ST_LATEST_RAW(s11)
    beqz t0, _rd_rapid_done          # no previous reading
    lw   t4, ST_RISE_LIMIT(s11)
    beqz t4, _rd_rapid_done
    sub  t0, s3, t0
    blt  t0, t4, _rd_rapid_done      # signed: a falling river is never rapid
    li   t3, 1
_rd_rapid_done:
    sw   t3, ST_RAPID(s11)

    /* Siren re-arm (spec 8.5): no request -> clear; else re-arm on a
       higher class than when silenced, or on a new rapid rise */
    li   t0, 3
    beq  t2, t0, _rd_request
    bnez t3, _rd_request
    sw   zero, ST_SILENCED(s11)
    j    _rd_log
_rd_request:
    lw   t0, ST_SILENCED(s11)
    beqz t0, _rd_log
    bnez t3, _rd_rearm
    lw   t0, ST_CLASS_AT_SIL(s11)
    bge  t0, t2, _rd_log
_rd_rearm:
    sw   zero, ST_SILENCED(s11)

    /* F3 log: store encode(raw) at head, advance (8 entries, circular) */
_rd_log:
    sw   s3, ST_LATEST_RAW(s11)
    li   t0, 1
    sw   t0, ST_GOT_READING(s11)
    mv   a0, s3
    jal  ra, ecc_encode
    lw   t0, ST_LOG_HEAD(s11)
    slli t1, t0, 2
    add  t1, t1, s11
    sw   a0, ST_LOG(t1)
    addi t0, t0, 1
    andi t0, t0, 7
    sw   t0, ST_LOG_HEAD(s11)
    jal  ra, update_outputs
    j    reply_ok

cmd_set_rise:
    sw   s3, ST_RISE_LIMIT(s11)
    j    reply_ok
```

and append after `check_button`:

```asm
/* ---------------------------------------------------------------- ECC */
# parity: a2 = parity (0/1) of the low 16 bits of a2   (leaf, uses t5)
parity:
    srli t5, a2, 8
    xor  a2, a2, t5
    srli t5, a2, 4
    xor  a2, a2, t5
    srli t5, a2, 2
    xor  a2, a2, t5
    srli t5, a2, 1
    xor  a2, a2, t5
    andi a2, a2, 1
    ret

# ecc_encode: a0 = data byte -> a0 = Hamming(12,8)+overall-parity codeword
#   data d0..d7 at positions 3,5,6,7,9,10,11,12; p1,p2,p4,p8 at 1,2,4,8; bit 0 overall
ecc_encode:
    mv   s8, ra
    andi t0, a0, 0x01
    slli a3, t0, 3                   # d0 -> 3
    andi t0, a0, 0x0E
    slli t0, t0, 4                   # d1..d3 -> 5..7
    or   a3, a3, t0
    andi t0, a0, 0xF0
    slli t0, t0, 5                   # d4..d7 -> 9..12
    or   a3, a3, t0
    li   t6, 0xAA8                   # p1: 3,5,7,9,11
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 1
    or   a3, a3, a2
    li   t6, 0xCC8                   # p2: 3,6,7,10,11
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 2
    or   a3, a3, a2
    li   t6, 0x10E0                  # p4: 5,6,7,12
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 4
    or   a3, a3, a2
    li   t6, 0x1E00                  # p8: 9,10,11,12
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 8
    or   a3, a3, a2
    mv   a2, a3                      # overall parity over bits 12:1
    jal  ra, parity
    or   a0, a3, a2
    mv   ra, s8
    ret
```

- [ ] **Step 4: Assemble, run** — expected PASS for S2, S3, S7, S12.
- [ ] **Step 5: Full regression green, commit** "Flood terminal: READING (calibration, JPS classes, rapid rise, ECC log write)" + push.

---

### Task 5: Siren acknowledge button (edge-triggered) and re-arm

**Files:** Modify `flood_terminal.s` (`check_button`), `tb_soc_flood.v`.

- [ ] **Step 1: Add the scenarios:**

```verilog
        // ---- S4/S5a: acknowledge at Danger, re-arm when it clears ----
        do_reset;
        step(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "S5a SET_RISE 0");
        step(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'hC0, "S5a 10.65 m -> Danger + siren");
        press_button;
        check(pins_io[7:4] === 4'h4, "S4 acknowledge: siren off, Danger LED on", pins_io[7:4], 4'h4);
        step(8'h50, 8'h00,  0, 4, 32'h57AD0000, 0, 8'h00, "S4 STATUS: silenced, Danger, above normal");
        step(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'h40, "S5a still Danger: stays silenced");
        step(8'h20, 8'd172, 0, 1, 32'hA5, 1, 8'h20, "S5a back to Warning: silence cleared");
        step(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'hC0, "S5a Danger again: siren sounds");

        // ---- S5b: silenced during a rapid-rise siren, re-armed by a higher class ----
        do_reset;
        step(8'h44, 8'd17,  0, 1, 32'hA5, 0, 8'h00, "S5b SET_RISE 17 (0.85 m)");
        step(8'h20, 8'd140, 0, 1, 32'hA5, 1, 8'h10, "S5b 9.00 m -> Alert");
        step(8'h20, 8'd157, 0, 1, 32'hA5, 1, 8'hA0, "S5b +0.85 m -> Warning + rapid siren");
        press_button;
        check(pins_io[7:4] === 4'h2, "S5b acknowledged: Warning LED, siren off", pins_io[7:4], 4'h2);
        step(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'hC0, "S5b +0.80 m -> Danger (higher class) re-arms");

        // ---- S5c: a HELD button cannot swallow a re-armed siren ----
        do_reset;
        step(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "S5c SET_RISE 0");
        step(8'h20, 8'd173, 0, 1, 32'hA5, 1, 8'hC0, "S5c Danger + siren");
        hold_button(1'b1);
        check(pins_io[7:4] === 4'h4, "S5c press (held) silences", pins_io[7:4], 4'h4);
        step(8'h44, 8'd10,  0, 1, 32'hA5, 0, 8'h00, "S5c SET_RISE 10 (button still held)");
        step(8'h20, 8'd200, 0, 1, 32'hA5, 1, 8'hC0, "S5c rapid rise re-arms despite held button");
        hold_button(1'b1);
        check(pins_io[7:4] === 4'hC, "S5c held button does not re-silence", pins_io[7:4], 4'hC);
        hold_button(1'b0);
        press_button;
        check(pins_io[7:4] === 4'h4, "S5c a new press silences again", pins_io[7:4], 4'h4);
```

- [ ] **Step 2: Run** — expected FAIL at "S4 acknowledge" (stub).

- [ ] **Step 3: Replace the `check_button` stub with:**

```asm
# check_button: a NEW press of P0 (edge-triggered, so a held/stuck button
# cannot silence future alarms) silences a sounding siren (spec 8.5)
check_button:
    lw   t0, GPIO_DATAIN(s0)
    andi t0, t0, 1
    lw   t1, ST_BTN_PREV(s11)
    sw   t0, ST_BTN_PREV(s11)
    beqz t0, _cb_ret                 # not pressed
    bnez t1, _cb_ret                 # still held from before: not a new press
    lw   t0, ST_CLASS(s11)
    li   t1, 3
    beq  t0, t1, _cb_request
    lw   t1, ST_RAPID(s11)
    beqz t1, _cb_ret                 # nothing to silence
_cb_request:
    lw   t1, ST_SILENCED(s11)
    bnez t1, _cb_ret
    li   t1, 1
    sw   t1, ST_SILENCED(s11)
    sw   t0, ST_CLASS_AT_SIL(s11)
    mv   s9, ra
    jal  ra, update_outputs
    mv   ra, s9
_cb_ret:
    ret
```

- [ ] **Step 4: Assemble, run** — PASS. **Step 5:** regression green; commit "Flood terminal: edge-triggered siren acknowledge and re-arm" + push.

---

### Task 6: FETCH_LOG with ECC decode + scrubbing; FLIP_TEST

**Files:** Modify `flood_terminal.s`, `tb_soc_flood.v`.

**Interfaces:** Produces `ecc_decode` (a0 codeword → a0 byte, a1 0 clean / 1 corrected / 2 uncorrectable; uses t0 t4 t5 t6 a2 a3 s8).

- [ ] **Step 1: Add the scenarios:**

```verilog
        // ---- S8: log -- empty entries, then the newest 8 of 10, oldest first ----
        do_reset;
        step(8'h44, 8'd0,  0, 1, 32'hA5, 0, 8'h00, "S8 SET_RISE 0");
        step(8'h20, 8'd11, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 11");
        step(8'h20, 8'd12, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 12");
        step(8'h20, 8'd13, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 13");
        step(8'h30, 8'd0,  0, 4, 32'h00000000, 0, 8'h00, "S8 FETCH_LOG 0: 4 empty entries");
        step(8'h30, 8'd1,  0, 4, 32'h000B0C0D, 0, 8'h00, "S8 FETCH_LOG 1: empty, 11, 12, 13");
        step(8'h20, 8'd14, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 14");
        step(8'h20, 8'd15, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 15");
        step(8'h20, 8'd16, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 16");
        step(8'h20, 8'd17, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 17");
        step(8'h20, 8'd18, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 18");
        step(8'h20, 8'd19, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 19");
        step(8'h20, 8'd20, 0, 1, 32'hA5, 0, 8'h00, "S8 reading 20");
        step(8'h30, 8'd0,  0, 4, 32'h0D0E0F10, 0, 8'h00, "S8 FETCH_LOG 0: 13..16 (oldest)");
        step(8'h30, 8'd1,  0, 4, 32'h11121314, 0, 8'h00, "S8 FETCH_LOG 1: 17..20 (newest)");
        step(8'h30, 8'd2,  0, 1, 32'h3C, 0, 8'h00, "S8 FETCH_LOG 2 rejected");

        // ---- S9: single bit flip corrected, scrubbed, counted once ----
        step(8'h31, 8'h02, 0, 1, 32'hA5, 0, 8'h00, "S9 FLIP_TEST entry 2, one bit");
        step(8'h30, 8'd0,  0, 4, 32'h0D0E0F10, 0, 8'h00, "S9 FETCH_LOG 0: corrected value");
        step(8'h50, 8'h00, 0, 4, 32'h40140001, 0, 8'h00, "S9 STATUS: ECC corrected = 1");
        step(8'h30, 8'd0,  0, 4, 32'h0D0E0F10, 0, 8'h00, "S9 refetch after scrub");
        step(8'h50, 8'h00, 0, 4, 32'h40140001, 0, 8'h00, "S9 STATUS: still 1 (scrubbed)");

        // ---- S10: double bit flip detected, flagged 0xFF, counted once ----
        step(8'h31, 8'h0D, 0, 1, 32'hA5, 0, 8'h00, "S10 FLIP_TEST entry 5, two bits");
        step(8'h30, 8'd1,  0, 4, 32'h11FF1314, 0, 8'h00, "S10 FETCH_LOG 1: entry 5 = FF");
        step(8'h50, 8'h00, 0, 4, 32'h40140011, 0, 8'h00, "S10 STATUS: uncorrectable = 1");
        step(8'h30, 8'd1,  0, 4, 32'h11FF1314, 0, 8'h00, "S10 refetch: still FF");
        step(8'h50, 8'h00, 0, 4, 32'h40140011, 0, 8'h00, "S10 STATUS: still 1");
        step(8'h31, 8'h10, 0, 1, 32'h3C, 0, 8'h00, "S10 FLIP_TEST bits 7:4 != 0 rejected");
```

(Entry 2 of `13..20` is 15 = `0x0F`; entry 5 is 18 = `0x12` → `0xFF`. STATUS byte 1 = latest raw 20 = `0x14`.)

- [ ] **Step 2: Run** — expected FAIL at "S8 FETCH_LOG 0".

- [ ] **Step 3: Implement** — delete `cmd_fetch:` and `cmd_flip:` from the stub block; add before `/* ---- STATUS */`:

```asm
/* ---------------------------------------------------------------- FETCH_LOG */
cmd_fetch:
    li   t0, 1
    bltu t0, s3, reply_invalid       # data must be 0 or 1
    slli s5, s3, 2                   # first entry: 0 or 4
    addi s6, s5, 4
_fe_loop:
    lw   t0, ST_LOG_HEAD(s11)        # head = oldest entry
    add  t0, t0, s5
    andi t0, t0, 7
    slli t0, t0, 2
    add  s7, t0, s11
    lw   a0, ST_LOG(s7)
    jal  ra, ecc_decode              # a0 = byte, a1 = 0/1/2
    beqz a1, _fe_send
    li   t0, 1
    bne  a1, t0, _fe_uncorr
    lw   t0, ST_ECC_CORR(s11)        # corrected: count (sat 15), scrub
    li   t1, 15
    bgeu t0, t1, _fe_scrub
    addi t0, t0, 1
    sw   t0, ST_ECC_CORR(s11)
    j    _fe_scrub
_fe_uncorr:
    lw   t0, ST_ECC_UNCORR(s11)      # uncorrectable: count (sat 15), flag 0xFF
    li   t1, 15
    bgeu t0, t1, _fe_flag
    addi t0, t0, 1
    sw   t0, ST_ECC_UNCORR(s11)
_fe_flag:
    li   a0, 0xFF
_fe_scrub:
    mv   s2, a0                      # rewrite the word so it is not counted twice
    jal  ra, ecc_encode
    sw   a0, ST_LOG(s7)
    mv   a0, s2
_fe_send:
    jal  ra, tx_byte
    addi s5, s5, 1
    bne  s5, s6, _fe_loop
    j    main_loop

/* ---------------------------------------------------------------- FLIP_TEST */
cmd_flip:
    andi t0, s3, 0xF0
    bnez t0, reply_invalid
    lw   t0, ST_LOG_HEAD(s11)
    andi t1, s3, 7
    add  t0, t0, t1
    andi t0, t0, 7
    slli t0, t0, 2
    add  t0, t0, s11
    lw   t1, ST_LOG(t0)
    li   t2, 0x40                    # position 6 (d2)
    andi t3, s3, 8
    beqz t3, _fl_apply
    li   t2, 0x840                   # positions 6 and 11 (d2, d6)
_fl_apply:
    xor  t1, t1, t2
    sw   t1, ST_LOG(t0)
    j    reply_ok
```

and append after `ecc_encode`:

```asm
# ecc_decode: a0 = codeword -> a0 = data byte, a1 = 0 clean / 1 corrected / 2 uncorrectable
ecc_decode:
    mv   s8, ra
    mv   a3, a0
    li   t4, 0                       # syndrome
    li   t6, 0xAAA                   # p1 group incl. position 1
    and  a2, a3, t6
    jal  ra, parity
    or   t4, t4, a2
    li   t6, 0xCCC                   # p2 group incl. position 2
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 1
    or   t4, t4, a2
    li   t6, 0x10F0                  # p4 group incl. position 4
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 2
    or   t4, t4, a2
    li   t6, 0x1F00                  # p8 group incl. position 8
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 3
    or   t4, t4, a2
    li   t6, 0x1FFF                  # overall parity of all 13 bits
    and  a2, a3, t6
    jal  ra, parity
    li   a1, 0
    bnez a2, _dec_odd
    beqz t4, _dec_extract            # clean
    li   a1, 2                       # s != 0, even parity: double error
    j    _dec_extract
_dec_odd:
    li   a1, 1
    li   t0, 12
    bltu t0, t4, _dec_bad            # s > 12 cannot be a single error
    li   t0, 1
    sll  t0, t0, t4                  # s = 0 -> bit 0 (overall parity bit)
    xor  a3, a3, t0
    j    _dec_extract
_dec_bad:
    li   a1, 2
_dec_extract:
    srli t0, a3, 3
    andi a0, t0, 0x01
    srli t0, a3, 4
    andi t0, t0, 0x0E
    or   a0, a0, t0
    srli t0, a3, 5
    andi t0, t0, 0xF0
    or   a0, a0, t0
    mv   ra, s8
    ret
```

- [ ] **Step 4: Assemble, run** — PASS. **Step 5:** regression green; commit "Flood terminal: ECC log fetch with scrubbing, fault injection" + push.

---

### Task 7: Remote threshold update with order check

**Files:** Modify `flood_terminal.s`, `tb_soc_flood.v`.

- [ ] **Step 1: Add the scenarios:**

```verilog
        // ---- S11: remote threshold update (F4) ----
        do_reset;
        step(8'h44, 8'd0,   0, 1, 32'hA5, 0, 8'h00, "S11 SET_RISE 0");
        step(8'h41, 8'h20,  0, 1, 32'h3C, 0, 8'h00, "S11 SET_ALERT without STAGE rejected");
        step(8'h40, 8'h03,  0, 1, 32'hA5, 0, 8'h00, "S11 STAGE_HIGH 0x03");
        step(8'h50, 8'h00,  0, 4, 32'h80000000, 0, 8'h00, "S11 STATUS: stage pending");
        step(8'h41, 8'h20,  0, 1, 32'hA5, 0, 8'h00, "S11 SET_ALERT 0x0320 = 8.00 m");
        step(8'h20, 8'd120, 0, 1, 32'hA5, 1, 8'h10, "S11 8.00 m -> Alert under new threshold");
        step(8'h40, 8'h04,  0, 1, 32'hA5, 0, 8'h00, "S11 STAGE_HIGH 0x04");
        step(8'h41, 8'h4C,  0, 1, 32'h3C, 0, 8'h00, "S11 Alert 11.00 m > Warning rejected");
        step(8'h42, 8'h29,  0, 1, 32'h3C, 0, 8'h00, "S11 stage consumed by the rejection");
        step(8'h40, 8'h04,  0, 1, 32'hA5, 0, 8'h00, "S11 STAGE_HIGH 0x04");
        step(8'h42, 8'h29,  0, 1, 32'h3C, 0, 8'h00, "S11 Warning = Danger (10.65) rejected");
        step(8'h40, 8'h03,  0, 1, 32'hA5, 0, 8'h00, "S11 STAGE_HIGH 0x03");
        step(8'h43, 8'hE8,  0, 1, 32'hA5, 0, 8'h00, "S11 SET_DANGER 0x03E8 = 10.00 m");
        step(8'h20, 8'd160, 0, 1, 32'hA5, 1, 8'hC0, "S11 10.00 m -> Danger under new threshold");
        step(8'h20, 8'd120, 0, 1, 32'hA5, 1, 8'h10, "S11 rejected updates changed nothing");
```

- [ ] **Step 2: Run** — expected FAIL at "S11 STAGE_HIGH 0x03" (stub replies `3C`).

- [ ] **Step 3: Implement** — delete `cmd_stage:`, `cmd_set_alert:`, `cmd_set_warning:`, `cmd_set_danger:` from the stub block (leaving only the comment and `j reply_invalid` — delete those two lines as well; nothing jumps there any more), and add before `/* ---- STATUS */`:

```asm
/* ---------------------------------------------------------------- thresholds (F4) */
cmd_stage:
    slli t0, s3, 8
    sw   t0, ST_STAGE(s11)
    li   t0, 1
    sw   t0, ST_STAGE_PENDING(s11)
    j    reply_ok

cmd_set_alert:
    li   s5, ST_THR_ALERT
    j    set_threshold
cmd_set_warning:
    li   s5, ST_THR_WARNING
    j    set_threshold
cmd_set_danger:
    li   s5, ST_THR_DANGER
    # fall through

# set_threshold: s5 = offset of the threshold; commit (stage | DATA) only if
# Alert < Warning < Danger still holds. The stage is consumed either way.
set_threshold:
    lw   t0, ST_STAGE_PENDING(s11)
    sw   zero, ST_STAGE_PENDING(s11)
    beqz t0, reply_invalid
    lw   t0, ST_STAGE(s11)
    or   t0, t0, s3                  # candidate value (cm)
    lw   t1, ST_THR_ALERT(s11)
    lw   t2, ST_THR_WARNING(s11)
    lw   t3, ST_THR_DANGER(s11)
    li   t4, ST_THR_ALERT
    bne  s5, t4, _set_w
    mv   t1, t0
_set_w:
    li   t4, ST_THR_WARNING
    bne  s5, t4, _set_d
    mv   t2, t0
_set_d:
    li   t4, ST_THR_DANGER
    bne  s5, t4, _set_check
    mv   t3, t0
_set_check:
    bge  t1, t2, reply_invalid       # strict order: Alert < Warning < Danger
    bge  t2, t3, reply_invalid
    add  t4, s11, s5
    sw   t0, 0(t4)
    j    reply_ok
```

- [ ] **Step 4: Assemble, run** — PASS. **Step 5:** regression green; commit "Flood terminal: remote threshold update with order check" + push.

---

### Task 8: Official GNU build, bit-exact ROM check, firmware mutation check

**Files:** Create `CoreX/firmware/Makefile`, `CoreX/sim/check_rom.py`, `CoreX/sim/mutate_flood.sh`; modify `CoreX/.gitignore` (`firmware/build/`).

- [ ] **Step 1: Makefile** `CoreX/firmware/Makefile`:

```make
# Official build with the RISC-V GNU toolchain: assembly -> .elf/.bin/.dump.
#   make            build every *.s into build/
#   make check      verify each build/*.bin is bit-identical to its ROM
TOOLCHAIN ?= $(HOME)/opt/riscv/bin/riscv64-unknown-elf-
ARCH      := -march=rv32i_zmmul -mabi=ilp32
SRCS      := $(wildcard *.s)
NAMES     := $(SRCS:.s=)

all: $(NAMES:%=build/%.bin) $(NAMES:%=build/%.dump)

build:
	mkdir -p build
build/%.o: %.s | build
	$(TOOLCHAIN)as $(ARCH) -o $@ $<
build/%.elf: build/%.o
	$(TOOLCHAIN)ld -m elf32lriscv -Ttext=0x00400000 -e _start -o $@ $<
build/%.bin: build/%.elf
	$(TOOLCHAIN)objcopy -O binary $< $@
build/%.dump: build/%.elf
	$(TOOLCHAIN)objdump -d $< > $@

check: all
	python3 ../sim/check_rom.py build

clean:
	rm -rf build
.PHONY: all check clean
```

- [ ] **Step 2: Checker** `CoreX/sim/check_rom.py`:

```python
#!/usr/bin/env python3
"""Check every firmware ROM against the GNU toolchain's binary (bit-exact).

    python3 sim/check_rom.py firmware/build     (run by `make check`)
"""
import re
import struct
import sys
from pathlib import Path

ROMS = {"organizer_uart": "IMEM_ECHO", "organizer_gpio": "IMEM_ORG_GPIO",
        "organizer_main": "IMEM_TESTFW", "uart_echo_guide": "IMEM_ECHO_GUIDE",
        "gpio_example": "IMEM_GPIO", "gpio_follow": "IMEM_GPIO_FOLLOW",
        "flood_terminal": "IMEM_FLOOD"}
IMEM = Path(__file__).resolve().parent.parent / "modules" / "imem"


def main():
    build = Path(sys.argv[1] if len(sys.argv) > 1 else "firmware/build")
    bad = 0
    for src, rom in ROMS.items():
        b = (build / f"{src}.bin").read_bytes()
        gnu = [struct.unpack("<I", b[i:i + 4])[0] for i in range(0, len(b), 4)]
        mine = [int(w, 16) for w in
                re.findall(r"r_Rom\[\d+\] = 32'h([0-9A-F]{8})", (IMEM / f"{rom}.v").read_text())]
        ok = gnu == mine
        bad += not ok
        print(f"{src:16s} -> {rom:17s} {len(gnu):4d} words  {'IDENTICAL' if ok else 'DIFFERENT'}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
```

- [ ] **Step 3: Run** — `cd CoreX/firmware && make check`. Expected: all 7 `IDENTICAL`. Add `firmware/build/` to `CoreX/.gitignore`.

- [ ] **Step 4: Mutation script** `CoreX/sim/mutate_flood.sh` (proves `tb_soc_flood` catches real firmware bugs):

```bash
#!/usr/bin/env bash
# Each mutant must make tb_soc_flood FAIL. Run from CoreX/.
set -u
cd "$(dirname "$0")/.."
W=sim/build/mutants; rm -rf "$W"; mkdir -p "$W"
S3="modules/top/stage3_top.v modules/Address_Decoder.v modules/alu.v modules/BRANCH_COMPARATOR.v \
modules/Control_Unit.v modules/CRC16_Unit.v modules/Datapath_Mux.v modules/dmem/DMEM.v \
modules/GPIO.v modules/GPIO_PADS.v modules/IMM_GENERATOR.v modules/LSU.v modules/MULT_Unit.v \
modules/PC_Unit.v modules/Register_File.v modules/UART.v"
mut() { # name  sed-expression
  sed "$2" firmware/flood_terminal.s > "$W/$1.s"
  if cmp -s firmware/flood_terminal.s "$W/$1.s"; then echo "$1: PATTERN NOT FOUND"; return; fi
  python3 sim/rv32_asm.py "$W/$1.s" "$W/$1_rom.v" > /dev/null
  iverilog -g2012 -o "$W/$1.out" $S3 "$W/$1_rom.v" testbench/soc/tb_soc_flood.v
  (cd "$W" && timeout 600 vvp -n "$1.out" > "$1.log" 2>&1)
  if grep -q "tb_soc_flood PASSED" "$W/$1.log"; then echo "$1: SURVIVED"; else echo "$1: killed"; fi
}
mut skip_crc        's/^    bne  t0, s4, cmd_badcrc/    nop/'
mut gt_not_ge       's/^    blt  t1, t0, _rd_class_done/    bge  t0, t1, _rd_class_done/'
mut no_scrub        's/^    sw   a0, ST_LOG(s7)/    nop/'
mut short_timeout   's/^\.equ RX_TIMEOUT_LOOPS,   1000/.equ RX_TIMEOUT_LOOPS,   20/'
mut level_button    's/^    bnez t1, _cb_ret .*# still held.*$/    nop/'
mut no_order_check  's/^    bge  t2, t3, reply_invalid/    nop/'
mut wrong_calib     's/^    addi t1, t1, 200/    addi t1, t1, 195/'
```

(`gt_not_ge` turns `level >= threshold` into `level > threshold` for all three classes.)

- [ ] **Step 5: Run** — `bash sim/mutate_flood.sh`. Expected: every line `killed`. Commit "Flood terminal: GNU build, bit-exact ROM check, mutation check" + push.

---

### Task 9: ChipInventor platform version, paste file, docs

**Files:** Create `CoreX/testbench/platform/tb_platform_flood.v`; modify `CoreX/sim/make_paste_hdl.py` (`ROMS["flood"] = "IMEM_FLOOD"`), `CoreX/run_all_tests.sh`, `CoreX/chipinventor/README.md`, `STAGE3_PLAN.md`.

- [ ] **Step 1: Platform testbench** — `tb_platform_flood.v` is `tb_soc_flood.v` restricted to the scenarios a platform reviewer wants to see, with only top-level signals dumped. Create it by copying `tb_soc_flood.v` and keeping only S1, S2, S3, S4/S5a, S6, S8, S9, S10 blocks (delete S5b, S5c, S7, S11, S12, S13 blocks and the `c16` register), renaming the three `tb_soc_flood` strings to `tb_platform_flood`, and replacing the header comment's first line with:

```verilog
// ChipInventor platform test: flood telemetry terminal. Paste
// CoreX/chipinventor/hdl_flood.v as the design; same checks as tb_soc_flood.v,
// fewer scenarios so the run and waveform stay small.
```

- [ ] **Step 2: Register** — add `"flood": "IMEM_FLOOD"` to `ROMS` in `make_paste_hdl.py`; in `run_all_tests.sh` canvas section add:

```bash
  add tb_canvas_flood       testbench/soc/tb_soc_flood.v            "$PASTE/hdl_flood.v"
  add tb_platform_flood     testbench/platform/tb_platform_flood.v  "$PASTE/hdl_flood.v"
```

Run `./run_all_tests.sh flood`. Expected: `tb_soc_flood`, `tb_canvas_flood`, `tb_platform_flood` PASS.

- [ ] **Step 3: Regenerate paste files** — `python3 sim/make_paste_hdl.py ../hdl_stage3.v chipinventor`; add to `chipinventor/README.md` the row:

```markdown
| `hdl_flood.v` | **KelantanFloodLink flood terminal** | `testbench/platform/tb_platform_flood.v` | `tb_platform_flood PASSED` |
```

- [ ] **Step 4: Record progress** — append to `STAGE3_PLAN.md` a dated section: firmware done, test counts, the `VERIFIED ./emu` lines location (`sim/build/tb_soc_flood/run.log`), mutation results, paste files. Full regression green.

- [ ] **Step 5: Commit** "Flood terminal: platform testbench and ready-to-paste hdl_flood.v" + push.
