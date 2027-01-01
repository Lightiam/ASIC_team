#!/usr/bin/env python3
"""Run summary for pad-ring hardening runs.

Stdlib only, in the house style of signoff_checklist.py. Reads one
run's metrics JSON (the schema signoff_checklist.py consumes) plus the
run's signoff report files, and writes run_summary.txt: one PASS/FAIL
line per gate, with counts and worst slacks. The exit code carries the
verdict -- 0 only if every gate passes on evidence actually present.

Missing evidence is a FAIL, never a silent skip: a gate whose metrics
field is null/absent, or whose required report file is absent, fails
with the reason named. This script does not establish fab-readiness;
it reports the checked gates of one run, nothing more.

Usage:
    python3 run_summary.py --run-dir <dir> [--metrics metrics.json]
                           [--out run_summary.txt]

The run directory is expected to hold:
    metrics.json            (or the file named by --metrics)
    reports/drc_klayout.txt (required evidence: KLayout DRC report)
    reports/lvs.summary     (required evidence: LVS verdict summary,
                             as written by scripts/lvs_die_top.py check)
    reports/sta_summary.txt (required evidence: STA summary)

The STA summary must carry three structured evidence lines, written
by whoever assembles the run's STA evidence from the OpenSTA reports:

    pad_arc_lib_loaded: true
    pad_clk_path_delay_ns: 1.30
    unconstrained_output_endpoints: 0

pad_arc_lib_loaded / pad_clk_path_delay_ns feed the pad_arc gate
(fix directed 2026-12-31): chip.sdc roots the signoff clock at the
pad_clk port and depends on EXTRA_LIBS resolving the pad_arc stub;
loaded without the arc, STA silently shows the padring7 symptom (no
clock propagation, no reg-to-reg paths), so the summary FAILs unless
the arc library loaded AND the clock path carries the pad delay.
unconstrained_output_endpoints feeds its own gate: the pad_arc stub
models the clock path only (PAD->IN; no core->PAD arcs exist), so
set_output_delay checks on the data pads can read as unconstrained
instead of failing -- the count must be evidenced, and a nonzero
count is reported as exactly that limitation, never as a pass.

Slack values, when present, are labelled "tt pad arc at all
corners": the stub carries the PDK's tt PAD->IN arc and chip.sdc
uses it at every corner, an approximation that flatters setup.
Setup must be quoted two ways once derived -- at the tt pad delay
and at a scaled worst-case pad delay -- and no earlier run's
number (padring8's included) carries over.

Exit code: 0 = all gates PASS, 1 = any gate FAIL, 2 = bad input.
"""

import argparse
import json
import re
import sys
from pathlib import Path

REQUIRED_REPORTS = {
    "report:drc_klayout": "reports/drc_klayout.txt",
    "report:lvs_summary": "reports/lvs.summary",
    "report:sta_summary": "reports/sta_summary.txt",
}


def gate(results, name, ok, detail):
    results.append((name, bool(ok), detail))


def count_gate(results, name, value):
    if value is None:
        gate(results, name, False, "count not evidenced (null/missing)")
    elif isinstance(value, dict):
        if not value:
            gate(results, name, False, "empty dict (no evidence)")
        else:
            bad = {k: v for k, v in value.items() if v is None or v != 0}
            detail = ", ".join(f"{k}={v}" for k, v in sorted(value.items()))
            gate(results, name, not bad, detail)
    elif isinstance(value, (int, float)):
        gate(results, name, value == 0, f"count={value}")
    else:
        gate(results, name, False, f"unrecognised value {value!r}")


def slack_gate(results, name, value):
    if not isinstance(value, dict) or not value:
        gate(results, name, False, "no per-corner slack evidence")
        return
    bad = {k: v for k, v in value.items()
           if not isinstance(v, (int, float)) or v < 0}
    detail = ", ".join(
        f"{k}={v:+.4f} ns" if isinstance(v, (int, float)) else f"{k}={v}"
        for k, v in sorted(value.items()))
    # Every slack number from this flow's signoff SDC uses the
    # tt pad arc at all corners (see module docstring); label
    # it on the number itself so it cannot be quoted bare.
    detail += " [tt pad arc at all corners]"
    gate(results, name, not bad, detail)


def sta_evidence(run_dir):
    """Structured STA evidence lines from reports/sta_summary.txt.

    Returns a dict with any of: pad_arc_lib_loaded (bool),
    pad_clk_path_delay_ns (float), unconstrained_output_endpoints
    (int). Absent file or absent lines -> keys missing, and the
    gates below fail on the missing evidence, per house rule.
    """
    path = run_dir / REQUIRED_REPORTS["report:sta_summary"]
    ev = {}
    if not path.is_file():
        return ev
    text = path.read_text(errors="replace")
    m = re.search(r"pad_arc_lib_loaded:\s*(true|false)", text, re.I)
    if m:
        ev["pad_arc_lib_loaded"] = m.group(1).lower() == "true"
    m = re.search(r"pad_clk_path_delay_ns:\s*([0-9]+(?:\.[0-9]+)?)", text)
    if m:
        ev["pad_clk_path_delay_ns"] = float(m.group(1))
    m = re.search(r"unconstrained_output_endpoints:\s*([0-9]+)", text)
    if m:
        ev["unconstrained_output_endpoints"] = int(m.group(1))
    return ev


def pad_arc_gate(results, ev):
    loaded = ev.get("pad_arc_lib_loaded")
    delay = ev.get("pad_clk_path_delay_ns")
    if loaded is None:
        gate(results, "pad_arc", False,
             "pad arc load not evidenced in STA summary "
             "(pad_arc_lib_loaded line missing)")
    elif not loaded:
        gate(results, "pad_arc", False,
             "pad arc library did NOT load: clock rooted at pad_clk "
             "has no PAD->IN arc (padring7 symptom: no clock "
             "propagation, no reg-to-reg paths)")
    elif delay is None:
        gate(results, "pad_arc", False,
             "pad arc loaded but clock path carries no evidenced pad "
             "delay (pad_clk_path_delay_ns line missing)")
    elif delay <= 0:
        gate(results, "pad_arc", False,
             f"clock path pad delay not positive: {delay} ns")
    else:
        gate(results, "pad_arc", True,
             f"pad arc loaded; pad_clk path delay {delay} ns "
             f"[tt pad arc at all corners]")


def unconstrained_gate(results, ev):
    n = ev.get("unconstrained_output_endpoints")
    if n is None:
        gate(results, "unconstrained_outputs", False,
             "unconstrained output endpoint count not evidenced in "
             "STA summary (unconstrained_output_endpoints line "
             "missing)")
    elif n == 0:
        gate(results, "unconstrained_outputs", True,
             "0 unconstrained output endpoints evidenced")
    else:
        gate(results, "unconstrained_outputs", False,
             f"{n} unconstrained output endpoints: the pad_arc stub "
             f"models the clock path only (PAD->IN; no core->PAD "
             f"arcs), so set_output_delay checks on those pads are "
             f"not evidenced -- only the clock path is modelled")


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--run-dir", required=True)
    ap.add_argument("--metrics", default=None)
    ap.add_argument("--out", default=None)
    args = ap.parse_args(argv)

    run_dir = Path(args.run_dir)
    metrics_path = (Path(args.metrics) if args.metrics
                    else run_dir / "metrics.json")
    results = []

    metrics = None
    if metrics_path.is_file():
        try:
            metrics = json.loads(metrics_path.read_text())
        except json.JSONDecodeError as exc:
            print(f"metrics JSON unreadable: {exc}", file=sys.stderr)
            return 2
    else:
        gate(results, "metrics", False,
             f"metrics file missing: {metrics_path}")

    if metrics is not None:
        count_gate(results, "drc", metrics.get("drc_violations"))
        lvs_match = metrics.get("lvs_match")
        lvs_err = metrics.get("lvs_error_count")
        if lvs_match is None:
            gate(results, "lvs", False,
                 "LVS verdict not evidenced (lvs_match null/missing)")
        else:
            gate(results, "lvs",
                 lvs_match is True and (lvs_err in (0, None)),
                 f"lvs_match={lvs_match}, lvs_error_count={lvs_err}")
        slack_gate(results, "setup_slack", metrics.get("setup_slack_ns"))
        slack_gate(results, "hold_slack", metrics.get("hold_slack_ns"))
        count_gate(results, "antenna",
                   metrics.get("antenna_nets"))
        count_gate(results, "slew", metrics.get("slew_violations"))
        count_gate(results, "cap", metrics.get("cap_violations"))

    for name, rel in REQUIRED_REPORTS.items():
        path = run_dir / rel
        if path.is_file() and path.stat().st_size > 0:
            gate(results, name, True, f"present: {rel}")
        else:
            gate(results, name, False,
                 f"required evidence missing: {rel}")

    ev = sta_evidence(run_dir)
    pad_arc_gate(results, ev)
    unconstrained_gate(results, ev)

    failed = [r for r in results if not r[1]]
    lines = [f"{'PASS' if ok else 'FAIL'}  {name}: {detail}"
             for name, ok, detail in results]
    if metrics is not None and (metrics.get("setup_slack_ns")
                                or metrics.get("hold_slack_ns")):
        lines.append(
            "NOTE: slack values above use the tt pad arc at all "
            "corners (approximation). Quote setup two ways: at the "
            "tt pad delay and at a scaled worst-case pad delay. No "
            "earlier run's slack (padring8's included) carries over "
            "to this SDC; numbers exist only from this run's STA.")
    verdict = "PASS" if not failed else "FAIL"
    lines.append(f"verdict: {verdict} "
                 f"({len(results) - len(failed)}/{len(results)} gates pass)")
    out_path = Path(args.out) if args.out else run_dir / "run_summary.txt"
    out_path.write_text("\n".join(lines) + "\n")
    print("\n".join(lines))
    print(f"run summary written: {out_path}")
    return 0 if not failed else 1


if __name__ == "__main__":
    sys.exit(main())
