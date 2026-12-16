#!/usr/bin/env bash
# Pad bridge digital-core checks (mock slave; not fab-ready).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
mkdir -p build reports
iverilog -g2012 -Wall -s tb_lr_pad_bridge -o build/tb_lr_pad_bridge.vvp \
    rtl/host_if/lr_pad_bridge.v tb/host_if/tb_lr_pad_bridge.v
vvp build/tb_lr_pad_bridge.vvp | tee reports/tb_lr_pad_bridge.log
grep -q "^PASS tb_lr_pad_bridge:" reports/tb_lr_pad_bridge.log
! grep -q "^FAIL" reports/tb_lr_pad_bridge.log
if [ "${SKIP_LINT_SYNTH:-0}" != "1" ]; then
    verilator --lint-only -Wall -Wno-fatal --top-module lr_pad_bridge \
        rtl/host_if/lr_pad_bridge.v
    yosys -q -p "read_verilog rtl/host_if/lr_pad_bridge.v; \
        hierarchy -check -top lr_pad_bridge; proc; opt; check -assert;"
fi
echo "pad bridge checks completed"
