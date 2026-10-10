# RackSentinel: live demo script

For the final-stage live demo and pitch. Each block is one `./emu` run: it starts from a reset
and returns at most 8 bytes. The lines are copied from `emu_runs.txt`, which the testbench
verified; replay any of them without the FPGA from `CoreX/` with
`apps/rack_sentinel/emu.sh <options>` (the same options, without `./emu`).

**How to read a line:** `-t4 0x{CRC}{DATA}{CMD}` sends one command; `-r1 0xA5` expects
"accepted"; `-o` checks the output pins (`10` fan boost, `20` fans max, `40` overload, `80`
EPO); `-i 0x01` presses the reset button and `-i 0x02` is the leak sensor.

**Suggested order for a short slot:** R3, R5, R9. For a longer one: R2, R3, R4, R5, R6, R8, R9.

## With the demo page (`demo/rack_demo.html`)

Open the file in a browser on the presenting laptop; it needs no network.

1. Choose a rehearsed run (R1 to R9), or press **Random case**; a judge can also name a
   scenario or any seed from 1 to 1,000. The badge must say "pre-verified".
2. Press **Copy** and paste the `./emu` line into the FPGA terminal.
3. Copy the terminal output into **Compare with the FPGA**. The page marks every step, and
   says "MATCH" when all of them equal the expected values.
4. Walk through the steps with **Next** (or the arrow keys). The rack picture, the lights and
   the stored settings show the chip's state after each step.

The noisy-link scenario covers a damaged packet that is rejected (`5A`) and then resent, and
an invalid command (`3C`). The chip never retransmits by itself: it rejects, and the
management system sends again.

## R1 normal rack: 22.0 C, 20 A, STATUS

```
./emu -d 0xF0 -t4 0xFE072C20 -r1 0xA5 -o 0x00 -t4 0x04FA6421 -r1 0xA5 -o 0x00 -t4 0x13B00050 -r4 0x00642C40
```

A healthy rack: 22 °C and 20 A. All outputs stay off, and STATUS reports both readings.

## R2 heating up: Normal -> Warm (fan boost) -> Hot (fans max)

```
./emu -d 0xF0 -t4 0xDC070044 -r1 0xA5 -t4 0x7D1F3520 -r1 0xA5 -o 0x00 -t4 0x4D7C3620 -r1 0xA5 -o 0x10 -t4 0x532D4020 -r1 0xA5 -o 0x20
```

The rack heats up. At 27 °C the fan boost comes on (`10`); at 32 °C the fans go to maximum (`20`). These are the ASHRAE limits.

## R3 Critical -> EPO latched; reset refused until it cools; trip record

```
./emu -d 0xF0 -t4 0x33EB4620 -r1 0xA5 -o 0xA0 -i 0x01 -o 0xA0 -i 0x00 -t4 0xEC363C20 -r1 0xA5 -o 0x90 -i 0x01 -o 0x10 -i 0x00 -t4 0x46E30053 -r4 0x01004601
```

35 °C is Critical: fans at maximum and the emergency power-off trips (`A0`). The operator presses reset, and the chip refuses (still `A0`). After it cools to 30 °C the reset is accepted (`10`). TRIP_INFO then answers "why did it trip?": cause 01 (over-temperature) at 0x46 = 35.0 °C.

## R4 cooling failure: thermal runaway trips the EPO before Warm

```
./emu -d 0xF0 -t4 0x2DBA3020 -r1 0xA5 -o 0x00 -t4 0x7D1F3520 -r1 0xA5 -o 0x80 -t4 0x4D7C3620 -r1 0xA5 -o 0x90 -i 0x01 -o 0x10 -i 0x00 -t4 0x46E30053 -r4 0x01003502
```

A cooling failure: +2.5 °C in one reading while the rack is still in the normal range. That rate means the cooling has failed, so the EPO trips at once (`80`). TRIP_INFO shows cause 02 (runaway).

## R5 water leak on P1: EPO at once, reset only when dry

```
./emu -d 0xF0 -i 0x02 -o 0x80 -i 0x00 -o 0x80 -i 0x01 -o 0x00 -i 0x00 -t4 0x46E30053 -r4 0x01000004
```

Water on the floor. No command is sent at all: the leak sensor on P1 trips the EPO (`80`). It stays latched when the floor dries, until the operator resets it. TRIP_INFO shows cause 04 (leak).

## R6 power = V x I: overload at 80 % of a 32 A feed

```
./emu -d 0xF0 -t4 0x04FA6421 -r1 0xA5 -o 0x00 -t4 0x99128221 -r1 0xA5 -o 0x40 -t4 0x87E27D21 -r1 0xA5 -o 0x00 -t4 0x0029F045 -r1 0xA5 -t4 0x87E27D21 -r1 0xA5 -o 0x40
```

Power is volts times amps. 20 A at 230 V is fine; 26 A is over 80% of the feed, so the overload alarm comes on (`40`). 25 A is fine at 230 V, but the same 25 A is an overload once the voltage is 240 V.

## R7 energy metering: 3 minutes at 4.6 kW = 230 Wh (mulhu)

```
./emu -d 0xF0 -t4 0x04FA6421 -r1 0xA5 -t4 0x04FA6421 -r1 0xA5 -t4 0x04FA6421 -r1 0xA5 -t4 0x20810051 -r4 0x000000E6
```

Energy metering: three minutes at 4.6 kW is 230 Wh, and the chip returns exactly 0xE6 = 230. The chip has no divide instruction, so it multiplies by a reciprocal (`mulhu`).

## R8 memory fault, 1 bit: the Critical threshold is corrected, protection intact

```
./emu -d 0xF0 -t4 0x0BE90231 -r1 0xA5 -t4 0x03884520 -r1 0xA5 -o 0x20 -t4 0x33EB4620 -r1 0xA5 -o 0xA0 -t4 0x75D20052 -r4 0x00000100
```

**A memory fault, one bit.** We flip a bit in the stored Critical threshold. The rack behaves exactly as before: 34.5 °C is still Hot, 35 °C is still Critical. COUNTERS shows one error corrected.

## R9 memory fault, 2 bits: fail-safe EPO until the setting is rewritten

```
./emu -d 0xF0 -t4 0x19D81231 -r1 0xA5 -t4 0xFE072C20 -r1 0xA5 -o 0x80 -i 0x01 -o 0x80 -i 0x00 -t4 0x6D924643 -r1 0xA5 -i 0x01 -o 0x00 -i 0x00 -t4 0x46E30053 -r4 0x01002C08
```

**A memory fault, two bits.** Now the threshold cannot be trusted. On the next reading (a perfectly normal 22 °C) the chip refuses to guess: it cuts power (`80`) and refuses the reset. Only after the management system rewrites the setting is the reset accepted. TRIP_INFO shows cause 08 (config fault).

## Pitch points

- **It protects the rack locally.** Heat, cooling failure, a leak or an overload are handled in
  the rack itself, without waiting for the management system.
- **The power-off latches like a real EPO.** Only a person can reset it, only when the cause is
  gone, and a stuck button never can.
- **It protects itself too.** Every safety setting is stored with an error-correcting code and
  checked each time it is used. One flipped bit is repaired; two make it fail safe. The latch
  cannot be cleared by a flipped bit.
- **It explains itself.** After a trip, one command returns the cause and the temperature and
  current at that moment.
- **It is verified.** 524 checks, 23 deliberately planted bugs all caught, and every demo command proven in simulation
  with the emulator's own rules.
- **Real numbers.** The thresholds come from the ASHRAE data-centre guideline (27 / 32 / 35 °C)
  and the power limit from the 80% rule on a 32 A feed.
