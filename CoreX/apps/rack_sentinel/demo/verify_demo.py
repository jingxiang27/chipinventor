#!/usr/bin/env python3
"""Prove the demo page's model against the RTL.

rack_demo.html carries a JavaScript model of the firmware in <script id="rack-model">. This
tool runs that exact block under Node, generates the ./emu line of every case the page can
show, and replays each line on the design with sim/emu_sim.py (same options and checks as
the organizer's ./emu):

  * the nine rehearsed runs must be identical to apps/rack_sentinel/emu_runs.txt;
  * seeds 1..VERIFY_SEEDS (the random cases) must all pass on the RTL.

Only after a full pass is the stamp in <script id="rack-verified"> rewritten (seed count,
hash of the model block, date). The page shows "pre-verified" only when its own hash of the
model block equals the stamp, so an edited model can never keep an old stamp.

  verify_demo.py                full run (about 15 minutes on 12 cores), then stamp
  verify_demo.py --seeds 40     partial run, no stamp
  verify_demo.py --check        no simulation: the stamp matches the model, the nine
                                rehearsed lines match emu_runs.txt, every seed generates
"""
import argparse
import concurrent.futures
import datetime
import json
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
RACK = os.path.dirname(HERE)
COREX = os.path.dirname(os.path.dirname(RACK))
PAGE = os.path.join(HERE, "rack_demo.html")
DESIGN = os.path.join(RACK, "hdl_rack.v")
RUNS = os.path.join(RACK, "emu_runs.txt")
MODEL_RE = re.compile(r'<script id="rack-model">(.*?)</script>', re.S)
STAMP_RE = re.compile(r'(<script id="rack-verified">)(.*?)(</script>)', re.S)

NODE_MAIN = """
const M = require(process.argv[2]);
const n = parseInt(process.argv[3], 10);
const out = { verifySeeds: M.VERIFY_SEEDS, fixed: [], seeds: [] };
for (let i = 0; i < M.FIXED.length; i++) out.fixed.push(M.fixedRun(i).line);
for (let s = 1; s <= n; s++) { const c = M.randomCase(s); out.seeds.push({ seed: s, template: c.template, line: c.line, replies: c.replyBytes }); }
process.stdout.write(JSON.stringify(out));
"""


def model_hash(text):
    """FNV-1a over UTF-16 code units; the page computes the same in modelHash()."""
    h = 0x811C9DC5
    raw = text.encode("utf-16-le")
    for i in range(0, len(raw), 2):
        h ^= raw[i] | (raw[i + 1] << 8)
        h = (h * 16777619) & 0xFFFFFFFF
    return f"{h:08X}"


def generate(model, n):
    with tempfile.TemporaryDirectory() as d:
        mod = os.path.join(d, "model.js")
        main = os.path.join(d, "main.js")
        open(mod, "w", encoding="utf-8").write(model)
        open(main, "w").write(NODE_MAIN)
        r = subprocess.run(["node", main, mod, str(n)], capture_output=True, text=True)
        if r.returncode:
            sys.exit("verify_demo: the model failed under Node\n" + r.stderr)
        return json.loads(r.stdout)


def replay(line):
    r = subprocess.run([sys.executable, os.path.join(COREX, "sim", "emu_sim.py"), "--design", DESIGN] + line.split(),
                       capture_output=True, text=True)
    return "RESULT PASS" in r.stdout, r.stdout + r.stderr


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--seeds", type=int, default=None)
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    a = ap.parse_args()

    page = open(PAGE, encoding="utf-8").read()
    m = MODEL_RE.search(page)
    if not m:
        sys.exit("verify_demo: no <script id=\"rack-model\"> block in rack_demo.html")
    model = m.group(1)
    digest = model_hash(model)

    probe = generate(model, 0)
    full = probe["verifySeeds"]
    n = full if a.seeds is None else a.seeds
    gen = generate(model, full if a.check else n)

    want = [l.strip() for l in open(RUNS) if l.startswith("./emu")]
    if gen["fixed"] != want:
        for i, (g, w) in enumerate(zip(gen["fixed"], want), 1):
            if g != w:
                print(f"R{i} differs from emu_runs.txt:\n  page: {g}\n  file: {w}")
        sys.exit("verify_demo: FAIL, the rehearsed runs in the page differ from emu_runs.txt")
    print(f"verify_demo: the {len(want)} rehearsed runs equal emu_runs.txt")

    if a.check:
        s = STAMP_RE.search(page)
        js = re.search(r"window\.RACK_VERIFIED\s*=\s*(\{.*?\}|null)\s*;", s.group(2), re.S) if s else None
        stamp = json.loads(js.group(1)) if js else None
        if not stamp or stamp.get("hash") != digest or stamp.get("seeds") != full:
            sys.exit(f"verify_demo: STALE stamp (model hash {digest}); run demo/verify_demo.py")
        print(f"verify_demo: {full} seeds generate; the stamp matches the model ({digest})")
        return 0

    lines = [(f"seed {c['seed']} ({c['template']})", c["line"]) for c in gen["seeds"]]
    # The rehearsed lines are replayed too, on the same footing as the random ones.
    lines = [(f"R{i}", l) for i, l in enumerate(gen["fixed"], 1)] + lines
    fails = []
    done = 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=a.jobs) as ex:
        futs = {ex.submit(replay, l): (name, l) for name, l in lines}
        for f in concurrent.futures.as_completed(futs):
            name, l = futs[f]
            ok, log = f.result()
            done += 1
            if not ok:
                fails.append(name)
                print(f"FAIL {name}\n  {l}\n" + "\n".join("  " + x for x in log.splitlines()[-6:]))
            if done % 50 == 0 or done == len(lines):
                print(f"  {done} of {len(lines)} replayed, {len(fails)} failed", flush=True)
    by = {}
    for c in gen["seeds"]:
        by[c["template"]] = by.get(c["template"], 0) + 1
    print("verify_demo: cases per scenario: " + ", ".join(f"{k} {v}" for k, v in by.items()))
    if fails:
        sys.exit(f"verify_demo: FAIL, {len(fails)} of {len(lines)} lines failed on the RTL: " + ", ".join(fails[:20]))
    print(f"verify_demo: PASS, {len(lines)} of {len(lines)} lines passed on the RTL ({os.path.relpath(DESIGN, COREX)})")
    if n == full:
        stamp = {"seeds": full, "hash": digest, "date": datetime.date.today().isoformat(),
                 "design": os.path.relpath(DESIGN, COREX)}
        page = STAMP_RE.sub(lambda s: s.group(1) + "\nwindow.RACK_VERIFIED = " + json.dumps(stamp) + ";\n" + s.group(3), page, count=1)
        open(PAGE, "w", encoding="utf-8").write(page)
        print(f"verify_demo: stamp written to rack_demo.html (model hash {digest})")
    else:
        print(f"verify_demo: partial run ({n} of {full} seeds), stamp not written")
    return 0


if __name__ == "__main__":
    sys.exit(main())
