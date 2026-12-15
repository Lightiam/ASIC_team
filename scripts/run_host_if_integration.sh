#!/usr/bin/env bash
# Phase 2 host-interface integration checks (skeleton, not fab-ready).
# 1) Router + integrated host_if vs mock backend/memory (bit-exact TB).
# 2) Standalone skeleton regression (28 checks).
# 3) Full nce_axi_host_if_top elaboration against the real RTL file list
#    (compile only; functional AXI-top TB extension is gate G1 in
#    docs/fab_ready/HOST_INTERFACE_INTEGRATION.md).
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${PROJECT_ROOT}"
mkdir -p build reports

echo "===== Integration TB (router + host_if, mock backend) ====="
iverilog -g2012 -Wall -s tb_lr_host_if_integration \
    -o build/tb_lr_host_if_integration.vvp \
    rtl/host_if/lr_host_if_integrated.v \
    rtl/host_if/lr_axi_backend_router.v \
    tb/host_if/tb_lr_host_if_integration.v
vvp build/tb_lr_host_if_integration.vvp | tee reports/tb_lr_host_if_integration.log
grep -q "^PASS tb_lr_host_if_integration" reports/tb_lr_host_if_integration.log

echo "===== Skeleton regression ====="
iverilog -g2012 -Wall -s tb_lr_host_if_skeleton \
    -o build/tb_lr_host_if_skeleton.vvp \
    rtl/host_if/lr_host_if_skeleton.v \
    tb/host_if/tb_lr_host_if_skeleton.v
vvp build/tb_lr_host_if_skeleton.vvp | tee reports/tb_lr_host_if_skeleton.log
grep -q "^PASS tb_lr_host_if_skeleton" reports/tb_lr_host_if_skeleton.log

echo "===== Full top elaboration (real RTL, compile only) ====="
RTL_FILES=(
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
    rtl/bus/nce_axi_csr_backend.sv
    rtl/host_if/lr_host_if_integrated.v
    rtl/host_if/lr_axi_backend_router.v
    rtl/top/nce_axi_host_if_top.sv
)
iverilog -g2012 -Wall -s nce_axi_host_if_top \
    -o build/nce_axi_host_if_top.vvp "${RTL_FILES[@]}"
echo "Elaboration OK: nce_axi_host_if_top"
echo "===== All host-interface integration checks completed ====="
