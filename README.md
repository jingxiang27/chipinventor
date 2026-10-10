# CoreX: RVBL-2 RISC-V SoC and RackSentinel

ChampionCHIP eXperience Malaysia, Team CoreX. A multicycle RV32I + Zmmul + Xicrc processor with
GPIO and UART, built on the ChipInventor platform, running **RackSentinel**: a data-centre rack
thermal and power guardian. It runs on the AWS FPGA with the organizer's `./emu`.

- **Status, next steps and the repository map:** `PLAN.md`
- **The application:** `CoreX/apps/rack_sentinel/README.md` (behaviour in `SPEC.md`, live demo in `DEMO.md`)
- **AWS FPGA package and results:** `CoreX/aws/README.md`, `CoreX/aws/evidence/`

Reproduce the checks (iverilog 12, Python 3; the RISC-V GNU toolchain only for rebuilding firmware):

    cd CoreX
    ./run_all_tests.sh                                                   # 59 testbenches
    apps/rack_sentinel/emu.sh --all                                      # the 9 ./emu runs, chip-level
    python3 aws/aws_emu_sim.py --file apps/rack_sentinel/emu_runs.txt    # same runs through the AWS top.sv
