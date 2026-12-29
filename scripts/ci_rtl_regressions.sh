#!/usr/bin/env bash
# RTL regression runner shared by CI (.github/workflows/test.yaml,
# job rtl-regressions) and local runs on the EDA host.
#
# Failure convention (verified per script, Dec 2026): every script
# listed below runs under `set -euo pipefail`, greps its own log for
# the testbench PASS line and rejects any FAIL line, so the script's
# exit code is the authoritative verdict -- the same discipline the
# Tiny Tapeout job in test.yaml applies to cocotb's results.xml.
# This runner therefore trusts exit codes only, and additionally
# requires the PASS line in the captured log before calling a
# testbench green.
#
# SKIP_LINT_SYNTH=1 is exported for every script: it is the scripts'
# own documented switch to skip their Verilator/Yosys stages, so this
# job stays an Icarus-only simulation regression (minutes, not a
# full-flow run). Lint/synthesis evidence is produced by the flow
# runs, not by this job.
#
# Testbenches are added to TESTBENCHES only after their runtime and
# failure convention have been measured locally. One entry per line:
#   <script-path>|<testbench-name>|<pass-line-regex>
#
# Widening record (2026-12-28, measured with Icarus 12 locally):
#   run_pad_bridge.sh            PASS 13 checks,  <1 s, exit-code
#                                convention with PASS/FAIL greps.
#   run_host_if.sh               PASS 28 checks,  <1 s, same.
#   run_host_if_integration.sh   PASS 56 checks,  <1 s, same.
#   run_axi_int8_top.sh          PASS 66 checks,  <1 s; convention
#                                differs -- the script greps nothing
#                                itself and relies on set -e/pipefail
#                                plus the testbench $fatal, so this
#                                runner additionally requires its
#                                PASS line in the script's log.
#   run_nce_complete_design_regression.sh is deliberately NOT in
#   this job: it runs ~82 suites with per-suite timeouts of
#   420/900/1800 s by its own configuration -- a nightly-scale
#   regression, not a per-push one. It stays a host-run suite.
set -uo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${PROJECT_ROOT}"
export SKIP_LINT_SYNTH=1
mkdir -p reports

TESTBENCHES=(
    "scripts/run_bridge_endpoint.sh|tb_lr_bridge_endpoint|^PASS tb_lr_bridge_endpoint:"
    "scripts/run_die_top_x2.sh|tb_nce_die_top_x2|^PASS tb_nce_die_top_x2"
    "scripts/run_pad_bridge.sh|tb_lr_pad_bridge|^PASS tb_lr_pad_bridge:"
    "scripts/run_host_if.sh|tb_lr_host_if_skeleton|^PASS tb_lr_host_if_skeleton:"
    "scripts/run_host_if_integration.sh|tb_lr_host_if_integration|^PASS tb_lr_host_if_integration"
    "scripts/run_axi_int8_top.sh|tb_nce_axi_int8_top|^PASS: nce_axi_int8_top passed all"
)

# Optional subset: RTL_REGRESSION_ONLY="tb_lr_bridge_endpoint,..."
ONLY="${RTL_REGRESSION_ONLY:-}"

overall=0
for entry in "${TESTBENCHES[@]}"; do
    script="${entry%%|*}"
    rest="${entry#*|}"
    name="${rest%%|*}"
    pass_re="${rest#*|}"
    if [ -n "${ONLY}" ] && [[ ",${ONLY}," != *",${name},"* ]]; then
        echo "SKIP ${name} (not in RTL_REGRESSION_ONLY)"
        continue
    fi
    log="reports/ci_${name}.log"
    echo "===== ${name}: ${script} ====="
    if bash "${script}" > "${log}" 2>&1 && grep -q "${pass_re}" "${log}"; then
        echo "PASS ${name}"
    else
        echo "FAIL ${name} (see ${log})"
        tail -20 "${log}" || true
        overall=1
    fi
done
if [ "${overall}" -eq 0 ]; then
    echo "rtl-regressions: all selected testbenches PASS"
else
    echo "rtl-regressions: FAILURES present"
fi
exit "${overall}"
