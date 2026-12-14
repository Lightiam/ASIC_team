#!/usr/bin/env python3
"""Signoff checklist automation for LightRail ASIC hardening runs.

Stdlib only. Reads a JSON metrics file, checks signoff gates, prints
PASS/FAIL per item. Overall verdict is NOT FAB-READY if any gate fails
OR any required evidence is missing/null -- missing evidence is a FAIL,
never a silent skip. Even if every checked gate passes, this script does
not by itself establish fab-readiness (SerDes/PHY, PIC, package, test,
and foundry signoff are outside its scope); it only reports that the
checked gates passed.

Usage:
    python3 signoff_checklist.py [metrics.json] [--json]

Default metrics file: example_metrics_phasec4.json next to this script.
Exit code: 0 = all checked gates pass, 1 = NOT FAB-READY, 2 = bad input.

Metrics JSON schema (all fields required unless noted):
{
  "design": "nce_axi_int8_top",
  "run": "phasec4",
  "clock_period_ns": 40.0,
  "setup_slack_ns":  {"max_ss": 4.211, ...},   // worst slack per corner, >= 0 to pass
  "hold_slack_ns":   {"max_tt": -0.085, ...},  // worst incl. I/O paths, >= 0 to pass
  "drc_violations":  {"magic": 0, "klayout": 0},
  "lvs_match": true,
  "lvs_error_count": 0,
  "antenna_nets": 1,
  "antenna_pins": 1,
  "slew_violations": {"max_ss": 5987},          // count or {corner: count}; 0 to pass
  "cap_violations": null,                       // count/{corner:count}; null = not evidenced -> FAIL
  "ir_drop_worst_mv": 0.44,
  "ir_drop_limit_mv": 50.0,                     // EXAMPLE limit, confirm per supply/design
  "power_mw": 34.2,                             // reported; gated only if power_limit_mw given
  "power_limit_mw": null,                       // optional
  "pad_ring_present": null,                     // true required; false/null -> FAIL
  "esd_present": null,
  "seal_ring_present": null,
  "notes": ["free text, printed at the end"]
}
"""

import json
import sys
from pathlib import Path


def check(results, name, ok, detail):
    results.append((name, bool(ok), detail))


def fmt(value):
    return "MISSING" if value is None else repr(value)


def count_gate(results, name, value):
    """Gate on a violation count given as int or {corner: int}."""
    if value is None:
        check(results, name, False, "count not evidenced (null/missing)")
    elif isinstance(value, dict):
        if not value:
            check(results, name, False, "empty corner dict (no evidence)")
        else:
            bad = {k: v for k, v in value.items() if v is None or v != 0}
            detail = ", ".join(f"{k}={fmt(v)}" for k, v in sorted(value.items()))
            check(results, name, not bad, detail)
    elif isinstance(value, (int, float)):
        check(results, name, value == 0, f"count={value}")
    else:
        check(results, name, False, f"unrecognised value {value!r}")


def slack_gate(results, name, value):
    """Gate on worst slack per corner; every reported corner must be >= 0."""
    if not isinstance(value, dict) or not value:
        check(results, name, False, "no per-corner slack evidence")
        return
    detail = ", ".join(
        f"{k}={v:+.3f} ns" if isinstance(v, (int, float)) else f"{k}={fmt(v)}"
        for k, v in sorted(value.items())
    )
    ok = all(isinstance(v, (int, float)) and v >= 0 for v in value.values())
    check(results, name, ok, detail + "  (require >= 0 every corner)")


def evaluate(m):
    results = []

    slack_gate(results, "setup_slack", m.get("setup_slack_ns"))
    slack_gate(results, "hold_slack (worst incl. I/O)", m.get("hold_slack_ns"))

    drc = m.get("drc_violations")
    if isinstance(drc, dict) and drc:
        for tool in sorted(drc):
            count_gate(results, f"drc_{tool}", drc[tool])
    else:
        check(results, "drc", False, "no DRC evidence")

    check(results, "lvs_match", m.get("lvs_match") is True,
          f"lvs_match={fmt(m.get('lvs_match'))}")
    count_gate(results, "lvs_error_count", m.get("lvs_error_count"))

    for field in ("antenna_nets", "antenna_pins"):
        count_gate(results, field, m.get(field))

    count_gate(results, "slew_violations", m.get("slew_violations"))
    count_gate(results, "cap_violations", m.get("cap_violations"))

    ir, ir_limit = m.get("ir_drop_worst_mv"), m.get("ir_drop_limit_mv")
    if isinstance(ir, (int, float)) and isinstance(ir_limit, (int, float)):
        check(results, "ir_drop", ir <= ir_limit,
              f"worst={ir} mV vs limit={ir_limit} mV (limit is an example; confirm per design)")
    else:
        check(results, "ir_drop", False,
              f"worst={fmt(ir)} mV, limit={fmt(ir_limit)} mV (both required)")

    power, power_limit = m.get("power_mw"), m.get("power_limit_mw")
    if power_limit is None:
        # Report-only: not a gate, but surface it so it is never hidden.
        check(results, "power (report-only, no limit set)",
              isinstance(power, (int, float)),
              f"power={fmt(power)} mW; set power_limit_mw to gate it")
    elif isinstance(power, (int, float)):
        check(results, "power", power <= power_limit,
              f"power={power} mW vs limit={power_limit} mW")
    else:
        check(results, "power", False, f"power={fmt(power)} mW vs limit={power_limit} mW")

    for field in ("pad_ring_present", "esd_present", "seal_ring_present"):
        check(results, field, m.get(field) is True,
              f"{field}={fmt(m.get(field))} (true required; false/null = not evidenced)")

    return results


def main(argv):
    args = [a for a in argv[1:] if a != "--json"]
    as_json = "--json" in argv[1:]
    path = Path(args[0]) if args else Path(__file__).with_name("example_metrics_phasec4.json")
    try:
        metrics = json.loads(path.read_text())
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: cannot read metrics JSON {path}: {exc}", file=sys.stderr)
        return 2
    if not isinstance(metrics, dict):
        print(f"ERROR: metrics JSON {path} is not an object", file=sys.stderr)
        return 2

    results = evaluate(metrics)
    failed = [r for r in results if not r[1]]
    overall_pass = not failed

    if as_json:
        print(json.dumps({
            "design": metrics.get("design"),
            "run": metrics.get("run"),
            "gates": [{"gate": n, "pass": ok, "detail": d} for n, ok, d in results],
            "overall": "ALL CHECKED GATES PASS" if overall_pass else "NOT FAB-READY",
            "failed_gates": [n for n, _, _ in failed],
        }, indent=2))
    else:
        print(f"Signoff checklist: {metrics.get('design', '?')} / run {metrics.get('run', '?')}"
              f"  (clock period {fmt(metrics.get('clock_period_ns'))} ns)")
        print(f"Metrics file: {path}")
        print("-" * 72)
        for name, ok, detail in results:
            print(f"[{'PASS' if ok else 'FAIL'}] {name}: {detail}")
        print("-" * 72)
        for note in metrics.get("notes") or []:
            print(f"NOTE: {note}")
        if overall_pass:
            print("OVERALL: ALL CHECKED GATES PASS "
                  "(checklist only -- not by itself a fab-ready claim; SerDes/PHY, "
                  "PIC, package, test and foundry signoff are outside this script)")
        else:
            print(f"OVERALL: NOT FAB-READY ({len(failed)} gate(s) failed/missing: "
                  + ", ".join(n for n, _, _ in failed) + ")")
    return 0 if overall_pass else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
