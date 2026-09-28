#!/usr/bin/env python3
"""Recover an assembly source from IMEM_DATA_CENTER_teammate.v.

The teammate's firmware was delivered only as a ROM whose comments hold the
assembly. This rebuilds a .s file from it: the instruction text comes from the
comments, every symbol's value (constants, state offsets, labels) is decoded
from the actual instruction encoding, and li/la pseudo-instructions that
expanded to two words are folded back into one line. The result must
reassemble to exactly the same words (checked by build.sh).

    python3 rebuild_source.py > dc_teammate_orig.s
"""
import re
import sys
from pathlib import Path

ROM = Path(__file__).resolve().parent / "IMEM_DATA_CENTER_teammate.v"
rows = [(int(a, 16), int(w, 16), c.strip()) for a, w, c in
        re.findall(r"32'h([0-9A-Fa-f]{8}):\s*o_Data\s*=\s*32'h([0-9A-Fa-f]{8});\s*//\s*(.*)", ROM.read_text())]
assert rows and rows[0][0] == 0x00400000


def sx(v, bits):
    return v - (1 << bits) if v & (1 << (bits - 1)) else v


def imm_i(w): return sx(w >> 20, 12)
def imm_s(w): return sx(((w >> 25) << 5) | ((w >> 7) & 0x1F), 12)
def imm_b(w): return sx((((w >> 31) & 1) << 12) | (((w >> 7) & 1) << 11) | (((w >> 25) & 0x3F) << 5) | (((w >> 8) & 0xF) << 1), 13)
def imm_j(w): return sx((((w >> 31) & 1) << 20) | (((w >> 12) & 0xFF) << 12) | (((w >> 20) & 1) << 11) | (((w >> 21) & 0x3FF) << 1), 21)


equ, labels, lines = {}, {}, []
i = 0
while i < len(rows):
    addr, w, text = rows[i]
    op = w & 0x7F
    mn, _, rest = text.partition(" ")
    ops = [o.strip() for o in rest.split(",")] if rest else []
    # li/la pseudo expanded to lui + addi (both words carry the same comment)
    if op == 0x37 and i + 1 < len(rows) and rows[i + 1][2] == text and (rows[i + 1][1] & 0x7F) == 0x13:
        val = (w & 0xFFFFF000) + imm_i(rows[i + 1][1])
        val &= 0xFFFFFFFF
        if mn in ("li", "la") and re.match(r"[A-Za-z_]\w*$", ops[1]):
            equ[ops[1]] = val
        lines.append((addr, text))
        i += 2
        continue
    if mn in ("li", "la") and len(ops) == 2 and re.match(r"[A-Za-z_]\w*$", ops[1]):
        equ[ops[1]] = (w & 0xFFFFF000) if op == 0x37 else imm_i(w)
    m = re.match(r"(\w+)\((\w+)\)$", ops[-1]) if ops else None
    if m and re.match(r"[A-Za-z_]\w*$", m.group(1)) and mn in ("lw", "sw", "lb", "lbu", "sb"):
        equ[m.group(1)] = imm_s(w) if op == 0x23 else imm_i(w)
    if mn in ("andi", "ori", "xori", "addi") and len(ops) == 3 and re.match(r"[A-Za-z_]\w*$", ops[2]):
        equ[ops[2]] = imm_i(w)
    if op == 0x63:                                  # branches (incl. beqz/bnez)
        labels.setdefault(addr + imm_b(w), []).append(ops[-1])
    if op == 0x6F:                                  # jal / j
        labels.setdefault(addr + imm_j(w), []).append(ops[-1])
    lines.append((addr, text))
    i += 1

labels.setdefault(0x00400000, []).insert(0, "_start")
out = ["# DC teammate firmware -- recovered from IMEM_DATA_CENTER_teammate.v by rebuild_source.py",
       "", ".macro crcb rd, rs1, rs2", "    .insn r 0x33, 0, 0x40, \\rd, \\rs1, \\rs2", ".endm", ""]
for k in sorted(equ):
    v = equ[k]
    out.append(f".equ {k + ',':24s} {hex(v) if v > 255 or v < 0 else v}")
out += ["", ".globl _start"]
for addr, text in lines:
    for name in dict.fromkeys(labels.get(addr, [])):
        out.append(f"{name}:")
    out.append("    " + text)
print("\n".join(out))
missing = sorted(set(labels) - {a for a, _ in lines})
if missing:
    sys.exit(f"labels at addresses with no instruction: {[hex(a) for a in missing]}")
