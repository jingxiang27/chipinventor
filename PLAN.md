# CoreX project plan (ChampionCHIP eXperience Malaysia)

Team CoreX: Law Hui Tan, Chia Jing Xiang, Ooi Chin Ming, Lee Wen Yi, Leow Jia Jun.
Read the status first; the dated log further down is the history.

## ▶ Status 2026-10-11 (read this first)

**Final stage (top 10). Demo day: 17 Oct 2026** — a live `./emu` demo on the AWS FPGA plus a pitch.
**The design works on the real FPGA:** all nine RackSentinel runs pass with the organizer's `./emu`.

| Area | State |
|---|---|
| Application | ✅ RackSentinel v2, `CoreX/apps/rack_sentinel/` (`SPEC.md`, `DEMO.md`): 524 checks, 23/23 planted bugs, 9 `./emu` runs |
| Canvas | ✅ `hdl_stage3.v` = 8-pin canvas with the v2 ROM; the 9 ChipInventor platform batches passed (user, 2026-10-10) |
| AWS build | ✅ organizer `top.sv` unmodified + `CoreX/aws/riscv.sv` (core at 250 MHz / 8): Vivado 0 errors, routed WNS +0.711 ns, no negative slack |
| AWS FPGA runs | ✅ R1–R9 all `[ok]` on the FPGA (image `agfi-0a4f37f7744a84a88`); screenshots and log in `CoreX/aws/evidence/` |
| Local checks | ✅ `./run_all_tests.sh` 59/59; `aws/aws_emu_sim.py` 9/9 through their `top.sv` |
| Demo page | ✅ `CoreX/apps/rack_sentinel/demo/rack_demo.html` (offline, one file): rehearsed and random cases, the `./emu` line, each step explained, FPGA output compared. Every case it offers as "pre-verified" (seeds 1–1,000 and R1–R9) was replayed on the RTL by `demo/verify_demo.py` |
| Fallback | git tag `rack-v1-verified` = the Stage 3 submission state |

## Next steps (to 17 Oct)

| # | Task | Who | By |
|---|---|---|---|
| 1 | **Freeze the firmware.** No more changes unless a bug is found; any change means a new synthesis, a new image and nine new runs | team | now |
| 2 | Tell the organizer that our `riscv.sv` divides the 250 MHz clock by 8 internally (their README says the processor uses the main clock directly; `top.sv` is unchanged). Ask what must be handed in before demo day (files, slides, report?) | user | 11 Oct |
| 3 | Pick the demo runs and rehearse with `apps/rack_sentinel/DEMO.md` and the demo page. Suggested short set: R3 (overheat + reset rules), R5 (leak), R9 (memory fault → fail-safe), then one random "Noisy link" case and one case of the judges' choice | team | 13 Oct |
| 3a | **Try the demo page against the real FPGA:** run about ten random seeds (one per scenario), paste each `./emu` output into the page, confirm "MATCH". Random cases have so far been proven in simulation only | user | 13 Oct |
| 3b | Act on the Stage 3 feedback (`Guide/organizer_announcements.txt`, item 6): normal speaking speed, every member presents a part and is seen, show the rejected-and-resent packet and an invalid command, show a waveform or two (`python3 sim/emu_sim.py --vcd run.vcd ./emu ...`, then GTKWave) | team | 14 Oct |
| 4 | Prepare the pitch (points at the end of `DEMO.md`) and a backup: the screenshots in `CoreX/aws/evidence/`, and `apps/rack_sentinel/emu.sh` to replay any run in simulation if the FPGA is unavailable | team | 14 Oct |
| 5 | Full rehearsal on the FPGA: clear, load, manual reset, then the chosen runs, timed | team | 15 Oct |
| 6 | On the day before: confirm the AFI still loads; keep the AGFI id and the command list (`Guide/AWS_FPGA_Guide_Commands.txt`) at hand | user | 16 Oct |

Open point: the Stage 3 report in `apps/rack_sentinel/report/` describes v1 (as submitted). It
is only worth updating if the organizer asks for a document in the final stage.

## Repository map

| Path | What it holds |
|---|---|
| `CoreX/apps/rack_sentinel/` | The application: firmware, ROM, testbenches, `./emu` lines, release files, spec, demo script |
| `CoreX/aws/` | AWS FPGA package (`riscv.sv`, wrapper blocks, simulation of the organizer's `top.sv`) and `evidence/` from the FPGA |
| `CoreX/modules/`, `CoreX/testbench/`, `CoreX/sim/` | Processor RTL, block and system testbenches, tools; `CoreX/run_all_tests.sh` runs everything |
| `CoreX/chipinventor/` | Paste-ready designs and block files for the ChipInventor canvas; official-test platform log |
| `CoreX/firmware/` | The guide's and organizer's example programs (echo, GPIO, official test firmware) |
| `hdl_stage3.v` | The current ChipInventor canvas export (source for all paste files) |
| `Guide/` | Organizer guides, announcements, AWS guide and commands |
| `stage_2/` | Stage 2 proof: OpenLane run, waveforms, logs, report |
| `Class/` | Lecture transcripts |
| `CCX_Malaysia_Edition_*` | Organizer repositories (Stage 3 and 4 are local only, not committed) |

## ⚠️ 2026-09-24 class (Class/Video2.mp4, transcript in Class/Video2_transcript.txt) — SCOPE CHANGED

- **New deadline: Wednesday 30 Sep 2026, midnight Malaysia time** (was 5 Oct). Top-10 teams announced ~1 Oct.
- **AWS/FPGA implementation is NOT required for this delivery** — only the top 10 teams do it later.
  **The organizer provides the AXI wrapper** ("OCL wrapper": RST 0x00 active-low, IN/DIR 0x04, OUT 0x08,
  TX 0x0C, RX 64-bit circular FIFO at 0x10/0x14, current byte 0x18, PC 0x1C read hierarchically from
  `u_PROCESSOR.w_PC_Output`, its own tri-state logic on `io_Pins[7:0]`). → **Step 8 (our AXI wrapper) is cancelled.**
  FPGA core clock mentioned: **250 MHz** (UART CLK_HZ would then be 250e6 → divisor 2170; fits the 16-bit counters).
- **No new OpenLane/GDS run.** Report: **PDF, max 7 pages**. Video: **8 minutes**.
- **What must be delivered:**
  1. GPIO + UART integrated with the core (✅ done), **updated block diagram on ChipInventor**, testbench run on ChipInventor.
  2. Run the organizer's **test firmware** (they will hand over ~5 firmwares: ecu / gpio / test / uart / ui).
     Their `test_firmware/main.s` (seen at 41:00): reads P3–P0, **`slli t0, t0, 4`**, writes P7–P4, then waits on
     RXDONE and echoes — i.e. GPIO nibble copy + UART echo in one loop. (Confirms the guide 1.3.2 example lacked a shift.)
  3. **Application**: define a use case (drone, stock market, …: inputs → processing → outputs via UART/GPIO),
     write the **application firmware** (assembly + binary, built with the organizer's Makefile + riscv toolchain),
     and **our own testbench** for it. Judged on creativity + feasibility; explained in the report, demoed in the video.
  4. **Emulator adaptation**: specify the `./emu` command line(s) that would drive the application on the FPGA,
     e.g. `./emu -d 0xF0 -i 0x02 -o 0x20 -t1 0x20 -r1 0x20` (order matters; each step runs one-by-one).
     emu options: -d DIR, -i DATA, -o DATA (expected), -t1/-t2/-t4 transmit, -r1/-r2/-r4 receive (expected).
- Toolchain: prebuilt riscv-gnu-toolchain (riscv-collab releases, Ubuntu gcc build), organizer Makefile does
  assemble → link → objcopy → Verilog ROM + dump. Our `sim/rv32_asm.py` is bit-exact for RV32I base but the
  submission should come from their Makefile.
- Still unanswered: the `pins_io` canvas question; TRANSMIT vs TXDATA (our UART accepts both — safe either way).

## ⚠️ Stage 3 kickoff class (Class/Video.mp4, transcript Class/Video_transcript.txt) — findings

- **TRANSMIT is mandatory — auto-send on TXDATA write is explicitly NOT wanted** (35:26–36:22, Pedro):
  "The data being here doesn't say much. You have to set the transmit bit … some processors transmit
  automatically if you write to this field. **We're not going to do this.** You have to transmit it
  manually … it's a project definition." Timing (36:58): TRANSMIT written in cycle 1, transmission of
  TXDATA starts the cycle after, TRANSMIT auto-clears. TXDONE "starts at one because it's done" (37:52).
  → our `TX_ON_TXDATA_WRITE = 1` default contradicts the spec; switch to **0**.
- **The organizer's real `uart.s`** (shown 42:09–44:26) is the guide's §2.3.3 echo **plus** a read-modify-write
  of CONTROL after the TXDATA write — the printed guide truncated it:
  ```
  sw t1, UART_TXDATA(s0)          /* Data to send */
  lw t0, UART_CONTROL(s0)         /* Send data */
  ori t0, t0, UART_CONTROL_TRANSMIT
  sw t0, UART_CONTROL(s0)
  j _check_rxdone
  ```
- **The organizer's real `gpio.s`** (32:58): `lw DATADIR; ori t0, t0, 0xF0; sw DATADIR` (P3–P0 in, P7–P4 out,
  read-modify-write), loop `lw DATAIN; slli t0, t0, 4; sw DATAOUT`. `main.s` (55:47) combines both
  (s0 = UART_BASE, s1 = GPIO_BASE): GPIO nibble copy, then the echo — the "test firmware".
- Self-checking testbenches are expected ("some test benches don't compare anything — this is bad", 47:45).
- Extras (e.g. interrupts, 54:35): allowed only in a **separate folder**, must not change the graded design.
- Application firmware example given: "read something sent to you, calculate the CRC / a multiplication,
  send it back" (47:23).
- Top-level pins confirmed: RX, clock, reset, TX and the pins (54:19). GPIO: output mode disables the input
  buffer (26:00) — matches our DATAIN freeze.

## Context

- **Stage 2 result:** 93.5/100 — Functionality 27/30, Report + Demo Video 16.5/20, Validation 50/50.
  Feedback: validation was perfect; datapath diagram and report structure could be clearer;
  video explanations could improve slightly.
- **Stage 3 Part 1** (`Guide/BlockGuide_Stage3_Part1.pdf`) specifies two new memory-mapped peripherals:
  GPIO and UART. **Part 2 is not yet released.** ~2 weeks total for both parts.
- **Verbal-only (from class slides):** running on FPGA via AWS, an AXI-Lite wrapper converting
  AXI-Lite to the SoC's inputs/outputs, and a Linux `./emu` host program for testing.
  None of this appears in any written guide yet.
- **Team size: 1 (solo).**

## Confirmed by the organizer's class slides

- SoC top-level interface is exactly: `clk_i`, `rst_i`, `rx_i` (in), `tx_o` (out),
  `pins_io[7:0]` (bidirectional).
- GPIO and UART hang off the Address Decoder alongside IMEM and DMEM.
- The Address Decoder gives UART and GPIO `we` and `oe` but **no `bw`** — peripherals are
  word-access only. DMEM keeps `bw`; IMEM gets `oe` only.
- Device read data is selected by a mux back into the core (matches existing `o_core_data`).
- The AXI-Lite topology is: AWS Shell → AXI-Lite → TOP wrapper → plain SoC inputs/outputs → DUT.
  The SoC is the **slave**. There is no memory backdoor; firmware lives in the bitstream.
- The emulator is a **Linux userspace CLI program** (`./emu -t1 20 -r1 20`), not Verilator,
  not an ISS. It transmits a byte and checks the echoed byte.
  (Slide printed `-r1 40`; organizer verbally corrected it to `20` — it is a true echo.)

## Architecture

| Module | Role |
|---|---|
| `soc_core` | The real design. Unidirectional `pins_out` / `pins_oe` / `pins_in`, plus `o_PC` / `o_State` / `o_RD_We` for observability. **No tristate anywhere.** |
| `top` | Thin spec-conformant wrapper: `soc_core` + 8 collapse assigns producing `inout pins_io[7:0]`. Goes to the ChipInventor canvas and OpenLane. |
| `axi_wrapper` | Instantiates `soc_core`, **never** `top`. Keeps tristate out of the FPGA fabric. |

**Why the split:** FPGAs have no internal tristate (only at I/O pads). Driving an `inout` from
inside the AXI wrapper forces the synthesiser into "tristate elimination", after which contention
silently resolves to a mux instead of `x` — so contention tests pass in simulation and mean
nothing in hardware. Splitting keeps tristate in exactly one place where a real pad exists.
It also matches how the ChipInventor canvas works: its INOUT primitive generates
`assign w3 = C ? D : 1'bZ;` at top level (C = output enable, D = output data, right pin = readback),
which expects unidirectional blocks.

### GPIO — base `0xF0000000`
- DATAOUT (0x0), DATAIN (0x4), DATADIR (0x8); 32-bit registers, bits [7:0] used.
- **DATAIN freezes while DATADIR[i] = 1** — guide §1.3.1 requires the input buffer be isolated in
  output mode. ChipInventor's INOUT primitive feeds the raw net back, so this isolation must live
  in RTL or the spec is silently violated.

### UART — base `0xF1000000`
- TXDATA (0x0), RXDATA (0x4), CONTROL (0x8). 8-N-1, full duplex, 115200 baud, no oversampling.
- CONTROL: [2] TXDONE (R), [1] RXDONE (RW), [0] TRANSMIT (W).
- `parameter CLK_HZ = 25_000_000; parameter BAUD = 115200;` → derive divisor locally.
- RX samples **1.5 bit periods** after the start-bit falling edge, then every bit period.
  Sampling from the edge itself lands on bit boundaries and is broken.
- RX verifies the stop bit; on a bad frame return to idle and wait for a fresh start bit,
  otherwise one glitch desyncs the receiver permanently.
- 2-flop synchronizers on `rx_i` and all 8 GPIO inputs (async external signals → metastability).

### Address Decoder
- Add two `else if` branches with the same base/mask pattern.
- **Leave the IMEM and DMEM branches byte-identical** and re-run the existing testbench unchanged
  as a regression before adding new cases.
- Peripherals ignore `bw`; peripheral register reads are **combinational** (like IMEM, not DMEM) —
  the Control Unit already holds `o_Mem_Oe` through EXECUTE and WRITEBACK.

### AXI-Lite wrapper (only if Part 1 is green — see day-7 gate)
- SoC as slave; single clock domain (no CDC until Part 2 proves it's needed).
- Full 5-channel handshake (AW, W, B, AR, R), always-ready, single outstanding transaction.
  Never skip B/R responses — a master awaiting BVALID/RVALID hangs the bus with no diagnostic.
- Contains its **own** UART TX/RX mirror, because the host works in bytes (`-t1`/`-r1`) and
  bit-banging 115200 from Linux userspace over PCIe is not possible.
- Whole register map in a single `localparam` block with a parameterized base address, so a
  Part 2 mandate is a ten-line edit.
- Registers: reset control (**defaults to reset asserted** for deterministic startup),
  UART TX byte, UART RX byte + `rx_valid` + `rx_overrun` (sticky — makes a missed byte
  detectable rather than silent), PIN_DRIVE / PIN_OBSERVE / PIN_DIR, DBG_PC / DBG_STATE.
- `emu` written in C against the simulation BFM's register map first.

## Build sequence

1. ✅ **`run_all_tests.sh`** across the existing 30 testbenches — green baseline before touching anything.
2. ✅ *(user — ChipInventor)* Canvas check: the built-in Inout Pin **cannot** serve GPIO → custom `GPIO_PADS` block.
   ⚠️ Canvas **drops** the connection to a custom block's `inout` port → run
   `python3 CoreX/sim/patch_hdl_pins.py hdl.v` after **every** export (see log).
3. ✅ **GPIO** + per-case and full testbenches, including the DATAIN-freeze test and the contention test.
4. ✅ **Address Decoder** extension + full regression.
5. ✅ **UART** + per-case and full testbenches, including loopback (`tx_o` → `rx_i`).
6. ✅ Integration: local top + canvas export (`hdl_stage3.v`) both pass every system test — **46/46, 2026-09-24**.
   Test firmware taken **verbatim** from guide §1.3.2 (GPIO) and §2.3.3 (UART echo).
7. ✅ **DAY-7 GATE — Part 1 fully green, or AXI is dropped.** Passed on day 4 (2026-09-24).
8. ~~If green: AXI slave FSM + register file → BFM → end-to-end round-trip → `emu`.~~ **Cancelled 2026-09-24: organizer provides the AXI wrapper; FPGA only for top-10 teams.**

Order rationale: GPIO is small but exercises the entire new path (decoder, pin plumbing, canvas),
de-risking shared infrastructure before UART's real complexity lands on top.

## Progress log

### 2026-09-22 — steps 1, 3, 4 done (32/32 green)

**Regression runner — `CoreX/run_all_tests.sh`**
- `./run_all_tests.sh` runs everything (~6 s); `./run_all_tests.sh gpio uart` filters by name.
  Each test runs in `sim/build/<test>/`, keeping its `testbench.vcd` as ready-made evidence.
- The testbenches target ChipInventor's per-block wrapper (`top ai45`), so `sim/gen_wrappers.py`
  regenerates a matching `module top` adapter from each real module's port header on every run —
  adapters can't drift when ports change. Pin renames live in its `BLOCKS` table
  (ALU `a/b/sel/q`, Register File `i_write_enable` + instance `blk2832_16`).
  **New block = one line in `BLOCKS` + one `blk` line in the runner.**
- Judging is deliberately not a bare `FAIL` grep: `tb_firmware` always prints
  `(want 00000000 = PASS, FFFFFFFF = FAIL)`. A test passes only if it compiles, reaches
  `$finish`, prints no failure line, and prints a PASS/SUCCESS line. Zero matched tests = exit 1.
- Verified by mutation: functional bug, compile error, hang (`TIMEOUT=5`), firmware landing on
  the error handler, and an empty filter all go red.
- Fixed along the way: `testbench/mult/tb_mult.v` was missing its closing `endmodule`.

**GPIO — `CoreX/modules/GPIO.v`**
- Ports mirror `DMEM` naming: `i_Clk, i_Rst, i_Address, i_We, i_Oe, i_Data, o_Data`, plus the
  split-triple `o_Pins_Out, o_Pins_Oe, i_Pins_In`. Decodes offset `i_Address[11:2]`; anything
  but 0x0/0x4/0x8 is reserved (reads 0, writes ignored) — no aliasing. Reads gated by `i_Oe`.
- Input path latency is exactly 3 clocks (2 synchronizer flops + DATAIN).
- `tb_gpio_per_case.v`: 28 checks. Models ChipInventor's INOUT primitive exactly
  (`assign pin = C ? D : 1'bZ`, raw net read back), so Test 6 (§1.3.1 freeze) and Test 7
  (contention: pad goes x, DATAIN protected) exercise real pad behaviour.
- `tb_gpio.v`: 125,654 randomized checks against a cycle-accurate model.
- Both killed all mutants: no isolation, no synchronizer, `[3:2]`-only decode,
  writable DATAIN, read ignoring `i_Oe`. **The no-isolation mutant shows DATAIN[3] going `X`
  under contention — good report evidence for why the freeze exists.**

**Address Decoder — `CoreX/modules/Address_Decoder.v`**
- **Decision: 4 kB window per peripheral (`PERI_MASK = 0xFFFFF000`).** The guide gives bases only;
  4 kB matches the peripherals' `[11:2]` decode, so nothing outside the window can alias.
- New ports: `o_gpio_address/we/oe, i_gpio_data, o_uart_address/we/oe, i_uart_data` — no `bw`
  to either peripheral (matches the organizer's decoder slide).
- Diff is purely additive: 0 existing lines changed, 30 added. Both original testbenches passed
  **unchanged** before any new test was written.
- Per-case +Tests 14–21 (routing, window edges, idle, cross-isolation); full testbench gained a
  second, peripheral-biased random loop (original loop untouched): 24,027 → 90,027 checks.
- Killed mutants: 16 MB window, byte-mask leak, swapped read data, missing UART branch.

**Integration note for step 6:** GPIO/UART `i_Data` connects to `LSU.mem_data_o` (same as
DMEM's write data — the decoder doesn't route write data). The `hdl_*.v` bundles still carry
their own old decoder copy; they only change at canvas re-export.

### 2026-09-22 — step 5 done (34/34 green)

**UART — `CoreX/modules/UART.v`**
- Parameters `CLK_HZ = 25_000_000`, `BAUD = 115_200` → divisor 217 (0.08 % baud error).
  Same bus ports as GPIO plus `o_Tx`, `i_Rx`. Offsets 0x0/0x4/0x8, others reserved; reads gated by `i_Oe`.
- TX: 10-bit `{stop, data, start}` shift register, LSB first. TXDONE **resets to 1** (idle = ready;
  the §2.3.3 echo polls it before its first send and would deadlock on 0). Requests while busy are ignored.
- RX: 2-flop synchronizer (reset to 1 = idle line), start bit confirmed at half a bit (shorter
  glitches ignored), data sampled at bit centres, stop bit checked. Bad stop → byte dropped,
  RXDATA untouched, wait for the line to go high before hunting for a new start.
- RXDONE is a plain RW flop per Table 8 (set by hardware, software writes store the bit).
  If a hardware set and a software write land on the same edge, **the hardware set wins** so a byte
  is never lost.
- ⚠️ **Decision for the user — `TX_ON_TXDATA_WRITE` (default 1).** The guide contradicts itself:
  §2.2.1 says a byte is sent only when TRANSMIT is set, but the §2.3.3 echo writes TXDATA and never
  sets TRANSMIT. With 1, *either* starts a frame and TXDATA-then-TRANSMIT still sends exactly once
  (tested), so both firmware styles work. Set 0 for the spec-literal UART. Re-check when Part 2's
  firmware arrives.
- ⚠️ **Firmware gotcha (spec-inherent, not a bug):** since RXDONE is RW, writing `CONTROL = 1` to
  set TRANSMIT also writes RXDONE = 0 and clears a pending received byte. Firmware that transmits
  while a byte may be waiting must write `CONTROL = 0x3` in that case, or drain RX first (the
  echo program does the latter, so it is safe).

**Testbenches — `CoreX/testbench/uart/`**
- `tb_uart_per_case.v`: 18 tests, 41 checks. Exact bit period (2170 ns), TXDONE low/high around a frame,
  TRANSMIT self-clear, TXDATA+TRANSMIT sends exactly once (line idle for 2 frame times afterwards),
  RX + RXDONE clear keeps RXDATA, RXDATA read-only, full duplex, **loopback**, ±3 % sender baud,
  framing error + recovery, quarter-bit glitch, reserved offset, `i_Oe` gating, mid-frame reset.
  Test 17 calibrates the exact edge RXDONE rises, then replays the frame with a software clear
  on that edge (byte kept) and one edge later (cleared) — the second proves the alignment.
- `tb_uart.v`: randomized full duplex at the real divisor. Firmware-like master (echo-style,
  spec-style and TRANSMIT re-send, plus TXDATA rewrites mid-frame), a centre-sampling TX monitor,
  and an independent sender with ±2.5 % baud error, 0–3 bit gaps (back-to-back frames) and ~10 %
  framing errors. 250 TX + 250 RX frames, 54,281 checks. VCD limited to the first ~20 frames
  (a full dump was 4 GB).
- Mutation: 13/14 killed — edge sampling, no stop check, sticky TRANSMIT, RXDONE priority
  reversed, TXDONE reset 0, spec-literal TX, MSB-first, no wait state, no glitch check, read ignores
  `i_Oe`, restart while busy, divisor +1, RXDATA written on bad frame. **Survivor: removing the
  synchronizer** — metastability does not exist in RTL simulation, so this is a review-only rule.
- Testbench bugs found and fixed while bringing it up (worth knowing for future benches):
  a module-level loop variable shared by two concurrent processes (scrambled bytes both ways),
  and the expected RX byte being queued after the DUT had already raised RXDONE.

### 2026-09-22 — step 2: canvas Inout Pin can't do GPIO → `GPIO_PADS` (35/35 green)

- User exported a GPIO + one 8-bit Inout Pin canvas (`hdl_gpio.v` in repo root). Generated code:
  `assign inout[7:0] = w_1 ? w_2 : 1'bZ;` with **1-bit** `w_1`/`w_2`. Checked in iverilog:
  the canvas truncates GPIO's buses to bit 0; the template uses the whole enable as one
  condition; sized `1'bZ` zero-extends, so disabled pins read `0000000z` (inputs driven to 0).
  Also: naming the pin `inout` (a Verilog keyword) breaks compilation, and the export wired
  `o_Pins_Out` as the condition and `o_Pins_Oe` as the data — recheck C/D order on the next export.
- Splitting into 8 single-bit Inout Pins (`pins_io[0]`…) isn't supported by the canvas (user).
- **Fix: `CoreX/modules/GPIO_PADS.v`** — 8 per-bit `assign pins_io[i] = oe[i] ? out[i] : 1'bz;`,
  `o_Pins_In = pins_io`. Sits between GPIO and the chip pins; the only tristate in the design.
- `testbench/gpio_pads/tb_gpio_pads_per_case.v`: 7 tests, 2,323 checks (all 256 DATADIR values
  exhaustively, with and without an external driver; contention shows `x`). Killed mutants:
  canvas-style whole-vector enable, C/D swapped, readback from DATAOUT instead of the pad.
- **Canvas export (`hdl_gpio_pads.v`, repo root):** GPIO_PADS + Input/Output pins + an Inout Pin
  named `pins_io` wired to the pad block's `pins_io` (C/D empty). The generated `top` declares
  `inout wire [7:0] pins_io` but the instance has **no `.pins_io(...)`** — the canvas silently drops
  custom-block `inout` connections. Platform per-block sim: 2305/2323 failed; the same export run
  locally fails identically (2305/2323), so the local flow matches the platform.
- **Fix: `CoreX/sim/patch_hdl_pins.py`** adds `.pins_io (pins_io[7:0])` to the GPIO_PADS instance
  (and removes any canvas `assign pins_io = C ? D : 1'bZ;` if C/D were wired). Patched export:
  2323/2323. Idempotent; refuses a file without a `pins_io` port or without exactly one
  GPIO_PADS instance. **Must be re-run after every canvas export** — the platform overwrites hdl.v.
- **Platform per-block test — `CoreX/modules/GPIO_PADS_CANVAS.v`** (simulation only, never in the chip):
  keeps the tristate net *inside* the block, where the canvas can't drop it, and decodes pad state
  into plain buses (`o_Pad_Value` / `o_Pad_Float` / `o_Pad_Conflict`) because z and x can't leave
  through a normal output pin. The board's device is modelled by `i_Ext_En` / `i_Ext_Val`.
  `testbench/gpio_pads_canvas/tb_gpio_pads_canvas.v`: 5,425 checks, same coverage, no tristate in
  the testbench, so it runs on ChipInventor as-is. Killed mutants: canvas-style whole-bus enable,
  C/D swapped, readback from DATAOUT, `1'b0` instead of `1'bz`, one pin stuck high.
  **Upload `sim/build/upload/GPIO_PADS_CANVAS_standalone.v`** (GPIO_PADS + wrapper concatenated by
  the runner — ChipInventor compiles one file per block). GPIO's own per-block canvas test needs no
  Inout Pin: use plain Input/Output pins for `i_Pins_In` / `o_Pins_Out` / `o_Pins_Oe`.
- ⏳ (asked 2026-09-27, no answer yet; the `.pins_io` line is added by hand / by `patch_hdl_pins.py`) Ask the organizer how `pins_io[7:0]` is meant to be built on the canvas (the built-in Inout Pin
  is not per-bit, and custom `inout` ports aren't wired). Until then, the patch is the plan.

### 2026-09-22 — step 6: SoC integration, guide firmware running (40/40 green)

**Stage 3 top — `CoreX/modules/top/stage3_top.v`** (local reference for the canvas)
- Flat like the canvas top; Stage 2 blocks keep their **canvas instance names** (`blk2832_43`, …),
  so the Stage 2 `tb_isa.v` / `tb_firmware.v` run on it **unchanged** (`tb_s3_isa` 47/47,
  `tb_s3_firmware` 10/10). A script compared its connectivity with the Stage 2 export:
  all 111 Stage 2 port connections identical. New: GPIO, GPIO_PADS, UART, ports `rx_i`,
  `tx_o`, `pins_io[7:0]`. Peripherals take DMEM's write data (`LSU.mem_data_o`).

**Bug found and fixed — decoder ↔ peripheral zero-delay loop (would hang any Icarus sim).**
The decoder's `always @(*)` set `o_uart_oe = 0` then `= i_core_oe`, so the select glitched on
every evaluation; UART/GPIO read data is combinational and gated by `oe`, so the glitch changed
`i_uart_data`, which re-triggered the block → infinite loop at the first peripheral load
(PC 0x00400008, t = 540 ns). Stage 2 never saw it: DMEM's read is registered, IMEM ignores `oe`.
Fix: peripheral selects are now continuous `assign`s outside the `always` block. Still purely
additive vs. the Stage 2 decoder (0 lines removed); both decoder benches pass unchanged.

**Assembler — `CoreX/sim/rv32_asm.py`** (no RISC-V toolchain installed)
- `.s` → drop-in IMEM ROM variant. `la` = auipc+addi and `li` sizing exactly as GNU `as`.
- **Verified bit-exact against the organizer's Stage 2 hex**: `sim/check_asm.py` assembles the
  official `firmware.s` → 216/216 supported words identical, same length (259 words).

**Firmware (`CoreX/firmware/`) and system tests (`CoreX/testbench/soc/`)** — black box (pins only),
so they run unchanged on a canvas export:
- `uart_echo.s` (§2.3.3 verbatim) → `IMEM_ECHO.v` → `tb_soc_echo`: 25 MHz / 115200 baud, first byte
  **20** (the `./emu -t1 20 -r1 20` test), 24 bytes (back-to-back, then ±2 % host clock) all echoed.
  Needs `TX_ON_TXDATA_WRITE = 1` — with 0 the echo sends nothing (mutant killed).
- ⚠️ **Guide bug: §1.3.2 GPIO example doesn't do what its comments say.** `lw DATAIN` → `sw DATAOUT`
  with no shift puts P0 in DATAOUT bit 0 (an input: drives nothing); P1 gets DATAIN bit 1 = its own
  frozen input value. So P1 holds its pre-configuration level forever.
  - `gpio_example.s` (verbatim) → `IMEM_GPIO.v` → `tb_soc_gpio` checks the *actual* behaviour
    (P1 driven strong at 1 with a pull-up, 0 with a pull-down, ignores 80 P0 edges). It's the only
    test that catches removing the §1.3.1 freeze — good report evidence.
  - `gpio_follow.s` = verbatim + `slli t0, t0, 1` → `IMEM_GPIO_FOLLOW.v` → `tb_soc_gpio_follow`:
    P1 follows P0, worst latency 16 cycles.
- Mutants killed at SoC level: spec-literal TX, pad enable swapped, no DATAIN freeze, wrong UART
  base, RX edge sampling. Old decoder → SoC tests hang → runner reports TIMEOUT.

**Canvas rebuild checklist (user):** start from the Stage 2 canvas —
1. Re-upload `Address_Decoder.v`; upload `GPIO.v`, `GPIO_PADS.v`, `UART.v`, and an IMEM ROM
   (`IMEM_ECHO.v` for the emu test; each variant declares `module IMEM` — rename on upload as in Stage 2).
2. Wire exactly as `stage3_top.v` (the "Stage 3" lines). GPIO/UART `i_Data` ← LSU `mem_data_o`.
3. Pins: `rx_i` (Input Pin), `tx_o` (Output Pin), Inout Pin `pins_io` → `GPIO_PADS.pins_io` (C/D empty).
4. Export → `python3 CoreX/sim/patch_hdl_pins.py hdl.v` → run the `tb_soc_*` bench matching the ROM.

### 2026-09-24 — canvas export `hdl_stage3.v` verified

- All 16 included modules identical to local RTL (decoder uploaded as `Addr_dec`, ROM as `IMEM_ECHO`;
  the canvas passes `#(.TX_ON_TXDATA_WRITE(1))` to UART). Wiring vs `stage3_top.v`: every connection
  identical except the expected dropped `GPIO_PADS.pins_io`.
- With pins patched and named per spec, **all system tests pass on the canvas wiring**: echo 24/24
  (`20 → 20`), Stage 2 ISA 47/47, Stage 2 firmware 10/10, GPIO verbatim, GPIO follow. Without the pin
  patch, GPIO follow fails — the patch is necessary and the test notices.
- ✅ (fixed in later exports) **Export still to fix on the canvas:** Inout Pin labelled `pins_io` exports 1-bit `inout pins_io`
  (label it `pins_io[7:0]`); UART pins are `i_Rx`/`o_Tx`, spec says **`rx_i`/`tx_o`**.
- **`CoreX/sim/canvas_variants.py`** + runner: if `../hdl_stage3.v` exists, the runner patches it and
  builds one copy per ROM (wiring untouched), then runs `tb_canvas_{isa,firmware,echo,gpio,gpio_follow}`.
  `./run_all_tests.sh canvas`. Port names are deliberately not fixed up, so a wrong pin name is red.
  `patch_hdl_pins.py` now also widens a 1-bit `inout pins_io` (with a warning).

### 2026-09-24 — Part 1 complete: canvas re-export green (46/46)

- Re-exported `hdl_stage3.v` differs from the previous export only by the pin fixes
  (`inout wire [7:0] pins_io`, `rx_i`, `tx_o`). Full regression 46/46, including all five
  `tb_canvas_*` tests on the canvas wiring (echo `20 → 20`, 24/24 bytes).
- Remember after every future export: the runner patches `GPIO_PADS.pins_io` automatically for the
  tests, but the file uploaded anywhere else (OpenLane, FPGA) must be patched too:
  `python3 CoreX/sim/patch_hdl_pins.py hdl_stage3.v`.

### 2026-09-24 — testbenches for the ChipInventor platform itself (50/50)

The platform simulates its own **unpatched** hdl.v (GPIO_PADS.pins_io dropped), so tests that use
`pins_io` can't pass there. What to paste into the platform, with the canvas IMEM block to use:

| Testbench | Canvas IMEM block | Notes |
|---|---|---|
| `testbench/top/tb_isa.v` | IMEM_ISA | Stage 2 bench, unchanged; instance names unchanged in the export |
| `testbench/top/tb_firmware.v` | IMEM_FIRMWARE | Stage 2 bench, unchanged |
| `testbench/platform/tb_platform_echo.v` | IMEM_ECHO | 4 bytes (20, 0x55, 0xAA, 0xFF), 3.2 MB VCD (full echo test: 51 MB) |
| `testbench/platform/tb_platform_gpio.v` | IMEM_GPIO_FOLLOW | Forces GPIO's `i_Pins_In`, watches `o_Pins_Out/Oe` via `` `GPIO_INST `` (= `DUT.blk4579_59`; update if the canvas renames it). Fails on the verbatim ROM, as it should |

All four are run by the regression against the unpatched export (`raw_*` from `canvas_variants.py`),
exactly as the platform sees it. Pad logic on the platform: `tb_gpio_pads_canvas` (per-block).

### 2026-09-25 — UART is TRANSMIT-only; organizer firmware rebuilt (56/57, 1 intentional red)

- `UART.v`: `TX_ON_TXDATA_WRITE` default **0** — only CONTROL.TRANSMIT starts a frame (lecture rule).
  UART benches: per-case Test 2 now proves "TXDATA write alone sends nothing, TRANSMIT sends it" (43 checks);
  the random bench mixes the organizer's read-modify-write TRANSMIT, CONTROL=1, re-send, and TXDATA-only loads
  that must send nothing (54,354 checks). Both reject the old auto-send mode.
- Firmware (assembled with `sim/rv32_asm.py`):
  `organizer_uart.s` → **IMEM_ECHO.v** (replaces the guide's truncated echo; same module name as on the canvas),
  `uart_echo_guide.s` → IMEM_ECHO_GUIDE.v (guide as printed — must echo **nothing**),
  `organizer_gpio.s` → IMEM_ORG_GPIO.v, `organizer_main.s` → **IMEM_TESTFW.v** (reconstructed test firmware:
  P3–P0 → P7–P4 + echo; replace with the official files when released).
- New system tests: `tb_soc_echo_guide`, `tb_soc_org_gpio` (all 16 nibbles), `tb_soc_testfw` (emu-style steps,
  incl. "outputs hold until a byte is echoed"), platform `tb_platform_testfw` (canvas IMEM_TESTFW).
- ✅ (2026-09-27) **Canvas (user):** set the UART block parameter `TX_ON_TXDATA_WRITE` to **0** (the export has
  `#(.TX_ON_TXDATA_WRITE(1))`), re-upload `IMEM_ECHO.v` (new ROM), re-export `hdl_stage3.v`.
  Until then `tb_canvas_echo_guide` is red on purpose (the export echoes 3 frames; must be 0).
- Toolchain: riscv-collab 2026.08.27 `riscv64-elf-ubuntu-24.04-gcc` in `~/opt/riscv`
  (`-march=rv32i_zmmul -mabi=ilp32`; link with `-m elf32lriscv -Ttext=0x00400000`).
  Cross-check found GNU `as` expands `la rd, <.equ constant>` as `li` (one `lui`), and only `la rd, <label>`
  as auipc+addi. `rv32_asm.py` now matches: all 6 guide/organizer programs are **bit-identical to GNU as**,
  and the Stage 2 official hex check is still 216/216. (ROMs are 1–2 words shorter than before.)

### 2026-09-25 — application chosen: flood telemetry terminal (spec written)

- Design session settled the application: **KelantanFloodLink**, a remote flood-telemetry terminal at
  Sg. Kelantan di Air Mulih (official JPS thresholds Alert 9.00 / Warning 9.82 / Danger 10.65 m), UART =
  satellite link, CCSDS CRC16 on every command, ECC-protected store-and-forward log, local siren logic.
- **Spec: `docs/superpowers/specs/2026-09-25-flood-terminal-design.md`** — commands, bytes, pins,
  behaviour, and the test scenarios with real CRC values. ✅ reviewed, planned and built (next entry).

### 2026-09-25 — flood terminal application built (plan docs/superpowers/plans/2026-09-25-flood-terminal.md)

- **Firmware `CoreX/firmware/flood_terminal.s`** (406 words, ROM `IMEM_FLOOD.v`): CRC16-checked 4-byte packets,
  calibration (`mul`), JPS classes for Sg. Kelantan di Air Mulih, rapid-rise siren, edge-triggered acknowledge,
  8-entry Hamming-SECDED log with scrubbing, fault injection, remote threshold update with order check, STATUS,
  inter-byte resync timeout. Bit-identical to the GNU toolchain build (`cd CoreX/firmware && make check`).
- **`tb_soc_flood`**: 207 checks (S1–S13 of the spec, incl. codeword layout vs spec 8.8); prints a
  `VERIFIED ./emu …` line per step → `CoreX/sim/build/tb_soc_flood/run.log` (the emulator deliverable).
  Also passes on the canvas-wired paste design (`tb_canvas_flood`). Platform version `tb_platform_flood`
  (115 checks, 24 KB waveform). `sim/mutate_flood.sh`: 8/8 firmware mutants killed.
- **ChipInventor without rewiring:** `CoreX/chipinventor/hdl_<rom>.v` (+ README) are complete designs to paste
  (canvas wiring, pins_io connected, UART TRANSMIT-only, blocks = repo RTL). `hdl_stage3.v` is now that design
  (echo ROM). Regenerate with `python3 sim/make_paste_hdl.py ../hdl_stage3.v chipinventor`.

### 2026-09-26 — organizer's Stage 3 repo integrated (`CCX_Malaysia_Edition_Stage_3/`)

- **Official test firmware** now used verbatim (`firmware/organizer_main.s` = their `main.s`; our video
  reconstruction differed in 3 instructions). `make check` also compares `IMEM_TESTFW` with their
  `firmware.txt` → IDENTICAL. Their Makefile + our toolchain reproduces their `firmware.txt` exactly,
  and builds the flood firmware bit-identical to `IMEM_FLOOD` (406 words).
  (Their Makefile needs the toolchain on PATH: `export PATH=$HOME/opt/riscv/bin:$PATH`.)
- All generated ROMs use **their `case`-statement IMEM template** (`r_Instruction`, `default 0`).
- **`tb_official_testfw`**: their README's testbench requirements line by line (0xA on P3–P0 from reset,
  0x30 echo, timeouts, their `[PASS]` lines; waveform: clk, rst, P3–P0, P7–P4, RX, TX).
- **`./emu` facts** (their `emu.c`): LSB-first multi-byte values; each run resets the FPGA; ≤ 8 reply bytes
  per run. → Flood protocol changed to `[CMD][DATA][CRC_LO][CRC_HI]` so `-t4 0x{CRC16}{DATA}{CMD}`.
  → Emulator deliverable = **8 self-contained runs** R1–R8, each verified and printed as a full
  `./emu` line by `tb_soc_flood` / `tb_platform_flood` (`grep -A1 "EMU RUN" sim/build/tb_soc_flood/run.log`).
- ChipInventor: pasting a full `hdl.v` works (user verified with `hdl_flood.v`). ✅ (2026-09-27) Update the canvas
  (IMEM block → `IMEM_FLOOD`, UART parameter 0), export, send `hdl_stage3.v` for the staleness check.

### 2026-09-26 — ChipInventor simulation-length limit

- Pasting `hdl_flood.v` + `tb_platform_flood.v` (all 8 runs, 15.4 ms simulated, ~6 s locally) on the platform
  stopped after R2 (3.05 ms) with no summary line: the platform cuts long simulations.
- `tb_platform_flood.v` now has `FIRST_RUN`/`LAST_RUN` (default 1..8). Batches ≤ 3.05 ms: 1–2, 3, 4–5, 6, 7, 8
  (table in `CoreX/chipinventor/README.md`). Keep every platform testbench ≲ 3 ms of simulated time.

### 2026-09-27 — inter-byte timeout was too short for the real `./emu`

- `emu.c` sleeps 50 ms (`DELAY_AXI`) before every AXI access; `-t4` writes a byte, then polls
  TX-done, so the bytes of one packet reach the chip **>= 100 ms apart**. The FPGA core runs at
  **250 MHz** (kickoff class). The old `RX_TIMEOUT_LOOPS = 1000` measured 20 cycles/loop = 0.8 ms
  at 25 MHz = **0.08 ms at 250 MHz**: every emulator packet would have been dropped on AWS.
  Simulation never showed it because the testbenches send bytes back to back.
- Fix: `RX_TIMEOUT_LOOPS = 0x00BEC000` (12,500,992 loops = 1.0 s at 250 MHz, 10 s at 25 MHz); a
  single `lui`, so **one ROM word changes** (0x004003E8: 3E800313 -> 00BEC337), no address moves.
- Tests: `tb_soc_flood` S13c measures the timeout from the live loop counter (x6) and requires
  >= 0.5 s at 250 MHz (failed on the old ROM: 622 loops left); S13a fast-forwards x6 to exercise
  drop-and-resync. 289 checks. Mutants: 9/9 killed (new `old_timeout`). Regression 60/60.
- Canvas: the IMEM_FLOOD block must get the one changed line. Platform R1-R8 results do not depend
  on the constant (bytes back to back, the timeout is never reached).
- Also 2026-09-27: canvas export with `IMEM_FLOOD` taken as `hdl_stage3.v`; it still drops
  `GPIO_PADS.pins_io` (asked the organizer); CRC16 rs1/rs2 comments fixed.

### 2026-09-27 — repo tidy, report draft, canvas export, RackSentinel

- **Repo:** unreferenced Stage 2 artefacts moved to `_to_review/` (index in its README; user deletes);
  organizer repo and the other team's report are gitignored; platform screenshots under
  `CoreX/simulation_log/Stage_3/`; submission firmware in `CoreX/firmware/release/flood_terminal/`.
- **Report:** `Reports/Stage3/` (docx-js `build_report.js` → `npm run build` → PDF), greyscale,
  7/7 pages, compliance map, key facts, canvas screenshot + peripheral close-up. Links reserved.
  Video script `Reports/Stage3/video_script.md` (7:30).
- **Canvas export** of the IMEM_FLOOD design taken as `hdl_stage3.v`; it still drops
  `GPIO_PADS.pins_io` (user adds `.pins_io (pins_io[7:0])` by hand on the platform; asked organizer).
  CRC16 rs1/rs2 comments fixed in the repo.
- **`CoreX/sim/emu_sim.py`**: replays `./emu` lines on the simulated chip (emu.c semantics);
  `emu_runs.txt` per app; runner fails if they drift from what the testbench verified.
- **RackSentinel** (team idea: data centre), fully isolated in `CoreX/apps/rack_sentinel/`: ASHRAE inlet
  classes, latching EPO (Critical / runaway / leak on P1), V x I overload (`mul`), Wh = E/300 via `mulhu`
  (reciprocal proved exact for all 2^32 inputs), same protocol/CRC/ECC. 380 checks, 15/15 mutants,
  8 ./emu runs (one platform batch each, 1.2-2.6 ms). Vote sheet `IDEA.md`. Regression 63/63.

### 2026-09-28/29 — organizer: one Inout Pin per bit; teammate variant

- Organizer: each Inout Pin block is one physical pin → 8 Inout Pins. The canvas cannot select a
  bit of a bus and an input takes one wire, so `modules/GPIO_PIN_SPLIT.v` fans out/in. The Inout
  Pin generates `pin = D ? C : Z` (D = direction, C = value; read from the export).
- A teammate's data-centre variant was reworked on request (P0 reset, no power factor, no
  energy); kept only as git tag `teammate-version-final`.

### 2026-10-08 — final stage: single design, RackSentinel v2

- Flood terminal and teammate version removed (history and tags keep them). GPIO_PADS, its
  canvas wrapper and `patch_hdl_pins.py` retired; every testbench drives eight scalar pins.
- **RackSentinel v2** (design session of 2026-10-08): thresholds in raw 0.5 C units (one byte,
  one SET command; STAGE_HIGH and FETCH_LOG removed); the six settings and a 3-byte trip record
  are SECDED codewords checked on every use (1 flip corrected + scrubbed; 2 flips → setting reads
  0, fault bit, fail-safe EPO with cause config until rewritten); latch = all ones; EPO pin driven
  before the record is written; `TRIP_INFO` 0x53. 547 instructions, boot 2,949 cycles.
- `tb_soc_rack` 16 scenarios + 9 runs, 524 checks; platform runs 1.2–2.7 ms each; mutants 23/23 killed.

### 2026-10-10 — AWS FPGA: built, loaded, all nine runs pass

- Organizer Stage 4 files: `top.sv` (AXI-Lite OCL registers ↔ processor), clock `clk_main_a0`
  250 MHz, `io_Pins[7:0]` bus, active-low reset, `Transmitter`/`Receiver` required in `riscv.sv`,
  PC read at `riscvtop.e_PROCESSOR.w_PC_Output`.
- `CoreX/aws/`: wrapper with exactly those names so `top.sv` is unmodified; core on clock / 8
  (31.25 MHz, UART divisor 271); `aws_emu_sim.py` = their `top.sv` + AXI model of `emu.c`, 9/9.
- User built and ran it: Vivado 2024.1, 0 errors, WNS +0.711 ns; AFI `afi-0d0eb57f78ad69e3b`;
  R1–R9 all `[ok]` on the FPGA. Evidence in `CoreX/aws/evidence/`.
- Repo tidied: `PLAN.md` (was `STAGE3_PLAN.md`), Stage 2 report into `stage_2/`, organizer
  notes into `Guide/`, old flood screenshots removed.

## Guard rails

- **Never push to the ChipInventor canvas without a green `run_all_tests.sh`.**
  Stage 2's worst time sinks were integration failures (duplicated-module `hdl.v` corruption,
  missing Control Unit reset connection, testbench/firmware mismatches). Solo, nobody else catches these.
- ~~Simulation overrides `CLK_HZ`~~ — not done: ChipInventor's generated per-block wrapper can't
  pass parameters, so the UART benches run at the **real** divisor (217). Cost is fine: ~7 s locally.
- Save the waveform and log **at the moment each test passes**, into a named folder like the
  existing `Wavefirm_Per_Case/`. Regenerating evidence later on a flaky platform under deadline
  is what made the Stage 2 report a scramble.
- **If Part 2 contradicts the AXI design, delete it rather than salvage it.**
- Report: defer the *writing* (Part 2 may reshape the narrative) but never defer the *evidence capture*.

## Open / deferred

- ~~ChipInventor FPGA flow specifics~~ — answered 2026-09-24: AWS/FPGA only for the top 10, organizer
  provides the wrapper; `./emu` behaviour read from `emu.c` (see 2026-09-27 timeout entry).
- ~~Fresh OpenLane/GDSII run~~ — not required for Stage 3. ~~Report required?~~ — yes, PDF <= 7 pages
  covering guide topics 1-5.
- Open: the organizer's answer on building `pins_io[7:0]` on the canvas (workaround in place).
