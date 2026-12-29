#!/usr/bin/env bash
# LVS negative control: prove the verdict layer catches a real defect.
#
# Builds the reference netlist twice from a COPY of the input set in a
# scratch directory -- once clean, once with one planted swap of two
# pad-signal nets (signal pins, because signal pins must match by
# name; the swap is exactly the class of defect LVS exists to catch).
# The planted reference must differ from the clean one, and, when a
# netgen binary is available, the comparison of the planted reference
# against the layout netlist must be judged FAIL by
# scripts/lvs_die_top.py check. If netgen is not on PATH, the plant
# stage still runs and the netgen stage is reported as NOT RUN --
# never silently skipped.
#
# The real inputs are never modified: all work happens in the
# scratch copy, which is removed on exit unless KEEP_CONTROL_DIR=1.
#
# Usage:
#   scripts/run_lvs_negative_control.sh <plant-spec>
#   e.g. scripts/run_lvs_negative_control.sh \
#          'nce_die_chip_top/u_pad_jtag_tms:pad,core'
set -uo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLANT_SPEC="${1:?usage: run_lvs_negative_control.sh <plant-spec>}"
CONFIG="flow/nce_die_chip/lvs/config.yaml"
BUILDER="scripts/lvs_die_top.py"

WORK="$(mktemp -d)"
if [ "${KEEP_CONTROL_DIR:-0}" != "1" ]; then
    trap 'rm -rf "${WORK}"' EXIT
fi
cd "${PROJECT_ROOT}"
mkdir -p "${WORK}/clean" "${WORK}/planted"

echo "===== negative control: clean reference ====="
python3 "${BUILDER}" netlist --config "${CONFIG}" \
    -o "${WORK}/clean/reference.spice" || {
    echo "CONTROL FAIL: clean reference did not build"; exit 1; }

echo "===== negative control: planted reference (${PLANT_SPEC}) ====="
python3 "${BUILDER}" netlist --config "${CONFIG}" \
    --plant "${PLANT_SPEC}" \
    -o "${WORK}/planted/reference.spice" || {
    echo "CONTROL FAIL: planted reference did not build"; exit 1; }

if cmp -s "${WORK}/clean/reference.spice" "${WORK}/planted/reference.spice"; then
    echo "CONTROL FAIL: planted reference is identical to the clean one"
    exit 1
fi
echo "plant stage: PASS (planted reference differs from clean)"

if ! command -v netgen >/dev/null 2>&1; then
    echo "netgen stage: NOT RUN (no netgen binary on PATH)"
    echo "negative control: PARTIAL -- plant proven, verdict stage not run"
    exit 3
fi

LAYOUT_SPICE="$(python3 -c "
import yaml
cfg = yaml.safe_load(open('${CONFIG}'))
print(cfg['inputs']['layout_spice'])")"
echo "===== negative control: netgen on planted reference ====="
netgen -batch "lvs {${WORK}/planted/reference.spice nce_die_chip_top} \
{${LAYOUT_SPICE} nce_die_chip_top} \
-flow/nce_die_chip/netgen_setup.tcl" \
    > "${WORK}/planted/comp.out" 2>&1
RC=$?
if python3 "${BUILDER}" check --config "${CONFIG}" \
        --comp "${WORK}/planted/comp.out" --rc "${RC}" \
        --out-dir "${WORK}/planted"; then
    echo "CONTROL FAIL: check judged the planted comparison PASS"
    exit 1
fi
echo "negative control: PASS (planted defect judged FAIL)"
