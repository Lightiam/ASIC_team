# Pad ring, ESD and seal ring — standalone int8 die (G-02)

**Date:** 14 December 2026
**Gap:** G-02 of `FAB_READY_PROGRAMME.md` (pad ring, ESD, seal ring, die
finishing). **Status: design baseline only — NOT fab-ready.** Nothing in
this document upgrades any claim: the Tiny Tapeout tile is
submission-ready, the standalone int8 die has a produced GDS with 25 MHz
setup closed and hold/slew open, and the full photonic accelerator is
not fab-ready (no SerDes/PHY, photonics unvalidated, no packaging
partner). A pad ring for the int8 die is one input to the product, not
the product.

> **Headline finding:** padding out the full AXI4-Lite interface needs
> **154 signal pads** and makes the die **pad-limited at ≈4.4 × 4.4 mm
> (19.4 mm²)** — 3.6× the 5.448 mm² core-only die — and it does not fit
> any standard shuttle frame (Caravel/OpenFrame expose 38/44 user
> GPIOs). The generated wrapper in this change exists so that cost is
> explicit and reviewable. The recommended route is the reduced-pin
> host bridge in §6, which is a the project lead decision (it interacts with D-04
> host/PCIe architecture), not something this change silently assumes.

## 1. Pad list from `nce_axi_int8_top` ports

Counted directly from the port list of `rtl/top/nce_axi_int8_top.sv`
(main): **113 inputs + 41 outputs = 154 signal pads**, one pad per bit.

| Group | Signals | Pads | Side |
|---|---|---:|---|
| Clock/reset | `clk_i`, `rst_ni` | 2 | south |
| AW channel | `awaddr[31:0]`, `awprot[2:0]`, `awvalid`, `awready` | 37 | south |
| W channel | `wdata[31:0]`, `wstrb[3:0]`, `wvalid`, `wready` | 38 | east |
| B channel | `bresp[1:0]`, `bvalid`, `bready` | 4 | north |
| AR channel | `araddr[31:0]`, `arprot[2:0]`, `arvalid`, `arready` | 37 | north |
| R channel | `rdata[31:0]`, `rresp[1:0]`, `rvalid`, `rready` | 36 | west |
| **Signal total** | | **154** | |
| Power/ground | 2× each of VCCD, VSSD, VDDIO, VSSIO per side | 32 | all |
| Corners | `sky130_ef_io__corner_pad` | 4 | — |
| **Ring total** | | **190 cells** | |

Per-side totals (signal + power): south 47, east 46, north 49, west 44.
Full pin-by-pin list: `flow/nce_int8_chip/pin_list.csv` (generated).
Channels are kept whole on one edge; power pads are interleaved evenly
along each side so ESD-clamp and rail impedance are uniform.

Notes on the list itself:

- `awprot`/`arprot` (6 pads) and the top address bits are almost
  certainly not worth pads on a test die — the CSR space is small.
  Dropping prot + truncating addresses to, say, 12 bits saves 46 pads
  and still leaves a >100-pad die. Only a serialising bridge (§6)
  changes the picture qualitatively.
- There is no interrupt, no test/scan, no JTAG, no clock-out, and no
  spare/GPIO pad in this list. A real test die wants at least a few of
  those (G-08 DFT is undefined); adding them makes the pad problem
  worse, which is another argument for §6.
- Reset goes through a general-purpose GPIO pad here. The PDK also has
  a dedicated reset cell (`sky130_fd_io__top_xres4v2`, 75 × 200 µm)
  with its own ESD/pull behaviour; whether the shuttle/foundry wants
  xres instead of gpiov2 for `rst_ni` is blocker B-2.

## 2. Cells available in the SKY130 PDK (verified on the Mac PDK)

PDK: sky130A via ciel (`~/.ciel`, version
`8afc8346a57fe1ab7934ba5a6056ea8b43078e71`), LibreLane 3.0.17 image.
Sizes read from the LEFs in `libs.ref/sky130_fd_io/lef/`.

| Cell | Size (µm) | Use here |
|---|---|---|
| `sky130_ef_io__gpiov2_pad_wrapped` | 80 × 210.965 | all 154 signal pads |
| `sky130_ef_io__vccd_lvc_clamped_pad` | 75 × 197.965 | 1.8 V core supply |
| `sky130_ef_io__vssd_lvc_clamped_pad` | 75 × 197.965 | core ground |
| `sky130_ef_io__vddio_hvc_clamped_pad` | 75 × 197.965 | 3.3 V IO supply |
| `sky130_ef_io__vssio_hvc_clamped_pad` | 75 × 197.965 | IO ground |
| `sky130_ef_io__corner_pad` | 200 × 204 | 4 corners, rail continuity |
| `sky130_ef_io__com_bus_slice_{1,5,10,20}um` | 1–20 × 197.965 | ring fillers (rail continuity) |
| `sky130_ef_io__analog_esd_pad` / `analog_pad` | 75 × 200 | not used (no analog I/O on int8 die; product photonics pads are G-05/G-02 jointly) |
| `sky130_fd_io__top_xres4v2` | 75 × 200 | candidate dedicated reset pad (B-2) |
| `sky130_fd_io__top_hvclamp` / `top_lvclamp` / `hvclampv2` | 75/47.9 × 200 | standalone clamps if a domain needs more clamp density than the clamped power pads provide |
| `sky130_ef_io__disconnect_vccd/vdda_slice_5um`, `connect_…_slice_20um` | 5/20 × 197.965 | domain splits/joins in the ring (see VDDA note below) |

Liberty exists for `gpiov2_pad_wrapped` across corners
(`libs.ref/sky130_fd_io/lib/sky130_ef_io__gpiov2_pad_wrapped_*.lib`);
GDS/LEF/CDL/SPICE views are present (`sky130_ef_io.{gds,lef,cdl}`,
`sky130_fd_io.spice` — note there is no `sky130_ef_io.spice`).
Licence: the open SKY130 PDK / ef_io cells are Apache-2.0 open-source
views; no licence blocker was found for using them, but the *shuttle's*
terms (which frame, which precheck, who owns the seal ring) are the
binding constraint, not the cell licence (§5).

### ESD structure

- Each gpiov2 pad carries ESD diodes to the VDDIO/VSSIO ring rails;
  the **clamped** power pads carry the rail-to-rail ESD clamps
  (HVC = high-voltage clamp for the 3.3 V domain, LVC = low-voltage
  clamp for the 1.8 V domain). Unclamped power-pad variants exist in
  the library and must not be substituted.
- With 8 clamped power pads per side (2 per rail), every side has
  clamp coverage for both domains; corners and `com_bus_slice`
  fillers keep all ring rails (VDDIO/VSSIO, VCCD/VSSD, VDDA/VSSA,
  VCCHIB, VSWITCH, VDDIO_Q/VSSIO_Q, AMUXBUS_A/B) continuous around
  the die — a gap in the ring is an ESD open circuit.
- **VDDA/VSSA:** this die has no analog domain, but VDDA/VSSA are
  still ring rails inside every pad cell and must not float. Baseline
  assumption: package ties VDDA→VDDIO and VSSA→VSSIO. The alternative
  (on-die `connect`/`disconnect` slices) changes the ring composition
  and must be confirmed against shuttle rules (B-3).
- No ESD/latch-up verification has been run: no clamp-count rule
  check, no ESD current-path (CDM/HBM) analysis, no latch-up deck.
  The open PDK does not ship a signoff ESD checker comparable to a
  foundry deck; on a shuttle, the frame owner's precheck is the gate.

### Pad configuration tie-offs (in the generated RTL)

Input pads: `DM=3'b001` (input only), `OE_N=1`, `INP_DIS=0`.
Output pads: `DM=3'b110` (strong push-pull), `OE_N=0`, `INP_DIS=1`.
`ENABLE_H/ENABLE_INP_H/ENABLE_VDDA_H/ENABLE_VSWITCH_H/ENABLE_VDDIO=1`,
analog path off, `HLD_H_N=1`, `HLD_OVR=0`, `SLOW=0`, `VTRIP_SEL=0`,
`IB_MODE_SEL=0`. These follow the gpiov2 drive-mode table; they are
hard tie-offs (no Caravel-style serial GPIO configuration chain), so
pad direction is fixed at tape-out. Confirm against the chosen
frame's rules before any run is treated as evidence (B-2).

## 3. Die-size impact

Pad pitch is the limiter: signal pads are 80 µm wide, power pads
75 µm, corners 200 µm at each end of every side.

| Side | Pads | Ring width incl. corners |
|---|---:|---:|
| south | 47 | 4,120 µm |
| east | 46 | 4,040 µm |
| north | 49 | 4,280 µm |
| west | 44 | 3,880 µm |

Square die set by the north side: **4,280 µm + 2 × 60 µm edge spacing
= 4,400 × 4,400 µm = 19.36 mm²**, vs the core-only die at 5.448 mm²
(phasec4). The core inside the ring (≈3,860 µm square after the
211 µm pad height and edge spacing) is ~2.7× the area the logic
needs at the current 15% utilisation — i.e. most of the die would be
empty silicon bought by the pad count. On any per-mm² shuttle pricing
this is the dominant cost of the standalone die, and it buys nothing
for the full product, whose die target is 3 × 8 mm with SerDes/PHY
and optical I/O defining the edges (G-04/G-05), not AXI pads.

Power-pad count check: core power is 34.2 mW at 1.8 V ≈ 19 mA, so
8 VCCD + 8 VSSD pads are far beyond DC need; they are there for ESD
clamp distribution, rail impedance and symmetry, not current. The
3.3 V IO domain current is dominated by output-pad switching into
package/board loads, which are undefined (no package, G-06) — another
reason the 32-power-pad figure is a baseline, not a signoff number.

## 4. LibreLane padframe config (implemented, not run)

This change adds, all generated by `scripts/gen_pad_ring.py` except
the SDC and this document:

- `rtl/top/nce_int8_chip_top.sv` — explicit instantiation of all
  190 ring cells around `nce_axi_int8_top`; top-level ports are the
  186 bond pads (154 signal + 32 power). Ring-internal rails are
  common wires (abutment-connected in layout).
- `flow/nce_int8_chip/config.json` — LibreLane **Chip** flow
  (`meta.flow = "Chip"`, which inserts `OpenROAD.PadRing` and
  `KLayout.SealRing` relative to Classic), absolute die/core area,
  `PAD_SOUTH/EAST/NORTH/WEST` instance lists, `PAD_CORNER`,
  `PAD_FILLERS`, `PAD_EDGE_SPACING`, and design-supplied
  `PAD_LEFS/GDS/VERILOG_MODELS/SPICE_MODELS/CDLS`.
- `flow/nce_int8_chip/chip.sdc` — clock on `pad_clk`, placeholder
  I/O delays (no board budget exists).
- `flow/nce_int8_chip/pin_list.csv` — controlled pin list (§1).

**Why it is not run:** the sky130A PDK config in ciel supplies only
the legacy `GPIO_PADS_*` variables — **no `PAD_*` Chip-flow defaults
and no `KLAYOUT_SEALRING_SCRIPT`** (verified by inspecting
`libs.tech/openlane/config.tcl` and the LibreLane 3.0.17 variable
set). The ef_io LEF also declares **no SITE**, so the config supplies
`PAD_FAKE_SITES` for OpenROAD's ICeWall pad placer. Every one of
those values is therefore design-supplied and unverified; a Chip run
is the next step (§7), and until it passes with DRC/LVS clean *with
the ring in place*, this is a design baseline, not evidence. Per
task constraints no full hardening was started; verification here is
lint/synthesis-level only (see PR description for exact results).

## 5. Seal ring and shuttle rules

- **Seal ring:** LibreLane's `KLayout.SealRing` step needs a PDK
  `KLAYOUT_SEALRING_SCRIPT`; sky130A does not provide one, so the step
  would skip with a warning. What the PDK does ship is a Magic-based
  generator (`libs.tech/magic/seal_ring_generator/`,
  `sky130_gen_sealring.py`) and KLayout DRC support for checking a
  seal ring (`seal` define in `sky130A_mr.drc`). `PAD_EDGE_SPACING`
  is set to 60 µm as a placeholder to leave room; the real number
  comes from the shuttle/frame owner (B-4). **Do not hand-draw a
  seal ring** — on every SKY130 shuttle route the seal ring (and die
  ID) is supplied or specified by the aggregator.
- **Caravel/OpenFrame (Efabless/ChipFoundry harness):** fixed
  3,588 × 5,188 µm die, padframe owned by the harness, 38 user GPIOs
  (Caravel) or 44 (OpenFrame). The 154-pad AXI interface cannot fit;
  this route *requires* the reduced-pin bridge (§6) and then the pad
  ring is the harness's problem, not ours — which is precisely its
  value for a first test die.
- **Wafer.space:** current public template work is GF180MCU
  chip-on-board (fixed die/pad positions, template seal ring,
  precheck against the template). It is not a SKY130 full-custom
  pad-ring route for this die as far as public material shows;
  confirm current offerings directly before planning around it.
- **Cadence/SkyWater MPW:** Caravel-sized bounding box
  (3.588 × 5.188 mm), seal ring with integrated die ID supplied by
  Cadence, DRC deck from the SKY130 PDK. Our 4.4 × 4.4 mm full-AXI
  die exceeds the width; the reduced-pin die would fit the box.
- **ASIC design partner / SkyWater direct (product route):** pad/ESD library,
  seal ring, scribe and finishing rules would come from that
  engagement (D-02 foundry lock). Nothing here pre-empts it; the
  ef_io ring is the open-PDK baseline only.

## 6. Recommended alternative: reduced-pin host bridge

Serialise the AXI4-Lite CSR interface behind a small host bridge
(SPI/UART/MMIO-style, consistent with the G-03 host-interface spec)
so the test die needs roughly: clk, rst, 4–8 bridge pins, a few
GPIO/status/interrupt, scan/test, and 8–12 power pads ≈ **24–32 pads
total**. Consequences:

- Die becomes core-limited again (~2.6 mm square class at current
  utilisation, before any floorplan rework), ~5× less area than the
  full pad-out.
- Fits Caravel (38 GPIO) / OpenFrame (44) harness frames, inheriting
  a qualified padframe, ESD ring and seal ring instead of owning
  them.
- Costs: bridge RTL + verification (G-03/G-08), slower register
  access in bring-up, and it does not exercise a wide parallel
  interface — acceptable for an int8 test die, since the product
  interface is SerDes/PHY + photonics, not 154 CMOS pads.
- This is a **the project lead decision** tied to D-04 (host/PCIe topology) and
  D-02 (foundry/shuttle route). This change deliberately does not
  implement the bridge; it makes the cost of *not* having one
  explicit.

## 7. Blockers and next steps (exact)

- **B-1 — No Chip-flow run yet.** sky130A provides no `PAD_*`
  defaults; config values here are design-supplied. Next: run
  LibreLane Chip flow on the Mac (synthesis → PadRing → PDN →
  DRC/LVS with ring) when the Mac is free, fix `PAD_FAKE_SITES` /
  PDN-to-pad connections (`VDD_NETS=VCCD`, `GND_NETS=VSSD` vs core
  `VPWR/VGND` global connections) from real tool errors, and archive
  reports per G-09. Expect iterations; do not quote die size as
  signoff until then.
- **B-2 — Pad tie-offs and reset cell unconfirmed** against any
  frame/foundry rule set (DM/OE_N/INP_DIS/ENABLE_* values, gpiov2
  vs `top_xres4v2` for reset, `SLOW`/drive strength vs package load).
- **B-3 — VDDA/VSSA handling unconfirmed** (package tie to
  VDDIO/VSSIO vs on-die connect/disconnect slices).
- **B-4 — Seal ring ownership/width unknown** until shuttle route is
  chosen (D-02); `PAD_EDGE_SPACING=60 µm` is a placeholder.
  KLayout.SealRing will skip on sky130A (no script); Magic seal-ring
  generator or aggregator-supplied ring are the routes.
- **B-5 — No package** (G-06): bond-pad/bump choice, package pin
  count (186 pads ⇒ large BGA/QFP class), wire-bond length/angle at
  corners, and IO load/timing budget are all undefined. Pad order
  here is channel-grouped for escape, not package-verified.
- **B-6 — ESD/latch-up signoff path undefined** in the open flow;
  depends on frame owner's precheck (Caravel/Cadence) or foundry
  deck (ASIC design partner route).
- **B-7 — Product pad ring is a different design.** SerDes/PHY pads
  are hard-macro-defined (G-04) and optical I/O constrains die edges
  (G-05); nothing in this int8 ring transfers except the method.
  G-02 gate criteria (foundry-qualified ESD, finishing checks,
  controlled pin/bump map) remain open for the product.

## 8. Sources

- `FAB_READY_PROGRAMME.md` §1, G-02, D-02/D-04 (this repo).
- `rtl/top/nce_axi_int8_top.sv`, `flow/nce_int8/config.json`,
  `flow/nce_int8/int8.sdc` (main) — port list, 40 ns clock, core die.
- SKY130 PDK on the primary EDA host (ciel sky130A
  `8afc8346a57fe1ab7934ba5a6056ea8b43078e71`): ef_io/fd_io LEF cell
  sizes and pin lists, liberty/GDS/CDL/SPICE views,
  `libs.tech/openlane/config.tcl` (no `PAD_*` defaults),
  `libs.tech/magic/seal_ring_generator/`.
- LibreLane 3.0.17 (Mac image): Chip vs Classic step lists
  (`OpenROAD.PadRing`, `KLayout.SealRing`), `PAD_*` variable set.
- Public shuttle/frame material: Caravel/OpenFrame GPIO counts and
  die size; Cadence/SkyWater MPW bounding box and supplied seal
  ring; Wafer.space GF180MCU chip-on-board template. No partner
  costs or dates are cited because none have been quoted.
