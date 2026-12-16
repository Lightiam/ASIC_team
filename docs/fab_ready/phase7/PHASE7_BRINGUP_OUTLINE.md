# Phase 7 — Silicon bring-up: outline

**Outline only. NOT FAB-READY.** No product silicon exists. This
document outlines steps 28–30 so bench, test, and decision criteria
are defined before first silicon arrives, not improvised after.

## 1. Step 28 — first silicon test plan (write before tape-out)

- [ ] Bench definition: carrier, host system, optical source/
      receiver, measurement equipment, calibration procedure.
- [ ] Power-up sequence: rails, clocking, reset, host enumeration,
      register-level smoke tests before any datapath test.
- [ ] Digital functional tests reusing the pre-silicon regression
      vectors; pass criteria identical to simulation expectations.
- [ ] Host/DMA/IRQ tests through the production driver surface.
- [ ] Lane tests: loopback, eye/BER vs the Phase 3 measured
      criteria, FEC error counters.
- [ ] Photonic tests: bias/thermal control loops, insertion loss,
      extinction, large-signal eye/BER end to end.
- [ ] Package/link acceptance: same written acceptance test as the
      Phase 5 lot-of-five gate; per-unit traceability records.
- [ ] Safety/handling: ESD, fibre handling, thermal limits, abort
      criteria for out-of-spec units.

## 2. Step 29 — measured results, errata, respin decision

- Results recorded against spec line by line: measured, simulated,
  and target values in separate columns; no column is relabelled.
- Errata log: symptom, reproduction, root cause status, workaround,
  severity. Open errata block any fab-ready declaration unless
  waived in writing with a named risk owner.
- Respin decision criteria agreed in advance: which failures force
  a respin, which are firmware/driver-fixable, which are acceptable
  with documented limits. Decision signed by the project lead.

## 3. Step 30 — fab-ready declaration

Declared only when Phases 0–6 exit evidence is complete and archived
with hashes, first-silicon measured results meet spec (or signed
waivers cover every gap), and the lot-of-five yield gate has passed.
No earlier claim, in any document, pitch, or enquiry.

## 4. Decisions needed from the project lead

1. Bench route: in-house vs partner facility, and budget shape.
2. Acceptance criteria ownership and sign-off authority.
3. Respin budget contingency stance.

## 5. Prep vs exit scoring

Phase 7: ~20% preparation (this outline), 0% exit. No silicon, no
bench, no measured results.
