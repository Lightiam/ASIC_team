# SerDes / PHY requirements — the project full photonic accelerator

**Status: NOT FAB-READY. Requirements document only — nothing here is a claim
of achieved performance, IP availability, standards compliance, or silicon
validation. Nothing merged; Mac hardening untouched by this document.**

Date: 2026-12-14. Repo context: https://github.com/Lightiam/ASIC_team
Sources: `~/memory/topics/asic-eda.md`,
`~/workspace/proactivity/PhaseC_Step4_Result_Dec14_2026.md`,
`~/workspace/proactivity/Int8_GDS_Signoff_Sheet_Dec13_2026.md`,
partner meeting record Dec 9, 2026 (`~/memory/topics/broadcom.md`).

## 0. Where we actually are

- SerDes today is a **behavioural stub**: no analog PHY, no TX driver, no
  receiver/CDR, no PLL, no package/channel model. Recorded bandwidth gap is
  **~6,000×** versus the photonic-link target. Arithmetic illustration only:
  400 Gb/s ÷ 6,000 ≈ 66.7 Mb/s implied stub-class rate — the stub's actual
  modelled rate must be read from the RTL and recorded, not inferred.
- The standalone INT8 die (`nce_axi_int8_top`, SkyWater SKY130) closing
  25 MHz setup at 40 ns all reported corners (Phase C step 4, worst
  +4.211 ns max_ss) proves **nothing** about SerDes feasibility: 25 MHz
  digital logic and 25–100 Gbaud analog PHY differ by ~3 orders of
  magnitude in signalling rate and by discipline (analog/RF design, jitter,
  signal integrity, packaging).
- photonics foundry partner stock TFLN dies are **NOT validated for large-signal 400G PAM4**
  (no large-signal eye/BER evidence on record). Small-signal or analytic
  photonics models do not substitute.
- partner Dec 9, 2026 context: their 400G PAM4 CPO route is **Silicon
  Photonics, not TFLN**; Davisson at **200G PAM4/lane**; **1550 nm not
  hyperscaler-adopted / limited volumes**; **OCI-MSA proposed**. partner
  will not discuss design files/PDK/timeline/quantities until end customer
  and ROI are known. POC-vs-production, quantities, ROI: unconfirmed.
- Carrier context: PCIe Gen5 x16. ASIC route context: ASIC design partner / SkyWater
  130 nm. Photonic MPW context: photonics foundry partner, 21 March 2027. **These are three
  separate schedules** (carrier board, electronic ASIC, photonic PIC) and
  must not be conflated into one "tape-out" date.

## 1. Lane-budget math (explicit)

Definitions used throughout:

- Bits per symbol: NRZ = 1, PAM4 = 2.
- `baud (Gbaud) = line rate per lane (Gb/s) ÷ bits per symbol`
- `unit interval UI (ps) = 1000 ÷ baud (Gbaud)`
- `Nyquist frequency (GHz) = baud ÷ 2` — the channel/PIC/driver chain must
  have usable response around and beyond Nyquist; exact bandwidth
  requirement is a REQUIREMENT TO CONFIRM per chosen standard (§4).
- `aggregate line rate = lanes × line rate per lane`

### 1.1 Nominal tiers (clean numbers, before overhead)

| Tier | Lanes × rate/lane | Modulation | Baud/lane | UI | Nyquist | Aggregate |
|---|---|---|---|---|---|---|
| T1 | 2 × 200 Gb/s | PAM4 | 200÷2 = **100 Gbaud** | 10 ps | 50 GHz | 2×200 = **400 Gb/s** |
| T2 | 4 × 100 Gb/s | PAM4 | 100÷2 = **50 Gbaud** | 20 ps | 25 GHz | 4×100 = **400 Gb/s** |
| T3 | 8 × 50 Gb/s | PAM4 | 50÷2 = **25 Gbaud** | 40 ps | 12.5 GHz | 8×50 = **400 Gb/s** |
| T4 | 8 × 50 Gb/s | NRZ | 50÷1 = **50 Gbaud** | 20 ps | 25 GHz | 8×50 = **400 Gb/s** |
| T5 | 16 × 25 Gb/s | NRZ | 25÷1 = **25 Gbaud** | 40 ps | 12.5 GHz | 16×25 = **400 Gb/s** |
| T6 | 16 × 25 Gb/s | PAM4 | 25÷2 = **12.5 Gbaud** | 80 ps | 6.25 GHz | 16×25 = **400 Gb/s** |

Reading the table: halving baud (PAM4 vs NRZ at same rate, or more lanes)
relaxes analog bandwidth/jitter but PAM4 pays ~9.5 dB intrinsic SNR penalty
(3 stacked eyes, 1/3 eye height at same swing: 20·log10(3) ≈ 9.54 dB) and
demands linearity; more lanes pay in PIC count, fibre attach, driver/TIA
count, power, and package escapes. T1 (2×200G, Davisson-class) is the
hardest analog problem; T5/T6 are the de-risking end. **No tier is selected
yet — selection is a decision gate (§6), not an assumption.**

### 1.2 FEC / encoding overhead — ASSUMPTIONS, labelled

"400G" is ambiguous until we state whether it is payload or line rate.
Worked examples below are **assumptions to confirm against the chosen
standard**, not claims of compliance with any standard:

- **ASSUMPTION A1 (RS-FEC, KP4-like RS(544,514)):** overhead factor
  544÷514 = 1.0584 (+5.84%).
  - If line rate = 400 Gb/s → payload = 400 × 514÷544 = **377.9 Gb/s**.
  - If payload = 400 Gb/s → line rate = 400 × 544÷514 = **423.3 Gb/s**.
- **ASSUMPTION A2 (64b/66b encoding):** overhead factor 66÷64 = 1.03125
  (+3.125%). Payload 400 → line 400 × 66÷64 = **412.5 Gb/s**; line 400 →
  payload 400 × 64÷66 = **387.9 Gb/s**.
- **ASSUMPTION A3 (Ethernet-style overhead-inclusive lane rates, reference
  only):** 100G PAM4 lanes commonly run 53.125 Gbaud (106.25 Gb/s/lane),
  so 4 lanes = **425 Gb/s line** for 400 Gb/s payload-class service;
  50G PAM4 lanes at 26.5625 Gbaud (53.125 Gb/s/lane) × 8 = **425 Gb/s**;
  25G NRZ lanes at 25.78125 Gb/s × 16 = **412.5 Gb/s**. Whether the project
  targets an Ethernet PCS/FEC stack, a proprietary framing, or raw lanes
  is **TO CONFIRM** — it changes baud, FEC latency, and BER targets.
- A1 and A2 must not be blindly stacked: in real stacks the PCS/FEC
  ordering determines the true factor. The requirement is: **freeze one
  framing/FEC assumption in writing before any PHY spec is quoted.**

Per-lane baud under A3-style overhead (the numbers a PHY vendor will
actually ask for): T2 → 53.125 Gbaud, T3 → 26.5625 Gbaud, T5 →
25.78125 Gbaud NRZ, T1 → ~106.25 Gbaud if 200G/lane carries the same
overhead ratio (212.5 Gb/s/lane) — TO CONFIRM against Davisson/OCI-MSA
definitions (§8).

### 1.3 Host-side budget: PCIe Gen5 x16 carrier

- Gen5 signalling: 32 GT/s/lane, NRZ, 128b/130b encoding.
- Effective per direction: 16 lanes × 32 GT/s × 128÷130
  = **504.1 Gb/s ≈ 63.0 GB/s per direction** (full duplex: each direction
  separately).
- Margin vs 400 Gb/s payload in one direction: 504.1 ÷ 400 = **1.26×**
  before PCIe TLP/DMA overhead, flow-control, and host memory bandwidth.
  Raw math says the bus is not the first bottleneck for a single 400G
  direction; **sustained** throughput after protocol overhead, DMA engine
  design, and host/root-complex behaviour is a REQUIREMENT TO CONFIRM by
  measurement on the actual carrier, not by this arithmetic.
- Open: bifurcation/retimer needs, slot power/thermal envelope, whether
  the accelerator datapath (not just the link) can source/sink 400 Gb/s —
  internal fabric and memory bandwidth are currently unspecified and are
  part of the ~6,000× gap, not solved by buying a PHY.

### 1.4 Power budget framing (targets TO CONFIRM, not claims)

- Express PHY+driver+TIA power as pJ/bit at the chosen tier:
  `power (W) = energy/bit × aggregate rate`. Illustrative arithmetic only:
  at 400 Gb/s, 5 pJ/bit = 2.0 W, 10 pJ/bit = 4.0 W, 20 pJ/bit = 8.0 W —
  before laser, thermal tuning, DSP/FEC, and host ASIC logic. The actual
  pJ/bit requirement must come from the carrier thermal envelope and the
  end-customer/ROI discussion; no vendor number is quoted here because
  none has been obtained.

## 2. Electrical interface requirements (TO CONFIRM each)

1. Differential impedance and termination (e.g. 100 Ω diff — confirm),
   coupling (AC/DC), common-mode range, TX swing (mVppd) into the
   modulator driver load vs into a standard electrical load — these are
   different loads and must be specified separately.
2. TX equalisation (FFE taps/range), RX equalisation (CTLE/DFE taps),
   CDR architecture and lock range, PLL/refclk requirements (frequency,
   phase-noise/jitter mask), clock forwarding vs embedded clock.
3. Channel definition: package + interposer/substrate + board trace loss
   budget at Nyquist (dB), crosstalk budget, return-loss mask. No channel
   model exists yet — creating one is a deliverable, not an assumption.
4. Supply rails, sequencing, ESD strategy for high-speed pins (ESD
   capacitance vs bandwidth trade-off), pad/bump map and escape routing.
5. Digital interface to the accelerator fabric: width/clock of the
   parallel interface (e.g. bits × MHz must equal lane rate — show the
   math for the chosen tier), gearbox/FEC placement, latency budget.
6. Testability: PRBS generation/checking, eye-scan/margining, loopback
   modes, calibration (offset, gain, skew — PAM4 needs level linearity
   calibration), built-in BER counters.

## 3. Optical interface requirements (TO CONFIRM each)

1. Wavelength decision: 1310 nm-class vs 1550 nm, explicitly weighed
   against partner's "1550 nm not hyperscaler-adopted, limited volumes"
   input and photonics foundry partner TFLN device availability at each wavelength. This is
   a market + device decision, not a default.
2. Modulator: Vπ (and Vπ·L), electro-optic bandwidth (small-signal S21
   **and** large-signal eye at target baud), insertion loss, extinction
   ratio, chirp, linearity (PAM4 level separation / RLM), drive swing
   required from the electrical driver, bias control loop.
3. Receiver: photodetector responsivity/bandwidth, TIA noise/sensitivity,
   overload, optical power budget shown as an explicit equation:
   `P_rx = P_laser − Σ losses (coupler, modulator IL, fibre attach,
   connectors, margin)` with every term measured or labelled assumed.
4. Laser source: integrated vs external CW, wavelength grid/accuracy,
   RIN, linewidth, power, safety class, thermal tuning power and control.
5. Fibre attach: edge vs grating coupling, alignment tolerance, attach
   loss distribution (not just best die), rework/yield, fibre count =
   lane count implications per tier (T5/T6 need 16 optical lanes/direction
   class routing; T1 needs 2 but at 100+ Gbaud each).
6. photonics foundry partner stock-die evidence gap: before any 400G PAM4 claim, require
   large-signal measurement on the actual die type — eye diagram and BER
   vs received power at the target baud/modulation, with the actual driver
   swing. Until then: **not validated**.

## 4. Jitter / BER targets — REQUIREMENTS TO CONFIRM, not claims

No target below is asserted as met, achievable on SkyWater 130 nm, or
required by a named standard until the framing/standard choice (§1.2) is
frozen and the numbers are taken from that standard or the customer spec:

| Item | Requirement to confirm |
|---|---|
| Pre-FEC BER threshold | Value implied by chosen FEC (KP4-class thresholds are ~10⁻⁴ order — confirm exact figure from the standard text, do not quote from memory) |
| Post-FEC BER | e.g. ≤10⁻¹² or stricter per customer — confirm; also error-floor / burst behaviour |
| Total jitter at target BER | TJ budget split RJ/DJ, in ps and UI at chosen baud (UI from §1.1: 10–80 ps) |
| TX jitter generation / RX jitter tolerance | Masks vs frequency, per chosen standard |
| Eye height/width, SNR, PAM4 linearity (RLM) | At TX output and at RX slicer, after equalisation |
| Refclk phase noise / integrated jitter | Over the CDR-relevant integration band |
| Link training / adaptation time, FEC latency | ns/µs budget vs accelerator use case |

Acceptance method for each: simulation (with extracted package/channel),
bench measurement (BERT/eye), and on-silicon margining — in that order,
with pass criteria written **before** measurement.

## 5. What "done" looks like (staged, no tier skipped silently)

- **Stage 0 (now):** behavioural stub; ~6,000× gap; no PHY. Claim allowed:
  none beyond stub existence.
- **Stage 1:** framing/FEC + tier frozen in writing (§1.2, §6); channel and
  optical budget models with assumed terms labelled; photonics foundry partner large-signal
  measurement plan executed on stock dies at the lowest-baud tier first.
- **Stage 2:** PHY path chosen (make/license/partner silicon, §6) with
  written feasibility evidence for the chosen baud on the chosen process.
- **Stage 3:** electrical loopback + optical link BER at target baud on
  bench hardware (evaluation board / partner silicon acceptable if
  labelled as such).
- **Stage 4:** integrated ASIC+PIC link, BER/jitter vs §4 targets,
  package/fibre-attach yield data. Only after Stage 4 evidence exists may
  any "400G PAM4" capability wording be used, and only at the tier proven.

## 6. Make-vs-license decision gate

Decide per tier; criteria scored with evidence, not preference. Gate must
close **before** committing the 21 Mar 2027 photonics foundry partner MPW design to a lane
rate the electronics cannot drive/receive.

| Criterion | Evidence required |
|---|---|
| Baud feasibility on available process | Written vendor/foundry data at target Gbaud, not extrapolation from 25 MHz digital |
| IP availability & licence terms | Named IP, licence cost/royalty, field-of-use, export limits — obtained in writing; none assumed here |
| Time to silicon | Design + tape-out + bring-up schedule vs MPW and customer dates |
| Power (pJ/bit) & area | Vendor datasheet or measured silicon, at target tier |
| Analog design staffing | Named designer(s) with shipped SerDes at comparable baud, or explicit gap |
| Risk | Single-source, process portability, second-source/exit |
| Integration | Digital interface, FEC/PCS inclusion, test/calibration features (§2.6) |
| Total cost | NRE + licence + mask/MPW + package + test, vs ROI/end-customer gate partner raised |

Options to evaluate (none pre-judged): license PHY IP for the ASIC process;
use partner/merchant SerDes or CPO silicon alongside the project PIC/ASIC;
build in-house (only with staffing evidence above); reduce tier
(T5/T6 first) to match what is licensable/buildable.

## 7. ASIC design partner / SkyWater 130 nm feasibility questions

Ask in writing; **no IP availability, cost, or performance is asserted
here.** SkyWater SKY130 success for the 25 MHz INT8 die does not answer
any of these:

1. What SerDes/PHY IP (if any) is available through ASIC design partner on SkyWater
   130 nm, at what max baud/modulation (NRZ/PAM4), with what measured
   silicon evidence, jitter/BER data, and licence terms?
2. Process analog suitability at 12.5 / 25 / 50 / 100 Gbaud: transistor
   fT/fmax, available device options (RF/analog variants), metal stack,
   inductor/MIM availability and Q, supply voltages, reliability limits.
3. PLL/CDR, TX driver (swing into modulator load), TIA — in IP, in
   ASIC design partner design service scope, or on the project?
4. PDK/model access: RF/analog models, corner/Monte-Carlo, package models,
   ESD library for high-speed pins, pad/bump options.
5. MPW/shuttle access, mask cost class, schedule, minimum quantities,
   test/characterisation support, known-good-die options.
6. If 130 nm cannot reach the chosen tier: what process does ASIC design partner
   recommend, and what does that do to cost/schedule/integration with the
   existing SKY130 digital die (chiplet vs monolithic)?
7. Packaging: substrate/interposer options for 400G-class escapes,
   fibre-attach co-packaging experience, thermal solution.

## 8. partner / OCI-MSA alignment questions

For the partner management pack and follow-ups (end customer/ROI
gate noted in §0 — POC vs production, quantities, timeline still
[TO CONFIRM] on our side first):

1. OCI-MSA: which revision/spec, lane rate/modulation definitions
   (200G PAM4/lane Davisson assumptions), FEC/framing, wavelength plan,
   fibre/interface definition, compliance test regime?
2. Silicon Photonics vs TFLN: is TFLN acceptable anywhere in their CPO
   roadmap, or is alignment only via SiPh? What evidence would change
   that (large-signal data at what baud/BER)?
3. 1550 nm: what volumes/applications do they see, and what wavelength
   would they require for hyperscaler alignment?
4. Electrical interface expectations: host SerDes rate, package/channel
   loss budget, power pJ/bit envelope, thermal limits for CPO.
5. What do they need from the project to open design-file/PDK/timeline
   discussion: end customer identity/commitment form, ROI model inputs,
   quantities, POC success criteria?
6. Davisson 200G/lane: electrical and optical interface definitions we
   should design to if T1 is ever targeted; interoperability testing path.

## 9. Open items / owners (fill in, do not guess)

- [ ] Freeze framing/FEC assumption (§1.2) and tier (§1.1) — owner/date.
- [ ] Record stub's actual modelled rate; restate 6,000× gap precisely.
- [ ] photonics foundry partner large-signal measurement plan + results at lowest tier.
- [ ] ASIC design partner written answers (§7); partner/OCI-MSA answers (§8).
- [ ] Channel/package model; optical budget with measured terms (§3.3).
- [ ] Jitter/BER targets copied from chosen standard/customer spec (§4).
- [ ] Make-vs-license gate scored and signed (§6) before MPW commitment.
