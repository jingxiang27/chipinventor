# KelantanFloodLink — flood telemetry terminal firmware (design spec)

*Stage 3 application for the RVBL-2 SoC. Agreed in the design session of 2026-09-25.*
*Status: draft for review. Working name — rename freely.*

## 1. Purpose

A **remote flood-telemetry terminal** installed at **Sungai Kelantan di Air Mulih** (Pasir Mas,
Kelantan). It reads the river level, **raises the flood alarm locally and immediately**, keeps a
radiation/noise-protected log, and exchanges data with HQ over a **satellite link** — for river sites
with no reliable cellular coverage.

Why it is needed (for the report):

- JPS Malaysia's Public InfoBanjir collects real-time data from ~200 telemetry stations and classifies
  every river station as **Normal / Alert / Warning / Danger**; KL's stations drive warning sensors and
  sirens. (Borneo Post, 2025; NADMA; publicinfobanjir.water.gov.my)
- Many river sites are beyond reliable cellular coverage; satellite IoT terminals are the established
  alternative. (Ground Control, "How to connect remote sensors using satellite IoT")
- The station's **official thresholds** are used unchanged (read by the team from InfoBanjir, 2026-09-25).

What each part of the chip does:

| Chip feature | Job in the terminal |
|---|---|
| UART | Stands in for the satellite modem (and, in the demo, for the river-level sensor) |
| **CRC16 custom instruction (`CRCB`)** | Verifies every received command; corrupted commands are never executed |
| **Multiplier (Zmmul)** | Sensor calibration: raw reading → centimetres |
| **ECC (firmware Hamming SECDED)** | Protects the stored log until the next satellite pass (store-and-forward) |
| GPIO outputs P7–P4 | Alert / Warning / Danger LEDs and the siren |
| GPIO input P0 | Siren-acknowledge button |

## 2. Scope and constraints

- **Firmware only.** No hardware change to the graded SoC. Runs on the current Stage 3 top
  (TRANSMIT-only UART, 25 MHz, 115200 baud, IMEM at 0x0040_0000, DMEM at 0x1001_0000).
- Must be drivable by the organizer's `./emu` (only for top-10 teams, later) — hence:
  every command is **one `-t4` step**, every reply is `-r1`, `-r2` or `-r4`, outputs checked with `-o`,
  steps run one at a time, replies are deterministic.
- `./emu` facts (organizer's `RVBL-Emulator`, 2026-09-26): multi-byte values go on the wire
  **least-significant byte first**, and the first reply byte is the least significant of `-r`;
  **every `./emu` run resets the FPGA** and can return **at most 8 bytes** in total. So each
  demonstration is one self-contained run (§10.1).
- Deliverables: assembly source + binary, a **self-checking testbench**, and the `./emu` command lines
  (printed by the testbench for every verified step).
- F6 (rapid-rise) is a **stretch** item: specified here in full, built only if time allows. Everything
  else is core.

## 3. System view

```
 ./emu (Linux host)                                  RVBL-2 terminal at the river
 ├─ as RIVER SENSOR (hardware-in-the-loop):  READING ──UART──▶ check CRC → calibrate → classify
 │                                                              → log (ECC) → set LEDs/siren itself
 └─ as HQ via SATELLITE:  FETCH_LOG / STATUS / thresholds ────▶ reply with data over UART
```

The alarm is decided **locally**; a flood cannot wait for the next satellite pass. In the report the
sensor path is described honestly: *in the field the level comes from the gauge; in the demo the host
injects it over UART, as a hardware-in-the-loop test bench does.*

## 4. Hardware interface

| Pin | Dir | Meaning |
|---|---|---|
| P4 | out | Alert LED |
| P5 | out | Warning LED |
| P6 | out | Danger LED |
| P7 | out | **Siren** (see §8.5) |
| P0 | in | Siren-acknowledge button (1 = pressed) |
| P3–P1 | in | Spare (ignored) |

`DATADIR |= 0xF0` at boot (read-modify-write, as in the organizer's firmware). The level LEDs are
**one-hot** (only the current class lit): `-o` values Normal `0x00`, Alert `0x10`, Warning `0x20`,
Danger `0x40`, plus `0x80` while the siren sounds.

UART: 8-N-1, 115200 baud; a byte is sent by writing TXDATA then setting CONTROL.TRANSMIT
(read-modify-write), exactly like the organizer's `uart.s`.

## 5. Packet format

Every command is exactly **4 bytes**, sent in this order on the wire:

```
[ CMD ][ DATA ][ CRC_LO ][ CRC_HI ]
```

Because `./emu` sends LSB first, a command reads naturally as **`-t4 0x{CRC16}{DATA}{CMD}`**
(e.g. the 3.40 m reading `20 1C` with CRC `0xC854` is `-t4 0xC8541C20`).

- `CRC = CRC-16-CCITT` (poly 0x1021, init 0xFFFF, no reflection, no final XOR — the CCSDS TC
  frame-check variant) over the two bytes `[CMD, DATA]`, computed on the chip with `CRCB`.
  Verified: `CRCB` over `"123456789"` from 0xFFFF gives the standard check value **0x29B1**.
- Why not 2 data bytes + an 8-bit checksum: exhaustive test over all 1-, 2- and 3-bit errors in a
  packet (5,488 cases): CRC16 misses **0**, an XOR-8 checksum misses **48**.

### 5.1 Framing and resynchronisation (inter-byte timeout)

- Waiting for the **first** byte of a packet has no limit (the button P0 is polled meanwhile).
- While waiting for bytes 2–4, the firmware counts polling-loop iterations. If the count exceeds
  `RX_TIMEOUT_LOOPS` the partial packet is **discarded silently** (no reply) and the next byte is
  treated as a new first byte.
- `RX_TIMEOUT_LOOPS` is one `.equ`. **Revised 2026-09-27:** `emu.c` sleeps 50 ms before every AXI
  access, so the bytes of one `-t4` arrive >= 100 ms apart; the first value (1,000 loops = 0.08 ms at
  250 MHz) would have dropped every emulator packet. Now `0x00BEC000` = 12,500,992 loops x 20 cycles
  = **1.0 s at 250 MHz** (10 s at 25 MHz). `tb_soc_flood` S13c measures it from the live loop
  counter; S13a fast-forwards that counter to test the drop-and-resync path.

## 6. Replies

| Reply | Meaning |
|---|---|
| `0xA5` | Accepted and executed |
| `0x5A` | Rejected: CRC mismatch (nothing executed, whatever the command code) |
| `0x3C` | Rejected: unknown command, invalid data, or rule violated |
| data | `FETCH_LOG` and `STATUS` reply with their data instead of `0xA5` |

Every complete packet gets exactly one reply. A timed-out partial packet gets none.

## 7. Commands

| Code | Name | DATA | Reply | Effect |
|---|---|---|---|---|
| `0x20` | READING | raw level, 1–254 | `0xA5` (`0x3C` if 0 or 255) | §8.1–8.6 |
| `0x30` | FETCH_LOG | 0 = oldest 4, 1 = newest 4 | 4 raw bytes (`-r4`) | §8.7 |
| `0x31` | FLIP_TEST | bits 2:0 log index, bit 3 = 0 one flip / 1 two flips, bits 7:4 = 0 | `0xA5` | §8.8 |
| `0x40` | STAGE_HIGH | threshold high byte | `0xA5` | §8.9 |
| `0x41` | SET_ALERT | threshold low byte | `0xA5` / `0x3C` | §8.9 |
| `0x42` | SET_WARNING | threshold low byte | `0xA5` / `0x3C` | §8.9 |
| `0x43` | SET_DANGER | threshold low byte | `0xA5` / `0x3C` | §8.9 |
| `0x44` | SET_RISE | rise limit in raw units (0 = off) | `0xA5` | §8.6 (F6) |
| `0x50` | STATUS | 0 | 4 bytes (`-r4`) | §8.10 |

Reserved data values (e.g. FETCH_LOG 2, STATUS 1, FLIP bits 7:4 ≠ 0) reply `0x3C`.

## 8. Behaviour

### 8.1 Calibration (F2)
`level_cm = 200 + raw × 5` (computed with `mul`). Valid raw 1–254 → **2.05 m to 14.70 m in 5 cm
steps**. Raw 0 and 255 are reserved (0 = "no reading" in the log, 255 = "unreadable, flagged").

| Level | raw | Level | raw |
|---|---|---|---|
| 3.40 m (today) | 28 | 9.80 m | 156 |
| 4.00 m (normal) | 40 | 9.85 m | 157 |
| 8.95 m | 139 | 10.60 m | 172 |
| 9.00 m | 140 | 10.65 m | 173 |

### 8.2 Classification (F1)
Thresholds are held in centimetres (16-bit). Defaults = the station's official values:
**Alert 900, Warning 982, Danger 1065**. Class = the highest threshold with `level_cm ≥ threshold`
(Normal if none). A reading exactly at a threshold takes the higher class.

### 8.3 Normal level
Fixed at 400 cm. Status flag "above normal" = latest `level_cm > 400`. Report only — no alarm.

### 8.4 Outputs
After every READING (and every acknowledge), P6–P4 show the class one-hot and P7 the siren state (§8.5).

### 8.5 Siren
- `siren_request = (class == Danger) OR rapid_latest` (rapid_latest from §8.6; always 0 without F6).
- **Acknowledge:** when P0 = 1 while `siren_request` and not yet silenced → `silenced = 1`,
  remember `class_at_silence`. The LEDs are unaffected.
- **Re-arm** (`silenced = 0`) when a READING gives a class higher than `class_at_silence`, or a new
  rapid rise, or when `siren_request` becomes 0.
- `P7 = siren_request AND NOT silenced`.

### 8.6 Rapid rise (F6, stretch)
If a previous reading exists, `rise = raw_now − raw_prev`. `rapid_latest = (rise_limit ≠ 0 AND
rise ≥ rise_limit)`. Default `rise_limit = 10` (0.50 m per reading). `SET_RISE` changes it; 0 disables.

### 8.7 Log (F3)
- The last **8 readings** (raw bytes), each stored as an ECC codeword in its own DMEM word.
  Circular: a new reading overwrites the oldest. At boot all 8 hold `encode(0x00)` ("no reading").
- `FETCH_LOG 0` returns log entries 0–3, `FETCH_LOG 1` entries 4–7; entry 0 is the oldest, entry 7 the
  newest; within a reply the older entry is sent first. Missing entries read `0x00`.
- Every fetched word is decoded: **single error → corrected value returned and the word rewritten
  corrected (scrubbing), ECC-corrected counter +1; double error → `0xFF` returned, word rewritten as
  `encode(0xFF)`, ECC-uncorrectable counter +1.** A scrubbed or flagged word is not counted twice.

### 8.8 ECC code and fault injection
Hamming(12,8) + overall parity (SECDED), 13 bits in bits 12:0 of the word:

- Positions 1–12: parity bits at 1, 2, 4, 8; data bits d0–d7 at 3, 5, 6, 7, 9, 10, 11, 12.
- p1 covers 3,5,7,9,11 · p2 covers 3,6,7,10,11 · p4 covers 5,6,7,12 · p8 covers 9,10,11,12.
- Bit 0 = overall parity (even parity over bits 12:1).
- Decode: syndrome `s` over positions 1–12 and overall-parity check `o`:
  `s=0,o=ok` clean · `s≠0,o=bad` single error at position `s` → flip · `s=0,o=bad` error in bit 0 →
  flip · `s≠0,o=ok` double error → uncorrectable.
- `FLIP_TEST`: one flip toggles codeword position **6** (d2); two flips toggle positions **6 and 11**
  (d2 and d6), in the addressed log entry. It is a **fault-injection test** (as used to validate real
  EDAC), labelled as such in the report and video.

### 8.9 Remote threshold update (F4)
- `STAGE_HIGH d` stores `d << 8` and sets `stage_pending`.
- `SET_ALERT/WARNING/DANGER d`: requires `stage_pending` (else `0x3C`); candidate = `stage | d`.
  Accepted only if, with the candidate substituted, **Alert < Warning < Danger** holds; then
  committed and `0xA5`. Otherwise `0x3C` and nothing changes. `stage_pending` is cleared either way.
- Example: the official Alert value 900 = `0x0384` → `STAGE_HIGH 0x03`, `SET_ALERT 0x84`.

### 8.10 Status (F5) — 4 bytes
| Byte | Content |
|---|---|
| 0 | flags: bits 1:0 class (0–3), bit 2 above normal, bit 3 siren sounding (P7), bit 4 siren silenced, bit 5 rapid_latest, bit 6 a reading received since boot, bit 7 stage pending |
| 1 | latest raw reading (0 if none) |
| 2 | CRC-rejected packets (saturates at 255) |
| 3 | bits 7:4 ECC-uncorrectable count, bits 3:0 ECC-corrected count (each saturates at 15) |

### 8.11 Boot state
Thresholds 900/982/1065 cm, rise limit 10, log all `encode(0x00)`, counters 0, class Normal, siren
off and not silenced, no stage pending, `DATADIR |= 0xF0`, outputs 0.

## 9. Firmware structure

One file `CoreX/firmware/flood_terminal.s`, organized as small subroutines:
`rx_byte` (poll RXDONE with timeout; poll P0 when idle) · `rx_packet` · `crc_check` (`CRCB` ×2) ·
`dispatch` · one handler per command · `ecc_encode` / `ecc_decode` · `update_outputs` · `tx_byte`
(TXDATA + TRANSMIT RMW). State lives in DMEM at `0x1001_0000` (thresholds, log, counters, flags).
Built with the RISC-V GNU toolchain (`-march=rv32i_zmmul -mabi=ilp32`, `CRCB` via `.insn`) into ROM
`IMEM_FLOOD.v`; `sim/rv32_asm.py` gains the same instructions and is cross-checked bit-for-bit.

## 10. Verification plan

**`tb_soc_flood.v`** — self-checking, chip pins only (runs on the local top and the canvas export),
drives the chip exactly as `./emu` would. All packet bytes below are real CRC values, listed in the
order CMD, DATA, CRC high, CRC low (on the wire the two CRC bytes are swapped, §5).

| # | Scenario | Packets (hex, wire order) | Expected |
|---|---|---|---|
| S1 | Boot status | `50 00 13 B0` | `00 00 00 00` |
| S2 | Today's level 3.40 m | `20 1C C8 54` | `A5`, `-o 0x00`, status flags `0x40` |
| S3 | Boundaries (with `SET_RISE 0` = `44 00 DC 07` first) | 8.95 m `20 8B 3B 0A` · 9.00 m `20 8C 4B ED` · 9.80 m `20 9C 59 DC` · 9.85 m `20 9D 49 FD` · 10.60 m `20 AC 6F 8F` · 10.65 m `20 AD 7F AE` | `-o` 0x00 · 0x10 · 0x10 · 0x20 · 0x20 · **0xC0** (Danger + siren) |
| S4 | Acknowledge | P0 = 1 during Danger | `-o 0x40` (LED stays, siren off), status bit 4 |
| S5 | Re-arm / clear | reading drops below Danger | siren off, silenced cleared |
| S6 | Bad CRC | `20 1C C8 55` | `5A`, no change, CRC counter +1 |
| S7 | Invalid | raw 0 `20 00 1B E9` · raw 255 `20 FF 05 19` · unknown `77 00 8C C1` · FETCH 2 `30 02 38 D8` | `3C` each |
| S8 | Log | 8+ readings then `30 00 18 9A`, `30 01 08 BB` | oldest-first raw bytes |
| S9 | ECC single | `31 02 0B E9` then fetch | correct value; corrected = 1; refetch → no new count |
| S10 | ECC double | `31 0A 8A E1` then fetch | `0xFF`; uncorrectable = 1 |
| S11 | Thresholds | `40 03 20 A0` + `41 84 F2 FE` → `A5` · `40 04 50 47` + `41 4C AA BA` (Alert 11.00 > Warning) → `3C` · `41 84 F2 FE` without stage → `3C` | classification follows accepted values only |
| S12 | Rapid rise (F6) | `44 0A 7D 4D`, then 3.40 m → 4.20 m (`20 2C FE 07`, +0.80 m) | `-o 0x80` while class Normal; slow +0.20 m steps → no siren |
| S13 | Timeout resync | 2 bytes, pause > timeout, then `20 1C C8 54` | no stray reply; then `A5` |

### 10.1 Emulator runs (the `./emu` deliverable)

Each run starts from reset and returns ≤ 8 bytes; the testbench verifies it and prints the complete
command line (`EMU RUN …`). R1 normal river + STATUS · R2 Normal → Alert → Warning ·
R3 Danger → siren → acknowledge (`-i 0x01`/`-i 0x00`) · R4 flash flood · R5 corrupted command ·
R6 ECC single-bit repair (8 bytes) · R7 ECC double-bit detection (8 bytes) · R8 remote threshold update.

Plus **`tb_platform_flood.v`** (the 8 runs, for the ChipInventor platform) for the ChipInventor platform (unpatched canvas design: GPIO forced one
step inside the pads, like `tb_platform_testfw.v`), and mutation checks on the firmware (e.g. skip the
CRC check, `>` instead of `≥`, no scrubbing) to prove the testbench catches them.

## 11. Open questions (for the organizer; do not block the build)

1. ~~`./emu` byte order~~ — answered by the organizer's emulator source: LSB first (§2, §5).
2. In what form should the `./emu` command lines be submitted (report vs separate file)?
3. When the official test firmware and Makefile are released, re-run everything with them.

## 12. Out of scope

Real CCSDS frame headers, encryption, a real sensor driver, interrupts, low-power modes, any hardware
change, and time-stamping (readings are assumed to arrive at a fixed sampling interval).
