#!/usr/bin/env python3
"""Run manifest for pad-ring hardening runs.

Stdlib only, in the house style of signoff_checklist.py. Records the
provenance of one run -- code state, tool version, PDK commit, EDA
container image, flow config hash and GDS hash -- in a single text
block that is committed next to the run's evidence, so a later reader
never has to reconstruct which code and tools produced a result.

Nothing here is a signoff verdict; the verdict lives in run_summary.py.
A value that cannot be determined is recorded as "unknown", never
guessed.

Usage:
    python3 run_manifest.py --run dieA_padring16 --run-dir <dir>
                            [--gds <file.gds>] [--out manifest.txt]

Exit code: 0 = manifest written, 2 = bad input.
"""

import argparse
import hashlib
import json
import os
import platform
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path


def file_hash(path, algo):
    h = hashlib.new(algo)
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def git(repo, *args):
    try:
        out = subprocess.run(
            ["git", "-C", str(repo), *args],
            capture_output=True, text=True, timeout=30,
        )
        return out.stdout.strip() if out.returncode == 0 else None
    except (OSError, subprocess.SubprocessError):
        return None


def librelane_version():
    env = os.environ.get("LIBRELANE_VERSION")
    if env:
        return env
    try:
        out = subprocess.run(
            ["librelane", "--version"], capture_output=True, text=True,
            timeout=30,
        )
        if out.returncode == 0 and out.stdout.strip():
            return out.stdout.strip().splitlines()[0]
    except (OSError, subprocess.SubprocessError):
        pass
    return "unknown"


def pdk_commit():
    pdk_root = os.environ.get("PDK_ROOT")
    pdk = os.environ.get("PDK", "sky130A")
    if pdk_root:
        for cand in (Path(pdk_root) / pdk / "COMMIT",
                     Path(pdk_root) / "COMMIT"):
            if cand.is_file():
                return cand.read_text().strip().splitlines()[0]
    return os.environ.get("PDK_COMMIT", "unknown")


def image_identity():
    image_id = os.environ.get("EDA_IMAGE_ID")
    digest = os.environ.get("EDA_IMAGE_DIGEST")
    image = os.environ.get("EDA_IMAGE")
    if image and (not image_id or not digest):
        try:
            out = subprocess.run(
                ["docker", "image", "inspect", image, "--format",
                 "{{.Id}} {{index .RepoDigests 0}}"],
                capture_output=True, text=True, timeout=30,
            )
            if out.returncode == 0 and out.stdout.strip():
                parts = out.stdout.strip().split()
                image_id = image_id or parts[0]
                if len(parts) > 1:
                    digest = digest or parts[1]
        except (OSError, subprocess.SubprocessError):
            pass
    return image or "unknown", image_id or "unknown", digest or "unknown"


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--run", required=True, help="run identifier")
    ap.add_argument("--run-dir", required=True, help="run output directory")
    ap.add_argument("--gds", default=None, help="delivery GDS to hash")
    ap.add_argument("--out", default=None,
                    help="output file (default: <run-dir>/manifest.txt)")
    args = ap.parse_args(argv)

    run_dir = Path(args.run_dir)
    if not run_dir.is_dir():
        print(f"run directory not found: {run_dir}", file=sys.stderr)
        return 2
    repo = Path(__file__).resolve().parents[2]

    head = git(repo, "rev-parse", "HEAD") or "unknown"
    status = git(repo, "status", "--porcelain", "--", "flow/", "rtl/",
                 "scripts/")
    if status is None:
        sources = "unknown"
    elif status == "":
        sources = "committed"
    else:
        sources = "uncommitted changes"

    config = repo / "flow" / "nce_die_chip" / "config.json"
    config_hash = (file_hash(config, "sha256") if config.is_file()
                   else "unknown")

    gds_path = Path(args.gds) if args.gds else None
    if gds_path is None:
        for cand in sorted(run_dir.rglob("*.gds")):
            gds_path = cand
            break
    gds_line = "unknown"
    if gds_path is not None and gds_path.is_file():
        gds_line = f"{file_hash(gds_path, 'md5')}  {gds_path.name}"

    image, image_id, digest = image_identity()
    lines = [
        f"run: {args.run}",
        f"recorded: {datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')}",
        f"host: {platform.node() or 'unknown'}",
        f"git: {head}",
        f"sources: {sources}",
        f"librelane: {librelane_version()}",
        f"pdk: {os.environ.get('PDK', 'sky130A')} commit {pdk_commit()}",
        f"image: {image}",
        f"image_id: {image_id}",
        f"image_digest: {digest}",
        f"flow_config_sha256: {config_hash}",
        f"gds_md5: {gds_line}",
    ]
    out_path = Path(args.out) if args.out else run_dir / "manifest.txt"
    out_path.write_text("\n".join(lines) + "\n")
    print("\n".join(lines))
    print(f"manifest written: {out_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
