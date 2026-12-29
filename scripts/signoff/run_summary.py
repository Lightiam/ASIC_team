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

Exit code: 0 = all gates PASS, 1 = any gate FAIL, 2 = bad input.
"""

import argparse
import json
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
    gate(results, name, not bad, detail)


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

    failed = [r for r in results if not r[1]]
    lines = [f"{'PASS' if ok else 'FAIL'}  {name}: {detail}"
             for name, ok, detail in results]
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
