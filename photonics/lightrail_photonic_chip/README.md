# LightRail Photonic Chip

The TFLN photonic bridge PIC of the dual-NCE product is named the
**LightRail Photonic Chip**. Technology first, then foundry in order
of priority: foundry, packaging, driver, and detector are selected
against this spec; no vendor sits on the critical path and a gate
closes by artefact, not by commitment.

- `lightrail_photonic_chip.py` — parametric layout generator
  (generic abstract layers, GDSII writer, render). Run it to
  regenerate the GDS, render, and manifest in this directory.
- `LightRail_Photonic_Chip_Spec.md` — design spec and open gates.
- `lightrail_photonic_chip.gds` — generated layout scaffold
  (LIBNAME `LIGHTRAIL_PHOTONIC_CHIP`, 125 polygons, 36 labels).
- `lightrail_photonic_chip_render.png` — render from the same
  polygon list as the GDS.
- `lightrail_photonic_chip_manifest.json` — parameters and gates.

Baseline: 1550 nm, 2 lanes/direction (2x200G PAM-4 target, 4x100G
fallback), push-pull travelling-wave MZM per lane, 127 um fibre
facet pitch, die 11.5 x 1.6 mm, between Die A (west) and Die B
(east).

Status: design scaffold, **NOT fab-ready**. No foundry DRC/LVS, no
measured Vpi / insertion loss / bandwidth / BER, hybrid detector
interface only. See the spec for the open gates.
