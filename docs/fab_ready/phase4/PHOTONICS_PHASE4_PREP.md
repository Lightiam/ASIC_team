# Phase 4 — Photonics measurement preparation slice

**Status: PREPARE ONLY. NOT FAB-READY. No stock dies are in hand on
current record, no measured modulator data exists in the programme
record, and there is no validated 400G PAM4. Nothing in this document
is a claim of achieved optical performance, foundry-slot confirmation,
or partner commitment. No enquiry has been sent by this slice.**

Role-neutral document: no personal, company or partner names; role
terms only (project lead, photonics foundry partner, packaging
partner, prospective customer). Essential technical names only
(TFLN/PPLN, PAM4, PCIe, OCI-MSA).

**Finish line:** full photonic accelerator, fab-ready, including
SerDes/PHY and photonics. No negotiation, no rush. A step is done only
when its exit evidence exists, is archived with hashes, and is signed
off by the project lead. The March 2027 MPW date is a target slot,
not a reason to skip measurement.

**Claim split — never blurred:**

1. Shuttle tile — submission-ready. Not the product.
2. Standalone int8 die — digital core evidence only (setup closure at
   25 MHz, DRC/LVS clean, slew/cap/antenna zero in the latest merged
   configuration, input-port hold disposition still open). **Not full
   signoff, not fab-ready**, and digital closure evidences nothing
   optical.
3. Full photonic product — **NOT fab-ready.** Photonics are analytic
   models with no hardware I/O; stock photonics dies are **not
   validated for large-signal 400G PAM4** on current record.

**Tagging rule:** every number is **[EVIDENCED]** (programme record /
arithmetic shown), **[ASSUMPTION]** (working value until replaced), or
**[TO CONFIRM]** (from a written partner reply, datasheet, or governing
standard — never from memory). No costs are stated: every money or
schedule figure must come from a written quote.

Inputs read for this slice: existing stock-die measurement plan
(`docs/PHOTONICS_MEASUREMENT_PLAN.md`, stages 1–3), Phase 3 SerDes/PHY
preparation (optical interface checklist, lane tiers), Phase 0
decision pack (foundry-lock and packaging gates), step-by-step plan
Phase 4 steps 19–21.

---

## 1. Where Phase 4 stands

| Step | Content | Prep | Exit |
|---|---|---|---|
| 19 | Stock-die measurement: passive, small-signal, large-signal | plan written, equipment/data templates below | 0% — no dies, no data |
| 20 | Custom MPW design, DRC, submission | checklist below | 0% — no slot confirmation, no frozen design |
| 21 | Photonic–electronic co-design: driver/TIA, thermal, control | interface list below | 0% — needs measured device data + Phase 3 route |

**Phase 4 overall: ~35% preparation, 0% exit.** Preparation is real
(plan, gates, templates); exit requires hardware and measured data.

Known stock-die facts on record **[EVIDENCED]**: bare TFLN modulator
dies, 5 × 10 mm, 4–8 Mach–Zehnder modulators per die, 127 µm pitch
0° edge coupling, GSG pads 65 µm / 100 µm pitch, no attached fibres,
no monitor photodiodes on stock dies (dedicated run only), passive
structures (waveguides/coupler) are custom-run items, DC bias pads
possible in a custom run. Stock-lot written confirmation (dies, grade,
lead time, price, included data) is still outstanding **[TO CONFIRM]**.

## 2. Step 19 — measurement campaign, ready to execute

Order is fixed: passive → small-signal → large-signal. A later stage
never substitutes for an earlier one, and no stage upgrades the claim
beyond what it measured.

### 2.1 Before dies arrive (checklist)

- [ ] Written stock-lot confirmation: die count, grade
      (optical/mechanical), modulator count per die, included
      small-signal data, lead time, price, shipping/handling terms.
- [ ] Carrier + fibre-attach route quoted as one lot with test access
      (Phase 5 dependency): bare-die probing alone does not give
      repeatable optical numbers.
- [ ] Bench inventory confirmed: tunable laser covering the operating
      band **[TO CONFIRM wavelength position, Phase 3]**, polarisation
      control, optical power meter, calibrated attenuator, GSG probes
      at 100 µm pitch, bias supplies with current limit, temperature
      stage/chuck, microscope/facet inspection.
- [ ] RF chain for stage 2: vector network analyser + lightwave
      component analyser or equivalent, calibration kit, de-embedding
      plan (probe-tip calibration, cable/fixture loss recorded).
- [ ] Large-signal chain for stage 3 identified but **not** booked
      until stages 1–2 pass: PAM4-capable driver or arbitrary
      waveform generator + RF amplifier with documented swing at the
      die pads, sampling oscilloscope with optical module of adequate
      bandwidth, error detector / receiver if BER is to be claimed.
- [ ] Data schema (§2.5) and archive location agreed before first
      measurement; raw files hashed on capture.

### 2.2 Stage 1 — incoming / passive

Per die, per modulator: facet/pad inspection record, insertion loss,
extinction ratio over DC bias sweep, Vπ (DC and low frequency), bias
point and drift over ≥1 hour, attach loss per channel (from the
packaging route), polarisation dependence. Reference waveguides/
couplers measured if present on the die type supplied.

Gate to stage 2: majority of modulators measurable end-to-end;
loss/extinction/Vπ inside the foundry-stated range
**[TO CONFIRM range in writing]**; outliers listed per die, not
averaged away.

### 2.3 Stage 2 — small-signal RF

Electro-optic S21 bandwidth with calibrated GSG probing and
de-embedding stated; S11 return loss and electrode termination;
bias dependence of bandwidth; comparison against foundry-supplied
small-signal data die-by-die.

Gate to stage 3: measured EO bandwidth consistent with the target
baud class from the Phase 3 lane tier **[TO DECIDE tier]** on the
majority of modulators, or the tier assumption is revised in writing.
Small-signal bandwidth alone never supports a PAM4 claim.

### 2.4 Stage 3 — large-signal

NRZ eye at increasing baud steps as equipment allows, then PAM4 eye:
level separation / linearity (RLM-style metric where applicable),
extinction, TDECQ-style metrics only if the measurement chain supports
them, drive swing actually delivered at the pads recorded. BER versus
received power only with a suitable receiver; otherwise results are
reported as eye-only, labelled eye-only.

Claim rule: "400G PAM4 validated" requires an end-to-end PAM4
measurement at the frozen lane configuration (Phase 3 tier + FEC
assumption stated), not a single-modulator eye at an unstated baud.
Until then every external wording keeps "not validated".

### 2.5 Data schema (per measurement)

`die_id, modulator_id, stage, date, operator_role, bench_id,
calibration_id, wavelength_nm, temperature_c, bias_v, drive_swing_vpp,
baud_gbaud, modulation, insertion_loss_db, extinction_db, vpi_v,
eo_bw_ghz, attach_loss_db, raw_file, raw_sha256, notes`

Aggregates report median and spread across dies/modulators, never
best-die only. Attach-loss distribution feeds the Phase 5 yield gate
(4 of 5 packaged links passing the same acceptance test first build).

### 2.6 Link-budget template (rebuild from measured data)

```text
P_rx = P_laser
       - coupler/edge-coupling loss      [measured stage 1]
       - modulator insertion loss        [measured stage 1]
       - fibre-attach loss (per attach)  [measured, distribution]
       - connector/splice losses         [ASSUMPTION until built]
       - ageing/temperature margin       [ASSUMPTION, stated]
Require: P_rx >= receiver sensitivity at target BER [TO CONFIRM]
         + operating margin              [TO DECIDE]
```

Every term carries its tag; an analytic budget is labelled analytic.

## 3. Step 20 — custom MPW readiness

- [ ] Written slot position: target March 2027 slot availability,
      design-freeze date, submission format, DRC deck / foundry-kit
      version, price as quoted. No external date promised before this.
- [ ] Process-variant decision recorded with foundry recommendation
      (core vs plus-class offering) after stage 1–2 data, not before.
- [ ] Design content list frozen: modulators, passive structures,
      monitor photodiodes (dedicated-run item), DC bias pads,
      test structures for the §2 measurements on the custom die.
- [ ] Photonic layout passes foundry DRC with kit version recorded;
      electrical pad map reconciled with driver/TIA interface (§4)
      and package escape (Phase 5).
- [ ] Fallback: next available slot identified; readiness gates the
      date, not the reverse.

## 4. Step 21 — photonic–electronic co-design interfaces

To freeze jointly with Phase 3 (SerDes/PHY) and Phase 5 (packaging):
driver output swing/impedance into the measured modulator load;
termination strategy; bias control loop (no monitor photodiode on
stock dies — external tap or dither scheme **[TO DECIDE]**); receiver
photodetector/TIA pairing and sensitivity; thermal tuning power and
control; laser source (integrated vs external CW), wavelength
accuracy and safety class; fibre count and egress per lane tier.

## 5. Decisions needed from the project lead

1. Approve sending the stock-lot follow-up enquiry (companion draft,
   unsent) and name the recipient route.
2. Wavelength position (1310 nm-class vs 1550 nm) — shared with
   Phase 3; gates bench and die selection.
3. Bench route: in-house build, partner lab, or packaging-partner
   test bundle — with budget shape (figures only from quotes).
4. MPW slot stance: hold target March 2027 pending stage 1–2 data,
   or request written slot terms now.
5. Acceptance thresholds for stage gates (§2.2–2.4) once foundry
   ranges are in writing.

## 6. Exit criteria (Phase 4)

1. Stock-die position confirmed in writing; dies received and logged.
2. Stage 1–2 results recorded per §2.5 with raw data archived and
   hashed; stage 3 attempted only after gates pass.
3. Link budget rebuilt from measured terms; PAM4 wording matches
   measured evidence exactly.
4. MPW slot, variant, and design content confirmed in writing, or a
   recorded decision to take a later slot.
5. Co-design interface list (§4) frozen with Phase 3/5 owners.
