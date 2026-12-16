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
- NOT STARTED: no CDC/RDC report exists. Host, core, bridge serial,
  and lane clock domains are not yet integrated, so crossings cannot
  be enumerated yet. Clocking/CDC plan is a checklist item only.
- Evidence that closes it: clock-domain map for the integrated chip,
  CDC/RDC tool report with every crossing dispositioned (synchronizer,
  handshake, or false path with justification), reset sequencing
  simulated across domains.

## EM / IR — BLOCKED (core IR only)
- PROVEN: standalone core IR drop worst 0.161 mV at Iteration N.
- NOT STARTED: no electromigration / current-density signoff at core
  or chip level. Power budget is placeholder: host core, SRAM, bridge
  IO, PHY, laser, and thermal tuning allocations do not exist yet, so
  pad power counts and rail sizing cannot be evidenced.
- Evidence that closes it: power budget with named allocations,
  chip-level IR-drop and current-density reports against process
  limits, pad/rail counts derived from that budget.

## Hold repair — BLOCKED, repair run not reported
- Current merged Iteration N: hold worst -0.6652 ns max_ss,
  input-port only, register-to-register 0 violations all 9 corners.
  Setup worst +4.6922 ns max_ss. Slew 0, cap 0, antenna 0/0,
  DRC/LVS/XOR 0. Not full signoff.
- Superseded phasec4 figures (-0.085 ns hold, +4.211 ns setup) must
  not be cited.
- No hold-repair run has reported since Iteration N. A waiver draft
  exists locally with an integration constraint (earliest input change
  >= 1.40 ns after launching edge, checker stays red, expires at
  wrapper integration) but it is NOT approved.
- Decision on record: no waiver yet; waive only after repair evidence
  reports, with a named risk owner.
- Evidence that closes it, either: (a) repair run reporting input-port
  hold >= 0 at all corners with setup/slew/cap/antenna gates held, or
  (b) signed waiver with named risk owner and integration constraint
  committed, checker remaining red.

## Not claimed
No DFT, CDC, EM, or hold signoff. Full photonic accelerator is not
fab-ready.
