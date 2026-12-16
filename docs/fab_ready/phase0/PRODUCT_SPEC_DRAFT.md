# Product specification — DRAFT v0.1 for project-lead lock (Phase 0, step 1)

**Status: DRAFT. Not signed, not a datasheet, not a claim.** Exit for this
step is a spec signed by the project lead. Every line is tagged **[EVIDENCED]**,
**[TARGET]**, **[TO DECIDE]**, or **[ASSUMPTION]** — a target never reads
as achieved performance. Full photonic product: **NOT fab-ready.**

## 1. Product definition

- **[TARGET]** Photonic accelerator: electronic ASIC (digital core + host
  interface + SerDes/PHY) + TFLN/PPLN photonic die (photonics foundry partner, Neuchâtel,
  under NDA) + packaging/fibre attach, on a PCIe Gen5 x16 carrier.
  Integration form (separate dies in one package vs other) **[TO DECIDE,
  D-02]** — monolithic integration must be evidenced, not assumed.
- **[TARGET]** First packaged objective: lot of five packaged end-to-end
  optical links, ≥4 of 5 first-pass yield against criteria written before
  dies arrive (yield target approved by the project lead, Dec 13, 2026).
- **[TARGET]** Optical aggregate 400 Gb/s class. Lane configuration
  **[TO DECIDE, D-01]** — see §3. **No validated 400G PAM4** until
  large-signal measurement at rate exists (programme G-05).
- **[EVIDENCED]** the project accepted to industry accelerator programme (include in
  pitches/applications per the project lead, Dec 11, 2026). TRL 4, IP trade secret, no
  patent numbers / no formal FTO opinion (Innovate Bay IB-03). LOIs
  ($1.4B) on verge of execution, none confirmed signed — never present as
  signed or as committed budget.

## 2. What exists today (evidence baseline, Dec 14, 2026)

| Artefact | Evidenced state | Not |
|---|---|---|
| Tiny Tapeout `tt_um_nce_neural_engine` | Submission-ready; INT8 DOT4, 3×2 tiles, SKY130, 28.57 MHz | Not the product |
| Standalone int8 die (phasec4 + reset-tree fix) | GDS produced; bit-exact sim PASS; 25 MHz setup closes all corners (worst +4.444 ns after reset-tree fix per step-by-step plan; +4.211 ns phasec4); Magic/KLayout DRC 0, LVS match; power 34.2 mW; IR drop worst 0.44 mV; die 5.448 mm² (5.329 mm² reset-tree run); SRAM macros not needed for 25 MHz | Not full signoff: input-port hold disposition open, residual slew 4,252 (max_ss, reset-tree run), antenna 3/3; no pad ring/ESD/seal |
| Host interface | AXI4-Lite control path + generated HAL in repo; MMIO/DMA/IRQ skeleton sim PASS (28 checks, skeleton only) | No DMA/IRQ/PCIe RTL integrated; no firmware contract frozen |
| SerDes/PHY | Behavioural stub only; ~6,000× bandwidth gap vs product requirement | No analog PHY/driver/CDR/PLL |
| Photonics | photonics foundry partner foundry kit 2027 in hand (NDA); measurement plan merged; analytic models | No measured device data; no validated 400G PAM4; stock-lot reply awaited |
| Carrier PCB | Skeleton, 0 components; Megtron-7 fab blocker | No schematic/layout/SI |
| Packaging | Enquiry pack prepared, unsent | No partner, no quotes |

## 3. Lane configuration **[TO DECIDE — D-01, with the CTO]**

Nominal tiers for 400 Gb/s aggregate (before FEC/encoding overhead;
arithmetic from `SERDES_REQUIREMENTS.md` §1.1). No tier is selected.

| Tier | Lanes × rate | Mod. | Baud/lane | UI | Nyquist | Character |
|---|---|---|---|---|---|---|
| T1 | 2 × 200 Gb/s | PAM4 | 100 Gbaud | 10 ps | 50 GHz | Hardest analog; Davisson-class (partner context); fewest fibres |
| T2 | 4 × 100 Gb/s | PAM4 | 50 Gbaud | 20 ps | 25 GHz | Ethernet-400G-like lane count |
| T3 | 8 × 50 Gb/s | PAM4 | 25 Gbaud | 40 ps | 12.5 GHz | Mid |
| T4 | 8 × 50 Gb/s | NRZ | 50 Gbaud | 20 ps | 25 GHz | No PAM4 SNR penalty (~9.5 dB), double baud vs T3 |
| T5 | 16 × 25 Gb/s | NRZ | 25 Gbaud | 40 ps | 12.5 GHz | De-risking analog; 16 optical lanes/direction class |
| T6 | 16 × 25 Gb/s | PAM4 | 12.5 Gbaud | 80 ps | 6.25 GHz | Lowest baud; most fibres/drivers/TIAs |

Coupled decisions, all **[TO DECIDE]** before any PHY quote is meaningful:
payload vs line rate; framing/FEC (RS-FEC KP4-like +5.84%, 64b/66b
+3.125%, Ethernet-style overhead e.g. T2 → 53.125 Gbaud — worked
assumptions in `SERDES_REQUIREMENTS.md` §1.2, not compliance claims);
wavelength 1310 nm-class vs 1550 nm (partner Dec 9: their 400G PAM4 CPO
route is silicon photonics not TFLN; 1550 nm not hyperscaler-adopted,
limited volumes; OCI-MSA proposed — alignment position is the project lead's);
POC vs production, quantities, ROI/end customer (unconfirmed; partner
will not discuss design files/PDK/timeline/quantities until known).

Host-side check **[EVIDENCED arithmetic]**: PCIe Gen5 x16 =
16 × 32 GT/s × 128/130 = 504.1 Gb/s ≈ 63.0 GB/s per direction = 1.26× a
400 Gb/s payload before TLP/DMA overhead. Sustained throughput is
**[TO CONFIRM by measurement]**, and whether the accelerator datapath can
source/sink 400 Gb/s internally is unspecified — part of the gap, not
solved by buying a PHY.

## 4. Die size targets **[TO DECIDE — three numbers, three different dies]**

| Die | Figure | Status |
|---|---|---|
| Photonic product die | 3 × 8 mm = 24 mm² | [TARGET] from programme; final size follows floorplan + PHY choice; photonics foundry partner frame constraints unconfirmed |
| Standalone int8 electronic die | 5.448 mm² (phasec4) | [EVIDENCED] GDS; no pad ring — not a product floorplan |
| Electronic die, full 190-cell pad-out | 4.4 × 4.4 mm = 19.36 mm² | [ASSUMPTION in pad brief] pad-limited, ~3.6× the int8 core die area; see `PAD_STRATEGY_BRIEF.md` |

Spec must state which die each size belongs to; quoting 3×8 mm and
4.4×4.4 mm as if one die would be an error. Product electronic die size
cannot lock until D-01 (PHY macro size/pads) and pad strategy close.

## 5. Host architecture **[TO DECIDE — D-04, with the CTO]**

Options (detail `HOST_INTERFACE_SPEC.md` §9):
- **H1** AXI4-Lite external control (already built/tested/HAL-generated)
  + internal MMIO fabric, start/busy/done, 2-ch CPU-stall DMA, IRQ.
  Preserves verified work; word-at-a-time DMA is a correctness vehicle,
  **no bandwidth claim**.
- **H2** On-chip RV32I host core + MMIO + CPU-stall DMA (the external advisor note
  pattern). Decides whether `cpu_stall_o` stalls a real core.
- **H3** AXI-full / PCIe-native DMA from day one. No PCIe RTL exists;
  endpoint on-die vs bridge on carrier is the coupled choice.
Register map today: CSR span `0x000..0x138`, DEVICE_ID `0x4E434530`
('NCE0'), generated HAL — **[EVIDENCED]**. DMA/IRQ/peripheral regions are
spec/skeleton only. Firmware/driver + the software product integration surface:
**[TO SPECIFY]** after D-04.

## 6. Clocking **[TO DECIDE]**

- **[EVIDENCED]** Int8 core closes 25 MHz (40 ns) all corners; host_if
  rev-1 single clock domain, no PLL in block, divider-set peripherals.
- **[TO DECIDE]** Product clocking: reference source, PLL/CDR ownership
  (host vs PHY), clock domains + CDC, refclk phase-noise/jitter mask at
  chosen baud (UI 10–80 ps by tier), reset synchronisation in pad top.
  25 MHz digital closure evidences nothing about PHY clocking.

## 7. Power / thermal budget **[TO DECIDE — no product budget exists]**

- **[EVIDENCED]** Int8 core only: 34.2 mW, IR drop 0.44 mV worst.
- **[ASSUMPTION framing only]** PHY+driver+TIA at 400 Gb/s:
  5 pJ/bit = 2.0 W, 10 pJ/bit = 4.0 W, 20 pJ/bit = 8.0 W — before laser,
  thermal tuning, DSP/FEC, host logic. No vendor pJ/bit obtained; the
  requirement must come from carrier thermal envelope + customer/ROI.
- **[TO DECIDE]** Total envelope, rails/sequencing, power/ground pad
  count derived from it (feeds pad strategy), package thermal design,
  slot power. Nothing in §7 may be quoted externally as product power.

## 8. Interfaces & acceptance (draft criteria, the project lead to approve)

- Electrical: diff. impedance/termination, coupling, TX swing into
  modulator load vs standard load (separate specs), equalisation, channel
  loss/crosstalk/return-loss budgets — all **[TO CONFIRM]** per
  `SERDES_REQUIREMENTS.md` §2. No channel model exists yet.
- Optical: Vπ, EO bandwidth (small- **and** large-signal), IL, ER,
  linearity/RLM, detector/TIA, laser source, fibre attach (edge vs
  grating) — **[TO MEASURE]** on photonics foundry partner stock dies before claims.
- Jitter/BER targets: **[REQUIREMENTS TO CONFIRM]** from chosen
  standard/customer spec; pass criteria written before measurement.
- Lot-of-five acceptance **[DRAFT]**: link trains, eye/BER at target baud
  vs pre-written criteria, host → DMA → accelerator → completion
  bit-exact, ≥4/5 first-pass. Conditions/duration **[TO DECIDE]**.

## 9. Open-decision register (spec cannot lock until these close)

D-01 SerDes route + tier · D-02 foundry lock (photonics foundry partner + digital/PHY
process, integration form) · D-03 packaging partner profile · D-04 host/
PCIe topology · D-05 budget envelope (quotes first) · D-06 the external advisor
engagement ($1,000/hr, NDA sent Dec 14, scope/price awaited) · pad
strategy (step 4) · wavelength + OCI-MSA position · POC/production,
quantities, ROI/end customer.

## 10. Sign-off block (blank — the project lead's)

```
Product spec v1 approved:  the project lead __________  Date ______
Lane tier / framing:       ________________________
Host architecture (H1/H2/H3): _____________________
Die targets (PIC / electronic): ___________________
Power/thermal envelope:    ________________________
Exceptions / waivers:      ________________________
```
Until signed, this draft authorises no external claim, quote request
beyond the prepared partner packs, or MPW lane-rate commitment.
