# DFT / CDC / EM assessment and hold-repair status

Evidence only. Status words: PROVEN / BLOCKED / NOT STARTED / YOUR CALL.
No percentages. This document is an assessment, not signoff.

## DFT — NOT STARTED
- Code search on main: no scan chain, BIST, JTAG, or test-access RTL.
  "scan" hits are testbench $fscanf only. Programme documents state
  DFT (scan, BIST, test access for packaged parts) is undefined.
- Consequence: a packaged lot of five without a test strategy cannot
  localise failures or demonstrate the 4-of-5 first-pass yield target.
- Evidence that closes it: DFT architecture decision (scan vs BIST vs
  functional-only with boundary access), test pins allocated in the
  24-32 pad bridge budget, ATPG/coverage report on the integrated
  netlist, packaged-part test plan.
- YOUR CALL: boundary-scan / test-access pins in the pad budget, and
  coverage target. Architecture is [TBD] until then.

## CDC / RDC — BLOCKED (partial evidence only)
- PROVEN: reset is async-assert / sync-deassert through a two-flop
  synchronizer in the standalone top; downstream only control/valid/
  state flops carry async reset.
- PROVEN (block level): lane CDC FIFO `rtl/link/lr_lane_cdc_fifo.sv`
  (Gray pointers, 2-flop synchronizers, sticky overflow/underflow)
  simulation PASS, 65 checks / 64 words in order across unrelated
  clocks, lint clean (2026-12-16). Block evidence only; it is not
  integrated into a top and is not a CDC signoff.
- NOT STARTED: no CDC/RDC report exists. Host, core, bridge serial,
  and lane clock domains are not yet integrated, so crossings cannot
  be enumerated yet. Clocking/CDC plan is a checklist item only.
- Evidence that closes it: clock-domain map for the integrated chip,
  CDC/RDC tool report with every crossing dispositioned (synchronizer,
  handshake, or false path with justification), reset sequencing
  simulated across domains.

## EM / IR — BLOCKED (core IR only)
- PROVEN: standalone core IR drop worst 0.228 mV at lever R (0.160 mV at lever Q, retired).
- NOT STARTED: no electromigration / current-density signoff at core
  or chip level. Power budget is placeholder: host core, SRAM, bridge
  IO, PHY, laser, and thermal tuning allocations do not exist yet, so
  pad power counts and rail sizing cannot be evidenced.
- Evidence that closes it: power budget with named allocations,
  chip-level IR-drop and current-density reports against process
  limits, pad/rail counts derived from that budget.

## Hold repair — PROVEN for standalone top (boundary registering, lever R)
- Current lever R (full flow 2026-12-16, run holdR_bndreg): AXI
  payload inputs boundary-registered on the falling clock edge in
  the standalone top; VALID/READY direct rising-edge, no handshake
  cycle added, payload stable by the falling edge, clk_i duty
  cycle near 50%. Signoff SDC unchanged at 0.5 ns min input delay;
  PnR-only override stays -1.1 ns. Hold worst +0.0873 ns nom_ff,
  0 violations at all 9 corners. Setup worst +6.3100 ns max_ss.
  Slew 0, cap 0, antenna 0/0, detailed-route violations 0,
  Magic/KLayout DRC 0, XOR 0, LVS 0, IR 0.228 mV, power 26.81 mW,
  GDS produced. Full 9-corner table:
  docs/fab_ready/SIGNOFF_CORNER_TABLE.md; machine-readable:
  scripts/signoff/example_metrics_leverr.json.
- Retired, do not cite as current: lever Q hold -0.3506 ns max_tt
  / -0.1467 ns max_ss, 375 input-port violations, negative in
  6 corners (PnR-only -1.1 ns, RTL unchanged, lever saturating);
  lever P -0.3700 / -0.1848 ns; Iteration N -0.6652 ns max_ss;
  phasec4 -0.085 ns hold / +4.211 ns setup.
- No waiver was used or is approved. Hold closure is structural
  evidence, not a waiver or an SDC weakening.
- Scope limit: proven for the standalone int8 top at 40 ns with
  the boundary-register interface contract above. The integrated
  chip (host/bridge/PHY/photonics domains) still needs its own
  CDC/RDC and timing evidence; see CDC section.

## Not claimed
No DFT, CDC, or EM signoff; standalone-top hold is proven above. Full photonic accelerator is not
fab-ready.
