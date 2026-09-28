#!/usr/bin/env bash
# ./emu on the simulated DC teammate chip (hdl_dc_teammate.v), via sim/emu_sim.py:
#   apps/teammate_version/emu.sh -d 0xF0 -t4 0x417FE65A -t2 0xCB43 -r1 0xA5 -o 0xA0
#   apps/teammate_version/emu.sh --all          # the runs in emu_runs.txt
set -eu
cd "$(dirname "$0")"
mkdir -p build
# emu_sim drives an 8-bit pins_io; wrap the canvas top's eight scalar pins
python3 - <<'PY'
d = open("hdl_dc_teammate.v").read().replace("module top (", "module top_pins8 (", 1)
d += """
module top (input wire clk_i, input wire rst_i, input wire rx_i, output wire tx_o, inout wire [7:0] pins_io);
    top_pins8 u (.clk_i(clk_i), .rst_i(rst_i), .rx_i(rx_i), .tx_o(tx_o),
        .pins_io_0(pins_io[0]), .pins_io_1(pins_io[1]), .pins_io_2(pins_io[2]), .pins_io_3(pins_io[3]),
        .pins_io_4(pins_io[4]), .pins_io_5(pins_io[5]), .pins_io_6(pins_io[6]), .pins_io_7(pins_io[7]));
endmodule
"""
open("build/emu_design.v", "w").write(d)
PY
cd ../..
DESIGN=apps/teammate_version/build/emu_design.v
if [ "${1:-}" = "--all" ]; then
  exec python3 sim/emu_sim.py --design "$DESIGN" --file apps/teammate_version/emu_runs.txt
fi
exec python3 sim/emu_sim.py --design "$DESIGN" ./emu "$@"
