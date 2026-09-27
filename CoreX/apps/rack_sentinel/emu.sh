#!/usr/bin/env bash
# ./emu on the simulated RackSentinel chip (hdl_rack.v), same options as the
# organizer's emulator, via sim/emu_sim.py:
#   apps/rack_sentinel/emu.sh -d 0xF0 -t4 0xFE072C20 -r1 0xA5 -o 0x00
#   apps/rack_sentinel/emu.sh --all          # the 8 demo runs in emu_runs.txt
set -eu
cd "$(dirname "$0")/../.."
DESIGN=apps/rack_sentinel/hdl_rack.v
if [ "${1:-}" = "--all" ]; then
  exec python3 sim/emu_sim.py --design "$DESIGN" --file apps/rack_sentinel/emu_runs.txt
fi
exec python3 sim/emu_sim.py --design "$DESIGN" ./emu "$@"
