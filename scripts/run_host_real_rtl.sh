#!/usr/bin/env bash
# Gate G1: real-RTL host-interface integration checks (not fab-ready).
# 1) tb_nce_axi_host_if_top: AXI transactions through the REAL frontend,
#    router, CSR backend and command core/datapath (only DMA memory mocked).
# 2) tb_lr_host_if_integration regression (router+host_if, mock backend).
# 3) tb_lr_host_if_skeleton regression (28 checks).
# 4) Verilator lint + Yosys synth check on nce_axi_host_if_top
#    (SKIP_LINT_SYNTH=1 for simulation-only CI, same convention as
#    scripts/run_axi_int8_top.sh).
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${PROJECT_ROOT}"
mkdir -p build reports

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

echo "===== Real-RTL AXI host-interface TB (gate G1) ====="
iverilog -g2012 -Wall -s tb_nce_axi_host_if_top \
    -o build/tb_nce_axi_host_if_top.vvp \
    "${RTL_FILES[@]}" tb/host_if/tb_nce_axi_host_if_top.sv
vvp build/tb_nce_axi_host_if_top.vvp | tee reports/tb_nce_axi_host_if_top.log
grep -q "^PASS tb_nce_axi_host_if_top:" reports/tb_nce_axi_host_if_top.log
! grep -q "^FAIL" reports/tb_nce_axi_host_if_top.log

echo "===== Router + host_if mock-backend regression ====="
iverilog -g2012 -Wall -s tb_lr_host_if_integration \
    -o build/tb_lr_host_if_integration.vvp \
    rtl/host_if/lr_host_if_integrated.v \
    rtl/host_if/lr_axi_backend_router.v \
    tb/host_if/tb_lr_host_if_integration.v
vvp build/tb_lr_host_if_integration.vvp | tee reports/tb_lr_host_if_integration.log
grep -q "^PASS tb_lr_host_if_integration" reports/tb_lr_host_if_integration.log
! grep -q "^FAIL" reports/tb_lr_host_if_integration.log

echo "===== Skeleton regression ====="
iverilog -g2012 -Wall -s tb_lr_host_if_skeleton \
    -o build/tb_lr_host_if_skeleton.vvp \
    rtl/host_if/lr_host_if_skeleton.v \
    tb/host_if/tb_lr_host_if_skeleton.v
vvp build/tb_lr_host_if_skeleton.vvp | tee reports/tb_lr_host_if_skeleton.log
grep -q "^PASS tb_lr_host_if_skeleton" reports/tb_lr_host_if_skeleton.log
! grep -q "^FAIL" reports/tb_lr_host_if_skeleton.log

if [ "${SKIP_LINT_SYNTH:-0}" = "1" ]; then
    echo "===== Skipping Verilator/Yosys (SKIP_LINT_SYNTH=1) ====="
else
    echo "===== Verilator lint: nce_axi_host_if_top ====="
    verilator --lint-only --timing -Wall -Wno-fatal -Wno-PINCONNECTEMPTY \
        --top-module nce_axi_host_if_top "${RTL_FILES[@]}" \
        2>&1 | tee reports/verilator_nce_axi_host_if_top.log

    echo "===== Yosys synth check: nce_axi_host_if_top ====="
    yosys -q -p "
        read_verilog -sv ${RTL_FILES[*]};
        hierarchy -check -top nce_axi_host_if_top;
        proc; memory; opt; check -assert; stat;
    " | tee reports/yosys_nce_axi_host_if_top.log
fi
echo "===== All host real-RTL checks completed ====="
