# Programme Decisions — 2026-12-15

Role-neutral record. No external commitment is created by this file.

1. CI: paste the rtl-regressions job; merge the phase 6/7 prep PR.
   Hold waiver: NOT approved. Waive only after the repair run reports,
   with a named risk owner. Current merged configuration hold is
   input-port only (reg-to-reg positive); signoff constraints unchanged.
2. Pads: 24-32 pad serial bridge, wirebond, for the lot of five.
   Ring must extend to full pad-out without a refloorplan.
3. PHY: merchant licensed PHY. Not in-house, not partner build, not
   bespoke. Tier 2 x 200G PAM-4 per fibre direction; fallback
   4 x 100G if the driver quote tops out below 200G per lane.
4. Wavelength: 1550 nm, C-band. 1310 nm only if the route flips to
   silicon photonics for OCI-MSA.
5. MPW hold: conditional by 31 January on (a) photonic layout clean
   to the foundry kit and (b) packaging partner engaged with a quote.
   Otherwise release and take the next shuttle. No external March
   promise until the foundry confirms in writing.
6. Spend authority: act-under threshold for the foundry hold only;
   nothing above quote stage elsewhere. Total envelope to be set by
   the project lead, then split across PHY, MPW, packaging, carrier,
   contingency.
7. Enquiries approved to send, quote stage only, no price figures,
   quotes requested in USD: photonics foundry (stock-die spec,
   packaging route, written hold confirmation); packaging facility
   (packaging and fibre-attach quote); driver/PHY vendor (driver and
   PHY availability and pricing); ASIC partner (PHY scope only).
8. External reviewer: counter with deferred payment until the round
   closes, scope capped to three decisions — foundry route, packaging
   partner profile, host and PCIe topology. If deferral is refused,
   decline and use facility application engineers.
9. Host topology: RV32I host core, AXI4 plus MMIO register map, one
   MSI-X interrupt line, DMA with CPU-stall handoff. PCIe Gen5 bridge
   on the carrier for the lot of five, single 64-bit BAR0, on-die
   endpoint deferred to the product.
