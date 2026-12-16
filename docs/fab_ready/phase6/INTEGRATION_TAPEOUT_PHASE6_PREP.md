# Phase 6 — Integration and tape-out readiness: preparation slice

**Prepare only. NOT FAB-READY.** No integrated product floorplan
exists, no tape-out readiness review has been held, and no foundry
submission package has been assembled. This document prepares steps
25–27 of the fab-ready programme. It asserts no partner capability,
cost, schedule, or performance figure.

Programme mapping: gaps G-01 (digital signoff), G-02 (pad/ESD/seal),
G-03 (host), G-04 (SerDes/PHY), G-05 (photonics), G-06 (packaging),
G-07 (carrier), G-08 (verification/DFT), G-09 (archival), G-10
(power/clocking/spec).

## 1. Entry conditions (all must hold before step 25 starts)

- [ ] Phase 0 decisions recorded: product spec, SerDes route,
      foundry lock, pad strategy, budget envelope.
- [ ] Phase 1 exit: integrated digital signoff set archived
      (setup/hold all corners or signed waiver, slew/cap/antenna,
      DRC/LVS, IR/EM, DFT/CDC), pad/ESD/seal implemented.
- [ ] Phase 2 exit: host interface merged with regressions in CI,
      firmware/driver surface defined, carrier architecture frozen.
- [ ] Phase 3 exit: measured lane performance, not simulation alone.
- [ ] Phase 4 exit: measured photonic device data; MPW variant
      chosen from data, not calendar.
- [ ] Phase 5 exit path: partner engaged, package/fibre-attach
      flow and acceptance test written before dies arrive.

Until every box is evidenced, Phase 6 is preparation only and any
integrated floorplan is exploratory, labelled as such.

## 2. Step 25 — integrated product floorplan checklist

- [ ] Single controlled top level: digital core, host interface,
      SerDes/PHY, photonic control (bias/thermal/monitor loops),
      pad ring/ESD/seal, clock/reset/power domains.
- [ ] Floorplan as one system: die size, PHY placement vs optical
      I/O geometry, fibre keep-outs, thermal map, carrier footprint.
- [ ] Clocking/CDC plan across host, core, and lane clock domains;
      reset sequencing documented and simulated.
- [ ] Power integrity: domain voltages, IR/EM analysis on the
      integrated floorplan, decoupling strategy.
- [ ] DFT: scan/BIST/memory test strategy, test access through the
      chosen pad strategy, known-good-die test definition.
- [ ] Full signoff rerun on the integrated design — standalone-die
      results do not carry over. Same gates, no weakened constraints;
      any waiver written, bounded, with a named risk owner and expiry.
- [ ] Verification closure: bit-exact regressions, host/DMA/IRQ
      contract tests, lane PCS/PMA verification, photonic control
      loop models vs measured device data.

## 3. Step 26 — tape-out readiness review

- Review pack assembled from archived evidence only: spec, signoff
  reports with hashes, measured PHY/photonic data, package flow,
  carrier status, open-risk register.
- Independent reviewer engaged under NDA; scope, deliverables, and
  fee agreed in writing before material is shared.
- Review output is a written go / no-go with conditions. The project
  lead signs the decision. A conditional go lists each condition,
  owner, and evidence required to close it.
- No submission date is committed before the review; foundry slot
  follows readiness, never the reverse.

## 4. Step 27 — submission package

- [ ] Final GDS + layer map, DRC/LVS/antenna reports, STA reports,
      all with SHA-256 hashes in a signed manifest.
- [ ] Foundry-required forms/checklists completed from the manifest,
      not from memory; two-person check before submission.
- [ ] Package/carrier orders aligned to the same revision; revision
      identity recorded across die, package, and carrier.
- [ ] Archive: source, constraints, tool versions, run scripts, and
      reports sufficient to reproduce the submission bit-for-bit.

## 5. Decisions needed from the project lead

1. Independent reviewer engagement (scope/fee) and timing relative
   to Phase 3/4 measured data.
2. Integrated die-size / power envelope targets (with Phase 0 spec).
3. Whether an exploratory integrated floorplan is authorised before
   all entry conditions hold, labelled non-signoff.
4. Budget envelope shape for review + submission (no spend without
   explicit approval).

## 6. Prep vs exit scoring

Phase 6: ~30% preparation, 0% exit. Checklists and entry conditions
are written; no integrated floorplan, review, or submission exists.
