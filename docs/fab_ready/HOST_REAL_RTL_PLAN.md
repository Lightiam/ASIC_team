# Host Interface vs Real RTL — Gate G1 Plan + Findings (Dec 15, 2026)

**Status:** draft PR, not merged. Simulated on the primary EDA host:
**PASS, 252 checks** (168 real frontend/router/CSR/command checks in
`tb_nce_axi_host_if_top`, 56 router/host integration regression checks,
28 skeleton regression checks). Nothing here claims fab readiness.

## What the mock TB could not see (evidence-led findings)

The merged `tb_lr_host_if_integration` (56 checks PASS on Mac) mocks the
frontend backend interface and CSR backend. Reading the real RTL
(`nce_axi4lite_frontend`, `nce_axi_csr_backend`,
`nce_int8_command_decoder/core`, `nce_int8_register_mac_core`,
`nce_int8_mac_lane`, `nce_fp32_accumulator`) found:

1. **G4 resolved negatively — busy must be a counter.** Executes overlap:
   operand stage (refill-on-drain) → MAC lane stage → FP32 pipe = up to 3
   in flight; a COMMAND AXI write completes at `execute_issue`, cycles
   before `accumulator_update`. The merged 1-bit `busy_q` drops on the
   first update while later executes are in flight (early done IRQ), and
   a register/accumulator clear while busy flushes every stage so no
   update ever arrives — **busy sticks at 1 until reset**. Fix:
   8-bit in-flight counter, clear-forced to 0, done only on last update.
2. **Router aliasing.** Top-nibble-only decode aliased every register
   every 4 KB across each 256 MB region (`0x1000_1028` → IRQ_STATUS,
   `0x2000_1000` → DMA ch0). Fix: exact 4 KB windows
   (`addr[27:12]==0`), everything else SLVERR.
3. **DMA validation gaps.** Unaligned SRC/DST ran (spec says aligned);
   re-START of a pending/active channel was silently ignored. Fix: both set error sticky + IRQ bit 3, no state change.
4. **Soft-reset race.** The DMA FSM `case` sits after the MMIO write
   block in the same `always`, so same-cycle FSM NBA assignments could
   override soft-reset clears and resurrect a channel. Fix:
   `soft_reset_req` guard around accel events + FSM.
5. **HAL blindness (G3).** `gen_regs.py` parses only the CSR backend;
   host/DMA/peripheral registers were invisible to software and the
   generated header claimed "spans 0x000..0x138, no paged windows",
   false for `nce_axi_host_if_top`. Fix: optional host-RTL
   argument; CSR-only output verified byte-identical to main header;
   with host RTL it emits `NCE_HOST_*` region/register defines parsed
   from `lr_host_if_integrated.v`.
6. **Address-map consequence (decision, not silently changed).** Host
   registers decode only at `0x1000_0028..`, DMA at `0x2000_0000`,
   peripherals at `0x3000_0000`; legacy `0x028` is SLVERR. The
   integrator must map a ≥768 MB AXI window (PCIe BAR implication) or
   the host space is unreachable. Options for the design owner: (a) keep region map
   (spec as merged), (b) also decode host regs in the legacy window at
   `0x028..0x038` and compact DMA/peripherals, (c) defer to carrier
   design. The TB asserts today's behaviour and labels it
   D-legacy so the decision is explicit.
7. **`cpu_stall_o` does not stall the AXI host.** AXI transactions are
   accepted during DMA (polling works — desirable), contradicting the
   Phase 1 spec's "CSR access during DMA excluded by construction".
   That sentence is true only for a future on-chip core held by
   `cpu_stall_o`. Spec text needs the correction; DMA register
   reprogramming mid-transfer is possible via AXI and must stay safe
   (cur_* are latched at channel activation; SRC/DST/LEN writes during
   pending change what activates — software contract or RTL lock is a
   decision).
8. **DMA memory-port contract was implicit.** The TB documents:
   `rsp_valid` no earlier than the cycle after the req handshake;
   outstanding response across soft reset is dropped; `mem_req_valid`
   drops in WAIT states so the adapter must remember the request.

## Slice in this PR

| File | Change |
|---|---|
| `tb/host_if/tb_nce_axi_host_if_top.sv` | **New real-RTL AXI TB** (~110 checks): identity/alias, decode boundaries + alias probes, host regs, real operand load + DOT4 → done/IRQ/accumulators, 3-command burst (busy held, exactly one done pulse), rejected command SLVERR + error IRQ, clear-while-busy (busy not stuck), DMA copy/zero-len/unaligned/mem-error/soft-reset-mid-DMA, simultaneous AXI R+W, B backpressure, dividers. Bounded tasks (no infinite waits). |
| `rtl/top/nce_axi_host_if_top.sv` | Busy counter + clear flush (finding 1). |
| `rtl/host_if/lr_axi_backend_router.v` | Exact-window decode (finding 2). |
| `rtl/host_if/lr_host_if_integrated.v` | DMA validation + soft-reset priority (findings 3–4). |
| `scripts/run_host_real_rtl.sh` | Real TB + mock regression + skeleton + Verilator/Yosys (`SKIP_LINT_SYNTH=1` convention). |
| `sw/hal/tools/gen_regs.py` + generated `nce_regs.h` | Host-space generation (finding 5); regenerated header included in this PR. |
| `checks/check_interfaces.py` | VM-runnable static port cross-check (PASS Dec 15: 5 instantiations, 171 connections, 0 unknown/unconnected inputs). Not a substitute for elaboration. |
| `tb/host_if/tb_lr_host_if_integration.v` | Unchanged copy for regression; fixes must keep its 56 checks green. |

## Run on the primary EDA host — exact commands

```bash
# in a checkout of this repository
bash scripts/run_host_real_rtl.sh
# simulation-only (no verilator/yosys):
SKIP_LINT_SYNTH=1 bash scripts/run_host_real_rtl.sh
# expect: PASS tb_nce_axi_host_if_top: <N> checks, 0 errors
#         PASS tb_lr_host_if_integration: 56 checks, 0 errors
#         PASS tb_lr_host_if_skeleton: 28 checks, 0 errors
```

Known TB risks to watch on first run: the burst busy check is
timing-sensitive by construction (labelled in TB; re-time, don't
delete, if it reads drained), and hierarchical `dut.accel_done_pulse`
monitoring. Any failure is evidence to fix RTL/TB, not to weaken checks.

## Gates G1–G6 assessment (Dec 15)

- **G1 real-RTL TB:** **PASS** on the primary EDA host, 252 checks
  (168 real-RTL + 56 integration + 28 skeleton). Static interface check
  PASS. Lint/synth evidence still to archive.
- **G2 CI:** still open. `test.yaml` on main runs only Tiny Tapeout
  cocotb (verified Dec 15). Snippet below; workflow-file write
  likely needs a manual paste by the repository owner (GitHub App permission, PR #14).
- **G3 HAL:** generator extension and run in VM; repo header
  regeneration + HAL smoke test still to do in the PR.
- **G4 busy semantics:** **resolved by RTL reading** (finding 1) with
  counter fix; needs G1 sim evidence (burst + clear checks).
- **G5 decisions:** D1 RV32I vs carrier, D2 burst/PCIe DMA, D3 SRAM
  window, D5 peripherals on-die, D6 descriptor chains, D7 IRQ delivery
  all still design-owner decisions; plus new D-legacy address-map/window-size decision
  (finding 6) and DMA-reprogramming contract (finding 7).
- **G6 hardening:** no synth/timing/area for `nce_axi_host_if_top`
  exists; int8 die results (incl. iteration K screening) do not cover
  this top. Router is combinational in the CSR path — timing must be
  closed as its own top after G1.

## CI snippet for the repository owner to paste (G2; G1 now passes)

Add to `.github/workflows/test.yaml` as a second job (iverilog already
installed by the existing job's pattern):

```yaml
  rtl-regressions:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v6
        with: { submodules: recursive }
      - name: Install iverilog
        run: sudo apt-get update && sudo apt-get install -y iverilog
      - name: Host-interface real-RTL + AXI regressions
        env: { SKIP_LINT_SYNTH: "1" }
        run: |
          bash scripts/run_host_real_rtl.sh
          bash scripts/run_axi_int8_top.sh
          bash scripts/run_axi4lite_frontend.sh
          bash scripts/run_axi_csr_backend.sh
          bash scripts/run_host_if.sh
```

(All five script names verified present on main Dec 15. The workflow
file cannot be written by the GitHub App used for this PR — it lacks
workflows permission — so this job must be pasted by the repository
owner; until then CI does not run these regressions.)
