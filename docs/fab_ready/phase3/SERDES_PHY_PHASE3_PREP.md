# Phase 3 — SerDes / PHY preparation slice

**Status: PREPARE ONLY. NOT FAB-READY. No analog PHY exists, no lane tier
is frozen, no make-vs-license route is chosen, nothing in this document
is a claim of achieved performance, IP availability, standards
compliance, or silicon validation. No enquiry has been sent and no
external commitment exists.**

Role-neutral document: no personal, company or partner names; role terms
only (project lead, ASIC design partner, photonics foundry partner,
prospective customer). Essential technical names only (SkyWater 130 /
SKY130, PCIe, OCI-MSA).

**Finish line:** full photonic accelerator, fab-ready, including
SerDes/PHY and photonics. No negotiation, no rush. A step is done only
when its exit evidence exists, is archived with hashes, and is signed
off by the project lead.

**Claim split — never blurred:**

1. Shuttle tile — submission-ready. Not the product.
2. Standalone int8 die (SKY130) — latest local iteration: setup
   +4.692 ns at 25 MHz (40 ns), slew 0, cap 0, antenna 0/0, hold
   −0.665 ns input-port only. **Not full signoff, not fab-ready**, and
   25 MHz digital closure evidences nothing at 12.5–100 Gbaud.
3. Full photonic product — **NOT fab-ready.** SerDes is a behavioural
   stub (no TX driver, no receiver/CDR, no PLL, no package/channel
   model), no validated 400G PAM4, make-vs-license undecided.

**Tagging rule:** every number is **[EVIDENCED]** (programme record /
arithmetic shown), **[ASSUMPTION]** (working value until replaced), or
**[TO CONFIRM]** (copied from the governing standard, datasheet, or a
written partner reply — never from memory). No costs or vendors are
stated: every money/schedule figure must come from a written quote.

Inputs read for this slice: SerDes requirements document (lane math,
FEC assumptions, electrical/optical/jitter to-confirm tables), Phase 0
decision pack and make-vs-license brief (options A–E, D-01 gate),
Phase 2 PCIe Gen5 x16 carrier document (host budget, clocking/reset,
two-SerDes-problems split), existing SerDes/PHY enquiry pack draft.

---

## 1. Requirements freeze checklist (Phase 3 step 16)

Freeze = written, dated, signed by the project lead, with each value's
source named. Anything not frozen stays **[TO CONFIRM]** and must not
be quoted to a partner as a requirement or a capability.

### 1.1 Product / link definition

- [ ] Payload vs line rate: is "400G" payload, line rate, or both
      stated separately? (Changes every baud in §2 by up to ~6%.)
- [ ] Directionality: 400 Gb/s per direction full-duplex, aggregate
      both directions, or transmit-only first lot? **[TO DECIDE]**
- [ ] Sustained host payload sentence (shared with Phase 2 carrier):
      full-duplex 400G / half-duplex / burst / control-plus-staging.
      Sizes DMA, endpoint buffers, and internal fabric. **[TO DECIDE]**
- [ ] Lane tier selected from §2 (T1–T6), plus a named fallback tier.
- [ ] Modulation per lane (PAM4 / NRZ) and bits-per-symbol stated.
- [ ] Framing/PCS: Ethernet-style, OCI-MSA-aligned, proprietary, or
      raw lanes. **[TO DECIDE — gates FEC, latency, BER targets]**
- [ ] FEC scheme and overhead factor frozen in writing (§2.2); FEC
      ownership (PHY IP / PCS RTL / partner silicon) named.
- [ ] Latency budget end-to-end (PCS+FEC+gearbox+PHY), ns/µs, with
      the accelerator use case that sets it. **[TO CONFIRM]**
- [ ] Wavelength position: 1310 nm-class vs 1550 nm, weighed against
      prospective-customer adoption input and photonics foundry
      partner device availability at each wavelength. **[TO DECIDE]**
- [ ] OCI-MSA position: align, track, or explicitly not target; which
      revision/spec if aligning. **[TO DECIDE]**
- [ ] Internal fabric / memory bandwidth that sources/sinks the link
      rate specified (a PHY does not solve the internal ~6,000× gap).
- [ ] Stub's actual modelled rate read from RTL and recorded, so the
      ~6,000× gap figure is anchored, not inferred.

### 1.2 Electrical interface

- [ ] Differential impedance/termination, coupling (AC/DC), common-mode
      range — confirmed per load type (see next item).
- [ ] TX swing (mVppd) specified **separately** into (a) modulator
      driver load and (b) standard electrical load. Different loads,
      different numbers.
- [ ] TX equalisation (FFE taps/range), RX equalisation (CTLE/DFE
      taps), CDR architecture + lock range.
- [ ] Refclk: frequency, source, phase-noise/integrated-jitter mask
      over the CDR-relevant band; clock-forwarding vs embedded clock.
- [ ] Channel definition: package + interposer/substrate + board span
      loss budget at Nyquist (dB), crosstalk, return-loss mask. No
      channel model exists yet — creating one is a deliverable.
- [ ] Supply rails, sequencing, ESD strategy for high-speed pins
      (ESD capacitance vs bandwidth), pad/bump map + escape routing.
- [ ] Power envelope: pJ/bit ceiling derived from carrier thermal
      envelope (§2.4), allocated PHY / driver / TIA / laser / tuning /
      DSP-FEC separately.

### 1.3 Optical interface

- [ ] Modulator: Vπ (and Vπ·L), electro-optic bandwidth (small-signal
      S21 **and** large-signal eye at target baud), insertion loss,
      extinction ratio, chirp, PAM4 linearity (level separation / RLM),
      required drive swing, bias control loop. Large-signal evidence
      on the actual die type is required before any 400G PAM4 wording;
      stock photonics dies are **not validated** for large-signal
      400G PAM4 on current record.
- [ ] Receiver: photodetector responsivity/bandwidth, TIA
      noise/sensitivity/overload.
- [ ] Optical power budget as an explicit equation with every term
      measured or labelled assumed:
      `P_rx = P_laser − Σ losses (coupler, modulator IL, fibre attach,
      connectors, margin)`.
- [ ] Laser: integrated vs external CW, wavelength grid/accuracy,
      RIN, linewidth, power, safety class, thermal tuning power/control.
- [ ] Fibre attach: edge vs grating, alignment tolerance, attach-loss
      **distribution** (not best die), rework/yield, fibre count per
      tier (§2: T1 = 2 optical lanes/direction class, T5/T6 = 16).

### 1.4 Jitter / BER (copy from chosen standard or customer spec)

- [ ] Pre-FEC BER threshold implied by the frozen FEC.
- [ ] Post-FEC BER target, error-floor and burst behaviour.
- [ ] Total jitter budget at target BER, split RJ/DJ, in ps and UI at
      the frozen baud (UI range across tiers: 10–80 ps, §2).
- [ ] TX jitter generation and RX jitter tolerance masks vs frequency.
- [ ] Eye height/width, SNR, PAM4 RLM at TX output and RX slicer,
      after equalisation.
- [ ] Link training / adaptation time; FEC latency (§1.1).
- [ ] Acceptance method per item written **before** measurement:
      simulation (extracted package/channel) → bench (BERT/eye) →
      on-silicon margining.

### 1.5 Freeze exit criteria

Step 16 exits only when: §1.1–1.4 have no **[TO DECIDE]** left (or the
project lead signs a provisional freeze listing named exceptions),
every number names its source, and the frozen tier/framing is the one
used in the §3 enquiry. Until then step 16 is prep, not exit.

---

## 2. Lane-rate options with calculations

Definitions **[EVIDENCED arithmetic]**: NRZ = 1 bit/symbol, PAM4 = 2.
`baud = line rate/lane ÷ bits/symbol`; `UI (ps) = 1000 ÷ baud (Gbaud)`;
`Nyquist (GHz) = baud ÷ 2`; `aggregate = lanes × rate/lane`.

### 2.1 Nominal tiers (400 Gb/s line, before overhead)

| Tier | Lanes × rate | PAM4 baud / UI / Nyq | NRZ baud / UI / Nyq | Aggregate |
|---|---|---|---|---|
| T1 | 2 × 200 Gb/s | 100 Gbaud / 10 ps / 50 GHz | 200 Gbaud / 5 ps / 100 GHz | 400 Gb/s |
| T2 | 4 × 100 Gb/s | 50 Gbaud / 20 ps / 25 GHz | 100 Gbaud / 10 ps / 50 GHz | 400 Gb/s |
| T3 | 8 × 50 Gb/s | 25 Gbaud / 40 ps / 12.5 GHz | 50 Gbaud / 20 ps / 25 GHz | 400 Gb/s |
| T4 | 16 × 25 Gb/s | 12.5 Gbaud / 80 ps / 6.25 GHz | 25 Gbaud / 40 ps / 12.5 GHz | 400 Gb/s |

(Tier numbering here groups by lane count; the requirements document's
T4/T5/T6 split the 8×50 NRZ and 16×25 cases — same arithmetic.)

Reading: PAM4 halves baud vs NRZ at the same rate but pays
20·log₁₀(3) ≈ **9.54 dB** intrinsic SNR penalty (3 stacked eyes, ⅓ eye
height at equal swing) and demands level linearity/calibration. More
lanes relax analog bandwidth/jitter but multiply PIC count, fibre
attach, driver/TIA count, power and package escapes. T1 PAM4
(100 Gbaud) is the hardest analog problem; T4 is the de-risking end.
NRZ at T1/T2 baud (200/100 Gbaud) is listed for completeness — no
feasibility is asserted for any cell.

### 2.2 FEC / encoding overhead — assumptions, labelled

"400G" is ambiguous until §1.1 freezes payload vs line. Worked
**[ASSUMPTION]** examples, to confirm against the chosen standard:

| Assumption | Factor | Payload 400 → line | Line 400 → payload |
|---|---|---|---|
| A1 RS-FEC RS(544,514)-class | 544/514 = 1.0584 (+5.84%) | 423.3 Gb/s | 377.9 Gb/s |
| A2 64b/66b encoding | 66/64 = 1.03125 (+3.125%) | 412.5 Gb/s | 387.9 Gb/s |
| A1×A2 stacked (illustrative only — real PCS/FEC ordering decides; do not stack blindly) | 1.0914 (+9.14%) | 436.6 Gb/s | 366.5 Gb/s |
| A3 Ethernet-style overhead-inclusive lane rates (reference only) | — | 425 Gb/s line (PAM4 tiers) / 412.5 Gb/s (16×25 NRZ) | — |

Per-lane baud under A3-style overhead — the numbers a PHY supplier
will actually ask for **[ASSUMPTION, TO CONFIRM per standard]**:

| Tier | Modulation | Baud/lane | Line/lane | Aggregate line | UI |
|---|---|---|---|---|---|
| 2 × 200G | PAM4 | 106.25 Gbaud | 212.5 Gb/s | 425 Gb/s | 9.41 ps |
| 4 × 100G | PAM4 | 53.125 Gbaud | 106.25 Gb/s | 425 Gb/s | 18.82 ps |
| 8 × 50G | PAM4 | 26.5625 Gbaud | 53.125 Gb/s | 425 Gb/s | 37.65 ps |
| 8 × 50G | NRZ | 53.125 Gbaud | 53.125 Gb/s | 425 Gb/s | 18.82 ps |
| 16 × 25G | PAM4 | 13.28125 Gbaud | 26.5625 Gb/s | 425 Gb/s | 75.29 ps |
| 16 × 25G | NRZ | 25.78125 Gbaud | 25.78125 Gb/s | 412.5 Gb/s | 38.79 ps |

### 2.3 Host-side budget (PCIe Gen5 x16 carrier, from Phase 2)

16 lanes × 32 GT/s × 128/130 = **504.1 Gb/s ≈ 63.0 GB/s per
direction** **[EVIDENCED arithmetic]**; margin vs 400 Gb/s payload =
504.1/400 = **1.26×** before TLP/DMA/flow-control/host-memory
overhead. Raw math says the bus is not the first bottleneck for one
400G direction; sustained throughput is **[TO MEASURE]** on the actual
carrier. PCIe PHY (32 GT/s NRZ) and optical PHY (this document) are
two separate SerDes problems sharing only power, thermal, clocking
discipline, escapes and board area — choosing one route does not
decide the other.

### 2.4 Power framing (targets TO CONFIRM, not claims)

`power (W) = energy/bit × aggregate rate`. Illustrative arithmetic
only: at 400 Gb/s, 2/5/10/20 pJ/bit = 0.8/2.0/4.0/8.0 W; at 425 Gb/s
line, 0.85/2.125/4.25/8.5 W — before laser, thermal tuning, DSP/FEC
and host logic. The pJ/bit ceiling must come from the carrier thermal
envelope and prospective-customer/ROI inputs; no supplier figure is
quoted here because none has been obtained.

---

## 3. Make-vs-license evaluation matrix with evidence gates

Options (none pre-judged, sequences allowed e.g. partner silicon for
bench evidence now + licensed IP for integration later; reduced tier
first lot, higher tier roadmap):

- **A. License qualified PHY IP** for the ASIC process.
- **B. ASIC design partner route on SkyWater 130** (keeps digital
  process *if* feasible — unproven; 25 MHz digital evidences nothing
  at 12.5–100 Gbaud).
- **C. Partner/merchant SerDes or CPO silicon** alongside the
  photonic/digital dies (decouples PHY process; prospective-customer
  and ROI gates may apply; interconnect-standard alignment may live
  here).
- **D. Design in-house** — credible only with named designer(s) who
  shipped SerDes at comparable baud + RF models + lab/BERT +
  test-chip cycle. **No analog/SerDes capability is currently
  evidenced in the team record**, so D is a hope, not a plan, until
  that evidence exists.
- **E. Reduce tier first** (16×25G NRZ/PAM4) to match what is
  licensable/buildable, accepting 16 optical lanes/direction.

### 3.1 Scoring matrix — fill only from written replies

Score each cell with evidence class: **M** measured silicon,
**S** simulation, **R** roadmap, **—** unanswered (leave blank, never
estimate). A route with any gate cell blank cannot be selected.

| Criterion (evidence gate) | A License | B Partner/SKY130 | C Partner silicon | D In-house | E Reduced tier |
|---|---|---|---|---|---|
| Baud feasibility at frozen tier, data class M/S/R | | | | | |
| Jitter/BER data at tier (vs §1.4 targets) | | | | | |
| PAM4 linearity (RLM) evidence, if PAM4 | | | | | |
| TX swing into modulator load (not only standard load) | | | | | |
| Power pJ/bit + area at tier (measured vs datasheet, labelled) | | | | | |
| Process consequence (stay SKY130 / move / multi-die) | | | | | |
| Digital interface, gearbox/FEC/PCS inclusion, latency | | | | | |
| Testability: PRBS, eye-scan, loopback, BER counters, calibration | | | | | |
| Deliverables: hard-macro views, models, ESD/pad, channel assumptions | | | | | |
| Licence/engagement terms as offered (NRE, royalty, field-of-use, export, term) | | | | | |
| Schedule to integrated + characterised silicon, as quoted | | | | | |
| Analog staffing required from the project (named, evidenced) | | | | | |
| Single-source / portability / second-source / exit | | | | | |
| Total cost as quoted: NRE + licence + mask/MPW + package + test | | | | | |
| Evaluation access before commitment (board / partner silicon) | | | | | |

### 3.2 Evidence gates (all must pass before selection)

1. **G3-1 Frozen ask:** §1 freeze (or signed provisional) exists, so
   replies are comparable. Enquiring before freezing tier/framing
   produces unscoreable quotes.
2. **G3-2 Written replies:** at least the routes the project lead
   approved for enquiry have answered in writing; blanks stay blank.
3. **G3-3 Data class:** measured-silicon evidence at the frozen tier
   outranks simulation, which outranks roadmap. Roadmap-only at the
   frozen tier = tier or route must change.
4. **G3-4 Modulator bound:** photonics foundry partner large-signal
   stock-die data bounds the swing/baud the modulator can accept;
   PHY TX capability and modulator requirement must overlap with
   margin stated numerically.
5. **G3-5 Budget consequence:** total quoted cost + schedule scored
   against the budget envelope decision (quote-first or
   ceiling-first); unsigned prospective-customer interest is never
   treated as budget.
6. **G3-6 MPW protection:** the photonic MPW design is not committed
   to a lane rate the chosen electronics cannot drive/receive. MPW
   slot follows readiness, not the reverse.
7. **G3-7 Recorded decision:** route + tier + criteria + dissent (if
   any) recorded and signed by the project lead, on a recorded
   technical recommendation.

---

## 4. Interface contract to digital core / host

Contract-first: this interface is specified so the digital core, PCS
and host software can be built and verified against a behavioural
model (§5) before any PHY exists, and so a licensed/partner PHY can
be judged against it. Widths/clocks below are **[ASSUMPTION]** working
values derived from §2 arithmetic; the frozen tier replaces them.

### 4.1 Parallel data interface (per lane and aggregate)

`width (bits) = lane line rate (Gb/s) × 1000 ÷ parallel clock (MHz)`.

| Tier (nominal) | Per-lane @312.5 MHz | Per-lane @500 MHz | Per-lane @625 MHz | Aggregate @500 MHz |
|---|---|---|---|---|
| 2 × 200G | 640 b | 400 b | 320 b | 800 b |
| 4 × 100G | 320 b | 200 b | 160 b | 800 b |
| 8 × 50G | 160 b | 100 b | 80 b | 800 b |
| 16 × 25G | 80 b | 50 b | 40 b | 800 b |

Aggregate width at fixed clock is tier-independent (400 Gb/s ÷
500 MHz = 800 b; 425 Gb/s line ÷ 500 MHz = 850 b; ÷ 625 MHz = 680 b)
— the tier choice moves width between per-lane interfaces, gearbox
complexity and clock count, not total digital bandwidth. Contract
items to freeze:

- [ ] Parallel clock frequency(ies) and source (PHY-recovered,
      refclk-derived, core clock); ppm tolerance between TX/RX sides.
- [ ] Per-lane width + valid/ready or valid-only streaming semantics;
      backpressure behaviour (a line interface cannot stall — define
      idle insertion/deletion or elastic-buffer policy explicitly).
- [ ] Lane alignment / deskew: marker insertion, alignment lock
      indication, max inter-lane skew absorbed (UI and ns).
- [ ] Gearbox placement and ratio; FEC/PCS placement relative to the
      contract boundary (who owns encode/decode, scrambling, framing).
- [ ] Bit ordering, PAM4 symbol mapping (Gray or other **[TO
      CONFIRM]**), polarity inversion support per lane.
- [ ] Error signalling across the boundary: FEC corrected/uncorrected
      counts, loss-of-lock, loss-of-signal, per-lane status.

### 4.2 Clocking, reset, CDC

- Clock domains, minimum set: refclk domain, TX parallel domain, RX
  recovered domain (per lane or lane-group), core/host domain
  (25 MHz closure point today — do not assume faster until separately
  closed), management/CSR domain. PCIe REFCLK domain is separate
  (Phase 2); optical refclk jitter budget follows the frozen tier.
- [ ] Every domain crossing uses a named mechanism: async FIFO
      (data), 2-flop synchroniser (level), pulse synchroniser /
      toggle (event), handshake (multi-bit control). No direct
      multi-bit crossing without one.
- [ ] Elastic buffer depth sized from ppm offset × packet/frame
      length, arithmetic shown at freeze.
- Reset: async-assert / sync-deassert per domain (existing host
  pattern). Defined sequence: rails stable → refclk stable → PLL
  lock → CDR lock → lane alignment → FEC lock → link-up indication.
  Each stage has a timeout and a CSR-visible failure state; no stage
  may hang silently.
- [ ] Soft reset / link retrain contract: what state clears, what
      counters persist, host-visible behaviour (shared with Phase 2
      FLR/reset contract).
- [ ] Clock gating / power-down per lane and whole-PHY, wake latency.

### 4.3 Control / status (CSR) contract

- Per-lane: enable, loopback mode select (§4.4), PRBS mode, TX
  swing/equalisation controls (or calibration-owned, readback only),
  RX equalisation adaptation status, lock indicators.
- Counters: pre-FEC errors, FEC corrected/uncorrected, BER counter
  with saturating behaviour and clear-on-read vs W1C semantics stated
  (match existing host CSR conventions: sticky status + W1C, IRQ
  enable/status split).
- Interrupts: link-up/down, lock loss, error-threshold, calibration
  done — mapped into the host IRQ contract, maskable, no lost events
  under masking.
- [ ] Register map allocated in the host address map without colliding
      with existing accelerator/DMA/peripheral regions; offsets frozen
      before firmware/driver work binds to them.

### 4.4 DFT / BIST / loopback

Loopback modes required (each defined by injection and observation
point, and what it does **not** prove):

| Mode | Path | Proves | Does not prove |
|---|---|---|---|
| Digital loopback | PCS TX → PCS RX on-chip | Framing/FEC/gearbox/CSR | PHY, channel, optics |
| PMA loopback | TX driver → RX front-end (on-chip or package) | Driver/CDR/equalisation at baud | Modulator, fibre, photodetector/TIA optical path |
| Electrical far-end loopback | Partner/bench electrical channel | Channel + equalisation margin | Optical budget |
| Optical loopback | TX → modulator → fibre → photodetector/TIA → RX | Full link eye/BER at tier | Host/DMA sustained throughput |
| Host loopback | Host → DMA → link → DMA → host | End-to-end data integrity | Line-rate margin (unless run at rate, stated) |

- BIST: PRBS generation/checking per lane (polynomials **[TO
  CONFIRM]** per standard), PAM4 level/linearity test patterns,
  eye-scan/margining readout, BER counters (§4.3).
- Calibration: offset, gain, skew, PAM4 level linearity — foreground
  vs background, calibration-done/fail status, recalibration triggers
  (temperature, retrain).
- Scan/DFT for the digital PCS/gearbox/CSR logic in the product top;
  analog test access (test pads / muxed monitor outputs) decided with
  pad strategy — PHY macro pads/bumps are additional to every pad
  option count.
- [ ] Known-good-die / wafer-test strategy for the PHY-bearing die,
      and package-level test before fibre attach (attach is the
      expensive, low-rework step).

---

## 5. Verification plan

### 5.1 Behavioural model upgrade specification (the stub, specified)

Current stub: behavioural only, no analog PHY/driver/CDR/PLL/channel.
Upgrade target — a **contract model**, explicitly not a performance
model:

1. **Interface-true:** implements §4 exactly (widths, valid semantics,
   CSR map, reset sequence, lock indications with programmable
   lock delays and failure injection).
2. **Rate-true in simulation time:** lane data moves at the frozen
   tier's parallel rate (scaled clock allowed if the scaling is a
   named parameter and throughput assertions use unscaled math).
3. **Error injection:** programmable bit-error rate, burst errors,
   lane drop/lock loss, skew injection per lane, FEC
   correctable/uncorrectable patterns — so PCS/FEC/host error
   handling is verified before silicon.
4. **Loopback modes** of §4.4 modelled at digital/PMA abstraction;
   optical loopback represented by an impairment channel model
   (loss, noise, jitter parameters labelled **[ASSUMPTION]** until
   measured terms replace them).
5. **Assertions:** no data accepted before link-up, no silent stall,
   counter saturation, IRQ semantics, reset from any state returns
   to a defined state.
6. **Non-goals, stated in the model header:** no jitter, eye, BER or
   power claim may be derived from this model. Analog performance is
   evidenced only by §5.2 stages.

### 5.2 Staged evidence plan (no stage skipped silently)

| Stage | Content | Exit evidence |
|---|---|---|
| 0 (now) | Behavioural stub; ~6,000× gap; no PHY | None beyond stub existence |
| 1 | §1 freeze (or signed provisional); channel + optical budget models with assumed terms labelled; contract model (§5.1) passing PCS/host verification | Frozen checklist signed; model regression log |
| 2 | Route chosen via §3 gates; written feasibility evidence for frozen baud on chosen process/silicon | Scored matrix + recorded decision (G3-7) |
| 3 | Electrical loopback + optical link eye/BER at target baud on bench hardware (evaluation board / partner silicon acceptable **if labelled as such**) | BER/eye report vs §1.4 criteria written before the test |
| 4 | Integrated ASIC+PIC link, BER/jitter vs §1.4, package/fibre-attach yield data | Only after Stage 4 may "400G PAM4" capability wording be used, and only at the tier proven |

### 5.3 BER / jitter budget template (fill at freeze, before measuring)

Jitter budget (per lane, at frozen baud; UI from §2):

| Contributor | RJ (ps rms) | DJ (ps pp) | Source / evidence class |
|---|---|---|---|
| Refclk (integrated, CDR band) | | | |
| PLL / clock distribution | | | |
| TX driver + equalisation residual | | | |
| Channel / package / interposer ISI | | | |
| Modulator + driver interaction | | | |
| Photodetector / TIA noise → jitter | | | |
| CDR tracking residual | | | |
| **Total vs §1.4 TJ target (ps and UI)** | | | Margin: ___ ps / ___ UI |

BER test planning arithmetic **[EVIDENCED]**: zero-error confidence
needs ≈3/BER bits observed (rule-of-three, ~95%). At 400 Gb/s
aggregate: BER 10⁻¹² → 3×10¹² bits ≈ 7.5 s; 10⁻¹⁵ → ≈7,500 s
(~2.1 h). Per 25 Gb/s lane: 10⁻¹² → 120 s; 10⁻¹⁵ → ~33 h. Test-time
budget and per-lane vs aggregate testing must be planned from the
frozen post-FEC target — a 10⁻¹⁵ claim is a soak programme, not a
bench afternoon. Pre-FEC BER near FEC threshold (~10⁻⁴ order class,
exact figure **[TO CONFIRM]** from the standard) is measurable in
microseconds of traffic; the binding constraint is error-floor /
burst characterisation, which needs stated duration, temperature and
voltage corners.

| BER item | Frozen target | Method | Duration / bits | Pass criterion (pre-written) |
|---|---|---|---|---|
| Pre-FEC BER per lane | | | | |
| Post-FEC BER aggregate | | | | |
| Error floor / burst behaviour | | | | |
| Eye height/width, RLM (PAM4) | | | | |
| RX sensitivity (optical power) | | | | |
| Jitter tolerance mask | | | | |

---

## 6. Exact decisions needed from the project lead

In dependency order. Nothing below is pre-decided by this document.

1. **Payload sentence:** "400G" = payload or line rate; per-direction
   full-duplex or aggregate; sustained host payload the carrier/link
   is sized for. (Gates §1, §2, Phase 2 DMA.)
2. **Tier direction:** approve a primary + fallback tier from §2 for
   enquiry purposes (e.g. enquire at two tiers), or direct that
   enquiries ask suppliers to state their maximum evidenced tier.
3. **Framing/FEC + standards position:** Ethernet-style vs
   OCI-MSA-aligned vs proprietary/raw; FEC scheme ownership.
4. **Wavelength position:** 1310 nm-class vs 1550 nm direction for
   enquiry, pending photonics foundry partner device data.
5. **Enquiry approval:** approve sending the enquiry pack draft
   (separate document, currently unsent), to which named recipients
   (ASIC design partner and/or which licensors/partner-silicon
   suppliers), with what attachments, under NDA or not. Recipients
   verified from known contacts only; placeholders filled in the sent
   copy only; replies filed in a private archive, never in the repo.
6. **Prospective-customer / ROI inputs:** supply or approve the end
   customer, POC-vs-production, quantities and ROI inputs that gate
   any partner-silicon/CPO conversation — or explicitly defer that
   route.
7. **Budget shape:** quote-first envelope vs ceiling-first (and the
   ceiling + respin reserve if ceiling-first), plus the spend
   threshold needing explicit approval each time. (Shared with the
   Phase 0 budget decision.)
8. **In-house route honesty:** confirm route D stays closed unless
   named analog staffing evidence appears, or direct a staffing
   search as its own task.
9. **MPW protection:** confirm the photonic MPW lane-rate commitment
   waits for G3-4/G3-6 evidence, even if that moves the slot.
10. **Provisional freeze authority:** if §1 cannot fully freeze before
    enquiry, sign a provisional freeze listing named exceptions, so
    replies remain scoreable.

## 7. Phase 3 scoring — prep vs exit

Two numbers, as elsewhere: **prep readiness** (documents/questions
ready) and **exit-gate completion** (plan exit evidence + project-lead
sign-off). Prep is not progress toward fab-ready by itself. Phase 3 =
steps 16 (requirements freeze), 17 (execute make-vs-license),
18 (PCS/PMA + characterisation).

| Step | Prep before this slice | Prep after this slice | Exit | Basis |
|---|---|---|---|---|
| 16 Requirements freeze | ~50% | **~65%** | 0% | Freeze checklist (§1) + lane/FEC arithmetic (§2) complete as a decision instrument; nothing frozen, stub rate unrecorded, jitter/BER numbers not yet copied from a chosen standard |
| 17 Make-vs-license execution | ~10% | **~35%** | 0% | Scoring matrix + evidence gates (§3) and role-neutral enquiry draft ready to send on approval; no enquiry sent, zero written replies, no route chosen |
| 18 PCS/PMA + characterisation | ~5% | **~25%** | 0% | Interface contract (§4), contract-model spec and staged BER/jitter plan (§5) written; no PCS RTL, no model upgrade built, no bench data — exit is measured lane performance, currently zero |
| **Phase 3 overall** | **~22%** | **~40% prep** | **0% exit** | Prep gain is decision-readiness only; every exit gate still needs frozen requirements, written partner evidence, and measured silicon/bench data |

**Remaining gates, in dependency order:** §6 decisions 1–4 → §1
freeze/provisional (G3-1) → enquiry send approval (§6.5) → written
replies scored (§3.1) → modulator large-signal bound (G3-4) → budget
consequence (G3-5) → recorded route decision (G3-7) → contract model
build + PCS verification (§5.1) → bench electrical/optical BER
(Stage 3) → integrated link + yield (Stage 4).

**Blockers if deferred:** pad ring, package escapes, carrier thermal
and photonic MPW lane rate all wait on this phase; floorplan/layout
done meanwhile is likely redone. Conversely, committing the MPW or
package to an undrivable lane rate is the expensive failure mode this
document exists to prevent.

## 8. Sources

SerDes requirements document (tiers, FEC assumptions A1–A3, PCIe
Gen5 x16 arithmetic, electrical/optical/jitter to-confirm tables,
staged done definition); Phase 0 decision pack (D-01 options A–E,
evidence order, Phase 3 prep ~22% baseline) and make-vs-license
brief; Phase 2 PCIe carrier document (504.1 Gb/s/direction, clocking/
reset/CDC pattern, two-SerDes-problems split, sustained-payload
sentence); existing SerDes/PHY enquiry pack draft (question sets,
scoring table, pre-send checklist); host interface specification
(CSR sticky/W1C/IRQ conventions, 25 MHz closure point, reset pattern).
No external sources were needed; no URLs guessed; no vendor, cost,
licence term, or performance figure asserted.
