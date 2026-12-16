# SerDes make-vs-license decision brief (Phase 0, step 2 / D-01)

**For: the project lead (decision) + the CTO, CTO (technical
recommendation). Status: evidence only — no route recommended here, no
decision taken.** No partner cost, licence term, performance figure, or
date is asserted; none has been quoted. Full product **NOT fab-ready**;
SerDes today is a behavioural stub, ~6,000× bandwidth gap, no validated
400G PAM4.

## 1. Why this gates everything

The PHY is a hard analog macro: process, voltage, pads/ESD, PLL/CDR,
package escapes, and modulator drive all follow from it. Until D-01
closes, product floorplan (G-01), pad ring (G-02), packaging (G-06), and
carrier SI (G-07) are provisional, and the photonics foundry partner MPW design must not be
committed to a lane rate the electronics cannot drive/receive
(21 Mar 2027 slot is a target, unconfirmed). the external advisor's constraint
applies: technology/foundry fixed this quarter or March 2027 re-plans.

Lane tiers (nominal, pre-overhead; `SERDES_REQUIREMENTS.md` §1):
T1 2×200G PAM4 100 Gbaud · T2 4×100G PAM4 50 Gbaud · T3 8×50G PAM4
25 Gbaud · T4 8×50G NRZ 50 Gbaud · T5 16×25G NRZ 25 Gbaud ·
T6 16×25G PAM4 12.5 Gbaud. PAM4 halves baud but pays ~9.5 dB intrinsic
SNR penalty and linearity demands; more lanes pay in PIC/fibre/driver
count, power, escapes. Framing/FEC overhead moves the baud a vendor must
hit (e.g. T2 50 → 53.125 Gbaud Ethernet-style) — freeze payload-vs-line
and FEC before quoting.

## 2. Options

### A. License qualified PHY IP for the ASIC process
- **Upside:** measured-silicon evidence possible; fastest credible route
  to a hard macro with LEF/Liberty/GDS, test/calibration features.
- **Downside/unknowns:** IP availability on the chosen process, licence
  cost/royalty/field-of-use/export limits, single-source lock-in,
  integration support quality — **all unknown until quoted in writing**.
  May force a process change away from SKY130 (respins digital core,
  new PDK/pad libraries).
- **Evidence required:** named IP, process qualification, max baud/
  modulation with jitter/BER data class (measured vs sim vs roadmap),
  pJ/bit + area at tier, deliverables, terms as offered.

### B. Partner route via ASIC design partner / SkyWater 130 nm
- **Upside:** existing ASIC partner relationship (Hsinchu, SKY130 route);
  keeps digital die process if feasible; possible design-service scope.
- **Downside/unknowns:** scope **not yet agreed**; whether any SerDes IP
  exists through ASIC design partner on SKY130, and at what baud, is unanswered.
  SKY130 success at 25 MHz digital evidences nothing at 12.5–100 Gbaud.
  Analog suitability (fT/fmax, RF devices, metal stack, inductor/MIM,
  supplies) must be evidenced, not extrapolated.
- **Evidence required:** written answers to `SERDES_REQUIREMENTS.md` §7
  (IP, baud, silicon evidence, PLL/CDR/driver/TIA ownership, PDK/models,
  MPW/mask/schedule as quoted, fallback process + chiplet-vs-monolithic
  consequence, packaging).

### C. Partner/merchant SerDes or CPO silicon alongside the project PIC/ASIC
- **Upside:** decouples PHY process from digital/PIC; bench evidence on
  evaluation/partner silicon before committing; partner/OCI-MSA
  alignment may live here.
- **Downside/unknowns:** multi-die package complexity, channel between
  dies, supply/roadmap dependence, margin/IP position, partner gate:
  no design-file/PDK/timeline discussion until end customer + ROI known
  (POC/production, quantities unconfirmed); their route is silicon
  photonics, not TFLN; 1550 nm limited volumes.
- **Evidence required:** named silicon, interface definition (electrical
  + optical), evaluation access, supply terms as quoted, what evidence
  would make TFLN acceptable in that roadmap.

### D. Design in-house
- **Upside:** IP ownership, no licence/royalty, process freedom.
- **Downside/unknowns:** **no analog/SerDes design capability is
  currently evidenced in the team record.** Credible only with named
  designer(s) who have shipped SerDes at comparable baud, RF/analog
  PDK/models, lab/BERT access, and a test-chip cycle budgeted.
- **Evidence required:** staffing proof, tool/model access, test-chip
  plan, schedule with respin allowance. Without these, D is not a plan,
  it is a hope — the brief records that plainly for project lead/CTO to judge.

### E. Reduce tier / re-scope interface to what is obtainable
- **Upside:** T5/T6 (25 / 12.5 Gbaud) widen the licensable/buildable set;
  earlier measured link, even if aggregate or lane count differs from
  the 400G headline; protects MPW from an undrivable lane rate.
- **Downside:** 16 optical lanes/direction class (fibre attach, drivers,
  power, escapes); possible customer/OCI-MSA mismatch; headline claim
  must shrink to exactly what is proven.
- **Evidence required:** same scoring as A–C at the reduced tier +
  packaging consequence (G-06) + customer acceptance.

Options combine (e.g. C now for bench evidence, A later for integration;
E as first lot, T2/T1 as roadmap) — sequencing is the project lead's call with the CTO.

## 3. Scoring sheet (fill from written replies only; blanks stay blank)

| Criterion | A License | B ASIC design partner | C Merchant | D In-house | E Reduced tier |
|---|---|---|---|---|---|
| Baud feasibility, written data at tier | | | | | |
| Silicon evidence class (measured/sim/roadmap) | | | | | |
| IP/licence terms in writing | | | | | |
| Time to characterised silicon (as quoted) | | | | | |
| Power pJ/bit + area at tier | | | | | |
| Analog staffing required from the project | | | | | |
| Process impact on digital die / PIC | | | | | |
| Package/channel consequence | | | | | |
| Single-source / exit / second source | | | | | |
| Total cost NRE+licence+mask+package+test (as quoted) | | | | | |

Power framing **[ASSUMPTION arithmetic only]**: at 400 Gb/s,
5/10/20 pJ/bit = 2.0/4.0/8.0 W before laser/thermal/DSP. No vendor
figure exists yet; requirement comes from thermal envelope + ROI.

## 4. What must happen before the project lead can decide on evidence

1. the CTO recommendation: tier + framing/FEC freeze, wavelength position.
2. Enquiry pack sent (the project lead approves recipient/attachments; pack prepared,
   unsent: `../partner_packs/SERDES_PHY_ENQUIRY_PACK.md`) to ASIC design partner
   and/or licensors; partner/OCI-MSA questions separately
   (`SERDES_REQUIREMENTS.md` §8), gated on end customer/ROI inputs.
3. Written replies scored in §3; photonics foundry partner large-signal stock-die data
   bounds what the modulator can accept (driver swing/baud).
4. Budget consequence stated (D-05) from quotes — no internal estimate
   presented as a quote.

**Deferral cost:** G-01/G-02/G-06/G-07 wait; floorplan work before D-01
is likely redone; MPW lane-rate commitment stays blocked.

## 5. Decision record (blank — the project lead's, the CTO recommending)

```
the CTO recommendation (route + tier + rationale): ______________
the project lead decision (A/B/C/D/E or sequence): ______________________________
Tier + framing/FEC frozen: __________________________________________
Budget consequence (quoted source): _________________________________
Review trigger / exit condition: ____________________________________
Signed: Project lead __________  Date ______
```
