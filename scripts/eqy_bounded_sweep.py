#!/usr/bin/env python3
"""Bounded equiv_simple subset runner for nce_die_top (yosys 0.71).

Env: EQY_BASE (work dir with gold/gate IL), EQY_GOLD, EQY_GATE,
EQY_CELLS, EQY_LISTLOG, EQY_BLACKLIST, EQY_EXPECT, EQY_YOSYS.

Chunks the 12,782 $equiv cells, runs each chunk in its own yosys process
with an external timeout, bisects timed-out chunks down to singletons
(marked TIMEOUT/unknown), and records exact proved/failed/timeout counts.
Selection is by $equiv cell name (deterministic from equiv_make on the
same gold/gate IL pair; verified against equiv_status listing).
"""
import concurrent.futures as cf
import json
import os
import pathlib
import re
import subprocess
import sys
import time

BASE = pathlib.Path(os.environ.get("EQY_BASE", str(pathlib.Path.home() / "eqy_die_top")))
YOSYS = os.environ.get("EQY_YOSYS", str(pathlib.Path.home() / "oss-cad-suite/bin/yosys"))
CELLS_TSV = BASE / os.environ.get("EQY_CELLS", "equiv_cells.tsv")
BLACKLIST = os.environ.get("EQY_BLACKLIST", "")
GOLD_IL = os.environ.get("EQY_GOLD", "equiv_gold.il")
GATE_IL = os.environ.get("EQY_GATE", "equiv_gate.il")
LIST_LOG = os.environ.get("EQY_LISTLOG", "equiv_list.log")
EXPECT = int(os.environ.get("EQY_EXPECT", "0"))


def parse_list():
    rows = []
    for line in open(BASE / LIST_LOG, errors="ignore"):
        line = line.strip()
        if line.startswith("Unproven $equiv "):
            rest = line[len("Unproven $equiv "):]
            cell, wires = rest.split(": ", 1)
            parts = wires.split()
            if len(parts) == 2:
                gold, gate = parts
            else:  # port bits: \name_gold [31] \name_gate [31]
                assert len(parts) == 4, parts
                gold = parts[0] + parts[1]
                gate = parts[2] + parts[3]
            rows.append((cell, gold, gate))
    assert EXPECT == 0 or len(rows) == EXPECT, len(rows)
    CELLS_TSV.write_text("\n".join("\t".join(r) for r in rows) + "\n")
    return rows


def load_cells():
    if not CELLS_TSV.exists() or CELLS_TSV.stat().st_size < 1000:
        return parse_list()
    return [tuple(l.rstrip("\n").split("\t")) for l in open(CELLS_TSV)]


def run_chunk(tag, idxs, cells, seq=1, short=False, timeout=180, cmd="equiv_simple"):
    """Run one yosys process proving idxs; return dict idx->result."""
    outdir = BASE / "chunks"
    outdir.mkdir(exist_ok=True)
    ys = outdir / f"{tag}.ys"
    log = outdir / f"{tag}.log"
    sel = " ".join("c:" + cells[i][0] for i in idxs)
    opts = f"-seq {seq}" + (" -short" if short and cmd == "equiv_simple" else "") + (" -nogroup" if os.environ.get("EQY_NOGROUP") and cmd == "equiv_simple" else "")
    ys.write_text("\n".join([
        f"read_rtlil {BASE}/{GOLD_IL}",
        "rename nce_die_top gold",
        f"read_rtlil {BASE}/{GATE_IL}",
        "rename nce_die_top gate",
        ("equiv_make -blacklist " + BLACKLIST + " gold gate equiv") if BLACKLIST else "equiv_make gold gate equiv",
        "hierarchy -top equiv",
        f"{cmd} {opts} {sel}",
        "equiv_status",
        "",
    ]))
    t0 = time.time()
    timed_out = False
    try:
        subprocess.run(["nice", "-n", "10", YOSYS, "-Q", "-T",
                        "-l", str(log), str(ys)],
                       stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT,
                       timeout=timeout, cwd=BASE)
    except subprocess.TimeoutExpired:
        timed_out = True
    dt = time.time() - t0
    # parse Trying/success/failed from full log
    res = {}
    cur = None
    full = log
    if full.exists():
        for line in open(full, errors="ignore"):
            m = re.search(r"Trying to prove \$equiv for (.+?):(?: (?:failed|success)\.)?\s*$", line)
            if m:
                cur = m.group(1).replace(" [", "[")
                if "failed" in line:
                    res[cur] = "FAILED"; cur = None
                elif "success" in line:
                    res[cur] = "PROVED"; cur = None
                continue
            if cur and "success" in line:
                res[cur] = "PROVED"; cur = None
            elif cur and "failed" in line:
                res[cur] = "FAILED"; cur = None
    # map wire -> idx (gold wire without _gold suffix, leading backslash)
    by_wire = {}
    for i in idxs:
        w = cells[i][1]
        base = w.replace("_gold[", "[").removesuffix("_gold")
        by_wire[base] = i
        by_wire["\\" + base.lstrip("\\")] = i
    out = {}
    for wire, r in res.items():
        i = by_wire.get(wire) or by_wire.get("\\" + wire.lstrip("\\"))
        if i is not None:
            out[i] = r
    if not timed_out and len(out) == len(idxs) and \
            all(v == "PROVED" for v in out.values()):
        log.unlink(missing_ok=True)
    elif log.exists():
        subprocess.run(["gzip", "-f", str(log)], check=False)
    return {"tag": tag, "idxs": idxs, "results": out, "timeout": timed_out,
            "dt": round(dt, 1), "unparsed": len(idxs) - len(out)}


def solve(idxs, cells, tag, seq=1, short=False, timeout=180,
          cmd="equiv_simple", depth=0):
    """Recursively bisect on timeout; singletons that time out = TIMEOUT."""
    r = run_chunk(tag, idxs, cells, seq, short, timeout, cmd)
    print(f"{tag} n={len(idxs)} dt={r['dt']} timeout={r['timeout']} "
          f"parsed={len(r['results'])}", flush=True)
    if not r["timeout"] and len(r["results"]) == len(idxs):
        return r["results"]
    if len(idxs) == 1:
        # may have parsed result even if process later hung in status
        if idxs[0] in r["results"]:
            return r["results"]
        return {idxs[0]: "TIMEOUT"}
    # keep parsed results, bisect the rest
    done = dict(r["results"])
    rest = [i for i in idxs if i not in done]
    if not rest:
        return done
    mid = len(rest) // 2
    for j, part in enumerate([rest[:mid], rest[mid:]]):
        if part:
            done.update(solve(part, cells, f"{tag}.{j}", seq, short,
                              timeout, cmd, depth + 1))
    return done


def main():
    mode = sys.argv[1]
    cells = [] if mode == "genlist" else load_cells()
    if mode == "genlist":
        ys = BASE / "genlist.ys"
        bl = f"-blacklist {BLACKLIST} " if BLACKLIST else ""
        ys.write_text("\n".join([
            f"read_rtlil {BASE}/{GOLD_IL}", "rename nce_die_top gold",
            f"read_rtlil {BASE}/{GATE_IL}", "rename nce_die_top gate",
            f"equiv_make {bl}gold gate equiv", "hierarchy -top equiv",
            "equiv_status", ""]))
        subprocess.run([YOSYS, "-Q", "-T", "-l", str(BASE / LIST_LOG),
                        str(ys)], stdout=subprocess.DEVNULL,
                       stderr=subprocess.STDOUT, cwd=BASE, check=True)
        rows = parse_list()
        print("genlist", len(rows))
    elif mode == "parse":
        print(len(cells), cells[0], cells[-1])
    elif mode == "test":
        # first 16 cells, default opts
        print(solve(list(range(16)), cells, "test16", timeout=120))
    elif mode == "single":
        # single <idx> <seq> <short> <timeout> [cmd]
        i, seq, short, timeout = (int(sys.argv[2]), int(sys.argv[3]),
                                  bool(int(sys.argv[4])), int(sys.argv[5]))
        cmd = sys.argv[6] if len(sys.argv) > 6 else "equiv_simple"
        print(cells[i])
        print(solve([i], cells, f"single{i}_{cmd}{seq}{'h' if short else ''}",
                    seq, short, timeout, cmd))
    elif mode == "sweep":
        # sweep <seq> <short0/1> <chunk> <timeout> <jobs> <outfile> [idxfile]
        seq, short, chunk, timeout, jobs = (int(sys.argv[2]),
                                            bool(int(sys.argv[3])),
                                            int(sys.argv[4]),
                                            int(sys.argv[5]),
                                            int(sys.argv[6]))
        outfile = BASE / sys.argv[7]
        cmd = sys.argv[9] if len(sys.argv) > 9 else "equiv_simple"
        if len(sys.argv) > 8 and sys.argv[8] != "-":
            idxs = [int(x) for x in open(BASE / sys.argv[8]).read().split()]
        else:
            idxs = list(range(len(cells)))
        chunks = [idxs[i:i + chunk] for i in range(0, len(idxs), chunk)]
        print(f"sweep seq={seq} short={short} chunks={len(chunks)} "
              f"cells={len(idxs)} jobs={jobs} timeout={timeout}", flush=True)
        results = {}
        if outfile.exists():
            results = {int(k): v for k, v in
                       json.loads(outfile.read_text()).items()}
            print(f"resuming with {len(results)} recorded", flush=True)
            chunks = [[i for i in c if i not in results] for c in chunks]
            chunks = [c for c in chunks if c]
        t0 = time.time()
        with cf.ThreadPoolExecutor(max_workers=jobs) as ex:
            futs = {ex.submit(solve, c, cells,
                              os.environ.get("EQY_TAG","") + f"s{seq}{'h' if short else ''}_{n}",
                              seq, short, timeout, cmd): n
                    for n, c in enumerate(chunks)}
            for fut in cf.as_completed(futs):
                results.update(fut.result())
                outfile.write_text(json.dumps(
                    {str(k): v for k, v in sorted(results.items())}))
                from collections import Counter
                print(f"[{time.time()-t0:.0f}s] recorded={len(results)} "
                      f"{dict(Counter(results.values()))}", flush=True)
        from collections import Counter
        print("FINAL", len(results), dict(Counter(results.values())))


if __name__ == "__main__":
    main()
