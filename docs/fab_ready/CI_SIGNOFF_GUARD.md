# CI signoff guard

**Status: draft, for review. Nothing here upgrades any readiness claim.
The full photonic accelerator is NOT fab-ready**
(`FAB_READY_PROGRAMME.md`, gap G-08).

Workflow: `.github/workflows/signoff-guard.yml`
Runs on: every pull request, pushes to `main`, and manual dispatch.
Existing workflows (`test`, `gds`, `docs`, Pages) are untouched.

## Why this exists

The standalone int8 die (phasec4) has a produced GDS, setup timing closed
at 25 MHz on all reported corners (worst +4.211 ns, max_ss), DRC 0 and
LVS match — and it is still **not full signoff**: I/O hold worst
−0.085 ns, 5,987 slew violations (max_ss), antenna 1 net / 1 pin, cap
violations present but uncounted, and no pad ring / ESD / seal ring.
A checklist that passed that metrics file would be a false PASS, and a
false PASS is how a bounded claim quietly becomes an overstated one.
This workflow makes that failure mode break the build instead.

## Jobs

### 1. `signoff-checklist-guard` — phasec4 must FAIL

- Compiles `scripts/signoff/signoff_checklist.py` (Python stdlib only).
- Runs it on `scripts/signoff/example_metrics_phasec4.json` and requires:
  exit code exactly `1`, `OVERALL: NOT FAB-READY`, and `[FAIL]` lines for
  hold, slew, antenna, cap, pad ring, ESD and seal ring — while setup
  still `[PASS]`es. Exit `0` fails CI with a `FALSE PASS` error; exit `2`
  (bad input) also fails.
- Runs a synthetic complete-evidence fixture (generated in CI, labelled
  synthetic, not a design and not evidence) and requires exit `0` /
  `ALL CHECKED GATES PASS`, proving the script is not stuck on FAIL.
- Runs the same fixture with evidence removed (`cap_violations` and
  `pad_ring_present` set to null) and requires FAIL: missing evidence is
  a failure, never a silent skip.
- Gates any real run metrics committed as
  `scripts/signoff/metrics_*.json`: each must pass every checked gate.
  `example_*.json` is the known-failing example above. No `metrics_*.json`
  exists yet; committing one is how a future signoff claim gets gated,
  and it should land with its archive manifest (programme G-09).

### 2. `host-interface-sim`

- Fails if `rtl/host_if/lr_host_if_skeleton.v` or
  `tb/host_if/tb_lr_host_if_skeleton.v` is missing — no silent skip.
- Compiles with Icarus Verilog (`-g2012 -Wall`) and runs the testbench.
  The testbench ends with `$finish`, so `vvp` exits 0 even on failure;
  the workflow therefore gates on the output: a
  `PASS tb_lr_host_if_skeleton: N checks, 0 errors` line is required and
  any `FAIL` line fails the job.
- This proves the host-interface **skeleton** behaves as its testbench
  expects. It is not integration with the accelerator datapath, SerDes,
  PCIe or photonics, and it is not a fab-ready claim.

### 3. `rtl-lint`

- Verilator `--lint-only -Wall` on `rtl/host_if/lr_host_if_skeleton.v`.
  Benign skeleton warnings stay visible in the log (`-Wno-fatal`); the
  serious classes fail the job: WIDTH, CASEINCOMPLETE, CASEX, LATCH,
  MULTIDRIVEN, BLKSEQ, COMBDLY, UNOPTFLAT, PINMISSING, and any `%Error`.
  Tighten to plain `-Wall` (warnings fatal) once the skeleton is
  integrated and any remaining waivers are recorded in writing
  (programme G-08 gate 3).
- Icarus compile check (`-tnull -Wall`) over RTL + testbench.
- Scope is the host-interface RTL. The Tiny Tapeout tile RTL in `src/`
  remains covered by the existing `test` / `gds` workflows; this job does
  not claim whole-repo lint.

## Run it locally

```bash
python3 scripts/signoff/signoff_checklist.py \
  scripts/signoff/example_metrics_phasec4.json
echo "exit=$?"   # expect 1, OVERALL: NOT FAB-READY (8 gates failed/missing)

iverilog -g2012 -Wall -s tb_lr_host_if_skeleton -o /tmp/tb_host_if.vvp \
  rtl/host_if/lr_host_if_skeleton.v tb/host_if/tb_lr_host_if_skeleton.v
vvp /tmp/tb_host_if.vvp   # expect: PASS tb_lr_host_if_skeleton: N checks, 0 errors

verilator --lint-only -Wall --top-module lr_host_if_skeleton \
  rtl/host_if/lr_host_if_skeleton.v
```

Verified locally 14 Dec 2026 (VM, Python 3.12, stdlib only): the phasec4
example exits `1` with 8 failed/missing gates (hold, antenna nets,
antenna pins, slew, cap, pad ring, ESD, seal ring) and setup/DRC/LVS/IR/
power passing. Icarus/Verilator were not installed in that VM, so the sim
and lint jobs are verified by their first CI run on the draft PR, not
locally — check the Actions log before merging.

## If the workflow file cannot be pushed by automation

GitHub Apps often lack the `workflows` permission, so a bot push that
adds `.github/workflows/signoff-guard.yml` can be rejected even when
other files in the same PR push fine. If that happens, the exact file is
in this PR branch / delivered alongside it, and the human step is:

1. Open the repository on GitHub → **Actions** tab → **New workflow** →
   **set up a workflow yourself**.
2. Name the file `signoff-guard.yml`, paste the exact contents, and
   commit it to the `feat/ci-signoff-guard` branch (or to `main` only if
   the project lead decides to merge).
3. Confirm the `signoff-guard` run appears on the PR and all three jobs
   pass before merging. A green run on the phasec4 guard means the
   checklist correctly reported NOT FAB-READY — not that the design is
   ready.

## What this does not do

- It does not run hardening, STA, DRC or LVS; it gates the metrics those
  runs report. A metrics file with invented numbers would pass — which
  is why metrics files must arrive with archived reports and hashes
  (G-09) and human review.
- It does not cover SerDes/PHY, photonics, packaging or test. Those
  gates live in `FAB_READY_PROGRAMME.md` G-04/G-05/G-06 and the partner
  enquiry packs in `docs/fab_ready/partner_packs/`.
