# Phase 5 — Packaging and fibre attach: preparation slice

**Prepare only. NOT FAB-READY.** No packaging/fibre-attach partner is
selected or engaged, no package design exists, no dies have been
packaged, and no yield has been measured. This document prepares
steps 22–24 of the fab-ready programme so execution can start as soon
as the project lead takes the decisions in §6. It asserts no partner
capability, cost, schedule, or yield figure — those come only from
written partner replies.

Programme mapping: gap G-06 (packaging/fibre attach), with inputs from
G-02 (pad ring/ESD/seal), G-04 (SerDes/PHY), G-05 (photonics),
G-08 (verification/DFT), G-10 (power/clocking/spec); decisions D-03
(partner profile/selection) and D-05 (budget/engagement).

## 1. Objective and yield gate (step 24, defined first)

- Lot of **five packaged end-to-end optical links**.
- Yield gate: **at least 4 of 5 links pass the same acceptance test
  on first build** (first-pass yield ≥ 80%).
- The acceptance test must be written, versioned, and agreed with the
  partner **before dies arrive**; a yield number against criteria
  written after the build is not evidence.
- "First-pass" means: no rework after first assembly attempt counts
  toward the 4; reworked units are recorded separately with the
  failure mode and rework step named.
- Every link gets a traceability record: die IDs (photonic and
  electronic), assembly date/flow revision, fibre-attach parameters,
  test raw data with hashes, pass/fail per criterion.

## 2. Inputs: known / target / TBD

Do not present TBD as known to any candidate.

| Input | State |
|---|---|
| Objective | Lot of five; ≥4-of-5 first-pass against pre-written criteria |
| Photonic dies | Thin-film lithium niobate / PPLN route via foundry partner under NDA; stock dies first (bare, no fibres), custom MPW targeted 21 Mar 2027 — target, not confirmed |
| Product die target | 3 × 8 mm target; final size follows floorplan + PHY choice |
| Carrier | PCIe Gen5 x16 card; package footprint is an input to carrier layout, not yet frozen |
| Pad/bump technology (wirebond vs flip-chip) | **TBD** — drives package technology; partner input sought |
| Pin/bump map | **TBD** — controlled document once pad strategy is decided (G-02) |
| Optical I/O: edge vs grating, fibre count, pitch | **TBD** — jointly with photonics (G-05); fibre count follows lane tier |
| Electrical interface / driver | **TBD** — SerDes/PHY make-vs-license open (G-04) |
| Thermal envelope | **TBD** — product power budget does not exist yet (G-10) |
| Test access / known-good-die strategy | **TBD** — define with partner so 4-of-5 is measurable (G-08) |
| Digital die status | Standalone int8 die: GDS produced, 25 MHz setup closes all corners, slew/cap/antenna 0, DRC/LVS clean; input-port hold disposition and pad ring open. Capability evidence only — not the product die |

## 3. Step 22 — partner selection, ready to execute

1. Agree the partner profile (D-03 gate 1): must-have fibre-attach
   method match to the optical I/O decision, die-attach options,
   test capability, lot-size willingness (five units), NDA/SOW terms.
2. Build a candidate longlist from verified sources only; identity and
   contact verified, never guessed. No candidate is named in this
   repository.
3. Send the enquiry pack (`PACKAGING_ENQUIRY_PACK_DRAFT.md`, unsent)
   only to recipients the project lead approves, with the §2 table
   as the only pre-NDA technical content.
4. Score written replies in the comparison table (§5); blanks stay
   blank. No figure enters the table unless a partner quoted it.
5. Select and engage under NDA with a written statement of work:
   package design, assembly flow, fibre attach, test, yield criteria,
   cost and schedule as quoted.

## 4. Step 23 — package design and assembly flow checklist

To be completed with the selected partner; each item is an exit
artefact, not an assumption:

- [ ] Package stack-up reviewed as one system: pin/bump map, optical
      I/O geometry, carrier footprint, keep-outs, fibre bend radius
      and strain relief.
- [ ] Die-attach process defined (wirebond/flip-chip/other) with
      alignment tolerances and inspection points.
- [ ] Fibre-attach process defined: alignment approach, attach-loss
      budget per interface, cure/fixation, reworkability limits.
- [ ] Thermal path defined against a stated power map; lid/heat
      spreader decision recorded.
- [ ] Bare-die handling: facet protection, ESD, cleanliness, incoming
      inspection, per-die traceability.
- [ ] Known-good-die screening before photonic dies are committed to
      assembly; owner of that test named in the SOW.
- [ ] Assembly flow step list with the last point at which a failing
      link can be reworked vs scrapped.
- [ ] Acceptance test procedure (§1) signed off before dies arrive,
      including optical (insertion loss, extinction, eye/BER with
      stated driver/receiver), electrical continuity/functional, and
      any screening/burn-in.
- [ ] Long-lead items and dependencies named with quoted schedule.

## 5. Candidate comparison table (fill from written replies only)

| Criterion | Candidate A | Candidate B | Candidate C |
|---|---|---|---|
| Fibre-attach capability + attach-loss distribution evidence | | | |
| Die-attach match to pad/bump decision | | | |
| Comparable packaged-lot evidence / references | | | |
| Test + known-good-die approach | | | |
| Yield definition vs 4-of-5 target | | | |
| Schedule to five tested links (as quoted) | | | |
| Cost: NRE + per-unit + test (as quoted) | | | |
| Inputs required / blockers named | | | |
| Terms: NDA, SOW, confidentiality | | | |

## 6. Decisions needed from the project lead

1. Partner profile approval (D-03 gate 1) and candidate longlist
   scope — before any enquiry is sent.
2. Enquiry recipients and attachments, per recipient.
3. Pad/bump strategy (G-02) — wirebond vs flip-chip bounds the
   package technology candidates can offer.
4. Optical I/O geometry (edge vs grating, fibre count/pitch) with
   photonics (G-05), and lane tier with SerDes/PHY (G-04).
5. Budget envelope shape for NRE + lot of five (D-05); no spend
   without explicit approval.
6. Acceptance-test ownership: in-house bench vs partner test, and
   who signs the 4-of-5 gate.

## 7. Prep vs exit scoring

- Step 22 partner selection: ~35% prep (enquiry pack, profile and
  scoring ready), 0% exit (no profile agreed, no candidate
  approached, no partner engaged).
- Step 23 package design / lot of five: ~15% prep (checklist and
  input table ready), 0% exit (no design, no assembly).
- Step 24 yield gate: ~30% prep (gate and traceability defined),
  0% exit (nothing built or measured).
- **Phase 5 overall: ~25% preparation, 0% exit.** G-06 closes only
  when a partner is engaged under NDA/SOW, the package design is
  reviewed as one stack-up, and five links are built and tested
  against the pre-written acceptance criteria.
