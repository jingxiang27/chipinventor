#!/usr/bin/env bash
# Regression runner: compiles and runs every testbench, prints one PASS/FAIL table.
#
#   ./run_all_tests.sh            run everything
#   ./run_all_tests.sh alu lsu    run only tests whose name contains "alu" or "lsu"
#
# Rule: never push to the ChipInventor canvas without a green run.
# Each test runs in sim/build/<test>/ and keeps its testbench.vcd + logs there,
# so the waveform for any passing test is already on disk as evidence.
set -u
cd "$(dirname "$0")"

BUILD=sim/build
WRAP=$BUILD/wrappers
TIMEOUT=${TIMEOUT:-300}   # seconds per test; override with TIMEOUT=60 ./run_all_tests.sh

python3 sim/gen_wrappers.py "$WRAP" || { echo "wrapper generation failed"; exit 2; }

# Single-file version of the canvas test wrapper: ChipInventor compiles one
# file per uploaded block, so GPIO_PADS must travel with GPIO_PADS_CANVAS.
mkdir -p "$BUILD/upload"
cat modules/GPIO_PADS.v modules/GPIO_PADS_CANVAS.v > "$BUILD/upload/GPIO_PADS_CANVAS_standalone.v"

# name | testbench | source files (space separated)
TESTS=()
add() { TESTS+=("$1|$2|$3"); }

# Per-block tests use a generated ChipInventor-style `top` adapter (see sim/gen_wrappers.py).
blk() { # block module_file
  for tb in testbench/$1/*.v; do
    add "$(basename "$tb" .v)" "$tb" "$WRAP/wrap_$1.v $2"
  done
}
blk address_decoder   modules/Address_Decoder.v
blk alu               modules/alu.v
blk branch_comparator modules/BRANCH_COMPARATOR.v
blk control_unit      modules/Control_Unit.v
blk crc16             modules/CRC16_Unit.v
blk datapath_mux      modules/Datapath_Mux.v
blk dmem              modules/dmem/DMEM.v
blk gpio              modules/GPIO.v
blk gpio_pads         modules/GPIO_PADS.v
blk gpio_pads_canvas  "modules/GPIO_PADS_CANVAS.v modules/GPIO_PADS.v"
blk imm_generator     modules/IMM_GENERATOR.v
blk lsu               modules/LSU.v
blk mult              modules/MULT_Unit.v
blk pc_unit           modules/PC_Unit.v
blk register_file     modules/Register_File.v
blk uart              modules/UART.v

# IMEM: one adapter, three ROM variants (all declare `module IMEM`).
add tb_imem_mock     testbench/imem/tb_imem_mock.v     "$WRAP/wrap_imem.v modules/imem/IMEM_MOCK.v"
add tb_imem_isa      testbench/imem/tb_imem_isa.v      "$WRAP/wrap_imem.v modules/imem/IMEM_ISA.v"
add tb_imem_firmware testbench/imem/tb_imem_firmware.v "$WRAP/wrap_imem.v modules/imem/IMEM_FIRMWARE.v"

# Full-SoC tests: each hdl_*.v is a self-contained ChipInventor export.
add tb_mock     testbench/top/tb_mock.v     modules/top/hdl_mock.v
add tb_isa      testbench/top/tb_isa.v      modules/top/hdl_isa.v
add tb_firmware testbench/top/tb_firmware.v modules/top/hdl_firmware.v

# Stage 3 SoC (modules/top/stage3_top.v): every block + one IMEM ROM variant.
# The Stage 2 ISA/firmware testbenches run on it unchanged -- proof the new
# decoder branches and peripherals didn't disturb the core.
S3="modules/top/stage3_top.v modules/Address_Decoder.v modules/alu.v modules/BRANCH_COMPARATOR.v \
modules/Control_Unit.v modules/CRC16_Unit.v modules/Datapath_Mux.v modules/dmem/DMEM.v \
modules/GPIO.v modules/GPIO_PADS.v modules/IMM_GENERATOR.v modules/LSU.v modules/MULT_Unit.v \
modules/PC_Unit.v modules/Register_File.v modules/UART.v"
add tb_s3_isa      testbench/top/tb_isa.v      "$S3 modules/imem/IMEM_ISA.v"
add tb_s3_firmware testbench/top/tb_firmware.v "$S3 modules/imem/IMEM_FIRMWARE.v"
# Block Guide 1.3.2 / 2.3.3 example programs, assembled from firmware/*.s
# by sim/rv32_asm.py (verified bit-exact against the Stage 2 official hex).
add tb_soc_gpio        testbench/soc/tb_soc_gpio.v        "$S3 modules/imem/IMEM_GPIO.v"
add tb_soc_gpio_follow testbench/soc/tb_soc_gpio_follow.v "$S3 modules/imem/IMEM_GPIO_FOLLOW.v"
add tb_soc_echo        testbench/soc/tb_soc_echo.v        "$S3 modules/imem/IMEM_ECHO.v"
add tb_soc_echo_guide  testbench/soc/tb_soc_echo_guide.v  "$S3 modules/imem/IMEM_ECHO_GUIDE.v"
add tb_soc_org_gpio    testbench/soc/tb_soc_org_gpio.v    "$S3 modules/imem/IMEM_ORG_GPIO.v"
add tb_soc_testfw      testbench/soc/tb_soc_testfw.v      "$S3 modules/imem/IMEM_TESTFW.v"

# Canvas export (../hdl_stage3.v, if present): the same system tests against
# the wiring ChipInventor generated. sim/canvas_variants.py patches the pins
# and swaps in each ROM without touching the wiring. `./run_all_tests.sh canvas`
CANVAS_SRC=../hdl_stage3.v
if [ -f "$CANVAS_SRC" ]; then
  if python3 sim/canvas_variants.py "$CANVAS_SRC" "$BUILD/canvas" > "$BUILD/canvas_prep.log" 2>&1; then
    add tb_canvas_isa         testbench/top/tb_isa.v             "$BUILD/canvas/canvas_isa.v"
    add tb_canvas_firmware    testbench/top/tb_firmware.v        "$BUILD/canvas/canvas_firmware.v"
    add tb_canvas_echo        testbench/soc/tb_soc_echo.v        "$BUILD/canvas/canvas_echo.v"
    add tb_canvas_gpio        testbench/soc/tb_soc_gpio.v        "$BUILD/canvas/canvas_gpio.v"
    add tb_canvas_gpio_follow testbench/soc/tb_soc_gpio_follow.v "$BUILD/canvas/canvas_gpio_follow.v"
    add tb_canvas_echo_guide  testbench/soc/tb_soc_echo_guide.v  "$BUILD/canvas/canvas_echo_guide.v"
    add tb_canvas_org_gpio    testbench/soc/tb_soc_org_gpio.v    "$BUILD/canvas/canvas_org_gpio.v"
    add tb_canvas_testfw      testbench/soc/tb_soc_testfw.v      "$BUILD/canvas/canvas_testfw.v"
    # testbench/platform/: what to paste into ChipInventor. Run here on the
    # UNPATCHED export (raw_*), exactly as the platform simulates it.
    add tb_platform_isa       testbench/top/tb_isa.v               "$BUILD/canvas/raw_isa.v"
    add tb_platform_firmware  testbench/top/tb_firmware.v          "$BUILD/canvas/raw_firmware.v"
    add tb_platform_echo      testbench/platform/tb_platform_echo.v "$BUILD/canvas/raw_echo.v"
    add tb_platform_gpio      testbench/platform/tb_platform_gpio.v "$BUILD/canvas/raw_gpio_follow.v"
    add tb_platform_testfw    testbench/platform/tb_platform_testfw.v "$BUILD/canvas/raw_testfw.v"
  else
    echo "canvas export found but could not be prepared:"; cat "$BUILD/canvas_prep.log"; exit 2
  fi
fi

# A failure is a line that *reports* one. Deliberately not a bare "FAIL" match:
# tb_firmware always prints the legend "(want 00000000 = PASS, FFFFFFFF = FAIL)".
FAIL_RE='^[[:space:]]*(\[FAIL\]|FAIL|>> FAILURE)|FAILED|RESULT: (FAIL|TIMEOUT)|^ERROR'
PASS_RE='PASS|SUCCESS'

selected() { # name [filter...]  -- no filters means run everything
  local n=$1; shift
  [ $# -eq 0 ] && return 0
  for f in "$@"; do [[ "$n" == *"$f"* ]] && return 0; done
  return 1
}

pass=0; fail=0; failed=()
printf "%-28s %-8s %s\n" TEST RESULT DETAIL
printf "%-28s %-8s %s\n" "----" "------" "------"
for entry in "${TESTS[@]}"; do
  IFS='|' read -r name tb srcs <<< "$entry"
  selected "$name" "$@" || continue
  dir=$BUILD/$name
  rm -rf "$dir"; mkdir -p "$dir"

  # shellcheck disable=SC2086
  if ! iverilog -g2012 -o "$dir/sim.out" $srcs "$tb" > "$dir/compile.log" 2>&1; then
    status=COMPILE; detail=$(head -1 "$dir/compile.log")
  else
    (cd "$dir" && timeout "$TIMEOUT" vvp -n sim.out > run.log 2>&1); rc=$?
    log=$dir/run.log
    if [ $rc -eq 124 ]; then
      status=TIMEOUT; detail="no \$finish within ${TIMEOUT}s"
    elif ! grep -q '\$finish called' "$log"; then
      status=FAIL; detail="simulation ended without \$finish (rc=$rc)"
    elif grep -Eq "$FAIL_RE" "$log"; then
      status=FAIL; detail=$(grep -Em1 "$FAIL_RE" "$log")
    elif ! grep -Eq "$PASS_RE" "$log"; then
      status=FAIL; detail="no PASS/SUCCESS line printed"
    else
      status=PASS
      detail=$(grep -Ev 'VCD info|\$finish called|^[=[:space:]]*$' "$log" | tail -1)
    fi
  fi

  printf "%-28s %-8s %s\n" "$name" "$status" "${detail:0:90}"
  if [ "$status" = PASS ]; then pass=$((pass + 1)); else fail=$((fail + 1)); failed+=("$name"); fi
done

echo
echo "$pass passed, $fail failed"
if [ $((pass + fail)) -eq 0 ]; then
  echo "No tests matched -- refusing to report success."
  exit 1
fi
if [ $fail -ne 0 ]; then
  echo "Failed: ${failed[*]}"
  echo "Logs: $BUILD/<test>/compile.log and run.log"
  exit 1
fi
