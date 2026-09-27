# RackSentinel: specification

A data-centre **rack thermal and power guardian** on the RVBL-2 SoC (RV32I + Zmmul + Xicrc,
GPIO and UART). It uses the same hardware as the flood terminal; only the ROM differs
(`IMEM_DATA_CENTER`). Decisions were agreed in the design session of 2026-09-27.

## 1. Context

A controller for one rack in a Johor data hall, generic and not tied to any real operator. It
reads the rack **inlet temperature** and the **feed current** over the UART. It drives the fans,
an overload alarm and an **emergency power-off (EPO)** itself, watches a **water-leak sensor**,
and answers the data-centre management system (DCIM). Temperature classes follow the ASHRAE
thermal guidelines for data centres:

| Class | Inlet | Basis |
|---|---|---|
| Normal | < 27.0 °C | inside the recommended 18–27 °C range |
| Warm | ≥ 27.0 °C | above the recommended range → fan boost |
| Hot | ≥ 32.0 °C | above the class A1 allowable maximum → fans at maximum |
| Critical | ≥ 35.0 °C | above the class A2 allowable maximum → EPO |

## 2. Pins

| Pin | Dir | Meaning |
|---|---|---|
| P4 | out | Fan boost (Warm) |
| P5 | out | Fans at maximum (Hot or Critical) |
| P6 | out | Power overload / load-shed alarm |
| P7 | out | **EPO** (latched) |
| P0 | in | Operator reset (acts on a new press only) |
| P1 | in | Water-leak sensor (1 = water) |

`./emu -o` values: Normal 0x00, Warm 0x10, Hot 0x20, Critical 0xA0 (fans max + EPO), plus 0x40
for an overload and 0x80 while the EPO is latched.

## 3. Packet protocol (identical to the flood terminal)

`[CMD][DATA][CRC_LO][CRC_HI]`, CRC-16-CCITT (0x1021, seed 0xFFFF) over CMD and DATA, computed
with `crcb`. Emulator form: `-t4 0x{CRC}{DATA}{CMD}`. Replies: 0xA5 accepted, 0x5A bad CRC
(nothing executed, counted), 0x3C invalid, or data. Bytes 2–4 of a packet time out after 1.0 s
at 250 MHz (`./emu` spaces them at least 100 ms apart), and a timed-out fragment is dropped
without a reply.

## 4. Commands

| CMD | Name | DATA | Reply | Effect |
|---|---|---|---|---|
| 0x20 | TEMP | raw 1–254 (0.5 °C) | A5 / 3C | temperature ×10 = 5 × raw (`mul`); class; runaway; EPO; ECC log |
| 0x21 | CURRENT | raw 0–254 (0.2 A) | A5 / 3C | power = V × I (`mul`, 0.2 W units); overload; energy += power |
| 0x30 | FETCH_LOG | 0 oldest 4 / 1 newest 4 | 4 bytes | ECC decode, correct and scrub, 0xFF if uncorrectable |
| 0x31 | FLIP_TEST | entry, 1 or 2 bit flips | A5 | fault injection into the temperature log |
| 0x40 | STAGE_HIGH | threshold high byte | A5 | stage for SET_x |
| 0x41–0x43 | SET_WARM / SET_HOT / SET_CRIT | low byte | A5 / 3C | commit only if Warm < Hot < Critical |
| 0x44 | SET_RISE | raw units, 0 = off | A5 | runaway limit (default 4 = 2.0 °C per reading) |
| 0x45 | SET_VOLTAGE | 180–254 V | A5 / 3C | default 230 V |
| 0x46 | SET_POWER_LIMIT | 1–254 × 100 W | A5 / 3C | default 59 = 5.9 kW (80 % of a 32 A / 230 V feed) |
| 0x50 | STATUS | 0 | 4 bytes | flags, temperature raw, current raw, EPO trips |
| 0x51 | ENERGY | 0 | 4 bytes | energy in Wh, least-significant byte first |
| 0x52 | COUNTERS | 0 | 4 bytes | CRC rejects, ECC corrected, ECC uncorrectable, 0 |

STATUS flags: bits 1:0 class, bit 2 overload, bit 3 EPO latched, bit 4 leak now, bit 5 runaway
on the latest reading, bit 6 a temperature received, bit 7 stage pending. Counters saturate at 255.

## 5. Behaviour

- **Class:** the highest threshold that the temperature reaches or exceeds. A reading exactly on
  a threshold takes the higher class.
- **Runaway:** `raw − previous raw ≥ limit`, only when a previous reading exists. A falling
  temperature never counts as a runaway.
- **EPO trips** on Critical, a runaway, or a leak (P1, polled while idle, so it needs no UART
  traffic). It **latches**. A new press of P0 clears it only when every cause is gone: not
  Critical, no runaway on the latest reading, no leak. A held or stuck button never clears it.
  Each 0→1 transition counts one trip.
- **Power:** `P = V × I_raw` in 0.2 W units (maximum 254 × 254). The overload flag is set when
  P ≥ limit × 500 and follows the latest reading (it does not latch).
- **Energy:** one CURRENT reading per minute, so E grows by P each reading, in 0.2 W·min units,
  and saturates at 0xFFFFFFFF. **Wh = E / 300**, computed as `mulhu(E, 0xDA740DA8) >> 8`, the
  reciprocal of 300. This is exact for all 2³² values of E (checked exhaustively in C), because
  Zmmul has no divider.
- **Log:** the last 8 temperature raws, each stored as a Hamming(12,8)+parity SECDED codeword.
  This is identical to the flood terminal, and so is FLIP_TEST.
- **Boot:** thresholds 270/320/350, runaway limit 4, 230 V, 5.9 kW, everything else 0, outputs off.

## 6. Verification

- **`tb_soc_rack.v`:** 14 scenarios and 8 emulator runs, 380 checks. It covers every boundary,
  EPO latch and reset rule, the leak, the runaway, V × I overload, Wh including saturation, ECC,
  thresholds and framing.
- **`mutate.sh`:** 15 realistic firmware bugs, each of which the testbench must catch.
- **`tb_platform_rack.v`:** the 8 runs, one per ChipInventor batch.
- **`emu_runs.txt`:** the verified `./emu` lines, replayable with `sim/emu_sim.py`.
