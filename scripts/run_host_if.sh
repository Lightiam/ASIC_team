#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${PROJECT_ROOT}"

mkdir -p build reports

echo "===== Icarus compilation (host interface skeleton) ====="
iverilog \
    -g2012 \
    -Wall \
    -s tb_lr_host_if_skeleton \
    -o build/tb_lr_host_if_skeleton.vvp \
    rtl/host_if/lr_host_if_skeleton.v \
    tb/host_if/tb_lr_host_if_skeleton.v

echo "===== Host interface simulation ====="
vvp build/tb_lr_host_if_skeleton.vvp \
    | tee reports/tb_lr_host_if_skeleton.log

# The testbench $fatals on failure; also require the explicit PASS line so a
# truncated or silently-passing run can never be read as success in CI.
grep -q "^PASS tb_lr_host_if_skeleton:" reports/tb_lr_host_if_skeleton.log
! grep -q "^FAIL" reports/tb_lr_host_if_skeleton.log

echo "===== Host interface checks completed ====="
