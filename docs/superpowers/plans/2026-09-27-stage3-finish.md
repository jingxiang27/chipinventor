# Stage 3 Finish Implementation Plan (27–30 Sep 2026)

> **Progress (2026-09-27 night):** Task 3 partly done (Stage 2 proof moved to `stage_2/`, rest of
> `_to_review/` deleted; README still to write). Tasks 4R-1 (platform 8/8, `apps/rack_sentinel/evidence/`),
> 4R-3 (`apps/rack_sentinel/report/`, 7 pages) and 4R-4 (`report/video_script.md`) done ahead of the
> vote; 4R-2 open: the rack canvas UART parameter is 1, so set it to 0 and retake the screenshot. Task 6 is
> **deferred by the user** (keep the repo private so other teams cannot see it). The rack report lives
> in `CoreX/apps/rack_sentinel/report/` (not `Reports/Stage3_Rack/`), and the `./emu` line check
> must grep `'\./emu -d` (the table header also starts with `./emu`).

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Take the finished engineering to a complete, verified Stage 3 submission (PDF report,
GitHub link, YouTube video, source and firmware in binary and assembly) before **30 Sep 2026,
23:59 MYT**, for whichever application the team votes for.

**Architecture:** One SoC (RVBL-2 + GPIO + UART + GPIO_PADS) and two finished applications that
differ only in the IMEM ROM: **KelantanFloodLink** (`IMEM_FLOOD`, flood files in
`CoreX/firmware/`, `CoreX/chipinventor/`, `Reports/Stage3/`) and **RackSentinel**
(`IMEM_DATA_CENTER`, everything in `CoreX/apps/rack_sentinel/`). The team votes on the idea
(Task 2). Tasks 1, 3, 5, 6 and 7 run for either outcome; Task 4F runs only if the flood app wins,
Tasks 4R-1 to 4R-4 only if RackSentinel wins.

**Tech Stack:** Verilog (iverilog 12, `-g2012`), RISC-V GNU toolchain in `~/opt/riscv`
(`riscv64-unknown-elf-`, `-march=rv32i_zmmul -mabi=ilp32`), Python 3, Node + `docx` (report),
LibreOffice (`soffice`, docx → PDF), ChipInventor web platform, `gh` CLI.

**Spec:** `Guide/Submission Guide_Stage__Block_Guide_Stage_3.pdf` (deliverables);
`docs/superpowers/specs/2026-09-25-flood-terminal-design.md` (flood app);
`CoreX/apps/rack_sentinel/SPEC.md` (RackSentinel); status table in `STAGE3_PLAN.md`.

## Global Constraints

- Deadline: all deliverables submitted on the ChampionCHIP platform by **30 Sep 2026, 23:59 MYT**; late submissions are not accepted.
- Report: "topics 1 to 5 of this document in PDF format, with a maximum of 7 pages and a maximum file size of 10 MB".
- Report styling (user rule): black, white and shades of grey only for all text, headings, dividers, borders and structural elements.
- Block diagram: "It is mandatory to include in the report the block diagram generated directly in ChipInventor".
- Video: maximum 8 minutes, in the order Technical part → Application logic (emulator ↔ processor) → Pitch.
- Expected files: report PDF, GitHub link, YouTube link, all source (Verilog etc.), firmware "in both binary and assembly formats".
- Integrity: "Evaluators may reproduce the simulation and execution flow on AWS using the submitted files". Every claim must be reproducible from the repo.
- Never push to the ChipInventor canvas, and never commit, without a green `cd CoreX && ./run_all_tests.sh` (currently 63/63).
- Never commit `CCX_Malaysia_Edition_Stage_3/` (organizer, confidential) or `Report_Equire13/` (another team's work); both are gitignored.
- Commits end with the two attribution lines used throughout this repo (`Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` and the `Claude-Session:` line).
- The user deletes files; the agent only moves candidates to `_to_review/`.

## Review Focus

- **Canvas ROM differs from the submitted firmware.** The canvas is edited by hand, so one stale word (as the flood timeout word is today) means the "ChipInventor block diagram" design is not the firmware in `release/`. Expected: `python3 sim/make_paste_hdl.py --identify ../hdl_stage3.v` prints the winning tag (`flood` or `rack`). Test in Task 1 and Task 4R-2.
- **The report grows past 7 pages or 10 MB** when the links, the real screenshots or a rewritten section go in. Expected: `pdfinfo` shows `Pages: 7` or fewer and the file is under 10 MB. Test in Task 4F, Task 4R-3 and Task 7.
- **The repo shared with evaluators contains confidential or foreign material**, or cannot be opened. Expected: `git ls-files` has no `CCX_Malaysia_Edition_Stage_3/` or `Report_Equire13/` path, and the evaluators can open the repo. Test in Task 6.
- **The ./emu lines in the report differ from the verified ones.** Expected: every `./emu` line in the report equals a line of the app's `emu_runs.txt`, which the runner already checks against the testbench. Test in Task 4F and Task 4R-3.
- **A ChipInventor platform batch is cut at ~3 ms and prints no summary.** Expected: each RackSentinel run is pasted as its own batch (`FIRST_RUN = LAST_RUN = k`) and ends with `tb_platform_rack PASSED`. Test in Task 4R-1.

---

### Task 1: Bring the flood canvas ROM up to date and verify the export

The timeout fix changed exactly one IMEM_FLOOD word; the canvas still holds the old one.

**Files:**
- Modify: `hdl_stage3.v` (replaced by the new export)
- Modify (regenerated): `CoreX/chipinventor/hdl_*.v`, `CoreX/apps/rack_sentinel/hdl_rack.v`
- Delete: `CoreX/chipinventor/hdl_chipinventor_flood.v` (untracked duplicate of an old export; the user deletes it)

**Interfaces:**
- Consumes: `CoreX/firmware/release/flood_terminal/firmware.txt` (406 lines, the correct ROM).
- Produces: `hdl_stage3.v` = the canvas export with the correct IMEM_FLOOD, identified as `flood`.

- [ ] **Step 1: Show the check fails today**

Run: `cd CoreX && python3 sim/make_paste_hdl.py --identify ../hdl_stage3.v`
Expected: `unknown` (the export's IMEM_FLOOD still holds `32'h3E800313` at `32'h004003E8`).

- [ ] **Step 2 (user, ChipInventor): fix the word, check the UART parameter, export**

In the IMEM_FLOOD block, change this line:
```
32'h004003E8: r_Instruction = 32'h3E800313;
```
to:
```
32'h004003E8: r_Instruction = 32'h00BEC337;
```
Check that the UART block shows `TX_ON_TXDATA_WRITE = 0`. Export `hdl.v`, then save it over the
repo root `hdl_stage3.v`.

- [ ] **Step 3: Verify the export is identified**

Run: `cd CoreX && python3 sim/make_paste_hdl.py --identify ../hdl_stage3.v && grep -c "TX_ON_TXDATA_WRITE(0)" ../hdl_stage3.v`
Expected: `flood` and `1`.

- [ ] **Step 4: Regenerate the paste files and run the regression**

```bash
cd CoreX
python3 sim/make_paste_hdl.py ../hdl_stage3.v chipinventor
python3 sim/make_paste_hdl.py ../hdl_stage3.v apps/rack_sentinel rack
./run_all_tests.sh 2>&1 | tail -4
```
Expected: `63 passed, 0 failed` and no `STALE` line.

- [ ] **Step 5: Commit**

```bash
git add hdl_stage3.v CoreX/chipinventor/hdl_*.v CoreX/apps/rack_sentinel/hdl_rack.v
git commit -m "Canvas export with the timeout-fixed IMEM_FLOOD; paste files regenerated"
git push
```

---

### Task 2: Team vote (gate for Task 4)

**Files:**
- Modify: `STAGE3_PLAN.md` (status table row "Team vote")

- [ ] **Step 1 (team):** Everyone reads `CoreX/apps/rack_sentinel/IDEA.md`, then votes for **flood** or **rack**. The vote must finish before the video is recorded.
- [ ] **Step 2: Record the result.** In `STAGE3_PLAN.md`, change this row:
```
| Team vote flood vs rack | ⬜ by idea, using `CoreX/apps/rack_sentinel/IDEA.md`, before the video |
```
to (with the winner filled in, e.g. `rack`):
```
| Team vote flood vs rack | ✅ 2026-09-DD: **rack** wins — Tasks 4R-1..4R-4 |
```
- [ ] **Step 3: Commit**
```bash
git add STAGE3_PLAN.md && git commit -m "Record the team vote: <winner>" && git push
```

---

### Task 3: Repository ready for evaluators (either outcome)

**Files:**
- Create: `README.md` (repo root)
- Delete (user): `_to_review/`
- Modify: `.gitignore` (add `Reports/Stage3/Stage3_Report_test.pdf`, the user's scratch PDF)

**Interfaces:**
- Consumes: the paths listed below. Each must exist; check with `ls` before writing.
- Produces: the page an evaluator lands on from the GitHub link.

- [ ] **Step 1: Write the failing reproduction check.** From a fresh clone, try to follow the README:

```bash
rm -rf /tmp/claude-1000/repro && git clone -q --branch stage3 . /tmp/claude-1000/repro
test -f /tmp/claude-1000/repro/README.md && echo HAS_README || echo NO_README
```
Expected: `NO_README`.

- [ ] **Step 2: Create `README.md`.** Keep the line for the winning app and delete the other:

```markdown
# CoreX: RVBL-2 RISC-V SoC with GPIO and UART (ChampionCHIP eXperience Malaysia, Stage 3)

Team CoreX: Law Hui Tan, Chia Jing Xiang, Ooi Chin Ming, Lee Wen Yi, Leow Jia Jun.

## Where things are
| What | Path |
|---|---|
| RTL (all blocks) | `CoreX/modules/` |
| Canvas export (ChipInventor `hdl.v`) | `hdl_stage3.v` |
| Ready-to-paste designs for the ChipInventor simulator | `CoreX/chipinventor/hdl_*.v` |
| Official test firmware testbench | `CoreX/testbench/soc/tb_official_testfw.v` |
| **Application (flood): KelantanFloodLink** | `CoreX/firmware/flood_terminal.s`, release files in `CoreX/firmware/release/flood_terminal/` |
| **Application (rack): RackSentinel** | `CoreX/apps/rack_sentinel/` (release files in `release/`) |
| Report source | `Reports/Stage3/` |

## Firmware (binary and assembly)
Each `release/` folder holds `main.s` (assembly), `firmware.bin` (binary), `firmware.txt` (IMEM
case lines), `firmware.dmp` and `firmware.elf`, built with the organizer's RVBL-Firmware-Builder
(`make`). The binary is bit-identical to our own GNU build and to the IMEM ROM.

## Reproduce
    cd CoreX && ./run_all_tests.sh        # iverilog 12; 63 testbenches, expect "63 passed, 0 failed"
    cd CoreX && python3 sim/emu_sim.py --file firmware/release/flood_terminal/emu_runs.txt
    cd CoreX && python3 sim/emu_sim.py --design apps/rack_sentinel/hdl_rack.v --file apps/rack_sentinel/emu_runs.txt
`sim/emu_sim.py` replays `./emu` command lines on the simulated chip with the option semantics of
the organizer's `emu.c`.

## Known platform limitation
The ChipInventor export drops the connection to a custom block's `inout` port. Add
`.pins_io (pins_io[7:0])` to the `GPIO_PADS` instance, or run `CoreX/sim/patch_hdl_pins.py`.
```

- [ ] **Step 3: Check every path in the README exists**

```bash
for p in CoreX/modules hdl_stage3.v CoreX/chipinventor CoreX/testbench/soc/tb_official_testfw.v \
  CoreX/firmware/flood_terminal.s CoreX/firmware/release/flood_terminal CoreX/apps/rack_sentinel \
  Reports/Stage3 CoreX/sim/emu_sim.py CoreX/sim/patch_hdl_pins.py; do test -e "$p" || echo "MISSING $p"; done
```
Expected: no output.

- [ ] **Step 4 (user): delete the review folder and the duplicate export**

```bash
git rm -r -q _to_review
rm -f CoreX/chipinventor/hdl_chipinventor_flood.v
echo "Reports/Stage3/Stage3_Report_test.pdf" >> .gitignore
```

- [ ] **Step 5: Run the reproduction from a fresh clone**

```bash
git add -A README.md .gitignore && git commit -m "Root README for evaluators; remove reviewed Stage 2 leftovers"
rm -rf /tmp/claude-1000/repro && git clone -q --branch stage3 . /tmp/claude-1000/repro
cd /tmp/claude-1000/repro/CoreX && ./run_all_tests.sh 2>&1 | tail -2
```
Expected: `63 passed, 0 failed`. This proves the repo reproduces without local-only files.

- [ ] **Step 6: Push**

```bash
git push
```

---

### Task 4F: Finish the flood report (only if flood wins)

**Files:**
- Modify: `Reports/Stage3/build_report.js:13-16` (`VIDEO`, `GITHUB`)
- Regenerate: `Reports/Stage3/Stage3_Report.docx`, `Stage3_Report.pdf`

**Interfaces:**
- Consumes: the YouTube URL (Task 5), and the GitHub URL `https://github.com/jingxiang27/chipinventor` (or the submission repo from Task 6).

- [ ] **Step 1: Write the failing check**

```bash
cd Reports/Stage3 && pdftotext Stage3_Report.pdf - | grep -c "\[YouTube link\]\|\[GitHub link\]"
```
Expected: `1` or more (the placeholders are still there).

- [ ] **Step 2: Fill in the links** (in `build_report.js`)

```js
const VIDEO  = 'https://youtu.be/<id>';
const GITHUB = 'https://github.com/jingxiang27/chipinventor';
```

- [ ] **Step 3: Rebuild and check the page count, size, placeholders and ./emu lines**

```bash
cd Reports/Stage3 && npm run build >/dev/null 2>&1
pdfinfo Stage3_Report.pdf | grep Pages                       # Expected: Pages: 7 (or fewer)
stat -c %s Stage3_Report.pdf                                  # Expected: < 10000000
pdftotext Stage3_Report.pdf - | grep -c "\[YouTube link\]\|\[GitHub link\]\|PLACEHOLDER"   # Expected: 0
grep -o "'\./emu[^']*'" build_report.js | tr -d "'" | sort > /tmp/claude-1000/rep.txt
grep "^\./emu" ../../CoreX/firmware/release/flood_terminal/emu_runs.txt | sort | diff - /tmp/claude-1000/rep.txt && echo EMU-LINES-MATCH
```

- [ ] **Step 4: Commit**

```bash
git add Reports/Stage3 && git commit -m "Report: video and GitHub links" && git push
```

---

### Task 4R-1: RackSentinel platform evidence (only if rack wins)

**Files:**
- Create: `CoreX/simulation_log/Stage_3/rack_sentinel/platform_rack_R1.png` … `platform_rack_R8.png`

**Interfaces:**
- Consumes: `CoreX/apps/rack_sentinel/hdl_rack.v` (design) and `tb_platform_rack.v` (testbench).
- Produces: eight screenshots for Task 4R-3's Figure 8.

- [ ] **Step 1 (user, ChipInventor):** Paste `hdl_rack.v` as the design and `tb_platform_rack.v` as the testbench. For each k from 1 to 8, set:
```verilog
    localparam integer FIRST_RUN = k;
    localparam integer LAST_RUN  = k;
```
Run it, check the log ends with `tb_platform_rack PASSED` and `$finish called at` (1.2–2.6 ms), and save a screenshot as `platform_rack_Rk.png`.
- [ ] **Step 2: Check the screenshots match the verified lines.** For each image, the `./emu` line shown must equal line k of the `./emu` lines in `CoreX/apps/rack_sentinel/emu_runs.txt`. Read each image and compare by eye; no OCR is required.
- [ ] **Step 3: Commit**
```bash
git add CoreX/simulation_log/Stage_3/rack_sentinel && git commit -m "RackSentinel platform logs R1-R8" && git push
```

---

### Task 4R-2: Canvas swap to IMEM_DATA_CENTER (only if rack wins)

**Files:**
- Modify: `hdl_stage3.v` (new export)
- Replace: `Reports/Stage3_Rack/figures/canvas.png` and `canvas_peripherals.png`, as copies from `Reports/Stage3/figures/` (Task 4R-3 creates the folder; do this task after its Step 1)

- [ ] **Step 1 (user, ChipInventor):** Replace the IMEM block's case lines with the 476 lines of `CoreX/apps/rack_sentinel/release/firmware.txt`, rename the block `IMEM_DATA_CENTER`, then export and save over `hdl_stage3.v`. Take the high-resolution canvas screenshot (Firefox console: `:screenshot --dpr 4`).
- [ ] **Step 2: Verify**
```bash
cd CoreX && python3 sim/make_paste_hdl.py --identify ../hdl_stage3.v    # Expected: rack
python3 sim/make_paste_hdl.py ../hdl_stage3.v chipinventor
python3 sim/make_paste_hdl.py ../hdl_stage3.v apps/rack_sentinel rack
./run_all_tests.sh 2>&1 | tail -3                                        # Expected: 63 passed, 0 failed, no STALE
```
- [ ] **Step 3: Crop the close-up.** This crops the same region as the flood figure; if the canvas layout moved, adjust the box so GPIO, GPIO_PADS and UART are inside.
```bash
cd Reports/Stage3_Rack/figures && python3 -c "
from PIL import Image
im=Image.open('canvas.png').convert('RGB'); s=im.size[0]/1600
im.crop(tuple(int(v*s) for v in (262,440,640,662))).save('canvas_peripherals.png')"
```
- [ ] **Step 4: Commit**
```bash
git add hdl_stage3.v CoreX/chipinventor CoreX/apps/rack_sentinel/hdl_rack.v Reports/Stage3_Rack/figures
git commit -m "Canvas: IMEM_DATA_CENTER (RackSentinel)" && git push
```

---

### Task 4R-3: RackSentinel report (only if rack wins)

§2 (integration) and §3 (official testbench) are shared with the flood report word for word;
rewrite §1, §4, §5, §6, the title block, Table 1 (key facts), Table 2 (compliance) and Figures 1,
7 and 8.

**Files:**
- Create: `Reports/Stage3_Rack/` (copy of `Reports/Stage3/`, excluding `node_modules`, the PDF and the DOCX)
- Create: `Reports/Stage3_Rack/figures/fig_context.png`, `fig_flow.png` (from a modified `diag.py`)
- Modify: `Reports/Stage3_Rack/build_report.js`

**Interfaces:**
- Consumes: facts from `CoreX/apps/rack_sentinel/SPEC.md` and `emu_runs.txt`, and the screenshots from Task 4R-1 and Task 4R-2.
- Produces: `Reports/Stage3_Rack/Stage3_Report.pdf` (7 pages or fewer).

- [ ] **Step 1: Copy the report folder**
```bash
mkdir -p Reports/Stage3_Rack && cd Reports/Stage3 && \
cp -r build_report.js package.json .gitignore figures ../Stage3_Rack/ && cd ../Stage3_Rack && npm install >/dev/null
```

- [ ] **Step 2: Write the failing checks** (they must fail on the copied flood content)
```bash
cd Reports/Stage3_Rack && npm run build >/dev/null 2>&1
pdftotext Stage3_Report.pdf - | grep -ci "flood\|river\|Kelantan\|siren"      # Expected now: > 0; target: 0
grep -o "'\./emu[^']*'" build_report.js | tr -d "'" | sort > /tmp/claude-1000/rep.txt
grep "^\./emu" ../../CoreX/apps/rack_sentinel/emu_runs.txt | sort | diff -q - /tmp/claude-1000/rep.txt   # Expected now: differ
```

- [ ] **Step 3: Redraw Figures 1 and 7.** In `Reports/Stage3_Rack/figures/diag.py`, replace the text of the context figure's boxes as follows (the coordinates stay the same):

| Box | New text |
|---|---|
| Host | `'Host PC running ./emu'`; boxes `['DCIM (management system)','commands, log, energy']` and `['Rack sensors','(demo: sent by ./emu)']` |
| SoC | `['RVBL-2 SoC (25 MHz)','RV32I + Zmmul + Xicrc','firmware: rack_sentinel.s','CRC check (crcb)','V x I (mul), Wh (mulhu)','classify, ECC log, EPO']` |
| Outputs | `['Rack outputs','P4 fan boost','P5 fans max','P6 overload','P7 EPO']` |
| Inputs | `['Reset (P0)','Leak sensor (P1)']`, with the arrow label `'P1-P0 (-i)'` |
| Caption line | `'The EPO is decided on the chip; the DCIM only reports and reconfigures.'` |

In the flow figure, set the handler boxes to:
```python
hs=[(10,'TEMP 0x20',['temp = 5 x raw (mul)','class vs 27/32/35 C','runaway >= 2.0 C','EPO; ECC log']),
    (286,'CURRENT 0x21',['P = V x I (mul)','overload >= limit','energy += P','P6 overload']),
    (562,'SET 0x40-0x46',['thresholds (ordered)','runaway limit','voltage 180-254 V','power limit']),
    (838,'STATUS 0x50-0x52',['flags, temp, current','ENERGY: E/300 by','mulhu; COUNTERS','FETCH/FLIP: ECC log'])]
```
Also change the Boot box to `['Boot','DATADIR |= 0xF0','230 V, 5.9 kW, 27/32/35']` and the Wait box to `['Wait for CMD','poll RXDONE forever;','poll P0 reset, P1 leak']`. Then run `python3 diag.py` and convert with `magick -density 150 fig_X.svg fig_X.png`, as in the flood figures.

- [ ] **Step 4: Rewrite the application sections in `build_report.js`.** Replace the title constants and the content of §1, §4, §5 and §6 with the following facts, which come from `SPEC.md` and the verified results:
  - **Title:** `RackSentinel`, subtitle `A data-centre rack thermal and power guardian on the RVBL-2 RISC-V SoC with GPIO and UART`.
  - **Key facts (Table 1):** firmware `rack_sentinel.s`, 476 instructions (1,904 B), 14 commands; `tb_soc_rack.v` 380 checks, 0 failures; 15 of 15 planted bugs caught; 8 `./emu` runs; platform: 8 one-run batches (Task 4R-1); regression 63/63.
  - **§1 lead:** a controller for one rack in a Johor data hall. It reads inlet temperature and feed current over the UART, drives fan boost (P4), fans at maximum (P5), an overload alarm (P6) and a latching EPO (P7), and watches a leak sensor (P1) and an operator reset (P0).
  - **§4.1 context:** ASHRAE classes (Normal < 27.0 °C, Warm ≥ 27.0, Hot ≥ 32.0 as the A1 allowable maximum, Critical ≥ 35.0 as the A2 allowable maximum); overload at 80% of a 32 A / 230 V feed = 5.9 kW.
  - **§4.2 input, Table 4:** the command table from `SPEC.md` §4 (14 rows).
  - **§4.3 processing and output:** `SPEC.md` §5 (class, runaway, latching EPO and its reset rule, power, energy, log) and the `-o` values 0x00/0x10/0x20/0xA0, +0x40 for overload, +0x80 for EPO.
  - **§4.5 Table 5:** the 8 names and `./emu` lines exactly as in `CoreX/apps/rack_sentinel/emu_runs.txt`.
  - **§5:** keep the UART-handling and CRC subsections (they are the same code). Replace 5.3 with "Calibration, power and energy with Zmmul": `mul` for 5 × raw, `mul` for V × I in 0.2 W units, `mul` for limit × 500, and **Wh = mulhu(E, 0xDA740DA8) >> 8 = E / 300, exact for every 32-bit E (checked exhaustively)**, with the code:
    ```
    lw    t0, ST_ENERGY(s11)
    li    t1, WH_RECIP        # 0xDA740DA8 = ceil(2^40 / 300)
    mulhu t0, t0, t1
    srli  s5, t0, WH_SHIFT    # 8
    ```
    Replace 5.4 with "Latching EPO, leak sensor and ECC log": `check_inputs` polls P1 while idle; a new P0 press clears the EPO only if not Critical, the latest reading is not a runaway, and there is no leak.
  - **§6:** 380 checks over 14 scenarios; 15 mutants (list them from `mutate.sh`); `tb_platform_rack.v` in 8 batches; `emu_sim.py` replays 8/8; the same remaining issues as the flood report (pins_io export, 10 s simulated timeout, fixed sampling interval).
  - **Figure 8:** the platform screenshots from Task 4R-1 (stack two of them, as `plat_flood_R1R2_R6.png` does).

- [ ] **Step 5: Run the checks until they pass**
```bash
cd Reports/Stage3_Rack && npm run build >/dev/null 2>&1
pdfinfo Stage3_Report.pdf | grep Pages                                        # Expected: Pages: 7 (or fewer)
stat -c %s Stage3_Report.pdf                                                   # Expected: < 10000000
pdftotext Stage3_Report.pdf - | grep -ci "flood\|river\|Kelantan\|siren"       # Expected: 0
grep -o "'\./emu[^']*'" build_report.js | tr -d "'" | sort > /tmp/claude-1000/rep.txt
grep "^\./emu" ../../CoreX/apps/rack_sentinel/emu_runs.txt | sort | diff - /tmp/claude-1000/rep.txt && echo EMU-LINES-MATCH
```
Render the pages (`pdftoppm -png -r 70`) and look at every page: nothing overflows, no code block splits across pages, and only greyscale appears apart from the screenshots.

- [ ] **Step 6: Commit**
```bash
git add Reports/Stage3_Rack && git commit -m "RackSentinel report" && git push
```

---

### Task 4R-4: RackSentinel video script (only if rack wins)

**Files:**
- Create: `Reports/Stage3_Rack/video_script.md`

- [ ] **Step 1: Write the script.** It keeps the timing blocks of `Reports/Stage3/video_script.md` (Opening 0:00–0:25, Technical 0:25–3:00, Application 3:00–6:00, Pitch 6:00–7:30). Technical is identical up to 2:40. The live runs use:
```
python3 sim/emu_sim.py --design apps/rack_sentinel/hdl_rack.v <R3 line from emu_runs.txt>
python3 sim/emu_sim.py --design apps/rack_sentinel/hdl_rack.v <R5 line>
python3 sim/emu_sim.py --design apps/rack_sentinel/hdl_rack.v <R6 line>
python3 sim/emu_sim.py --design apps/rack_sentinel/hdl_rack.v <R7 line>
```
Paste the full lines from `CoreX/apps/rack_sentinel/emu_runs.txt`, not the `<…>` markers.
- [ ] **Step 2: Check the length and the lines:** `wc -w` gives at most about 1,000 words of narration. Each `./emu` line in the script must appear in `emu_runs.txt` (check with `grep -F -f`).
- [ ] **Step 3: Commit** `git add Reports/Stage3_Rack/video_script.md && git commit -m "RackSentinel video script" && git push`.

---

### Task 5: Record and upload the video (teammates)

- [ ] **Step 1:** Record following the winning script, in the order Technical → Application logic (`./emu` ↔ processor) → Pitch.
- [ ] **Step 2: Check the length.** Run `ffprobe -v error -show_entries format=duration -of csv=p=0 video.mp4`; it must be at most **480** seconds.
- [ ] **Step 3:** Upload to YouTube (unlisted unless the platform says otherwise). Open the link in a private window to confirm it plays without signing in.
- [ ] **Step 4:** Put the URL in `VIDEO` (Task 4F Step 2, or the rack report's `build_report.js`) and rebuild.

---

### Task 6: Publish the repository

**Files:** none (git and GitHub settings)

- [ ] **Step 1: Write the failing check**
```bash
gh repo view jingxiang27/chipinventor --json visibility -q .visibility    # Expected now: PRIVATE
git ls-files | grep -cE "^CCX_Malaysia_Edition_Stage_3/|^Report_Equire13/"   # Expected: 0
```
- [ ] **Step 2: Fast-forward `main` to `stage3`.** `main` is an ancestor of `stage3` (merge-base `26ed77d`), so this is a fast-forward:
```bash
git checkout main && git merge --ff-only stage3 && git push origin main && git checkout stage3
```
- [ ] **Step 3 (user decision):** either make the repo public (`gh repo edit jingxiang27/chipinventor --visibility public --accept-visibility-change-consequences`), or keep it private and add the evaluator accounts named by the organizer (`gh api -X PUT repos/jingxiang27/chipinventor/collaborators/<user>`).
- [ ] **Step 4: Verify from outside:** open `https://github.com/jingxiang27/chipinventor` in a private window (if public) and check the README renders and `CoreX/…/release/firmware.bin` is present.

---

### Task 7: Final checks and submission (by 30 Sep, 20:00 MYT, leaving a buffer)

- [ ] **Step 1: Full regression on `main`:** `cd CoreX && ./run_all_tests.sh 2>&1 | tail -2`. Expected: `63 passed, 0 failed`.
- [ ] **Step 2: Report checks:** in the winning report folder, `pdfinfo Stage3_Report.pdf | grep Pages` shows 7 or fewer, `stat -c %s` is under 10,000,000, and `pdftotext` finds no `[YouTube link]`, `[GitHub link]` or `PLACEHOLDER`.
- [ ] **Step 3: Firmware in binary and assembly:** `ls` the winning `release/` folder shows `main.s firmware.bin firmware.txt firmware.dmp firmware.elf`.
- [ ] **Step 4:** Submit on the ChampionCHIP platform: the PDF, the GitHub link and the YouTube link. Screenshot the confirmation page.
- [ ] **Step 5:** In `STAGE3_PLAN.md`, mark every row of the status table ✅ with the submission time, then commit and push.
