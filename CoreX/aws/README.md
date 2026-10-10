# AWS FPGA package (final stage)

**Result (2026-10-10): built with 0 errors and no negative slack; all nine RackSentinel runs pass
on the FPGA with the organizer's `./emu`. See `evidence/`.**

Files for the organizer's AWS FPGA flow (`Guide/AWS_Guide.pdf`, repo
`CCX_Malaysia_Edition_Stage_4`). Their project has four files: `cl_ports.vh` (AWS, do not
touch), `top.sv` (theirs), `riscv.sv` (ours) and `tick_gen.sv`.

| File | What it is |
|---|---|
| `riscv.sv` | **Paste this as `riscv.sv`.** The whole processor with RackSentinel, core clock 250 MHz / 8 = 31.25 MHz |
| `riscv_250mhz.sv` | Alternative with the core directly on the 250 MHz clock. Use only if synthesis meets timing |
| `riscv_testfw.sv` | Bring-up: the organizer's GPIO + UART test firmware on the same wrapper (31.25 MHz) |
| `aws_blocks.sv` | Source of the AWS-side modules appended to both files: `RISCV`, `RVBL2_AWS`, `Transmitter`, `Receiver` |
| `gen_riscv.py` | Regenerates both files from `apps/rack_sentinel/hdl_rack.v` |
| `aws_emu_sim.py`, `sim/` | Simulation of the organizer's unmodified `top.sv` with our `riscv.sv`, driven like `emu.c` over AXI-Lite; `sim/` holds stubs of the AWS shell files |

## What the organizer's files told us

- **Clock:** the processor gets `clk_main_a0`, 250 MHz (their own UART uses 2,170 clocks per
  bit: 250,000,000 / 115,200).
- **Pins:** one 8-bit bidirectional bus, `io_Pins`. Our canvas has eight separate pins, so
  `RVBL2_AWS` connects them bit by bit.
- **Reset:** `i_nRst`, active low. Ours is active high, so `RISCV` inverts it.
- **`top.sv` also needs `Transmitter` and `Receiver`** modules inside `riscv.sv`; we supply them.
- **PC readback:** `top.sv` reads `riscvtop.e_PROCESSOR.w_PC_Output`. Our wrapper uses exactly
  these names, so **`top.sv` needs no edits at all**: module `RISCV`, instance `e_PROCESSOR`,
  wire `w_PC_Output`, and the port names `i_Rx_Serial`, `i_Clk`, `i_nRst`, `o_Tx_Serial`, `io_Pins`.

## Why the core runs at 31.25 MHz

Our multicycle core does a full 32 × 32 multiply and a 32-step CRC in one clock cycle. It closed
timing at about 30 MHz in Stage 2, and it will not fit in the 4 ns of a 250 MHz clock. `RISCV`
therefore divides the clock by 8 inside our own file, and the UART is set to the divided clock
(divisor 271, 115,313 baud, 0.1 % from nominal). The firmware's inter-byte timeout becomes 8 s
(it was sized as 1 s at 250 MHz); `./emu` leaves 100 ms between bytes, so both are fine.

## Steps on ChipInventor (AWS FPGA area)

1. Create/open the project; keep `cl_ports.vh`; paste the organizer's `top.sv` unchanged.
2. Paste `CoreX/aws/riscv.sv` as `riscv.sv`. Save the project.
3. Start Synthesis and wait. **Look at the timing summary in the log** and send it to us
   (worst negative slack; any "timing not met").
4. Start the FPGA, open the console, wait for the AFI to become `available`, then clear and
   load it (`fpga-clear-local-image`, `fpga-load-local-image`, as in the guide).
5. Manual reset as in the guide, then run R1 from `apps/rack_sentinel/emu_runs.txt`.
6. Run R1 to R9 and save the terminal output of each.

**If nothing answers,** separate hardware problems from application problems: load
`riscv_testfw.sv` (the organizer's test firmware on the same wrapper) and run their example,
`./emu -d 0xF0 -i 0x02 -t1 0x30 -r1 0x30 -o 0x20`.

## Check locally before every upload (from `CoreX/`)

    python3 aws/gen_riscv.py
    python3 aws/aws_emu_sim.py --file apps/rack_sentinel/emu_runs.txt
