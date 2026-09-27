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
add tb_official_testfw testbench/soc/tb_official_testfw.v "$S3 modules/imem/IMEM_TESTFW.v"
add tb_soc_flood       testbench/soc/tb_soc_flood.v       "$S3 modules/imem/IMEM_FLOOD.v"
# RackSentinel (data-centre app, isolated in apps/rack_sentinel/, ROM IMEM_DATA_CENTER)
RACK=apps/rack_sentinel
add tb_rack_soc        $RACK/tb_soc_rack.v                "$S3 $RACK/IMEM_DATA_CENTER.v $RACK/imem_shim.v"

# Canvas export (../hdl_stage3.v): the system tests on the files the user pastes
# into ChipInventor (sim/make_paste_hdl.py: canvas wiring, pins patched, UART
# fixed, blocks = repo RTL, one file per ROM). `./run_all_tests.sh canvas`
CANVAS_SRC=../hdl_stage3.v
if [ -f "$CANVAS_SRC" ]; then
  PASTE=$BUILD/paste
  python3 sim/make_paste_hdl.py "$CANVAS_SRC" "$PASTE" > "$BUILD/paste.log" 2>&1 \
    || { echo "paste generation failed:"; cat "$BUILD/paste.log"; exit 2; }
  # The committed paste files (and hdl_stage3.v itself) must equal what the
  # generator makes from the current RTL and ROMs -- a stale file pasted into
  # ChipInventor would test an old design.
  STALE=""
  for f in "$PASTE"/hdl_*.v; do
    cmp -s "$f" "chipinventor/$(basename "$f")" || STALE="$STALE chipinventor/$(basename "$f")"
  done
  # hdl_stage3.v is either a raw canvas export (the source; not compared) or a
  # generated design, which must equal the generated file for the ROM it holds.
  CANVAS_ROM=$(python3 sim/make_paste_hdl.py --identify "$CANVAS_SRC")
  if head -1 "$CANVAS_SRC" | grep -q "^// Ready-to-paste"; then
    cmp -s "$PASTE/hdl_$CANVAS_ROM.v" "$CANVAS_SRC" 2>/dev/null || STALE="$STALE ../hdl_stage3.v"
  fi
  add tb_canvas_isa         testbench/top/tb_isa.v                "$PASTE/hdl_isa.v"
  add tb_canvas_firmware    testbench/top/tb_firmware.v           "$PASTE/hdl_firmware.v"
  add tb_canvas_echo        testbench/soc/tb_soc_echo.v           "$PASTE/hdl_echo.v"
  add tb_canvas_gpio        testbench/soc/tb_soc_gpio.v           "$PASTE/hdl_gpio.v"
  add tb_canvas_gpio_follow testbench/soc/tb_soc_gpio_follow.v    "$PASTE/hdl_gpio_follow.v"
  add tb_canvas_echo_guide  testbench/soc/tb_soc_echo_guide.v     "$PASTE/hdl_echo_guide.v"
  add tb_canvas_org_gpio    testbench/soc/tb_soc_org_gpio.v       "$PASTE/hdl_org_gpio.v"
  add tb_canvas_testfw      testbench/soc/tb_soc_testfw.v         "$PASTE/hdl_testfw.v"
  add tb_canvas_official_testfw testbench/soc/tb_official_testfw.v "$PASTE/hdl_testfw.v"
  add tb_platform_echo      testbench/platform/tb_platform_echo.v   "$PASTE/hdl_echo.v"
  add tb_platform_gpio      testbench/platform/tb_platform_gpio.v   "$PASTE/hdl_gpio_follow.v"
  add tb_platform_testfw    testbench/platform/tb_platform_testfw.v "$PASTE/hdl_testfw.v"
  add tb_canvas_flood       testbench/soc/tb_soc_flood.v            "$PASTE/hdl_flood.v"
  add tb_platform_flood     testbench/platform/tb_platform_flood.v  "$PASTE/hdl_flood.v"
  # RackSentinel paste file lives in its own folder (tag "rack", never generated by default)
  python3 sim/make_paste_hdl.py "$CANVAS_SRC" "$BUILD/paste_rack" rack >> "$BUILD/paste.log" 2>&1 \
    || { echo "rack paste generation failed:"; cat "$BUILD/paste.log"; exit 2; }
  cmp -s "$BUILD/paste_rack/hdl_rack.v" "$RACK/hdl_rack.v" || STALE="$STALE $RACK/hdl_rack.v"
  python3 "$RACK/gen_platform_tb.py" --check || STALE="$STALE $RACK/tb_platform_rack.v"
  add tb_rack_canvas        $RACK/tb_soc_rack.v                     "$BUILD/paste_rack/hdl_rack.v"
  add tb_rack_platform      $RACK/tb_platform_rack.v                "$BUILD/paste_rack/hdl_rack.v"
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
if [ -n "${STALE:-}" ]; then
  echo "STALE ChipInventor paste files:$STALE"
  echo "  regenerate: python3 sim/make_paste_hdl.py ../hdl_stage3.v chipinventor"
  echo "  (and if hdl_stage3.v is listed: cp chipinventor/hdl_${CANVAS_ROM}.v ../hdl_stage3.v)"
  echo "  rack: python3 sim/make_paste_hdl.py ../hdl_stage3.v $RACK rack; python3 $RACK/gen_platform_tb.py"
  exit 1
fi
# The submitted ./emu lines must be exactly the ones tb_soc_flood verified.
EMU_RUNS=firmware/release/flood_terminal/emu_runs.txt
if [ -f "$BUILD/tb_soc_flood/run.log" ] && ! cmp -s \
     <(grep -h '^  \./emu' "$BUILD/tb_soc_flood/run.log" | sed 's/^ *//') \
     <(grep -h '^\./emu' "$EMU_RUNS"); then
  echo "STALE $EMU_RUNS: its ./emu lines differ from those tb_soc_flood verified"
  exit 1
fi
if [ -f "$BUILD/tb_rack_soc/run.log" ] && ! cmp -s \
     <(grep -h '^  \./emu' "$BUILD/tb_rack_soc/run.log" | sed 's/^ *//') \
     <(grep -h '^\./emu' "$RACK/emu_runs.txt"); then
  echo "STALE $RACK/emu_runs.txt: its ./emu lines differ from those tb_soc_rack verified"
  exit 1
fi
if [ $((pass + fail)) -eq 0 ]; then
  echo "No tests matched -- refusing to report success."
  exit 1
fi
if [ $fail -ne 0 ]; then
  echo "Failed: ${failed[*]}"
  echo "Logs: $BUILD/<test>/compile.log and run.log"
  exit 1
fi
