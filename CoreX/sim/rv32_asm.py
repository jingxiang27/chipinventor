#!/usr/bin/env python3
"""Minimal RV32I assembler -> IMEM ROM module, for the guide's example programs.

No RISC-V toolchain is installed, and the Block Guide's examples are tiny, so
this covers exactly what they need rather than being a general assembler:

    .equ NAME, value        labels:          /* block */ and # comments
    lui auipc addi ori andi xori slli srli srai lw sw beq bne blt bge bltu bgeu jal jalr
    add sub and or xor sll srl sra slt sltu   mul mulh mulhsu mulhu (Zmmul)
    crcb crch crcw (Xicrc: rd, data, crc-state; GNU spells them via .macro/.insn)
    pseudo: la, li, j, nop, mv, ret, beqz, bnez -- sized exactly as GNU as emits them: `la` of a
            label is PC-relative (auipc+addi), `la` of an .equ constant is `li`
    ignored: .globl/.global/.text/.section .text/.align (code-only programs)

    python3 sim/rv32_asm.py firmware/uart_echo.s modules/imem/IMEM_ECHO.v

Output is a drop-in IMEM variant (same ports and ROM layout as
IMEM_FIRMWARE.v), with each word commented by its source line.
"""
import re
import sys

BASE = 0x0040_0000          # IMEM base / reset vector (PC_Unit c_RESET_VECTOR)
DEPTH = 1024

ABI = {"zero": 0, "ra": 1, "sp": 2, "gp": 3, "tp": 4, "t0": 5, "t1": 6, "t2": 7,
       "s0": 8, "fp": 8, "s1": 9, "t3": 28, "t4": 29, "t5": 30, "t6": 31}
ABI.update({f"a{i}": 10 + i for i in range(8)})
ABI.update({f"s{i}": 16 + i for i in range(2, 12)})
ABI.update({f"x{i}": i for i in range(32)})

R = {"add": (0, 0), "sub": (0, 0x20), "and": (7, 0), "or": (6, 0), "xor": (4, 0),
     "sll": (1, 0), "slt": (2, 0), "sltu": (3, 0), "srl": (5, 0), "sra": (5, 0x20),
     # Zmmul
     "mul": (0, 0x01), "mulh": (1, 0x01), "mulhsu": (2, 0x01), "mulhu": (3, 0x01),
     # Xicrc custom-0 R-type: .insn r 0x33, f3, 0x40 (rs1 = data, rs2 = CRC state)
     "crcb": (0, 0x40), "crch": (1, 0x40), "crcw": (2, 0x40)}
I_ALU = {"addi": 0, "xori": 4, "ori": 6, "andi": 7}
SHIFT = {"slli": (1, 0), "srli": (5, 0), "srai": (5, 0x20)}
BR = {"beq": 0, "bne": 1, "blt": 4, "bge": 5, "bltu": 6, "bgeu": 7}


class AsmError(Exception):
    pass


def reg(tok):
    tok = tok.strip()
    if tok not in ABI:
        raise AsmError(f"unknown register {tok!r}")
    return ABI[tok]


def value(tok, syms):
    tok = tok.strip()
    if tok in syms:
        return syms[tok]
    try:
        return int(tok, 0)
    except ValueError:
        raise AsmError(f"unknown symbol or number {tok!r}")


def signed_fits(v, bits):
    return -(1 << (bits - 1)) <= v < (1 << (bits - 1))


def imm12(v):
    if not signed_fits(v, 12):
        raise AsmError(f"immediate {v} does not fit in 12 bits")
    return v & 0xFFF


def enc_i(op, rd, f3, rs1, imm):
    return (imm12(imm) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op


def enc_s(rs2, rs1, imm):
    i = imm12(imm)
    return ((i >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((i & 31) << 7) | 0x23


def enc_b(f3, rs1, rs2, off):
    if off % 2 or not signed_fits(off, 13):
        raise AsmError(f"branch offset {off} out of range")
    o = off & 0x1FFF
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3F) << 25) | (rs2 << 20) | (rs1 << 15) \
        | (f3 << 12) | (((o >> 1) & 0xF) << 8) | (((o >> 11) & 1) << 7) | 0x63


def enc_j(rd, off):
    if off % 2 or not signed_fits(off, 21):
        raise AsmError(f"jump offset {off} out of range")
    o = off & 0x1FFFFF
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3FF) << 21) | (((o >> 11) & 1) << 20) \
        | (((o >> 12) & 0xFF) << 12) | (rd << 7) | 0x6F


def hi_lo(v):
    """Split v into (hi20, lo12) with lo sign-extended, as %hi/%lo do."""
    v &= 0xFFFFFFFF
    lo = v & 0xFFF
    if lo >= 0x800:
        lo -= 0x1000
    hi = ((v - lo) >> 12) & 0xFFFFF
    return hi, lo


def mem_operand(tok, syms):
    m = re.fullmatch(r"\s*(.*?)\s*\(\s*(\w+)\s*\)\s*", tok)
    if not m:
        raise AsmError(f"bad memory operand {tok!r}")
    return (value(m.group(1), syms) if m.group(1) else 0), reg(m.group(2))


def li_parts(v):
    """GNU as: addi alone if it fits 12 bits, lui alone if the low 12 bits are 0."""
    v &= 0xFFFFFFFF
    if v & 0x80000000:                # 0xFFFFFFCC is -52 as a 32-bit value
        v -= 1 << 32
    if signed_fits(v, 12):
        return None, v
    hi, lo = hi_lo(v)
    return hi, (lo if lo else None)


LABELS = set()   # names defined as labels (vs .equ constants), per assembly


def la_is_li(ops, syms):
    """GNU as: `la` of an absolute (.equ) symbol is just `li`."""
    name = ops[1].strip()
    return name not in LABELS and (name in syms or not re.fullmatch(r"[A-Za-z_]\w*", name))


def expand(mn, ops, syms):
    """Number of words an instruction occupies (pass 1)."""
    if mn == "la":
        if la_is_li(ops, syms):
            return expand("li", ops, syms)
        return 2
    if mn == "li":   # value must be a number or an .equ defined earlier
        return sum(p is not None for p in li_parts(value(ops[1], syms)))
    return 1


def encode(mn, ops, pc, syms):
    n = len(ops)
    syms = {**syms, ".": pc}          # `j .` = jump to self
    if mn in R:
        f3, f7 = R[mn]
        return [(f7 << 25) | (reg(ops[2]) << 20) | (reg(ops[1]) << 15) | (f3 << 12) | (reg(ops[0]) << 7) | 0x33]
    if mn in I_ALU:
        return [enc_i(0x13, reg(ops[0]), I_ALU[mn], reg(ops[1]), value(ops[2], syms))]
    if mn in SHIFT:
        f3, f7 = SHIFT[mn]
        sh = value(ops[2], syms)
        return [(f7 << 25) | ((sh & 31) << 20) | (reg(ops[1]) << 15) | (f3 << 12) | (reg(ops[0]) << 7) | 0x13]
    if mn == "lw":
        off, base = mem_operand(ops[1], syms)
        return [enc_i(0x03, reg(ops[0]), 2, base, off)]
    if mn == "sw":
        off, base = mem_operand(ops[1], syms)
        return [enc_s(reg(ops[0]), base, off)]
    if mn in BR:
        return [enc_b(BR[mn], reg(ops[0]), reg(ops[1]), value(ops[2], syms) - pc)]
    if mn == "jal":
        rd, tgt = (reg(ops[0]), ops[1]) if n == 2 else (1, ops[0])
        return [enc_j(rd, value(tgt, syms) - pc)]
    if mn == "jalr":                  # jalr rd, rs1, imm | jalr rd, imm(rs1) | jalr rs1
        if n == 3:
            rd, base, off = reg(ops[0]), reg(ops[1]), value(ops[2], syms)
        elif n == 2:
            rd = reg(ops[0])
            off, base = mem_operand(ops[1], syms)
        else:
            rd, base, off = 1, reg(ops[0]), 0
        return [enc_i(0x67, rd, 0, base, off)]
    if mn == "lui":
        return [((value(ops[1], syms) & 0xFFFFF) << 12) | (reg(ops[0]) << 7) | 0x37]
    if mn == "auipc":
        return [((value(ops[1], syms) & 0xFFFFF) << 12) | (reg(ops[0]) << 7) | 0x17]
    if mn == "la" and la_is_li(ops, syms):
        return encode("li", ops, pc, syms)
    if mn == "la":      # label: PC-relative, like GNU as in the default (non-PIC) mode
        hi, lo = hi_lo(value(ops[1], syms) - pc)
        rd = reg(ops[0])
        return [(hi << 12) | (rd << 7) | 0x17, enc_i(0x13, rd, 0, rd, lo)]
    if mn == "li":
        hi, lo = li_parts(value(ops[1], syms))
        rd = reg(ops[0])
        out = [] if hi is None else [(hi << 12) | (rd << 7) | 0x37]
        if lo is not None:
            out.append(enc_i(0x13, rd, 0, rd if hi is not None else 0, lo))
        return out
    if mn == "j":
        return [enc_j(0, value(ops[0], syms) - pc)]
    if mn == "mv":
        return [enc_i(0x13, reg(ops[0]), 0, reg(ops[1]), 0)]
    if mn == "nop":
        return [0x00000013]
    if mn == "ret":
        return [enc_i(0x67, 0, 0, 1, 0)]
    if mn in ("beqz", "bnez"):
        return [enc_b(0 if mn == "beqz" else 1, reg(ops[0]), 0, value(ops[1], syms) - pc)]
    raise AsmError(f"unsupported instruction {mn!r}")


def assemble(src):
    src = re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group(0).count("\n"), src, flags=re.S)
    # GNU .macro blocks (e.g. `.macro crcb` wrapping .insn): the mnemonics are native here
    src = re.sub(r"^\s*\.macro\b.*?^\s*\.endm\b[^\n]*", lambda m: "\n" * m.group(0).count("\n"),
                 src, flags=re.S | re.M)
    syms, items, pc = {}, [], BASE
    LABELS.clear()
    # Labels are known up front so `la label` sizes correctly even when the
    # label is defined later (forward reference).
    LABELS.update(re.findall(r"^\s*(\w+):", src, re.M))
    for lineno, raw in enumerate(src.splitlines(), 1):
        line = re.sub(r"(#|//).*", "", raw).strip()
        if not line:
            continue
        try:
            m = re.match(r"\.equ\s+(\w+)\s*,\s*(.+)$", line)
            if m:
                syms[m.group(1)] = value(m.group(2), syms)
                continue
            while True:
                m = re.match(r"(\w+):\s*(.*)$", line)
                if not m:
                    break
                syms[m.group(1)] = pc
                line = m.group(2)
            if not line:
                continue
            if re.match(r"\.(globl|global|text|align|section\s+\.text)\b", line):
                continue
            if line.startswith("."):
                raise AsmError(f"unsupported directive {line.split()[0]!r}")
            mn, _, rest = line.partition(" ")
            ops = [o.strip() for o in rest.split(",")] if rest.strip() else []
            items.append((pc, mn.lower(), ops, lineno, raw.strip()))
            pc += 4 * expand(mn.lower(), ops, syms)
        except AsmError as e:
            sys.exit(f"line {lineno}: {e}\n    {raw.strip()}")
    words = []
    for pc, mn, ops, lineno, text in items:
        try:
            enc = encode(mn, ops, pc, syms)
        except AsmError as e:
            sys.exit(f"line {lineno}: {e}\n    {text}")
        for k, w in enumerate(enc):
            words.append((pc + 4 * k, w, text if k == 0 else f"  (cont. of: {text})"))
    return words


def emit(words, src_name):
    out = [
        "module IMEM (",
        "    input  wire [31:0] i_Address,",
        "    input  wire        i_Oe,          // routed per 4.4; unused internally",
        "    output wire [31:0] o_Data",
        ");",
        f"    localparam DEPTH_W  = {DEPTH};       // 1024 words = 4 kB implemented",
        "    localparam IDX_HI   = 11;         // log2(DEPTH_W*4) - 1",
        "",
        "    reg [31:0] r_Rom [0:DEPTH_W-1];",
        "",
        "    wire [IDX_HI-2:0] w_Index = i_Address[IDX_HI:2];",
        "",
        "    assign o_Data = r_Rom[w_Index];",
        "",
        f"    // GENERATED by sim/rv32_asm.py from {src_name} -- edit the .s, not this.",
        "    integer k;",
        "    initial begin",
        "        for (k = 0; k < DEPTH_W; k = k + 1) r_Rom[k] = 32'h0000_0013; // addi x0,x0,0 (NOP)",
        "",
    ]
    for pc, w, text in words:
        out.append(f"        r_Rom[{(pc - BASE) // 4}] = 32'h{w:08X};   // {pc:08X}: {text}")
    out += ["    end", "endmodule", ""]
    return "\n".join(out)


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    src_path, dst = sys.argv[1], sys.argv[2]
    words = assemble(open(src_path).read())
    if len(words) > DEPTH:
        sys.exit(f"program is {len(words)} words; IMEM holds {DEPTH}")
    open(dst, "w").write(emit(words, src_path))
    print(f"rv32_asm: {len(words)} words -> {dst}")


if __name__ == "__main__":
    main()
