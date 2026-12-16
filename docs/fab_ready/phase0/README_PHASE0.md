# Phase 0 prep — decision briefs (Dec 14, 2026)

**Finish line locked by the project lead, Dec 14, 2026:** full photonic
accelerator, fab-ready, including SerDes/PHY and photonics. Nothing less.
**Decisions are the project lead's** (the CTO recommends on SerDes/host). These
briefs are evidence and options only — no decision is taken, implied, or
pre-filled in them. Nothing here has been sent or merged.

| Brief | Phase 0 step | Decision owner |
|---|---|---|
| `PRODUCT_SPEC_DRAFT.md` | 1. Lock product specification | the project lead signs |
| `SERDES_MAKE_VS_LICENSE_BRIEF.md` | 2. SerDes make-vs-license (D-01) | the project lead, on the CTO's recommendation |
| `PAD_STRATEGY_BRIEF.md` | 4. Pad strategy: full pad-out vs reduced-pin bridge | the project lead, on the CTO's recommendation |

Steps 3 (foundry lock), 5 (budget/the external advisor scope), 6 (repo discipline —
done Dec 14, maintain) are covered by the partner packs and programme, not
re-drafted here.

**Claim split, unchanged in every brief:** Tiny Tapeout
`tt_um_nce_neural_engine` submission-ready / standalone int8 die GDS
produced, 25 MHz setup closes all corners, DRC/LVS clean, hold/slew
residuals open — not full signoff / full photonic accelerator **NOT
fab-ready** (SerDes stub, no validated 400G PAM4, no pad ring/ESD/seal,
no packaging partner).

**No invented partner costs, terms, or dates.** Where money/schedule
matter, the brief names the quote that must be obtained. The only
commercial figures carried from the record: the external advisor $1,000/hr (no role
agreed) and the 21 Mar 2027 photonics foundry partner MPW slot as a *target*, unconfirmed.
Every other number is either cited evidence or labelled ASSUMPTION with
its arithmetic shown.

Sources: `~/workspace/your_files/the project_Full_Photonic_FabReady_StepByStep_Plan.md`,
`../FAB_READY_PROGRAMME.md`, `../SERDES_REQUIREMENTS.md`,
`../HOST_INTERFACE_SPEC.md`, `../partner_packs/`,
`~/workspace/proactivity/ResetTree_Result_Dec14_2026.md`.
