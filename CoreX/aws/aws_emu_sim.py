#!/usr/bin/env python3
"""Run ./emu command lines through the organizer's AWS top.sv in simulation.

    python3 aws/aws_emu_sim.py --file apps/rack_sentinel/emu_runs.txt        (from CoreX/)
    python3 aws/aws_emu_sim.py ./emu -d 0xF0 -t4 0xFE072C20 -r1 0xA5 -o 0x00

The design is exactly what goes to the FPGA: the organizer's Stage 4 top.sv
(unmodified) + aws/riscv.sv, on a 250 MHz clock. The host side is a model of
RVBL-Emulator/src/emu.c: every step is the same sequence of AXI-Lite reads
and writes of the OCL registers (RST 0x00, IN/DIR 0x04, OUT 0x08, TX 0x0C,
RX 0x10/0x14), including the start-up (direction 0x01, reset 1-0-1), the
TX-done polling after each byte, and reading replies from the 8-byte RX FIFO.
The only AWS files replaced are stubs for the shell (aws/sim/).

emu.c sleeps 50 ms before every access; here that pause is --axi-us (default
400 us) to keep simulations short. Pins the emulator does not observe read as
high-impedance in simulation and are compared as 0, which is what the FPGA
returns in the organizer's guide (-i 0x02 ... -o 0x20 reads 0x00000020).

Options: --riscv FILE (default aws/riscv.sv), --axi-us N, --vcd FILE.
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
COREX = os.path.dirname(HERE)
TOP = os.path.join(os.path.dirname(COREX), "CCX_Malaysia_Edition_Stage_4", "src", "top.sv")
EMU_OPT = re.compile(r"^-(d|i|o|t1|t2|t4|r1|r2|r4)$")


def parse_emu(argv):
    args = [a for a in argv if a not in ("./emu", "emu")]
    steps, i = [], 0
    while i < len(args):
        m = EMU_OPT.match(args[i])
        if not m or i + 1 >= len(args):
            sys.exit(f"aws_emu_sim: cannot parse '{args[i]}'")
        steps.append((m.group(1), int(args[i + 1], 0)))
        i += 2
    if not steps:
        sys.exit("aws_emu_sim: no ./emu options given")
    return steps


def testbench(steps, axi_us, vcd):
    body = []
    for op, v in steps:
        if op == "d":
            body.append(f"        emu_dir(8'h{v & 0xFF:02X});")
        elif op == "i":
            body.append(f"        emu_in(8'h{v & 0xFF:02X});")
        elif op == "o":
            body.append(f"        emu_out(32'h{v & 0xFFFFFFFF:08X});")
        elif op[0] == "t":
            body.append(f"        emu_tx({op[1]}, 32'h{v & 0xFFFFFFFF:08X});")
        else:
            body.append(f"        emu_rx({op[1]}, 32'h{v & 0xFFFFFFFF:08X});")
    dump = f'$dumpfile("{vcd}"); $dumpvars(1, DUT);' if vcd else ""
    return f"""`timescale 1ns / 1ps
module testbench();
    localparam real AXI_NS = {axi_us * 1000.0};      // stands in for emu.c's 50 ms DELAY_AXI
    reg clk = 0, rst_n = 0;
    always #2 clk = ~clk;                             // 250 MHz clk_main_a0

    reg         awvalid = 0, wvalid = 0, bready = 0, arvalid = 0, rready = 0;
    reg  [31:0] awaddr = 0, wdata = 0, araddr = 0;
    wire        awready, wready, bvalid, arready, rvalid;
    wire [31:0] rdata;

    top DUT (.clk_main_a0(clk), .rst_main_n(rst_n),
        .ocl_cl_awvalid(awvalid), .ocl_cl_awaddr(awaddr), .cl_ocl_awready(awready),
        .ocl_cl_wvalid(wvalid), .ocl_cl_wdata(wdata), .ocl_cl_wstrb(4'hF), .cl_ocl_wready(wready),
        .cl_ocl_bvalid(bvalid), .ocl_cl_bready(bready),
        .ocl_cl_arvalid(arvalid), .ocl_cl_araddr(araddr), .cl_ocl_arready(arready),
        .cl_ocl_rvalid(rvalid), .cl_ocl_rdata(rdata), .ocl_cl_rready(rready));

    // fpga_pci_poke / fpga_pci_peek: one AXI-Lite transaction, after the delay
    task poke(input [31:0] a, input [31:0] d);
        begin
            #(AXI_NS); @(negedge clk);
            awaddr = a; wdata = d; awvalid = 1; wvalid = 1; bready = 1;
            fork
                begin : aw wait (awready); @(negedge clk); awvalid = 0; end
                begin : w  wait (wready);  @(negedge clk); wvalid = 0;  end
            join
            wait (bvalid); @(negedge clk); bready = 0;
            @(negedge clk);
        end
    endtask
    task peek(input [31:0] a, output [31:0] d);
        begin
            #(AXI_NS); @(negedge clk);
            araddr = a; arvalid = 1; rready = 1;
            wait (rvalid); @(negedge clk);
            d = rdata; arvalid = 0; rready = 0;
            @(negedge clk);
        end
    endtask

    task fail; begin $display("aws_emu_sim: RESULT FAIL"); $finish; end endtask

    reg [31:0] in_reg;
    task emu_dir(input [7:0] v);                      // fpga_write_direction
        begin peek(32'h04, in_reg); poke(32'h04, (in_reg & 32'h00FF) | (v << 8));
              $display("[ok] Written 0x%08X to DIRECTION", v); end
    endtask
    task emu_in(input [7:0] v);                       // fpga_write_input
        begin peek(32'h04, in_reg); poke(32'h04, (in_reg & 32'hFF00) | v);
              $display("[ok] Written 0x%08X to INPUT PINS", v); end
    endtask
    task emu_out(input [31:0] want);
        reg [31:0] got; integer j;
        begin
            peek(32'h08, got);
            for (j = 0; j < 32; j = j + 1) if (got[j] === 1'bz) got[j] = 1'b0;   // unobserved pins
            if (got !== want) begin
                $display("[error] OUT read error. Expected 0x%08X. Got 0x%08X", want, got); fail;
            end
            $display("[ok] Read 0x%08X from OUTPUT PINS", got);
        end
    endtask
    task emu_tx(input integer n, input [31:0] v);     // fpga_write_uart
        integer i, polls; reg [31:0] t;
        begin
            for (i = 0; i < n; i = i + 1) begin
                poke(32'h0C, v[8*i +: 8]);
                polls = 0; t = 0;
                while (!t[8]) begin
                    peek(32'h0C, t); polls = polls + 1;
                    if (polls > 200) begin $display("[error] TX never done"); fail; end
                end
            end
            case (n)
                1: $display("[ok] Written 0x%02X to UART RX", v[7:0]);
                2: $display("[ok] Written 0x%04X to UART RX", v[15:0]);
                default: $display("[ok] Written 0x%08X to UART RX", v);
            endcase
        end
    endtask
    integer rptr = 0;
    task emu_rx(input integer n, input [31:0] want);  // fpga_read_uart
        reg [31:0] rx0, rx1, got; reg [63:0] fifo; integer i;
        begin
            peek(32'h10, rx0); peek(32'h14, rx1); fifo = {{rx1, rx0}};
            got = 0;
            for (i = 0; i < n; i = i + 1) got[8*i +: 8] = fifo[8*(rptr + i) +: 8];
            rptr = rptr + n;
            if (got !== want) begin
                case (n)
                    1: $display("[error] UART read error. Expected 0x%02X. Got 0x%02X", want[7:0], got[7:0]);
                    2: $display("[error] UART read error. Expected 0x%04X. Got 0x%04X", want[15:0], got[15:0]);
                    default: $display("[error] UART read error. Expected 0x%08X. Got 0x%08X", want, got);
                endcase
                fail;
            end
            case (n)
                1: $display("[ok] Read 0x%02X from UART TX", got[7:0]);
                2: $display("[ok] Read 0x%04X from UART TX", got[15:0]);
                default: $display("[ok] Read 0x%08X from UART TX", got);
            endcase
        end
    endtask

    reg [31:0] pc, walker;
    initial begin
        {dump}
        repeat (20) @(posedge clk); rst_n = 1;        // shell reset released
        // fpga_init: direction 0x01, then reset 1 -> 0 -> 1
        peek(32'h04, in_reg); poke(32'h04, (in_reg & 32'h00FF) | (32'h01 << 8));
        poke(32'h00, 1); poke(32'h00, 0); poke(32'h00, 1);
        $display("[ok] RISC-V started!");
{chr(10).join(body)}
        peek(32'h18, walker); peek(32'h1C, pc);
        $display("aws_emu_sim: RESULT PASS (%0d byte(s) in the RX FIFO, PC = 0x%08X)", walker / 8, pc);
        $finish;
    end
    initial begin #(2_000_000_000); $display("aws_emu_sim: RESULT FAIL (watchdog)"); $finish; end
endmodule
"""


def run(argv, riscv, axi_us, vcd):
    steps = parse_emu(argv)
    print("$ ./emu " + " ".join(a for a in argv if a not in ("./emu", "emu")))
    print(f"  (organizer top.sv + {os.path.relpath(riscv)}, simulated at 250 MHz)")
    with tempfile.TemporaryDirectory() as d:
        tb = os.path.join(d, "tb.v")
        with open(tb, "w") as f:
            f.write(testbench(steps, axi_us, os.path.abspath(vcd) if vcd else None))
        exe = os.path.join(d, "sim.out")
        c = subprocess.run(["iverilog", "-g2012", "-I", os.path.join(HERE, "sim"), "-o", exe, tb, TOP, riscv,
                            os.path.join(HERE, "sim", "sh_ddr_stub.sv")], capture_output=True, text=True)
        if c.returncode:
            sys.exit("aws_emu_sim: compile failed\n" + c.stdout + c.stderr)
        r = subprocess.run(["vvp", "-n", exe], capture_output=True, text=True, cwd=d)
        out = [re.sub(r"0x([0-9a-fA-F]+)", lambda m: "0x" + m.group(1).upper(), l)
               for l in r.stdout.splitlines() if not l.startswith("VCD info") and "$finish" not in l]
        print("\n".join(out))
        return any("RESULT PASS" in l for l in out)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--riscv", default=os.path.join(HERE, "riscv.sv"))
    ap.add_argument("--axi-us", type=float, default=400.0)
    ap.add_argument("--vcd", default=None)
    ap.add_argument("--file", default=None)
    known, rest = ap.parse_known_args()
    if not os.path.exists(TOP):
        sys.exit(f"aws_emu_sim: organizer top.sv not found at {TOP}")
    if known.file:
        cmds = [l.split() for l in open(known.file) if l.strip().startswith("./emu")]
        results = []
        for argv in cmds:
            results.append(run(argv, known.riscv, known.axi_us, None))
            print()
        print(f"aws_emu_sim: {sum(results)} of {len(results)} ./emu runs passed")
        return 0 if results and all(results) else 1
    return 0 if run(rest, known.riscv, known.axi_us, known.vcd) else 1


if __name__ == "__main__":
    sys.exit(main())
