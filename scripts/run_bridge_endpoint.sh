#!/usr/bin/env bash
# Bridge endpoint checks: UART-style serial endpoint + lr_pad_bridge
# driving the real nce_die_top (host role), plus a default-parameter
# instance for timeout/overrun. Digital framing only, not fab-ready.
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${PROJECT_ROOT}"
mkdir -p build reports

RTL_FILES=(
    rtl/link/nce_tfln_pkg.sv
    rtl/core/nce_int8_dot4.sv
    rtl/core/nce_int18_to_fp32.sv
    rtl/core/nce_fp32_decode.sv
    rtl/core/nce_fp32_add_special.sv
    rtl/core/nce_fp32_align.sv
    rtl/core/nce_fp32_addsub_raw.sv
    rtl/core/nce_fp32_normalize.sv
    rtl/core/nce_fp32_round_pack.sv
    rtl/core/nce_fp32_add.sv
    rtl/core/nce_fp32_accumulator.sv
    rtl/core/nce_int8_mac_lane.sv
    rtl/core/nce_int8_simd8_mac.sv
    rtl/memory/nce_regfile_16x256.sv
    rtl/memory/nce_register_banks.sv
    rtl/control/nce_int8_command_decoder.sv
    rtl/core/nce_int8_register_mac_core.sv
    rtl/core/nce_int8_command_core.sv
    rtl/bus/nce_axi4lite_frontend.sv
    rtl/bus/nce_axi4lite_master_adapter.sv
    rtl/bus/nce_axi_csr_backend.sv
    rtl/host_if/lr_host_if_integrated.v
    rtl/host_if/lr_axi_backend_router.v
    rtl/host_if/lr_pad_bridge.v
    rtl/host_if/lr_bridge_endpoint.v
    rtl/top/nce_axi_host_if_top.sv
    rtl/link/nce_tfln_serializer.sv
    rtl/link/nce_tfln_deserializer.sv
    rtl/link/nce_tfln_link_initiator.sv
    rtl/link/nce_tfln_link_target.sv
    rtl/top/nce_die_top.sv
)

echo "===== Icarus compilation: bridge endpoint + die top ====="
iverilog -g2012 -Wall -s tb_lr_bridge_endpoint \
    -o build/tb_lr_bridge_endpoint.vvp \
    "${RTL_FILES[@]}" tb/host_if/tb_lr_bridge_endpoint.sv

echo "===== Bridge endpoint simulation ====="
vvp build/tb_lr_bridge_endpoint.vvp | tee reports/tb_lr_bridge_endpoint.log
grep -q "^PASS tb_lr_bridge_endpoint:" reports/tb_lr_bridge_endpoint.log
! grep -q "^FAIL" reports/tb_lr_bridge_endpoint.log

if [ "${SKIP_LINT_SYNTH:-0}" != "1" ]; then
    echo "===== Verilator lint + Yosys check: bridge endpoint ====="
    verilator --lint-only -Wall -Wno-fatal --top-module lr_bridge_endpoint \
        rtl/host_if/lr_pad_bridge.v rtl/host_if/lr_bridge_endpoint.v
    yosys -q -p "read_verilog rtl/host_if/lr_pad_bridge.v \
        rtl/host_if/lr_bridge_endpoint.v; \
        hierarchy -check -top lr_bridge_endpoint; proc; opt; check -assert;"
fi
echo "bridge endpoint checks completed"
