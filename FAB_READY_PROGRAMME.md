# the project Full Photonic Accelerator — Fab-Ready Programme

**Date:** 17 December 2026 (supersedes 14 December 2026 version)
**Scope chosen by the project lead, 14 December 2026, product scope
confirmed 16 December 2026:** the dual-die photonic product end to end —
the identical product die instantiated twice around a photonic bridge,
on the product board — not only the Tiny Tapeout tile, not only the
standalone int8 die, and not only a serial-bridge lot of five (that lot
is a de-risk step, not the product). Gates close on artefacts, not on
dates or vendor commitments; no vendor sits on the critical path.
**Repository:** https://github.com/Lightiam/ASIC_team (public)
**Status: NOT fab-ready.** This document is the gap register, gate list, and
sequenced roadmap to get there. It does not upgrade any claim.

> **Claim discipline.** Three different things exist today and must never be
> blurred into one another, in this document or in any pitch, grant, partner
> pack, or customer conversation derived from it:
>
> 1. a submission-ready Tiny Tapeout tile;
> 2. a standalone int8 accelerator die, core-only hardening clean on all
>    9 corners (hold worst +0.0873 ns nom_ff, setup worst +6.3100 ns
>    max_ss, main `380e3d1`) — no pad ring / ESD / seal ring;
> 3. the product die top (`nce_die_top`, int8 core + link initiator/target
>    + host interface + role strap, same die twice), core-only hardening
>    clean on all 9 corners (dieA_core2: hold worst +0.0897 ns max_ff,
>    setup worst +4.1955 ns max_ss, main `35016f6`) — no pad ring / ESD /
>    seal band, no PHY, no photonics, no package;
> 4. the full dual-die photonic product, which is **not fab-ready**.
>
> A claim moves up only when its gate evidence (Section 3) is produced,
> archived with hashes (G-09), and signed off by the project lead. Progress on (1), (2) or (3)
> is evidence of engineering capability; it is not evidence that (4) can be
> fabricated, packaged, or sold.

---

## 1. Where things actually stand (17 Dec 2026)

| # | Artefact | Verified state | What it is **not** |
|---|---|---|---|
| 1 | Tiny Tapeout `tt_um_nce_neural_engine` | **Submission-ready.** INT8 DOT4, 3×2 tiles, SkyWater SKY130, 28.57 MHz / 35 ns. Main `gds` CI succeeded 13 Nov 2026 (precheck, gate-level test, `tt_submission` artifacts). Chip viewer live. | Not the full accelerator. The larger RTL is not in the Tiny Tapeout build; the SIMD8/regfile variant was 9–10× over the tile budget and was retired. |
| 2 | Standalone int8 accelerator die (`nce_axi_int8_top`, boundary-register run holdR_bndreg) | **Core-only hardening clean, GDS produced** (224 MB, sha256 `20f24c23…933bc8`, main `380e3d1`, corner table `docs/fab_ready/SIGNOFF_CORNER_TABLE.md`). AXI payload inputs boundary-registered on the falling edge; signoff SDC unchanged (0.5 ns min input delay, placeholder contract), PnR-only -1.1 ns override labelled in the PnR SDC. Post-route, 9 corners: hold worst **+0.0873 ns nom_ff, 0 violations**; setup worst **+6.3100 ns max_ss**; slew/cap/fanout/antenna/DRT/Magic+KLayout DRC/XOR/LVS all 0; IR worst 0.228 mV; power 26.81 mW (core only). Sim: AXI 66, frontend 1006, CSR 48 checks PASS. | **Not a product die and not fab-ready.** No pad ring / ESD / seal ring, no DFT, SDC is a placeholder until PHY/carrier timing is fixed, equivalence check not proven. phasec4 figures (-0.085 ns hold, 5,987 slew) are retired; that metrics file remains only as the signoff-guard false-PASS fixture. |
| 3 | Product die top (`nce_die_top`, same die instantiated twice, role strap host/target) | **Core-only hardening clean, GDS produced** (dieA_core2, 243 MB, sha256 `a0899fdb…09095`, main `35016f6`, corner table `docs/fab_ready/DIE_TOP_CORNER_TABLE.md`, frozen logical pin list `docs/fab_ready/DIE_TOP_PINLIST.md`). DMA response inputs boundary-registered on the falling edge, same contract as the AXI payload. Post-route, 9 corners: hold worst **+0.0897 ns max_ff, 0 violations** (thin, ~90 ps in ff corners); setup worst **+4.1955 ns max_ss**; slew/cap/fanout/antenna/DRT/DRC/XOR/LVS all 0. Die 2.413 x 2.424 mm, 171,693 stdcells, 12,701 flops, 20.81% utilisation. IR VPWR 35.08 mV / VGND 32.37 mV; STA power 206.57 mW vs IR-analysis 0.142 W, unreconciled, core top only, no power limit set. Two-instance sim PASS 81 checks, ideal link loopback only (1 bit/clock framing, no bandwidth claim). | **Not fab-ready.** Equivalence check skipped by its gating variable — not proven. Antenna-properties warned on 6 input pins without gate info and 2 output pins without diffusion info. Gate file overall FAIL: pad ring / ESD / seal ring null. No PHY/SerDes selected, no photonic measurement, no packaging quote, no ball map/substrate, no budget envelope. Mixed-precision die variant is parked: 1,135,227 generic cells, synthesis screening unfinished, scope/SRAM/host unresolved. |
| 4 | Full dual-die photonic product | Decisions locked 15-16 Dec 2026: identical int8 product die twice; merchant licensed PHY, 2x200G PAM-4 per direction, fallback 4x100G (16-lane WDM is roadmap, not baseline); 1550 nm C-band; host RV32I / AXI4 / MMIO / one MSI-X / DMA CPU-stall; PCIe Gen5 bridge carrier for the de-risk lot, single 64-bit BAR0; serial-bridge lot of five proves one packaged optical link only; product board (2500-ball class substrate, photonic bridge, power, cooling) remains the product target. Enquiries sent 15 Dec 2026 and waiting: photonics foundry partner (stock-die spec, packaging route, written slot terms) and a packaging/fibre-attach partner (lot-of-five quote). PHY/driver enquiry drafted partner-neutral, not sent — no recipient chosen. | **NOT fab-ready.** No validated 400G PAM4. No PHY/driver selected or quoted, no photonic measurement or measured link budget, no pad/ESD/seal band, no DFT/CDC report, no packaging partner/quote, no ball map or substrate, no budget envelope. No external date is promised; a slot is a gate only when confirmed in writing with terms. |

**Superseded note:** phasec4, lever P and lever Q timing figures are
retired (see `docs/fab_ready/SIGNOFF_CORNER_TABLE.md`). Draft PR #40
(lever Q) was closed unmerged on 17 Dec 2026 as superseded by the
boundary-register fix. Anyone reusing an older note must update its
timing paragraph to the corner tables above first, or the bounded claim
will be wrong in one place and at risk of being overstated elsewhere.

**External commitments that bound this programme** (context, not evidence of
readiness): DOE SBIR/STTR Topic 2 pitch carries only the bounded int8 claim
above; LOIs totalling $1.4 billion are on the verge of execution and none is
confirmed signed; no patent numbers or formal freedom-to-operate opinion are
claimed (IP position stated as trade secret, TRL 4, in Innovate Bay IB-03).

---

## 2. Owners

Roles are named where a person is already known; otherwise the owner is a
role to be filled, not an invented name. One owner per gap; the project lead owns every
decision gate in Section 5.

| Owner | Role in this programme |
|---|---|
| **Project lead** | Founder & CEO; final decision on every gate; direct-to-main repo decisions; budget authority; PI on the DOE Topic 2 pitch. |
| **CTO** | CTO. System/digital architecture authority; host-interface and SerDes make-vs-license technical recommendation. |
| **COO** | COO. Operations, supply chain, partner/slot logistics, programme tracking against these gates. |
| **photonics foundry partner — foundry contacts** | TFLN/PPLN photonics foundry partner (under NDA). Stock dies, foundry kit, measurement route. |
| **ASIC / PHY partner — TBD** | Partner-neutral: no ASIC design partner is engaged. Merchant licensed PHY route per D-01; candidates are selected against the interface spec, each interchangeable. |
| **External advisor** | Advisor **candidate** ($1,000/hr; **no role agreed**). System-level architecture review alongside photonics: die size, packaging, manufacturability, host CPU interface. NDA first, then spec/deck/roadmap for him to scope and price. His 8 Dec warning frames this programme: the card schematic and system diagram read as unrelated with no host CPU interface tying them together, and a a tape-out date means technology and foundry must be fixed before it is promised. |
| **Packaging / fibre-attach partner — TBD** | Not yet secured. Urgently needed for five packaged optical links. Profile to be defined at Gate D-03. |
| ASIC / physical-design lead — role TBD | Digital core signoff, pad ring/ESD/seal ring, GDS archival. (Mac hardening currently run under the project lead's direction.) |
| Verification lead — role TBD | Verification plan, coverage, CI gates. |
| Photonics lead — role TBD | photonics foundry partner interface, photonic design/measurement, PAM4 validation plan. |
| PCB / carrier lead — role TBD | PCIe Gen5 x16 carrier board. |
| Firmware / driver lead — role TBD | Host firmware, driver, the software product integration surface. |

---

## 3. Gap register

Reading guide: **Current state** is evidence, not aspiration. **Gap** is what
separates that state from fab-ready for the *full product*. **Gate / exit
criteria** is the evidence that must exist — archived per G-09 — before the
gap can be called closed. A gap is not closed by a meeting, a draft, an
unsigned LOI, or a partner's marketing material.

### G-01 — Digital core signoff (standalone int8 die → product digital core)

- **Current state:** PROVEN for the core-only tops. Standalone int8
  (main `380e3d1`) and product die top dieA_core2 (main `35016f6`) both
  close setup and hold on all 9 corners with slew/cap/fanout/antenna/
  DRT/DRC/XOR/LVS at 0 — see §1 rows 2-3 and the two corner tables.
  The structural fix in both is falling-edge boundary registering of
  payload/response inputs; signoff SDC unchanged, PnR-only overrides
  labelled. Hold margin is thin (~90 ps, ff corners).
- **Gap:** (a) Core-only is not product signoff: pad ring / ESD / seal
  band (G-02), PHY hard macro (G-04), photonic control, DFT (G-08) and
  package/power entry will change the floorplan and every number must
  be re-earned with them in place. (b) Equivalence check was skipped —
  not proven. (c) SDC I/O delays are a placeholder contract until the
  PHY/carrier interface spec fixes real tCO/duty/skew numbers.
  (d) STA power and IR-analysis power for dieA_core2 disagree and are
  unreconciled; no power limit is set. (e) Clocking strategy for the
  product (PLL vs. external clock, domains, CDC) is not yet defined.
- **Owner:** ASIC / physical-design lead (role TBD), under the CTO;
  the project lead owns claim decisions.
- **Gate / exit criteria:**
  1. Grown-die floorplan with pad/ESD/seal band (G-02) re-hardened:
     STA setup+hold all corners, DRC, LVS, antenna, slew/cap, IR/EM,
     power — reported worst-per-corner, archived per G-09.
  2. Equivalence check run and passing, or formally waived in writing
     with a named risk owner.
  3. Interface timing spec (tCO window, duty limit, lane/carrier skew)
     written before the driving part is chosen; SDC updated from it,
     never weakened to pass.
  4. Power figures reconciled and a power limit set before any
     product power claim.
- **Depends on:** G-02, G-03, G-04 (integration inputs); G-08
  (verification of any RTL change); G-09 (archival).

### G-02 — Pad ring, ESD, seal ring, and die finishing — NEXT GATE

- **Current state:** NOT STARTED for the product die. Design baseline
  only for the standalone die (`docs/fab_ready/PAD_RING_ESD.md`,
  14 Dec 2026): full AXI pad-out is 154 signal pads, pad-limited at
  ~4.4 x 4.4 mm, no Chip-flow run yet. The product die top is worse
  if padded out naively: its frozen logical pin list totals **264
  signal pins** (AXI 152, DMA memory port 101, link/status/clock/
  reset/strap 11), before power/ground, test, PHY lanes or optical
  I/O. Next-gate artefact: `docs/fab_ready/PAD_RING_NEXT_GATE.md`.
- **Gap:** Without a pad/bump ring there is no defined way to get
  signals, power and ground on/off the die; without ESD structures
  the die is not manufacturable/handlable; without seal ring and
  scribe/dicing rules the foundry cannot finish the die. The core
  currently occupies ~94% of the die outline, leaving no band for
  the ring: the die must grow or the core shrink, and timing/IR/DRC
  must then be re-earned. Which logical pins actually leave the die
  (vs. staying on substrate/interposer, or behind the serial bridge)
  is an allocation decision that must precede layout.
- **Owner:** ASIC / physical-design lead (role TBD); COO for
  foundry/packaging interface logistics.
- **Gate / exit criteria, in order:**
  1. Allocation tables frozen: ball map and photonic pad map inputs,
     then per-pin allocation (die pad/bump, substrate-only, bridge-
     serialised, tie-off), then acceptance numbers fixed before
     layout (wavelength, rate per lane, insertion loss, package form
     factor, fibre interface, BER).
  2. Pad/bump technology decision recorded (wirebond serial-bridge
     lot vs. flip-chip product substrate; feeds D-02/D-03).
  3. Grown-die floorplan: pad/ESD/seal band reserved, power straps
     terminating on real supply pads inside the seal ring.
  4. Pad ring implemented with ESD structures from the chosen
     foundry's qualified library — not hand-drawn substitutes — with
     ESD/latch-up rules checked; seal ring, scribe and finishing
     rules pass; DRC/LVS/STA/IR re-run clean **with** the ring.
  5. Pin/bump map published as a controlled document (contract with
     G-06 packaging and G-07 carrier).
- **Depends on:** D-02 (foundry lock — pad/ESD libraries are
  foundry-specific); G-04 (PHY pads are hard-macro-defined); G-05
  (optical I/O constrains die edge usage).

### G-03 — Host CPU interface (MMIO / DMA)

- **Current state:** Host interface RTL is implemented and simulated:
  real-RTL host checks PASS 252 (frontend/router/CSR/command 168,
  integration 56, skeleton 28), firmware/driver exercised against a
  mock MMIO model only, and the product die top carries the host
  interface with role strap (two-instance sim PASS 81). Topology
  locked 15 Dec 2026: RV32I / AXI4 / MMIO / one MSI-X / DMA
  CPU-stall, PCIe Gen5 bridge carrier with single 64-bit BAR0 for
  the de-risk lot; on-die PCIe endpoint is a later product step.
- **Gap:** (a) No silicon, no carrier, no bridge device selected —
  host evidence is simulation and mock-MMIO only. (b) OS/PCI IDs,
  mailbox/mux RTL details and the real DMA memory adapter are open.
  (c) Firmware/driver contract is proven only against the mock.
  (d) Memory architecture for the product (SRAM macros vs. flop regfile) is
  open: the int8 core closed timing **without** SRAM macros, so SRAM is no longer
  a timing-closure necessity for the int8 core, but product buffers may
  still favour macros on area/power — that is now an optimisation decision,
  not a rescue plan, and must be argued on product numbers.
- **Owner:** the CTO (CTO) for architecture; firmware/driver lead
  (role TBD) for the software contract; the external advisor review if/when engaged.
- **Gate / exit criteria:**
  1. Architecture decision recorded by the project lead (MMIO/DMA pattern vs. AXI /
     PCIe-native; PCIe endpoint location) — Gate D-04.
  2. Register map and programming model published as a controlled document
     before RTL is written against it.
  3. Host interface RTL implemented and verified end-to-end in simulation
     (host → DMA → accelerator → completion), bit-exact against the golden
     model, under CI (G-08).
  4. Firmware/driver stub exercised against the simulated register map.
- **Depends on:** D-04; G-07 (carrier/PCIe topology); G-08.

### G-04 — SerDes / PHY: merchant licensed route, partner-neutral

- **Current state:** Behavioural stub only (1 bit/clock framing,
  33.3 Mb/s in simulation). No analog PHY, no driver, no bandwidth
  evidence. Route locked 15-16 Dec 2026: merchant licensed PHY,
  2x200G PAM-4 per direction, fallback 4x100G, 1550 nm; enquiry
  drafted partner-neutral and not sent — no recipient chosen, no
  quote, no model. This is the single largest technical gap.
- **Gap:** A product-rate SerDes/PHY is an analog/mixed-signal hard macro
  with its own process, voltage, pad, ESD, clocking (PLL/CDR), and
  qualification requirements. Options are not yet evaluated on evidence:
  license a qualified PHY (from whom, on what process, at what cost and
  licence terms — **all unknown, no figures exist yet**), obtain one via a partner route (none engaged), or design
  in-house (no analog design capability is currently evidenced in the team
  record). The PHY choice constrains foundry/process (D-02), pad ring
  (G-02), package (G-06), carrier signal integrity (G-07), and the photonics
  interface (G-05: electrical drive into the modulator). Until this gate is
  decided, the product die cannot be floorplanned for real.
- **Owner:** the CTO (CTO) for technical evaluation; the project lead for the
  make-vs-buy decision (D-01); the COO (COO) for partner engagement
  logistics.
- **Gate / exit criteria:**
  1. Written options analysis: for each route — process compatibility with
     the digital core and with photonics foundry partner photonics integration, data-rate/PAM4
     capability **as evidenced by the provider**, licence/NDA terms, cost
     and schedule **as quoted by the provider** (no internal estimates
     presented as quotes), and what silicon evidence exists (measured
     silicon vs. simulation vs. roadmap).
  2. the project lead's decision recorded (D-01) with budget consequence stated (D-05).
  3. Chosen PHY integrated as a hard macro with its abstract views
     (LEF/Liberty/GDS), pads, and clocking in the product floorplan; STA/DRC/
     LVS clean with the macro in place.
  4. Electrical interface to the photonic modulator defined and simulated
     end-to-end (driver swing/impedance into the TFLN device model from
     photonics foundry partner, G-05).
- **Depends on:** D-01, D-02, D-05; feeds G-01, G-02, G-05, G-06, G-07.

### G-05 — Photonics: photonics foundry partner TFLN/PPLN, stock dies, PAM4 measurement

- **Current state:** photonics foundry partner (Neuchâtel) is the TFLN/PPLN foundry partner
  under NDA; the confidential Foundry Kit 2027 was received 1–2 Dec 2026.
  A measurement plan (`docs/PHOTONICS_MEASUREMENT_PLAN.md`) and a TFLN reference
  script (gdsfactory + Luxtelligence lnoi400; `mzm_with_pads` GDS local only,
  binary uncommitted) were merged in PR #7. Photonics in the product are
  analytic models with no hardware I/O. **No validated 400G PAM4** — this
  must be stated wherever the product is described.
- **Gap:** (a) Stock-die availability, specification, and measurement
  results are not yet in hand — an enquiry was sent 15 Dec 2026
  (stock-die spec, packaging route, written slot terms) and the
  reply is awaited: SENT-WAITING. (b) No measured
  modulator/detector data (bandwidth, Vπ, insertion loss, extinction,
  linearity) exists in the project's record, so the link budget is analytic.
  (c) Any MPW slot is a target only until booked, paid and confirmed in writing with a frozen design; no date is promised externally. (d) Electrical–optical co-design
  (driver ↔ modulator, G-04) cannot start in earnest without device models
  and measured data. (e) Fibre attach / optical I/O approach is undecided
  and is jointly owned with packaging (G-06).
- **Owner:** Photonics lead (role TBD) with photonics foundry partner (foundry contacts); the project lead owns the photonics foundry partner relationship decisions; the external advisor review
  of photonics manufacturability if/when engaged.
- **Gate / exit criteria:**
  1. photonics foundry partner stock-die position confirmed in writing (what dies, what spec,
     what measurement access) — closing the outstanding chase.
  2. Measurement results on stock dies recorded against the measurement
     plan, with raw data archived (G-09). Claims after this point may cite
     measured numbers only, with conditions stated.
  3. Link budget rebuilt from measured device data; PAM4 claim remains
     "not validated" until an end-to-end PAM4 measurement at rate exists.
  4. MPW slot: written confirmation of slot, design-freeze requirements,
     and cost **as quoted by photonics foundry partner** before any date is promised externally
     (D-02/D-05).
  5. Photonic design for the MPW tape-out passes photonics foundry partner's design-rule checks
     with the foundry kit version recorded.
- **Depends on:** D-02 (foundry lock), D-03 (packaging/fibre
  attach), G-04 (driver), D-05 (budget).

### G-06 — Packaging and fibre attach (lot of five)

- **Current state:** No packaging/fibre-attach partner selected or
  quoted. A lot-of-five quote enquiry was sent 15 Dec 2026 and the
  reply is awaited: SENT-WAITING. Objective: five packaged
  end-to-end optical links, 4-of-5 first-pass yield target approved
  by the project lead 13 Dec 2026. The lot proves one packaged link;
  it is not the dual-die product.
- **Gap:** Everything: partner selection, package technology (driven by
  G-02 pad/bump choice and G-05 optical I/O), fibre-attach method and
  alignment tolerances, thermal design, assembly flow, test access (known-
  good-die strategy before committing photonic dies), yield definition and
  measurement for the 4-of-5 target, and cost/schedule — **no partner, no
  quotes, no figures exist yet**. Packaging is on the critical path for the
  packaged-lot objective: a tape-out without a packaging route produces
  dies that cannot become the lot of five.
- **Owner:** the COO (COO) for partner search/logistics; packaging partner
  TBD; the external advisor input on partner profile if/when engaged; the project lead decides
  (D-03).
- **Gate / exit criteria:**
  1. Partner profile agreed (capabilities: optical fibre attach, die attach
     technology matching G-02, test) — the external advisor question, if engaged.
  2. Partner selected and engaged under NDA with a written statement of
     work: package design, assembly flow, fibre attach, test, yield
     criteria for the lot of five, cost and schedule **as quoted**.
  3. Package design reviewed against the pin/bump map (G-02), optical I/O
     (G-05), and carrier footprint (G-07) as one stack-up, not three
     separate drawings.
  4. Assembly/test plan for the lot of five with pass/fail criteria defined
     **before** dies arrive, so the 4-of-5 yield target is measurable.
- **Depends on:** D-03, D-05; G-02, G-05, G-07.

### G-07 — PCB carrier (PCIe Gen5 x16)

- **Current state:** Skeleton only — 0 components placed; Megtron-7 laminate
  is a fab blocker. The card schematic was criticised (the external advisor, 8 Dec) as
  unrelated to the system diagram, with no host interface tying them
  together.
- **Gap:** (a) No completed schematic: PCIe Gen5 x16 endpoint/bridge
  (depends on G-03/D-04), power delivery for die + PHY + photonics, clocking,
  management/control, optical module/fibre egress, and test/debug access are
  all undefined. (b) No layout, hence no signal-integrity analysis for
  Gen5-rate lanes or for the SerDes-to-modulator path. (c) Laminate/material
  choice unresolved (Megtron-7 blocker) — material, stack-up, and fab house
  must be chosen together. (d) Mechanical/thermal design (card form factor,
  cooling for the packaged optical links) undefined.
- **Owner:** PCB / carrier lead (role TBD); the CTO (CTO) for system
  architecture consistency with G-03.
- **Gate / exit criteria:**
  1. System block diagram and carrier schematic reconciled as one design
     (the external advisor criticism closed on paper before layout starts).
  2. Laminate/stack-up/fab-house decision recorded with the Megtron-7
     blocker explicitly resolved or routed around.
  3. Layout complete with SI/PI simulation evidence for PCIe Gen5 x16 lanes
     and high-speed paths; design-rule checks clean.
  4. Fabrication/assembly quotes obtained (**as quoted**, D-05) before any
     board date is promised.
  5. Bring-up plan: power sequencing, clocking, link training, and the
     optical-link test that defines a working card.
- **Depends on:** D-04 (PCIe topology), G-02/G-06 (package footprint), G-04
  (PHY electrical requirements), D-05.

### G-08 — Verification and CI

- **Current state:** Simulation evidence: standalone AXI 66 /
  frontend 1006 / CSR 48, host real-RTL 252, dual node 77,
  product die top two-instance 81 checks, all PASS (ideal loopback
  where a link is involved). Signoff-guard CI exists; the
  rtl-regressions job is still absent from the workflow file and
  needs the project lead to paste it. DFT not started, no CDC/RDC
  report, equivalence check skipped on dieA_core2.
- **Gap:** (a) Verification is unit/block-level and golden-model-based; there
  is no documented product-level verification plan (host → DMA → accelerator
  → SerDes → photonics model → completion), no coverage model, and no
  recorded coverage numbers. (b) Gate-level simulation with timing (SDF) on
  the product core, CDC/RDC checks for the product clocking scheme (G-01),
  and formal checks on control handshakes (start/busy/done, DMA stall) are
  not yet part of the flow. (c) DFT (scan, BIST, test access for packaged
  parts, G-06) is undefined — a packaged lot of five without a test strategy
  cannot demonstrate the 4-of-5 yield target. (d) CI signoff gating is partial (guard fixture only; rtl-regressions job absent). (e) Firmware/driver verification
  against the register map (G-03) does not exist.
- **Owner:** Verification lead (role TBD); ASIC lead for DFT insertion.
- **Gate / exit criteria:**
  1. Written verification plan for the integrated product with a coverage
     model; coverage reported from CI, not asserted.
  2. End-to-end simulation (host interface through accelerator to a SerDes/
     photonics behavioural model) passing bit-exact in CI.
  3. Gate-level + SDF simulation, CDC/RDC, and lint clean (or waived in
     writing) on the tape-out candidate.
  4. DFT/test strategy defined and implemented to the level the packaging
     test plan (G-06) requires.
  5. CI gates on signoff metrics (setup/hold WNS, DRC, LVS, antenna, slew)
     so a regression fails the build instead of being discovered at review.
- **Depends on:** G-03, G-04 (models), G-01; feeds every tape-out gate.

### G-09 — GDS / signoff archival and reproducibility

- **Current state:** Partial. The local3 GDS was archived with hashes; the
  phasec4 GDS (230 MB) and its metrics exist from the Mac run; PR #7
  corrected the delivery manifest. But no GDS/sign-off package for the full
  product is committed, the `mzm_with_pads` photonics GDS is local-only and
  uncommitted, and binary artefacts of this size do not belong in the public
  repo without a deliberate policy.
- **Gap:** Without a disciplined archive, no claim in §1 can be re-derived by
  a partner, a reviewer, or the project itself in six months. Missing: a
  single manifest per tape-out candidate tying together source commit, tool
  versions, PDK/foundry-kit versions, run configuration, all signoff
  reports, and SHA-256 hashes of every artefact (GDS, DEF, LEF, SPEF, SDF,
  Liberty, netlists, reports) — plus a storage location that survives a
  single laptop, and a rule for what is public (repo is public, CC0-1.0)
  versus partner-confidential (photonics foundry partner foundry kit is under NDA and must never
  enter the public repo or a public archive).
- **Owner:** ASIC / physical-design lead (role TBD); the COO (COO) for
  archive custody/access policy.
- **Gate / exit criteria:**
  1. Archive manifest template adopted: commit hash, tool/PDK/kit versions,
     configuration, corner table, DRC/LVS/antenna/IR/power reports, and
     SHA-256 for every artefact.
  2. holdR_bndreg and dieA_core2 archived to that standard — so the current bounded claims are reproducible, not just reported.
  3. Public-vs-confidential boundary written down and enforced (NDA material
     excluded from public artefacts; check before any push — coordinator
     integrates, this programme does not push).
  4. Every future gate in this document cites an archive manifest, not a
     chat message or a screenshot.
- **Depends on:** none — can and should start immediately; every other gate
  depends on it for evidence.

### G-10 — Cross-cutting: power, clocking, reliability, and product definition

- **Current state:** Core power is reported for core-only tops only (standalone 26.81 mW; product die top STA 206.57 mW vs IR-analysis 0.142 W, unreconciled). No product power number exists; a 48-phase/1000A-class board budget is not in the power budget. No product power budget, clocking architecture,
  thermal envelope, or reliability/qualification plan exists.
- **Gap:** Product power (digital + PHY + modulator drive + thermal control
  of photonics, if any) drives G-02 power pads, G-06 package thermal design,
  and G-07 power delivery — none can close without it. Clocking (reference,
  PLL/CDR ownership between G-03/G-04, jitter budget into PAM4) is undefined.
  Qualification expectations for the lot of five (what "working" means, over
  what conditions, for how long) are undefined beyond the 4-of-5 first-pass
  yield target. Datasheet/product specification does not exist; without it,
  "fab-ready" has no target to be ready against.
- **Owner:** the CTO (CTO) for product definition; the COO (COO) for
  qualification/logistics planning.
- **Gate / exit criteria:**
  1. Product specification v1: interfaces, rates (with PAM4 explicitly
     "target, not validated" until G-05 closes), power/thermal envelope,
     form factor — signed by the project lead.
  2. Power and clocking budgets derived from it, feeding G-02/G-06/G-07.
  3. Acceptance criteria for the lot of five written before tape-out.
- **Depends on:** D-01, D-02, D-04; feeds G-02, G-06, G-07.

---

## 4. Sequenced roadmap and dependencies

No partner costs or partner dates are stated anywhere in this roadmap,
because none have been quoted. There is no fixed external date; any foundry slot, and even that is a target until the photonics foundry partner confirms it in writing (G-05 gate 4). Sequence is by dependency, not by calendar
optimism. the external advisor's constraint governs the front of the sequence:
**technology and foundry fixed before a date is promised**, or any external date is not credible and must be re-planned honestly rather than compressed.

```
Phase 0 — Decide
  D-01 SerDes make-vs-license ──┐
  D-02 Foundry lock ────────────┼──► everything downstream
  D-03 Packaging partner ───────┤
  D-04 Host/PCIe architecture ──┤
  D-05 Budget envelope ─────────┘
  G-09 Archival standard (start now, no dependencies)
  G-01 core-only signoff PROVEN (380e3d1, 35016f6); PR #40 closed superseded

Phase 1 — Characterise and specify
  G-05 photonics foundry partner stock-die measurement ──► measured link budget
  G-10 Product specification v1, power/clocking budgets
  G-03 Register map + programming model (after D-04)
  G-04 PHY options analysis ──► licence/engagement (after D-01/D-05)

Phase 2 — Design integration
  G-03 Host MMIO/DMA RTL ──┐
  G-04 PHY hard-macro integration ──┤
  G-05 Photonic design to photonics foundry partner kit ──┼──► G-01 product floorplan/signoff
  G-02 Pad ring / ESD / seal ring ──┘        (needs D-02 libraries)
  G-08 Verification plan, end-to-end sim, DFT, CI signoff gates
  G-06 Package design (needs G-02 pin map + G-05 optical I/O)
  G-07 Carrier schematic/layout (needs D-04, G-06 footprint, G-04 electricals)

Phase 3 — Tape-out readiness review
  All G-01…G-10 gates evidenced and archived (G-09)
  MPW slot confirmed in writing, design freeze met (G-05)
  the project lead sign-off ──► tape-out. Not before.

Phase 4 — Packaged lot of five
  G-06 assembly + fibre attach, test against pre-written criteria
  G-07 carrier bring-up, PCIe link training
  End-to-end optical link measurement ──► only now may PAM4/rate
  claims be upgraded, to exactly what was measured
```

**Critical path:** D-01/D-02 (SerDes + foundry) → G-04/G-02 → G-01 product
signoff → tape-out; in parallel D-03 → G-06 packaging, without which
tape-out does not produce the lot of five; and G-05 measurement, without
which the photonic design is analytic. G-07 carrier work can start at
schematic level after D-04 but cannot finish layout before G-06 fixes the
package footprint.

**Explicit non-goals / anti-patterns:**

- Do not re-label the tile, the standalone die, the core-only product die top, or the serial-bridge lot as the dual-die product.
- Do not start product floorplanning around a placeholder PHY and call the
  result a schedule; the PHY is the schedule (G-04).
- Do not promise any slot date externally until G-05 gate 4 is met.
- Do not put NDA material (photonics foundry partner kit, partner quotes) in the public repo.
- Do not cite retired figures (phasec4, lever P/Q, dieA_core1) as current.

---

## 5. Decision gates for the project lead

Each gate lists the decision, the evidence that should be in hand before
deciding, and the cost of deferral. No option below carries an invented
price or date: where money or schedule matters, the gate requires a quote
from the partner first.

### D-01 — SerDes/PHY: make vs. license vs. partner route

- **Options:** (a) license a qualified PHY; (b) obtain via a partner route; (c) design in-house; (d) re-scope the product interface
  to what an obtainable PHY supports.
- **Evidence needed:** G-04 options analysis (process compatibility,
  evidenced rate/PAM4 capability, licence terms, quoted cost/schedule,
  silicon evidence). In-house design additionally needs an honest analog
  capability assessment — none is currently evidenced.
- **Deferral cost:** G-01, G-02, G-06, G-07 all wait; floorplan work done
  before this decision is likely to be redone.

### D-02 — Foundry lock

- **Decision:** Confirm the fabrication route(s) — photonics foundry partner for TFLN/PPLN
  photonics; digital/PHY process and foundry (partner-neutral, against the interface spec) — and how the dies integrate (separate dies in one package
  vs. any monolithic assumption, which must be evidenced, not assumed).
- **Evidence needed:** photonics foundry partner written position on stock dies and the
  slot terms in writing (G-05); partner scope in writing, if a partner route is chosen; pad/ESD library
  availability for the chosen process (G-02); the external advisor manufacturability
  review if engaged.
- **Deferral cost:** per the external advisor, a tape-out date with technology/foundry unfixed is not a plan; deferral converts any slot target into a re-plan.

### D-03 — Packaging / fibre-attach partner

- **Decision:** Partner profile first, then partner selection and engagement
  for the lot of five.
- **Evidence needed:** agreed profile (G-06 gate 1; the external advisor input if
  engaged), candidate capability evidence, quoted cost/schedule, yield/test
  approach against the 4-of-5 target.
- **Deferral cost:** packaging is on the critical path to the lot of five
  and to the DOE Topic 2 objective; dies without a packaging route cannot
  become packaged optical links.

### D-04 — Host interface and PCIe topology

- **Decision:** RV32I + MMIO + CPU-stall DMA sufficiency for the lot of five
  vs. AXI / PCIe-native DMA from day one; PCIe Gen5 x16 endpoint on-die vs.
  bridge on carrier. (Already posed to the external advisor in the 14 Dec note.)
- **Evidence needed:** the CTO (CTO) recommendation; the external advisor review
  if engaged; carrier implications costed by quote, not estimate (G-07).
- **Deferral cost:** G-03 RTL and G-07 schematic cannot start for real; the
  "unrelated card and system" criticism remains open in front of partners.

### D-05 — Budget envelope

- **Decision:** Total envelope and its allocation across PHY licence/
  engagement (D-01), foundry/MPW (D-02), packaging (D-03), carrier
  fabrication (G-07), advisor engagement (the external advisor at $1,000/hr, scope
  TBD), and contingency.
- **Evidence needed:** partner quotes for each line. **No figures are
  asserted in this programme**; the only known rate is the external advisor's
  $1,000/hr with no role or scope agreed. Funding context (equity raised,
  grants in flight, LOIs unsigned) must not be presented as committed
  budget for these items until it is.
- **Deferral cost:** every partner engagement above stalls at the quote
  stage; schedule promises made without D-05 are unbacked.

### D-06 — Advisor engagement (external advisor)

- **Decision:** Engage or not, on what scope (system architecture review
  alongside photonics: die size, packaging, manufacturability, host
  interface), under NDA, at $1,000/hr.
- **Evidence needed:** his scoped price after NDA + spec/deck/roadmap;
  the project lead's judgement on value against D-02/D-03/D-04 decisions his review
  would inform.
- **Deferral cost:** D-02/D-03/D-04 proceed without the independent
  manufacturability check that prompted this programme; note the 14 Dec
  note to him needs its timing paragraph updated (§1) before sending, and
  the draft remains unsent until the project lead says send.

### D-07 — Claim decisions (standing)

- **Decision:** wording of any external claim derived from §1.
- **Rule:** claims cite archived evidence (G-09) at exactly the strength
  measured — core-only clean is not fab-ready, analytic photonics is not
  validated 400G PAM4, unsigned LOIs are not signed, industry accelerator
  programme acceptance is included in the project pitches as the project
  lead directed 11 Dec 2026. No readiness percentages; a gate is PROVEN
  only with named evidence, otherwise SENT-WAITING / NOT SENT /
  NOT STARTED / BLOCKED / YOUR CALL with the blocker named.

## 6. Definition of "fab-ready" (exit criteria for this programme)

The full photonic accelerator may be called fab-ready only when **all** of
the following are true and archived per G-09:

1. Product specification v1 signed (G-10); acceptance criteria for the lot
   of five written.
2. Integrated product digital core signed off: STA setup+hold all corners,
   DRC, LVS, antenna, slew/cap, IR/EM, power — on the product floorplan
   with PHY macro and pad ring in place (G-01, G-02, G-04).
3. Pad ring with foundry-qualified ESD, seal ring, and finishing rules
   passing foundry checks; pin/bump map controlled (G-02).
4. Host interface implemented and verified end-to-end; register map and
   firmware/driver contract published (G-03, G-08).
5. SerDes/PHY is real silicon IP (licensed/partner/in-house per D-01) with
   evidenced capability, integrated as a hard macro — stub retired (G-04).
6. Photonics designed to the photonics foundry partner kit with measured stock-die data behind
   the link budget; MPW slot confirmed in writing (G-05).
7. Packaging/fibre-attach partner engaged with package design, assembly
   flow, and test plan for the lot of five (G-06).
8. Carrier board designed (schematic + layout + SI/PI) against the real
   package footprint and PCIe topology (G-07).
9. Verification plan executed with coverage reported; DFT/test strategy in
   place; CI gating on signoff metrics (G-08).
10. Complete archive manifest with SHA-256 hashes for the tape-out
    candidate; public/confidential boundary enforced (G-09).
11. the project lead's written sign-off at the Phase 3 tape-out readiness review.

Until then, the correct external statement remains the split claim in §1:
tile submission-ready; standalone int8 core-only clean (main `380e3d1`);
product die top core-only clean (dieA_core2, main `35016f6`);
**dual-die photonic product not fab-ready**, with this programme as the
route to close the gap. Next gate: G-02 pad ring / ESD / seal band
(`docs/fab_ready/PAD_RING_NEXT_GATE.md`).

---

## 7. Sources

- `docs/fab_ready/SIGNOFF_CORNER_TABLE.md` — standalone int8 corner
  table, retired figures.
- `docs/fab_ready/DIE_TOP_CORNER_TABLE.md` and
  `docs/fab_ready/DIE_TOP_PINLIST.md` — product die top evidence and
  frozen logical pin list.
- `docs/fab_ready/PAD_RING_ESD.md` — standalone pad-ring baseline.
- `docs/fab_ready/PAD_RING_NEXT_GATE.md` — G-02 next-gate artefact.
- Programme scope, product scope and claim split as directed by the
  project lead, 14-17 Dec 2026.
- No partner costs or partner dates are cited, because none have been
  quoted.
