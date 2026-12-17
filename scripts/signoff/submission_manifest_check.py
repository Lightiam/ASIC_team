#!/usr/bin/env python3
"""Submission manifest checker (prepare-only, stdlib only).

Validates a tape-out submission manifest JSON before any submission:
every required role must be present exactly once, every listed file must
exist under --root, and its SHA-256 must match the manifest. Missing,
duplicated, or mismatched evidence is a FAIL, never a silent skip.
This checker does not establish fab-readiness; it only proves the
package on disk is the package the manifest describes.

Manifest schema:
{
  "design": "integrated top name",
  "revision": "revision identity shared across die/package/carrier",
  "entries": [
    {"role": "gds", "path": "relative/path.gds", "sha256": "<64 hex>"},
    ...
  ]
}
Required roles: gds, layer_map, drc_report, lvs_report,
antenna_report, sta_report, constraints, tool_versions, run_scripts.
Extra roles are allowed and are hash-checked the same way.

Usage:
  python3 submission_manifest_check.py MANIFEST.json [--root DIR]
Exit: 0 = manifest complete and hashes match, 1 = FAIL, 2 = bad input.
"""
import hashlib
import json
import sys
from pathlib import Path

REQUIRED_ROLES = [
    "gds", "layer_map", "drc_report", "lvs_report", "antenna_report",
    "sta_report", "constraints", "tool_versions", "run_scripts",
]


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main(argv):
    args = [a for a in argv[1:] if not a.startswith("--")]
    root = Path(".")
    if "--root" in argv:
        root = Path(argv[argv.index("--root") + 1])
    if len(args) != 1:
        print(__doc__)
        return 2
    try:
        manifest = json.loads(Path(args[0]).read_text())
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: cannot read manifest {args[0]}: {exc}", file=sys.stderr)
        return 2
    entries = manifest.get("entries")
    if not isinstance(entries, list) or not entries:
        print("[FAIL] entries: missing or empty (no evidence)")
        print("OVERALL: NOT READY TO SUBMIT")
        return 1
    failures = []
    if not manifest.get("design"):
        failures.append("design: missing")
    if not manifest.get("revision"):
        failures.append("revision: missing (die/package/carrier identity)")
    seen = {}
    for entry in entries:
        role = entry.get("role") if isinstance(entry, dict) else None
        if not role:
            failures.append(f"entry without role: {entry!r}")
            continue
        if role in seen:
            failures.append(f"{role}: duplicate role")
            continue
        seen[role] = entry
        rel, want = entry.get("path"), entry.get("sha256")
        if not rel or not want:
            failures.append(f"{role}: path/sha256 missing")
            continue
        target = root / rel
        if not target.is_file():
            failures.append(f"{role}: file missing: {rel}")
            continue
        got = sha256_of(target)
        if got.lower() != str(want).lower():
            failures.append(f"{role}: sha256 mismatch for {rel}")
        else:
            print(f"[PASS] {role}: {rel} sha256 ok")
    for role in REQUIRED_ROLES:
        if role not in seen:
            failures.append(f"{role}: required role missing from manifest")
    for failure in failures:
        print(f"[FAIL] {failure}")
    if failures:
        print(f"OVERALL: NOT READY TO SUBMIT ({len(failures)} failure(s))")
        return 1
    print("OVERALL: MANIFEST COMPLETE, HASHES MATCH "
          "(package identity only; not a fab-ready claim)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
