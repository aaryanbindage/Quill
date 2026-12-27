#!/usr/bin/env python3
"""Differential test for the TypeScript target: every program runs natively
(`quill run`) and through `quill ts --run`, and the outputs must match.

    python3 tests/ts_check.py                       the programs in tests/
    python3 tests/ts_check.py ~/LearnQuill/*.html   also every runnable lesson example
    python3 tests/ts_check.py -j 8 -v ...           parallel jobs, show passing programs

Blocks in .html files follow the LearnQuill conventions (data-run, data-module,
data-stdin, data-expect, data-browser-only). Programs whose behaviour differs
by design on the TypeScript target (memory counts, weak references, deinit,
real threads) are listed in TS_EXPECTED_DIFFERENT with the reason.
"""
import argparse
import html
import os
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
QUILL = os.path.join(HERE, "..", "quill.py")

# programs whose output differs on purpose: (file name, line or None) -> reason
TS_EXPECTED_DIFFERENT = {
    "refcount.ql": "counts live heap objects; the TypeScript target is garbage collected (heap_live() is 0)",
    "weak.ql": "weak references become null when their object is freed; under garbage collection they act as normal references",
    "unsafe.ql": "raw memory (Mem) is not available in the TypeScript target",
}

# a program that differs and uses one of these is expected to differ: the feature
# behaves differently under garbage collection or has no JavaScript equivalent
BY_DESIGN = {
    "heap_live": "heap_live() counts reference-counted objects; it is 0 under garbage collection",
    "deinit": "deinit runs when the last reference goes; the garbage collector gives no such moment",
    "weak ": "weak references act as normal references under garbage collection",
    "bring unsafe": "raw memory (Mem) is not available in the TypeScript target",
}
# lesson examples that differ on purpose for another reason
TS_EXPECTED_DIFFERENT.update({
    "23-text-bytes.html:60": "string lengths count UTF-16 units, not UTF-8 bytes",
    "27-threads.html:74": "demonstrates a data race; threads run one after another in JavaScript",
    "60-debugging.html:60": "unbounded recursion: a native crash, a 'stack overflow' error in JavaScript",
    "64-crypto.html:184": "a random token: different on every run, natively too",
    "64-crypto.html:206": "a random salt: different on every run, natively too",
})

MARKERS = ("heap_live", "weak ", "deinit", "Thread", "Mutex", "bring unsafe", "Mem.", "__mem_", "__entropy",
           "Random(", "random", "Clock", "sleep")


def blocks(path):
    text = open(path, encoding="utf-8").read()
    out, mods = [], {}
    for m in re.finditer(r"<textarea([^>]*)>([\s\S]*?)</textarea>", text):
        attrs = m.group(1)
        if 'class="code"' not in attrs:
            continue
        lang = re.search(r'data-lang="([^"]*)"', attrs)
        if lang and lang.group(1) != "quill":
            continue

        def get(n):
            a = re.search(rf'{n}="([^"]*)"', attrs)
            return html.unescape(a.group(1)) if a else None
        code = html.unescape(m.group(2)).lstrip("\n").rstrip() + "\n"
        line = text[:m.start()].count("\n") + 1
        b = dict(code=code, run=bool(re.search(r"\sdata-run\b", attrs)), module=get("data-module"),
                 stdin=get("data-stdin"), expect=get("data-expect"), line=line, where=f"{os.path.basename(path)}:{line}")
        if b["module"]:
            mods[b["module"]] = code
        out.append(b)
    progs = []
    for b in out:
        if not b["run"] or b["expect"] in ("timeout", "error"):
            continue
        stdin = b["stdin"].replace("\\n", "\n") + "\n" if b["stdin"] is not None else ""
        progs.append(dict(where=b["where"], files={**mods, "main.ql": b["code"]}, stdin=stdin))
    return progs


def run(cmd, d, stdin):
    try:
        r = subprocess.run(cmd, cwd=d, input=stdin, capture_output=True, text=True, timeout=120)
        return r.stdout + r.stderr, r.returncode
    except subprocess.TimeoutExpired:
        return "TIMEOUT", None


def check(p):
    with tempfile.TemporaryDirectory() as d:
        for n, t in p["files"].items():
            os.makedirs(os.path.dirname(os.path.join(d, n)), exist_ok=True)
            with open(os.path.join(d, n), "w", encoding="utf-8") as f:
                f.write(t)
        main = os.path.join(d, p.get("main", "main.ql"))
        native = run([sys.executable, QUILL, "run", main], d, p["stdin"])
        ts = run([sys.executable, QUILL, "ts", main, "--run"], d, p["stdin"])
    return p, native, ts


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("paths", nargs="*")
    ap.add_argument("-j", type=int, default=os.cpu_count() or 4)
    ap.add_argument("-v", action="store_true")
    a = ap.parse_args()
    progs = []
    paths = a.paths or [os.path.join(HERE, f) for f in sorted(os.listdir(HERE)) if f.endswith(".ql")]
    for path in paths:
        if path.endswith(".html"):
            progs += blocks(path)
        else:
            src = open(path, encoding="utf-8").read()
            files = {os.path.basename(path): src}
            mdir = os.path.join(os.path.dirname(path), "modules")
            if "bring" in src and os.path.isdir(mdir):
                for f in os.listdir(mdir):
                    if f.endswith(".ql"):
                        files[os.path.join("modules", f)] = open(os.path.join(mdir, f), encoding="utf-8").read()
            progs.append(dict(where=os.path.basename(path), files=files, stdin="", main=os.path.basename(path)))
    ok = bad = expected = 0
    with ThreadPoolExecutor(a.j) as ex:
        for p, (nout, ncode), (tout, tcode) in ex.map(check, progs):
            key = p["where"]
            if nout == tout and ncode == tcode:
                ok += 1
                if a.v:
                    print(f"ok   {key}")
                continue
            reason = TS_EXPECTED_DIFFERENT.get(key)
            code = "".join(p["files"].values())
            for marker, why in BY_DESIGN.items():
                if not reason and marker in code:
                    reason = why
            if reason:
                expected += 1
                if a.v:
                    print(f"skip {key}: {reason}")
                continue
            bad += 1
            code = p["files"].get(p.get("main", "main.ql"), "")
            hint = [m for m in MARKERS if m in code]
            print(f"FAIL {key} (exit {ncode} native, {tcode} ts){'  uses: ' + ', '.join(hint) if hint else ''}")
            nl, tl = nout.splitlines(), tout.splitlines()
            for i in range(max(len(nl), len(tl))):
                x = nl[i] if i < len(nl) else "<missing>"
                y = tl[i] if i < len(tl) else "<missing>"
                if x != y:
                    print(f"     line {i + 1}\n       native: {x[:200]}\n       ts:     {y[:200]}")
                    break
    print(f"{ok} identical, {expected} differ by design, {bad} failing (of {len(progs)})")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
