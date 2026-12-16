# Partner Readiness — partner CPO and photonics foundry partner TFLN

Status as of 2026-12-11. This document separates what is silicon-ready from
what is roadmap, so partner discussions use accurate claims.

## Silicon-ready today
- `tt_um_nce_neural_engine`: INT8 DOT4 + INT32 accumulation + FP32 readout,
  3 source files, 3x2 Tiny Tapeout tiles, SkyWater SKY130, 35 ns / 28.57 MHz.
- gds CI on main (2026-11-13) succeeded with precheck, gate-level test and
  tt_submission artifacts on the ttsky26d shuttle.
- Action: archive the tt_submission CI artifact before it expires; no GDS is
  committed in this repository.

## Not yet fab-ready (roadmap, named gaps)
- Full accelerator RTL in `rtl/` is not part of the Tiny Tapeout build. The
  earlier SIMD8 + register-bank architecture was ~9-10x over tile budget and
  was retired (see AREA_AUDIT.md, SIMD8_SYNTHESIS_AUDIT.md).
- `rtl/link/nce_serdes_200g_stub.sv` is a behavioural stub and carries no
  bandwidth. There is no analog SerDes PHY or modulator driver in this repo.
  Public SKY130 SerDes references (OpenSERDES ~2 Gb/s; serdes_sky130 MIT,
  4/5 Gb/s NRZ) are useful references but do not close a 200G/lane gap.
- `photonics/` contains analytic models with no hardware I/O.
- `pcb/` is a stackup/outline skeleton: 0 footprints, 0 tracks, empty BOM,
  and the specified Megtron-7 laminate needs a fab that stocks it.

## partner track
- Davisson CPO is 200G PAM-4/lane silicon photonics. The credible the project
  position is alignment, not a competing TFLN CPO ask:
  - Interface target: OCI-MSA Gen1 (4 wavelengths x 50G NRZ per direction,
    200G per fibre per direction), partner is a founding member.
  - Driver: commercial PAM4 modulator drivers exist for SiPh and TFLN
    (e.g. MACOM MAOM-025408 / MAOM-022404, >120 GHz, 448G PAM4 class,
    wire-bondable or bumped die). Procure/evaluate rather than design.
  - Packaging: quote a photonic test/assembly/packaging facility with fibre
    attach and opto-electronic test (e.g. AIM Photonics TAP, Rochester NY,
    accepts customer-provided chips).
- Management pack checklist: presentation material shared, POC scope,
  quantities, timeline, ROI, end-customer status. Keep TT silicon claims
  separate from full-stack roadmap claims.

## photonics foundry partner track
- Stock lot first: bare TFLN modulator dies, edge coupling 127 um pitch,
  GSG pads 65 um / 100 um pitch, no attached fibres, large-signal PAM4 not
  yet validated by the foundry — measurement is on the project.
- Layout preparation can use the open Luxtelligence lnoi400/ltoi300
  gdsfactory PDK (MIT) for TFLN layout/DRC practice; final MPW layout must
  use the photonics foundry partner Foundry Kit under NDA.
- Confirm before MPW commitment: CLN-Core vs CLN-Plus, hold/cancel dates,
  deposit, die sketches, quote and lead time for the stock lot.
- Packaging/fibre attach must be quoted before dies arrive so bare dies are
  testable on receipt. See PHOTONICS_MEASUREMENT_PLAN.md.

## Repository hygiene
- DELIVERY_MANIFEST.md corrected to 35 ns / 28.57 MHz and ttsky26d.
- This repository is public under CC0-1.0. Decide deliberately what stays
  public versus trade-secret before sharing partner-specific material here.
