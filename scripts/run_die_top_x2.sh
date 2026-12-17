#!/usr/bin/env bash
# Two-instance product die checks (not fab-ready).
# 1) tb_nce_die_top_x2: identical nce_die_top instantiated twice, host
#    role + target role, ideal link loopback between them.
# 2) Verilator lint on nce_die_top (SKIP_LINT_SYNTH=1 skips it, same
#    convention as scripts/run_axi_int8_top.sh).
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
    rtl/top/nce_axi_host_if_top.sv
    rtl/link/nce_tfln_serializer.sv
    rtl/link/nce_tfln_deserializer.sv
    rtl/link/nce_tfln_link_initiator.sv
    rtl/link/nce_tfln_link_target.sv
    rtl/top/nce_die_top.sv
)

echo "===== Icarus compilation: product die top x2 ====="
iverilog -g2012 -Wall -s tb_nce_die_top_x2 \
    -o build/tb_nce_die_top_x2.vvp \
    "${RTL_FILES[@]}" tb/integration/tb_nce_die_top_x2.sv

echo "===== Product die top x2 simulation (ideal link loopback) ====="
vvp build/tb_nce_die_top_x2.vvp | tee reports/tb_nce_die_top_x2.log
grep -q "^PASS tb_nce_die_top_x2" reports/tb_nce_die_top_x2.log
! grep -q "^FAIL" reports/tb_nce_die_top_x2.log

if [ "${SKIP_LINT_SYNTH:-0}" = "1" ]; then
    echo "===== Skipping Verilator (SKIP_LINT_SYNTH=1) ====="
else
    echo "===== Verilator lint: product die top ====="
    verilator --lint-only --timing -Wall -Wno-fatal -Wno-PINCONNECTEMPTY \
        --top-module nce_die_top "${RTL_FILES[@]}" \
        2>&1 | tee reports/verilator_nce_die_top.log
fi

echo "===== Product die top x2 checks completed ====="
