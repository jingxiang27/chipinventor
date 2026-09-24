#!/usr/bin/env python3
# Cross-check sim/rv32_asm.py against the organizer's assembled Stage 2 firmware
# (CCX_Malaysia_Edition_Firmware_Stage_2: firmware.s + firmware.txt).
# Run from CoreX/:  python3 sim/check_asm.py   -> expects "0 mismatch".
# Unsupported instructions become 1-word placeholders so label addresses stay right.
import re, sys
from pathlib import Path
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE)); import rv32_asm as A
fw = str(HERE.parent.parent / 'CCX_Malaysia_Edition_Firmware_Stage_2') + '/'
ref = {int(a,16): int(w,16) for a,w in re.findall(r"32'h([0-9A-Fa-f]+):\s*r_Instruction\s*=\s*32'h([0-9A-Fa-f]+)", open(fw+'firmware.txt').read())}
src = open(fw+'firmware.s').read()
src = re.sub(r"\.macro.*?\.endm", "", src, flags=re.S)
src = ".equ test_ram, 0x10010000\n.equ dest_data, 0x10010010\n" + src[:src.index(".section .bss")]  # .bss lives in DMEM
# .word data -> one placeholder per word so later labels keep their addresses
src = re.sub(r"\.word\s+([^\n]*)", lambda m: "\n".join(["dataword"] * len(m.group(1).split(","))), src)
lines = []
for l in src.splitlines():
    t = re.sub(r"/\*.*?\*/|#.*", "", l).strip()
    if t.startswith('.') and not t.startswith('.equ'): continue   # .section/.globl
    lines.append(l)
# GNU numeric local labels: "1:" defines, "1f"/"1b" = next/previous definition.
defs = [(i, m.group(1)) for i, l in enumerate(lines) for m in [re.match(r"\s*(\d+):", re.sub(r"/\*.*?\*/", "", l))] if m]
def ln(i, n, d):
    c = [j for j, k in defs if k == n and (j > i if d == "f" else j <= i)]
    return f"_L{n}_{c[0] if d == 'f' else c[-1]}"
for i, l in enumerate(lines):
    l = re.sub(r"\b(\d+)([fb])\b", lambda m: ln(i, m.group(1), m.group(2)), l)
    l = re.sub(r"^(\s*)(\d+):", lambda m: f"{m.group(1)}_L{m.group(2)}_{i}:", l)
    lines[i] = l
# test_ram / dest_data are .bss LABELS placed in DMEM by the linker; they are
# faked above as .equ addresses, so tell `la` to size them as labels (PC-relative).
_orig_la_is_li = A.la_is_li
A.la_is_li = lambda ops, syms: False if ops[1].strip() in ("test_ram", "dest_data") else _orig_la_is_li(ops, syms)
orig_encode = A.encode
skipped = {}
def enc(mn, ops, pc, syms):
    try: return orig_encode(mn, ops, pc, syms)
    except A.AsmError as e:
        if 'unsupported instruction' in str(e):
            skipped[mn] = skipped.get(mn, 0) + 1; return [None]
        raise
A.encode = enc
words = A.assemble("\n".join(lines))
ok = bad = 0
for pc, w, text in words:
    if w is None: continue
    if ref.get(pc) == w: ok += 1
    else:
        bad += 1; print(f"MISMATCH {pc:08X}: mine {w:08X} ref {ref.get(pc, 0):08X}  {text}")
print(f"checked {ok+bad} words: {ok} match, {bad} mismatch; placeholders: {skipped}")
print(f"total words mine={len(words)} ref={len(ref)}")
sys.exit(1 if bad or len(words) != len(ref) else 0)
