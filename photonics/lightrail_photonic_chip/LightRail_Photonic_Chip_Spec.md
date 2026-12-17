# LightRail Photonic Chip — design spec

**Status: design scaffold, NOT fab-ready.** Technology first, then
foundry in order of priority: foundry, packaging, driver, and detector
are selected against this spec; a gate closes by artefact (DRC/LVS
report, measured data, quote), not by commitment.

## Architecture
- LightRail Photonic Chip: one TFLN PIC between Die A (west) and Die B
  (east) of the dual-NCE product.
- 2 lanes/direction baseline (2x200G PAM-4 target; 4x100G fallback and
  16-WDM scaling are re-parameterisations, not redraws), 1550 nm.
- Each lane: facet taper → 127 µm-pitch fan-out → Y-split → push-pull
  travelling-wave MZM (GSG electrodes, 8 mm phase) → Y-combine → fan-out
  → facet taper. AB lanes west→east, BA lanes east→west.
- Per lane interfaces: GSG RF pads at driver end, RF termination interface
  at far end, DC bias pad, heater phase-trim pad, monitor tap to a hybrid
  detector pad (TFLN has no native photodiode — detector is hybrid).
- Die 11.5 × 1.6 mm, alignment marks, dicing frame, test waveguide.
- Vπ ≈ 2.25 V is analytic from the 1.8 V·cm target only — not measured.

## Generic layers (remap wholesale to the chosen foundry kit)
WG 1/0 · SLAB 2/0 · RF 3/0 · DC 4/0 · HEATER 5/0 · TERM 6/0 · PAD 7/0 ·
MON 8/0 · KEEPOUT 9/0 · ALIGN 10/0 · TEXT 11/0

## Open gates (evidence, not percentages)
1. Foundry kit layer remap + DRC/LVS clean report.
2. Edge-coupler / fibre-attach design; insertion-loss budget measured.
3. Driver/PHY selected against the boundary timing spec; lane BER measured.
4. Hybrid detector + monitor calibration.
5. RF termination, bias, heater qualification.
6. Packaging/fibre-attach quote inside the $60k lot-of-five envelope
   ($10k hard pre-round cap).
7. Measured Vπ, loss, electro-optic bandwidth, BER on first silicon/PIC.

Files: `lightrail_photonic_chip.gds` (125 polygons, 36 labels, 1 nm db
unit), `lightrail_photonic_chip_render.png` (waveguides stroke-exaggerated
for visibility; geometry from the same polygon list as the GDS),
`lightrail_photonic_chip.py` (parametric generator),
`lightrail_photonic_chip_manifest.json`.
