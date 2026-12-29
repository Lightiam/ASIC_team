#!/usr/bin/env bash
# Pad-ring run evidence tail: write the run manifest and run summary
# for one completed (or historical) run directory. Standard last step
# of every padring run; read-only over the run's outputs apart from
# the two files it writes. The summary's exit code is the verdict:
# this wrapper exits non-zero when any gate fails or evidence is
# missing, so a failing run cannot be mistaken for a passing one.
#
# Usage:
#   scripts/run_padring_evidence.sh <run-id> <run-dir> [gds]
set -uo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_ID="${1:?usage: run_padring_evidence.sh <run-id> <run-dir> [gds]}"
RUN_DIR="${2:?usage: run_padring_evidence.sh <run-id> <run-dir> [gds]}"
GDS="${3:-}"

MANIFEST_ARGS=(--run "${RUN_ID}" --run-dir "${RUN_DIR}")
if [ -n "${GDS}" ]; then
    MANIFEST_ARGS+=(--gds "${GDS}")
fi
python3 "${PROJECT_ROOT}/scripts/signoff/run_manifest.py" "${MANIFEST_ARGS[@]}"
MANIFEST_RC=$?
python3 "${PROJECT_ROOT}/scripts/signoff/run_summary.py" --run-dir "${RUN_DIR}"
SUMMARY_RC=$?
if [ "${MANIFEST_RC}" -ne 0 ]; then
    exit "${MANIFEST_RC}"
fi
exit "${SUMMARY_RC}"
