# LightRail Photonic Chip — optical spec (first draft)

Date: 17 Dec 2026
Status: **first-draft specification on record. Design scaffold only,
NOT fab-ready.** No foundry DRC/LVS has been run, and no Vπ, insertion
loss, electro-optic bandwidth, or BER has been measured on any
LightRail Photonic Chip die. Every number below is labelled
DECIDED, TARGET, ANALYTIC, or MEASURED-none; nothing labelled TARGET
or ANALYTIC may be quoted externally as a measured result.

Ordering rule (decided): **technology first, then foundry in order of
priority.** This spec is written against the technology. Foundry,
packaging, driver/PHY, laser, and detector are each selected against
this spec, in that priority order, and are interchangeable until a
gate in §6 closes by artefact. No company is anchored in this
document, and no vendor or date sits on the critical path.

Baseline artefact this spec builds on (repo main `8a00807`):
`photonics/lightrail_photonic_chip/` — parametric generator, spec,
GDS (125 polygons, 36 labels, 1 nm database unit), render, manifest.
Die 11.5 × 1.6 mm, generic layers only (WG 1/0 · SLAB 2/0 · RF 3/0 ·
DC 4/0 · HEATER 5/0 · TERM 6/0 · PAD 7/0 · MON 8/0 · KEEPOUT 9/0 ·
ALIGN 10/0 · TEXT 11/0), to be remapped wholesale to the chosen
foundry kit. This document expands that scaffold spec; it does not
contradict it. Where the scaffold was silent, the number is an open
item in §2, not a silent assumption.

Architecture in one paragraph: the LightRail Photonic Chip is the
central thin-film lithium niobate (TFLN) bridge PIC of the dual-NCE
product, between Die A (west) and Die B (east), where Die A and Die B
are the same electronic die (same GDS, two instances). Two lanes per
direction (AB west→east, BA east→west). Each lane: facet taper →
127 µm-pitch fan-out → Y-split → push-pull travelling-wave
Mach–Zehnder modulator (GSG electrodes, 8 mm phase section) →
Y-combine → fan-out → facet taper. Per lane: GSG RF pads at the
driver end, RF termination interface at the far end, DC bias pad,
heater phase-trim pad, and a monitor tap to a hybrid detector pad
(TFLN has no native photodiode, so the monitor detector is hybrid).
Alignment marks, dicing frame, and a test waveguide are on the die.

---

## 1. Fixed numbers

| # | Item | Value | Status | Source / note |
|---|---|---|---|---|
| 1.1 | Product name, everywhere incl. RTL/synthesis | LightRail Photonic Chip | DECIDED | Owner direction, 17 Dec 2026 |
| 1.2 | Selection order | Technology first, then foundry; packaging, driver/PHY, laser, detector selected against this spec | DECIDED | Owner direction, 17 Dec 2026 |
| 1.3 | Platform | TFLN bridge PIC, central between Die A ×2 (same electronic GDS) | DECIDED | Dual-NCE product definition |
| 1.4 | Wavelength | 1550 nm, C-band | DECIDED | Programme decision |
| 1.5 | Baseline lane plan | 2 lanes/direction × 200G PAM-4 = 400G/direction | DECIDED (rate), TARGET (performance) | Lane plan adopted 16 Dec 2026 |
| 1.6 | Fallback lane plan | 4 lanes/direction × 100G PAM-4 | DECIDED as fallback | Re-parameterisation, not a redraw |
| 1.7 | Scaling roadmap | 16 WDM channels | TARGET, roadmap only | Not in lot-of-five scope; no number in this spec depends on it |
| 1.8 | Modulator | Push-pull travelling-wave MZM, GSG electrodes, 8 mm phase section, Y-split/Y-combine | DECIDED (topology), TARGET (performance) | Scaffold geometry |
| 1.9 | Die size | 11.5 × 1.6 mm | DECIDED for scaffold; re-frozen at foundry remap | Manifest, main `8a00807` |
| 1.10 | Facet pitch in scaffold | 127 µm fan-out pitch | DECIDED for scaffold; interface choice open, §2.6 | Manifest |
| 1.11 | Vπ·L | 1.8 V·cm | TARGET | Design target only |
| 1.12 | Vπ | ≈2.25 V (= 1.8 V·cm ÷ 0.8 cm) | ANALYTIC | Arithmetic from 1.11 and the 8 mm phase section. Not measured, not simulated against a foundry stack |
| 1.13 | Symbol rate / UI, baseline | 112 Gbaud class, UI 8.93 ps, Nyquist 56 GHz | DECIDED (plan), DERIVED (UI) | Boundary timing spec, 17 Dec 2026 |
| 1.14 | Symbol rate / UI, fallback | 56 Gbaud class, UI 17.86 ps, Nyquist 28 GHz | DECIDED (plan), DERIVED (UI) | Boundary timing spec |
| 1.15 | Intra-pair skew at receiver | ≤0.9 ps (0.10 UI baseline) | TARGET | Boundary timing spec §2.2; to confirm with PHY |
| 1.16 | Lane deskew | PHY PCS deskew ≥ ±50 ps required | TARGET, confirmation item | Not an assumed PHY fact; must be confirmed at PHY selection |
| 1.17 | Post-FEC BER | ≤1e-12 | TARGET | Boundary timing spec §2.4; FEC not yet selected |
| 1.18 | Jitter at baseline | TJ allocation ≈4.15 ps vs 2.68 ps (0.30 UI) target — **fails on current allocations** | TARGET, currently not met by allocation | Boundary timing spec §2.3. Honest state: RJ must tighten, DJ must shrink, or the TJ/BER operating point must be restated with the selected PHY's CDR tolerance. The same picosecond allocations meet 0.30 UI at the 4×100G fallback |
| 1.19 | Optical-interface jitter allocation | DJ ≤0.03 UI (0.27 ps pp) for the optical/electrical discontinuity | TARGET | Boundary timing spec §2.3; this spec owns proving the modulator/package contribution stays inside it |
| 1.20 | Lot size and acceptance shape | Lot of five packaged units; acceptance ≥4/5 units passing the same test | DECIDED | Owner decision; pass numbers open, §2.11 |
| 1.21 | Budget envelope | $60,000 all-in for the lot of five | DECIDED | Owner decision, 17 Dec 2026 |
| 1.22 | Pre-round cap | $10,000 hard cap before the round | DECIDED | Owner decision |
| 1.23 | Foundry spend gate | CHF 10,000 foundry amount only once the design is frozen | DECIDED | Owner decision; freeze = §6 gates G1–G3 artefacts in hand |
| 1.24 | Packaging | Biggest cost unknown; packaging quote sets the real envelope split | DECIDED (as risk statement) | Owner decision. Packaging overrun = owner decision, not absorbed silently |
| 1.25 | PHY/driver procurement | Parts only; no licensed SerDes IP | DECIDED | Owner decision |
| 1.26 | Carrier | $0 until footprint and PCIe interface are fixed | DECIDED | Owner decision |
| 1.27 | Contingency | Untouched until owner releases it | DECIDED | Owner decision |
| 1.28 | Advisor hours | Outside the $60,000 envelope | DECIDED | Owner decision |
| 1.29 | Measured Vπ / loss / EO bandwidth / BER | None. No die exists | MEASURED-none | Stated so no reader has to infer it |
| 1.30 | Foundry DRC/LVS | Not run; generic layers only | MEASURED-none | Remap is gate G1, §6 |

Enquiries were sent on 15 Dec 2026 to a TFLN foundry contact and to a
packaging institute; replies are pending. Neither enquiry changes
this spec: whoever replies is measured against §4, and a reply is not
a selection.

---

## 2. Open numbers — [OWNER TO SET]

Each item gives a recommended default and the consequence of the
choice. Defaults are engineering proposals for the lot of five, not
measurements and not commitments to any supplier. Until set, the
default is the working target for enquiries and quotes, labelled
TARGET wherever used.

### 2.1 Insertion loss budget — [OWNER TO SET]
- **Recommended default:** ≤6.0 dB fibre-to-fibre per lane at
  quadrature bias, 1550 nm, including both facet couplings, the
  monitor tap, and one connector pair; stretch goal ≤4.5 dB.
  Allocation in §3.
- **Consequence:** every 1 dB here is 1 dB more laser power or 1 dB
  of receiver sensitivity that must be bought elsewhere. Setting
  ≤4.5 dB as a hard gate before measured coupling data exists risks
  rejecting every quote; setting >7 dB pushes laser power and
  thermal load up and eats the margin that protects BER.

### 2.2 Extinction ratio — [OWNER TO SET]
- **Recommended default:** static (DC/low-frequency) ER ≥18 dB per
  lane; PAM-4 outer-eye extinction and level-separation mismatch
  reported at acceptance, with the pass number set once the PHY/FEC
  operating point is known (§2.5).
- **Consequence:** ER below ~15 dB costs OMA and eye margin directly
  at PAM-4 and makes bias-point drift a BER risk; demanding ≥25 dB
  from a first lot spends yield for margin the FEC may not need.
  ER and bias-control design (§2.9) are one decision, not two.

### 2.3 Vπ maximum — [OWNER TO SET]
- **Recommended default:** Vπ ≤2.5 V (DC, per lane, push-pull as
  driven), i.e. Vπ·L ≤2.0 V·cm at the 8 mm phase section; driver
  swing required for full PAM-4 outer levels to be stated by the
  driver selection against this number, not assumed.
- **Consequence:** the analytic value is 2.25 V from the 1.8 V·cm
  target (§1.12). A 2.5 V cap leaves ~11% headroom for a real stack
  while keeping the driver in parts-only territory (§1.25). If
  measured Vπ lands above the cap, the levers are a longer phase
  section (die grows, bandwidth falls), higher-swing driver parts
  (power, cost), or reduced swing with an OMA penalty — in that
  order of preference, and each is an owner-visible trade.

### 2.4 Electro-optic bandwidth, measured — [OWNER TO SET]
- **Recommended default:** EO 3 dB bandwidth ≥60 GHz measured
  (small-signal S21, de-embedded to the GSG pads), with the response
  at 56 GHz Nyquist reported explicitly; fallback configuration
  ≥30 GHz measured. **Measured data on a reference die is required
  before any quote is accepted (§4)** — a simulated or datasheet
  bandwidth does not close this item.
- **Consequence:** 112 Gbaud PAM-4 has 56 GHz Nyquist; a modulator
  that is 3 dB down well below Nyquist closes the eye and spends the
  jitter/ISI budget that §1.18 shows is already over-allocated.
  If no candidate demonstrates ≥60 GHz measured inside the budget,
  the honest move is the decided 4×100G fallback (§1.6), where the
  same hardware has 2× UI margin — not a relaxed bandwidth number
  on the baseline.

### 2.5 BER, pre- and post-FEC — [OWNER TO SET]
- **Recommended default:** post-FEC BER ≤1e-12 (already TARGET,
  §1.17); pre-FEC operating BER ≤1e-4 class at the receiver input
  under the §5 acceptance conditions, final threshold set by the
  selected FEC and recorded as a spec change, not a waiver.
- **Consequence:** the pre-FEC number is what the optics must
  actually deliver; the post-FEC number is what the FEC must clean
  up. Setting pre-FEC tighter than the FEC needs buys laser power
  and loss budget for nothing; setting it looser than the FEC
  threshold makes the link fail by construction. Measurement-time
  sanity: at 200 Gb/s, a zero-error run supporting 1e-12 at ~95%
  confidence needs ~15 s/lane; acceptance (§5) uses pre-FEC BER plus
  FEC-corrected counts, not a multi-hour error-free soak per unit.

### 2.6 Fibre interface — [OWNER TO SET]
- **Recommended default:** edge coupling at the facet tapers already
  in the scaffold, 127 µm pitch, polarisation-maintaining fibre
  array (fibre-array unit) at each facet, pigtailed to a standard
  connector agreed at packaging quote; grating coupling rejected for
  the lot of five.
- **Consequence:** edge coupling is what the scaffold geometry
  assumes, gives the lowest coupling loss and the widest optical
  bandwidth, and matches the 127 µm fan-out. Grating coupling would
  redraw the facet region, typically costs more loss and optical
  bandwidth, and adds polarisation/angle sensitivity — it is a
  different chip, not a packaging option. PM vs standard fibre is a
  cost/alignment decision the packaging quote must price both ways;
  TFLN modulator response is polarisation-sensitive, so standard
  fibre without polarisation control puts ER and loss at drift risk.

### 2.7 Package form factor — [OWNER TO SET]
- **Recommended default:** chip-on-carrier test package for the lot
  of five — PIC on a carrier/submount with fibre-array attach, GSG
  RF launch to the driver interface, DC/heater/monitor connections
  broken out for test; not a hermetic product package and not the
  final dual-NCE motherboard footprint.
- **Consequence:** the lot of five proves one packaged end-to-end
  optical link per unit (§5); spending the envelope on a product
  form factor before Vπ/loss/bandwidth are measured buys cosmetics
  with the packaging money that is already the biggest unknown
  (§1.24). The carrier stays $0 until footprint/PCIe are fixed
  (§1.26), so the test package must not silently become the carrier.

### 2.8 Operating temperature range — [OWNER TO SET]
- **Recommended default:** acceptance tested at 20–30 °C ambient
  (lab), design/qualification target 0–70 °C case temperature for
  the packaged unit, with bias and heater control (§2.9) holding
  quadrature across the range.
- **Consequence:** TFLN bias point drifts with temperature; the
  wider the range, the more heater/bias control range and power
  must be designed in now, even if the lot of five is only tested
  in the lab band. Setting a datacentre-grade range as a lot-of-five
  pass gate would fail units for a condition the lot is not built
  to prove; setting no range at all leaves the product design
  without a thermal contract.

### 2.9 Bias and heater power — [OWNER TO SET]
- **Recommended default:** heater phase-trim ≤50 mW per lane,
  ≤200 mW per chip (4 lanes) at the worst-case trim point; DC bias
  control range sufficient to hold quadrature over §2.8 with the
  monitor loop closed (§2.10), bias voltage range stated by the
  foundry/package evidence, not assumed here.
- **Consequence:** heater power is product power and thermal load
  next to the electronic dies; an unbounded trim budget hides a
  phase-error problem in the PIC. If measured trim need exceeds the
  cap, that is a PIC design/yield finding to report, not a budget
  to raise quietly.

### 2.10 Monitor detector spec — [OWNER TO SET]
- **Recommended default:** hybrid InGaAs PIN photodiode on the
  monitor pad, responsivity ≥0.8 A/W at 1550 nm, monitor tap ratio
  ~2% (−17 dB, ≈0.09 dB through-loss), monitor bandwidth DC to
  ≥1 MHz (bias/thermal control only, not a data receiver), dark
  current and saturation stated by the detector evidence.
- **Consequence:** the monitor exists to close the bias loop
  (§2.2, §2.9); a bigger tap steals link budget (§3), a smaller tap
  starves the control loop at low launch power. The data receiver
  is a separate PHY-side selection — this detector must not be
  silently promoted into the receive path, and its spec must not be
  used to imply receive sensitivity.

### 2.11 Acceptance pass numbers, lot of five — [OWNER TO SET]
- **Recommended default:** a unit passes only if **all four lanes**
  meet, in the same test (§5): fibre-to-fibre IL ≤6.0 dB (§2.1),
  static ER ≥18 dB (§2.2), Vπ ≤2.5 V (§2.3), EO 3 dB bandwidth
  ≥60 GHz baseline or ≥30 GHz if the fallback is invoked (§2.4),
  pre-FEC BER ≤1e-4 class with post-FEC ≤1e-12 at the §5 test
  conditions (§2.5), heater trim within §2.9, monitor loop locked.
  Lot acceptance: **≥4 of 5 units pass** (§1.20). The fifth unit's
  failure mode is reported either way; 5/5 is not required and 3/5
  is a failed lot, not a renegotiation.
- **Consequence:** these numbers inherit every choice above; setting
  them before §2.1–§2.10 are set would freeze guesses into a
  contract. Conversely, leaving them unset at quote time lets a
  supplier quote against its own pass criteria. They must be set,
  by the owner, before the foundry spend gate (§1.23) opens.

---

## 3. Link budget skeleton

Placeholders are marked `[TBD]`. The allocation column is the
§2.1 recommended default broken down so quotes can be compared
line by line; allocations are TARGETS to be replaced by measured
or quoted values, never presented as measurements.

Per lane, fibre-to-fibre, at quadrature, 1550 nm:

| Term | Symbol | Allocation (TARGET) | Actual | Evidence that replaces the placeholder |
|---|---|---|---|---|
| Laser launch power into fibre | P_launch | `[TBD]` dBm | `[TBD]` | Laser selection datasheet + measured launch at acceptance |
| Connector pair loss | L_conn | 0.4 dB | `[TBD]` | Packaging quote + measured at acceptance |
| Input facet coupling (edge, §2.6) | L_cpl,in | 1.25 dB | `[TBD]` | Foundry/package fibre-attach loss data (§4), then measured |
| Waveguide propagation + bends (~11.5 mm path) | L_prop | 0.5 dB | `[TBD]` | Foundry propagation-loss data (dB/cm) on reference die |
| Y-split + Y-combine excess loss | L_split | 0.5 dB | `[TBD]` | Reference-die data, then measured |
| MZM excess loss at quadrature (excl. splitting) | L_mzm | 1.0 dB | `[TBD]` | Reference-die data, then measured |
| Monitor tap through-loss (~2%, §2.10) | L_tap | 0.1 dB | `[TBD]` | Tap-ratio measurement |
| Output facet coupling | L_cpl,out | 1.25 dB | `[TBD]` | As L_cpl,in |
| Ageing / alignment / temperature margin | L_margin | 1.0 dB | `[TBD]` | Owner-set margin policy; consumed only by measured drift |
| **Total fibre-to-fibre IL** | **L_total** | **6.0 dB** | **`[TBD]`** | Sum of measured terms; pass vs §2.1 |
| Received average power | P_rx = P_launch − L_total | `[TBD]` dBm | `[TBD]` | Derived once P_launch and L_total are real |
| Received OMA (PAM-4 outer levels) | OMA_rx | `[TBD]` dBm | `[TBD]` | Derived from P_rx, ER (§2.2), and drive swing vs Vπ (§2.3) |
| Receiver sensitivity at pre-FEC BER (§2.5) | P_sens | `[TBD]` dBm | `[TBD]` | PHY/receiver selection evidence |
| **Link margin** | **P_rx − P_sens** (OMA basis) | **≥ `[TBD]` dB** | **`[TBD]`** | Must be positive with L_margin intact; a margin that only exists by spending L_margin is reported as zero |

Rules: no term may be filled from a simulation without the label
SIMULATED and the model named; no allocation may be quoted outside
this document without the label TARGET; the budget is not closed
until every `[TBD]` in the Actual column is a measured value from
the lot of five or a quoted value with evidence behind it (§4).

---

## 4. Foundry / package partner scope and evidence before quote

One scope, whoever performs it. The foundry and packaging roles may
be one supplier or two; the scope and the evidence bar do not change
with the supplier, and candidates are interchangeable against this
section until a gate in §6 closes.

**Scope (single statement):** custom modulator through die, fibre
attach, test, five packaged units. In detail:

1. Remap the generic layers (§1, scaffold) to the foundry kit;
   return a DRC/LVS-clean layout report on the remapped design.
2. Fabricate the LightRail Photonic Chip PIC (TFLN, §1.3–§1.10).
3. Fibre attach per §2.6 (edge coupling, 127 µm pitch, fibre-array
   unit at each facet) and package per §2.7.
4. Test each of the five packaged units against §5 and deliver the
   raw test artefacts, not only a summary.
5. Deliver five packaged units meeting §2.11, with the fifth unit's
   data delivered even if it fails.

**Evidence required before any quote is accepted** (a quote without
these is a price for an unknown, and is not comparable):

- **Measured electro-optic bandwidth data** on a reference die of
  the same modulator class: EO S21 plot/data, de-embedding method
  stated, against §2.4. Simulated bandwidth does not substitute.
- **Reference die data:** measured Vπ (or Vπ·L), insertion loss,
  extinction ratio, and propagation loss (dB/cm) from existing
  silicon/PIC of the same process, with test conditions stated.
- **Pad map:** GSG RF pads, termination interface, DC bias, heater,
  and monitor pad positions/pitches as they will exist after remap,
  checked against the scaffold pad geometry.
- **DRC deck remap:** the layer-by-layer mapping from the generic
  layers to the foundry kit, the DRC/LVS deck version, and a clean
  report on the remapped layout (gate G1).
- **Fibre-attach loss data:** measured coupling loss per facet for
  the §2.6 interface (edge, 127 µm pitch), alignment tolerance, and
  the attach process's repeatability across units — this data sets
  L_cpl,in/out in §3 and is the largest single term in the budget.
- **Price split against the envelope:** foundry, fibre attach,
  packaging, and test priced separately, so the §1.21–§1.24 budget
  rules can be applied line by line. Packaging priced explicitly;
  it is the biggest unknown and must not be buried in a lump sum.
- **Schedule as evidence, not commitment:** quoted lead times are
  recorded, but no supplier date becomes the programme critical
  path (§6); the gates close on artefacts.

---

## 5. Acceptance plan — five units, ≥4/5

Same test, every unit, all four lanes. Test conditions fixed before
the lot is built: 1550 nm, quadrature bias with monitor loop closed,
20–30 °C ambient (§2.8), launch power and receiver from the §3
budget once set, baseline 2×200G PAM-4 unless the §2.4 fallback has
been invoked by owner decision and recorded.

Per unit, per lane, measured and recorded:

1. Fibre-to-fibre insertion loss at quadrature (§2.1).
2. Static extinction ratio and bias voltage at quadrature (§2.2).
3. Vπ, DC sweep (§2.3).
4. EO small-signal S21 and 3 dB bandwidth, de-embedded (§2.4).
5. Heater trim power to hold quadrature; monitor photocurrent and
   loop lock over a stated soak (§2.9, §2.10).
6. Eye diagram and pre-FEC BER at rate; post-FEC BER / corrected
   error counts over a stated interval (§2.5). Interval sized from
   the §2.5 measurement-time arithmetic and recorded in the report.
7. Lane-to-lane and direction-to-direction crosstalk spot check:
   BER/eye with neighbouring lanes on vs off, delta recorded.

**Pass/fail artefacts (the deliverable is the evidence, not a
verdict):** for each unit — raw measurement files or instrument
exports for items 1–7, the test setup description (launch power,
receiver, fibre, temperature), the pass/fail line per lane against
§2.11, and a failure-mode note for any failing lane. Lot report:
5 units × 4 lanes table, ≥4/5 determination, and the §3 link budget
with Actual column filled from these measurements.

A unit with three passing lanes is a failing unit. A lot at 3/5 is
a failed lot (§2.11). Re-test is allowed only for a documented test
setup fault, with both runs retained in the artefacts.

---

## 6. Gates — what closes each gate

A gate closes by artefact, not by commitment, meeting, or date. No
vendor and no date is on the critical path; the critical path is
this list, in order, and each gate names its artefact and its owner
of the next action.

| Gate | Closes when this artefact exists | Owner of next action |
|---|---|---|
| G0 — This spec set | §2.1–§2.11 decided by the owner (defaults accepted or changed), recorded in this document | Owner |
| G1 — Foundry remap | Layer remap table + DRC/LVS clean report on the remapped layout (§4) | Candidate foundry, against §4 evidence bar |
| G2 — Evidence before quote | Measured EO bandwidth data, reference die data, pad map, fibre-attach loss data in hand (§4) | Candidate foundry/package partner |
| G3 — Design freeze | G0 + G1 + G2 artefacts reviewed; freeze recorded. Only then may the CHF 10,000 foundry amount be spent (§1.23) | Owner |
| G4 — Quote inside envelope | Itemised quote (foundry / attach / packaging / test) fitting §1.21–§1.27, packaging overrun explicitly owner-decided if present | Candidate supplier; owner accepts or rejects |
| G5 — Driver/PHY selection | Selection evidence mapped line-by-line onto §1.13–§1.19 and §2.3–§2.5, incl. deskew ≥ ±50 ps confirmation (§1.16) and a jitter restatement that closes or honestly carries the §1.18 failure | Programme, parts only (§1.25) |
| G6 — Detector + monitor | Hybrid detector evidence vs §2.10 and a bias-loop design note vs §2.2/§2.9 | Programme / package partner |
| G7 — Lot built | Five packaged units delivered with per-unit test artefacts (§5) | Foundry/package partner |
| G8 — Acceptance | Lot report: ≥4/5 units pass the same test (§5), §3 budget Actuals filled from measurement | Programme; owner accepts the lot |
| G9 — Measured performance on record | Vπ, IL, ER, EO bandwidth, BER from G8 replace every ANALYTIC/TARGET label they cover, in a revised spec | Programme |

Until G9, the LightRail Photonic Chip is **not fab-ready and not
performance-proven**: it is a scaffold layout, an analytic Vπ, and
this spec. That statement stays in every revision until measured
data replaces it.
