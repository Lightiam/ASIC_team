# SerDes / PHY feasibility enquiry pack — DRAFT, UNSENT

**DRAFT — DO NOT SEND without the project lead's explicit approval for
that exact send (named recipients, attachments, NDA terms).**
Role-neutral draft: no personal, company or partner names; role terms
only (project lead, ASIC design partner, photonics foundry partner,
prospective customer). Essential technical names only (SkyWater 130 /
SKY130, PCIe, OCI-MSA). Placeholders are filled in the sent copy only;
this committed draft stays unchanged.

No IP availability, price, licence term or performance figure is
asserted in this pack. Every number below is either the project's own
arithmetic (shown) or a question for the recipient to answer in
writing. Replies and quotes are filed in a private archive, never in
the repository.

---

## 1. Cover note (copy-ready once placeholders are filled)

Subject: SerDes/PHY feasibility and licensing enquiry — photonic
accelerator programme

Hello [name],

We are developing a photonic accelerator (thin-film lithium niobate
photonics via a photonics foundry partner, PCIe Gen5 x16 carrier) and
are evaluating the SerDes/PHY route — license, partner silicon, or
design service — before committing our photonic MPW design to a lane
rate.

To be direct about where we are: our SerDes today is a behavioural
stub with no analog PHY, and we have no validated 400G PAM4. Our
standalone int8 digital die (SKY130) closes 25 MHz setup timing with
DRC and LVS clean (latest local iteration: setup +4.692 ns, slew 0,
cap 0, antenna 0/0, hold input-port only — not full signoff); that
says nothing about PHY feasibility, which is exactly what we are
asking you to evidence. We would rather hear "that baud is not
achievable on that process" now than discover it after tape-out.

Could you answer the questions in §3 (and §4 if it applies to your
route) in writing, including what silicon evidence exists (measured
silicon vs simulation vs roadmap), licence/engagement terms, and cost
and schedule as quoted by you? We are comparing routes on evidence,
not preference, and a written "not feasible at tier X, feasible at
tier Y" is a useful answer.

[Sender name / title / contact — fill in the sent copy only]

## 2. What we are asking you to price / evidence

Lane tiers for a 400 Gb/s aggregate (nominal, before FEC/encoding
overhead; no tier selected yet — selection follows written answers).
Baud = rate/lane ÷ bits/symbol (PAM4 = 2, NRZ = 1); UI = 1000/baud ps.

| Tier | Lanes × rate | PAM4 baud / UI | NRZ baud / UI |
|---|---|---|---|
| T1 | 2 × 200 Gb/s | 100 Gbaud / 10 ps | 200 Gbaud / 5 ps |
| T2 | 4 × 100 Gb/s | 50 Gbaud / 20 ps | 100 Gbaud / 10 ps |
| T3 | 8 × 50 Gb/s | 25 Gbaud / 40 ps | 50 Gbaud / 20 ps |
| T4 | 16 × 25 Gb/s | 12.5 Gbaud / 80 ps | 25 Gbaud / 40 ps |

Open on our side, to freeze with the chosen route: payload vs line
rate, framing/FEC assumption (RS-FEC-class +5.84%, 64b/66b +3.125%,
or Ethernet-style overhead-inclusive lane rates — e.g. 4×100G PAM4
moves 50 → 53.125 Gbaud, 425 Gb/s aggregate line), wavelength
(1310 nm-class vs 1550 nm), OCI-MSA alignment position, and the
electrical drive interface into the photonic modulator. Jitter/BER
targets will be confirmed against the chosen standard/customer
specification; please state the jitter/BER your evidence was measured
against. Host context: PCIe Gen5 x16 carrier
(16 × 32 GT/s × 128/130 = 504.1 Gb/s per direction, arithmetic).

## 3. Questions — any PHY licensor / partner-silicon supplier

1. Named IP/product, process node(s) it is qualified on, and whether
   it can integrate with our digital process or only as separate
   silicon (multi-die/chiplet consequences stated).
2. Maximum baud and modulation per lane, with evidence class for each
   claim: measured silicon (with jitter/BER data), simulation, or
   roadmap. Please answer per tier in §2, including tiers you cannot
   support.
3. PAM4 linearity evidence (level separation / RLM), TX swing and
   equalisation (FFE taps/range), RX CTLE/DFE, CDR architecture and
   lock range, PLL/refclk requirements (frequency, phase-noise mask).
4. TX swing into a modulator driver load, separately from swing into
   a standard electrical load: what load assumptions does your data
   use, and what would you need from us to bound the modulator-drive
   case?
5. Power in pJ/bit and area at each tier you support, labelled
   measured vs datasheet vs simulation; supply rails and sequencing.
6. Digital interface: parallel width/clock per lane, valid/backpressure
   semantics, lane alignment/deskew, gearbox/FEC/PCS inclusion,
   latency; clock domains and CDC responsibilities at the boundary.
7. Testability: PRBS generation/checking, eye-scan/margining,
   loopback modes (digital / PMA / far-end), BER counters,
   calibration (offset, gain, skew, PAM4 linearity) and status
   reporting.
8. Deliverables: hard-macro views (LEF/Liberty/GDS or equivalent),
   behavioural/contract models, integration support, ESD/pad/bump
   requirements, package/channel assumptions your data depends on.
9. Licence/engagement terms as offered: NRE, royalty, field-of-use,
   export limits, term, second-source/exit, support and respin terms.
10. Schedule to integrated silicon and to characterised parts, as
    quoted, with dependencies on our side stated explicitly.
11. Evaluation access before commitment: evaluation board, partner
    silicon, or reference design we may measure, and on what terms.

## 4. Questions — ASIC design partner / SkyWater 130 route

Ask in writing; SKY130 success for the 25 MHz int8 die answers none
of these.

1. What SerDes/PHY IP (if any) is available through you on SkyWater
   130, at what maximum baud/modulation (NRZ/PAM4), with what measured
   silicon evidence, jitter/BER data, and licence terms?
2. Process analog suitability at 12.5 / 25 / 50 / 100 Gbaud:
   transistor fT/fmax, available device options (RF/analog variants),
   metal stack, inductor/MIM availability and Q, supply voltages,
   reliability limits.
3. PLL/CDR, TX driver (swing into the modulator load, not only into a
   standard electrical load), and TIA — in IP, in your design-service
   scope, or on us?
4. PDK/model access: RF/analog models, corner/Monte-Carlo, package
   models, ESD library for high-speed pins, pad/bump options.
5. MPW/shuttle access, mask cost class, schedule, minimum quantities,
   test/characterisation support, known-good-die options — as quoted.
6. If SkyWater 130 cannot reach a tier in §2: what process do you
   recommend, and what does that do to cost/schedule/integration with
   the existing SKY130 digital die (chiplet vs monolithic)?
7. Packaging: substrate/interposer options for 400G-class escapes,
   fibre-attach co-packaging experience, thermal solution.

## 5. Questions — partner/merchant CPO or interconnect-standard route

Only if the project lead approves this route and supplies the
prospective-customer/ROI inputs it is gated on:

1. Interconnect-standard (e.g. OCI-MSA) revision/spec you design to:
   lane rate/modulation definitions, FEC/framing, wavelength plan,
   fibre/interface definition, compliance test regime.
2. Photonic technology position: is thin-film lithium niobate
   acceptable anywhere in your roadmap, or is alignment only via
   silicon photonics? What large-signal evidence (baud, eye, BER)
   would change that?
3. Wavelength volumes/applications you see at 1550 nm vs 1310 nm-class
   for prospective-customer alignment.
4. Electrical interface expectations: host SerDes rate, package/channel
   loss budget, power pJ/bit envelope, thermal limits.
5. What you need from us to open design-file/PDK/timeline discussion:
   prospective-customer commitment form, ROI model inputs, quantities,
   proof-of-concept success criteria.

## 6. How answers will be scored

Evidence, not preference. One column per route, filled from written
replies only; blanks stay blank. Criteria: baud feasibility with data
class (measured > simulation > roadmap); jitter/BER vs targets;
PAM4 linearity; modulator-load drive; pJ/bit + area; process/package/
photonic consequences; digital interface and FEC/PCS inclusion;
testability; deliverables; licence terms as offered; schedule as
quoted; analog staffing required from us; single-source/exit risk;
total quoted cost (NRE + licence + mask/MPW + package + test);
evaluation access. The decision gate must close before the photonic
MPW design is committed to a lane rate the electronics cannot drive
or receive.

## 7. What we provide, and when

- Before NDA: this pack and the §2 summary only.
- Under NDA: full requirements document, interface contract, digital
  die status at exactly the strength in the cover note, carrier
  context.
- Never: photonics foundry partner kit material (under NDA with that
  partner), other suppliers' quotes, or unsigned prospective-customer
  interest presented as a commitment.

## 8. Pre-send checklist (internal — remove from sent copy)

- [ ] Project lead approves recipient(s), route (§3/§4/§5), attachments.
- [ ] Recipient name/address verified from a known contact, not guessed.
- [ ] Tier/framing ask frozen or provisional-freeze exceptions named,
      so replies are scoreable.
- [ ] Placeholders filled in the sent copy only; committed draft unchanged.
- [ ] No price/date/performance figure added that a partner has not quoted.
- [ ] §5 route only with prospective-customer/ROI inputs approved.
- [ ] Sent copy + replies filed in the private archive, not the repo.
- [ ] Scoring matrix updated from the written reply, blanks left blank.
