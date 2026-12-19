# Pad ring / ESD / seal band — next gate (G-02, product die top)

**Date:** 17 December 2026
**Status: NOT STARTED — this is the next gate. NOT fab-ready.**
Core-only evidence it builds on: product die top dieA_core2, main
`35016f6`, hold worst +0.0897 ns max_ff / setup worst +4.1955 ns
max_ss, 0 violations all 9 corners, DRC/LVS/antenna/slew/cap 0
(`docs/fab_ready/DIE_TOP_CORNER_TABLE.md`). Gate file overall FAIL
because pad ring / ESD / seal ring are null. This document is the
artefact that starts G-02; it does not close it.

## 1. Why allocation comes before layout

The frozen logical pin list (`docs/fab_ready/DIE_TOP_PINLIST.md`)
totals **264 signal pins**, counted from the pin list widths:

| Group | Pins |
|---|---:|
| Clock / reset / role strap | 3 |
| Host AXI slave (AW 37, W 38, B 4, AR 37, R 36) | 152 |
| Status (irq, cpu_stall) | 2 |
| DMA memory port (req 67, rsp 34) | 101 |
| Link / status (tx, rx, busy, timeout, crc, dropped) | 6 |
| **Signal total** | **264** |

Before power/ground, test access, PHY lanes or optical I/O. At the
open-PDK signal-pad pitch (80 um, see `PAD_RING_ESD.md`) a perimeter
wirebond pad-out of 264 signal pads alone needs ~5.3 mm of pad row
per side on average — a pad-limited die several times the current
2.413 x 2.424 mm core, most of it empty silicon. The standalone die
already showed this failure mode at 154 pads (~4.4 x 4.4 mm). Full
logical pad-out is therefore rejected as the product route; it is
recorded here so the cost stays explicit.

## 2. Gate sequence (artefact closes each step)

1. **Design basis.** Ball map and photonic (TFLN) pad map inputs,
   then allocation tables, then acceptance numbers fixed before
   layout: wavelength (1550 nm locked), data rate per lane
   (2x200G PAM-4 per direction, fallback 4x100G), insertion loss,
   package form factor, fibre interface, BER. Every one of the 264
   logical pins gets exactly one allocation: die pad/bump,
   substrate/interposer-only, serialised behind the bridge, or
   tie-off per role. Power/ground, test and PHY/optical pins are
   added to the same table, not afterwards.
2. **Interface spec before part selection.** Input timing written
   first: tCO window, duty-cycle limit (boundary-register contract
   needs clk near 50%), lane skew and carrier skew budget. Whatever
   part drives the die is chosen to that spec, not the other way
   round. The placeholder SDC (0.5 ns min input delay) is replaced
   from this spec, never weakened to pass.
3. **Floorplan.** Grow the die or shrink the core so the pad ring,
   ESD and seal ring get their band (core is ~94% of the current
   outline; pad height ~211 um plus seal/edge spacing per side in
   the open-PDK baseline). Power straps must terminate on real
   supply pads inside the seal ring. Timing, IR/EM and DRC are
   re-earned on the grown floorplan — dieA_core2 numbers do not
   transfer.
4. **Verification and test.** Gate-level sim, CDC/RDC report, DFT
   (scan/BIST/JTAG, known-good-die strategy), equivalence check
   (skipped on dieA_core2 — not proven), and the optical test plan
   with pass numbers written before anything is built.
5. **Partners last.** Packaging, foundry and driver/PHY each
   selected against the spec above, each interchangeable. Dates
   become gates; no vendor sits on the critical path.

## 3. Routes the allocation must choose between

- **Serial-bridge lot of five (de-risk only):** 24-32 pads total
  (clock, reset, bridge, status/irq, test, 8-12 power), wirebond,
  core-limited die. Proves one packaged end-to-end optical link.
  Bridge RTL exists in simulation (framed MMIO, mock slave); no
  electrical, pad/ESD/seal or package proof yet.
- **Dual-die product:** flip-chip/bump array on the product
  substrate (2500-ball class board), photonic bridge between the
  two identical dies. Needs ball-map signoff, substrate design,
  foundry-qualified bump/ESD library, and per-die power allocation
  — none proven, no quote, budget envelope not set.
- **Rejected:** full 264-pin perimeter pad-out (pad-limited, §1),
  and hand-drawn ESD/seal substitutes (foundry-qualified library
  only, `PAD_RING_ESD.md` B-4/B-6).

## 4. Blockers, named

- **YOUR CALL:** allocation decision (which pins leave the die) and
  pad/bump technology; budget envelope. Recommended default:
  serial-bridge allocation for the lot, bump-array allocation table
  for the product, both from the same 264-pin table so the lot
  stays extendable to the product.
- **BLOCKED:** foundry pad/ESD/seal library and finishing rules
  (D-02 foundry lock); PHY hard-macro pad definition (G-04, no
  part selected); photonic pad map (G-05, enquiry sent 15 Dec
  2026, reply awaited); packaging quote (G-06, enquiry sent
  15 Dec 2026, reply awaited).
- **NOT STARTED:** Chip-flow run with ring in place, ESD/latch-up
  check, seal-ring generation/check, pin/bump map as controlled
  document, DFT/CDC/equivalence.

## 5. Exit criteria for G-02

Allocation table frozen and reviewed; pad/bump decision recorded;
grown-die floorplan with ring band; ring implemented from a
qualified library; ESD/latch-up and finishing checks pass;
DRC/LVS/STA/IR re-run clean with the ring; pin/bump map published
as the controlled contract with packaging and carrier. Until then
the product die is core-only clean and **not fab-ready**.

## 4. Run evidence, 18 December 2026 (dieA_padring11 / dieA_padring14)

Product die top wrapper with placed pad ring, ESD cells and seal
ring on the kept 2.413 x 2.424 mm outline (sky130A, LibreLane
3.0.17, Mac). Dual/full photonic product NOT fab-ready.

- LVS FIXED (dieA_padring11, confirmed dieA_padring14): circuits
  match uniquely, devices 85,260 = 85,260, nets 84,708 = 84,708,
  pin lists equivalent, LVS error count 0. Was 59 errors
  (dieA_padring10). Root causes: per-side ring-rail segments vs
  one common schematic net, corner rail-stub offsets (+6.035 um
  south/north, +2.035 um east/west) shorting corner VSSIO, and
  identical power-pad permutations. Fixes in pad_cfg.tcl (row
  alignment), per-side rail nets in the wrapper, and
  netgen_setup.tcl (permute only identical same-side power pads).
- KLayout DRC (dieA_padring14, full deck in flow): 6 errors, all
  m2.2 min met2 spacing at pad DM[0] stub heads (5 east edge,
  1 south). Was 11 (dieA_padring10), 22 (dieA_padring11).
  Standalone BEOL metal width/space check on the sealed GDS
  agrees: 6 x m2.2, every other metal rule 0. Met2 routing
  obstructions with gaps at GPIO stub pins are in config.json.
- Magic DRC 8,683 and illegal overlap 41 (dieA_padring14):
  IO-cell maglef abstraction shapes, not core routing; not
  waived, not clean.
- Antenna 0, detailed-route DRC 0, XOR 0, density 0, slew/cap/
  fanout violations 0 all corners (dieA_padring14 metrics).
- Seal ring placed and verified in final GDS (dieA_padring10
  onward). GDS dieA_padring14 final/gds sha256
  7df814808145970ec9db5e0e9c43f620cad97dfc211cd808baf2f70cd5c4b72b;
  sealed KLayout GDS sha256
  7790f3c931e9754e900e74bd02c2a29c12ed5f1cf3bbb36d6190130d1c6830f1.
- Timing: in-flow STA does not propagate clock from the blackbox
  pad pin (ws inf); no timing claim from these runs. Last valid
  timing table remains dieA_padring8 (setup +7.470 ns max_ss,
  hold +0.098 ns min_ff, pruned wrapper, pad delay excluded).
- Still open: 6 x m2.2, Magic abstraction DRC, core PDN
  VCCD/VSSD not yet strapped to the pad ring (power pads dead
  w.r.t. core until the met3 crossing is designed), bridge
  endpoint (AXI tied idle in lot wrapper), DFT/CDC, equivalence
  not proven, PHY/SerDes, photonic measurement, packaging quote,
  ball map/substrate, ESD signoff.

## dieA_padring15 (2026-12-18): bridge endpoint, PDN straps, m2.2

53-cell ring (south 13 with bridge_rx/bridge_tx pads, east 14,
north 12, west 10) on the kept outline. Dual/full photonic
product NOT fab-ready.

- Bridge endpoint integrated in the lot wrapper: UART-style
  8N1 serial endpoint (rtl/host_if/lr_bridge_endpoint.v,
  CLKS_PER_BIT 16 at 25 MHz) drives the die-top AXI master in
  host role; AXI no longer tied idle. Sim PASS
  tb_lr_bridge_endpoint 463 checks 0 errors, tb_nce_die_top_x2
  81 checks 0 errors (Mac, oss-cad-suite). Electrical/pad
  contract for the serial pads is not proven.
- m2.2 root cause corrected: the notched stub head is
  ENABLE_H (pin centre 35.59 um), not DM[0]. Met2 obstruction
  strip widened to 3 um with per-pin gaps at every GPIO stub
  pin (466 segments). KLayout DRC total 1, the single error
  m2.2 at south bridge_rx (1797.84, 24.21). Was 6
  (dieA_padring14), 9 in the first padring15 attempt with a
  1 um strip. Detailed-route DRC 0, antenna 0, XOR 0,
  density 0, slew/fanout violations 0 all corners.
- PDN straps placed: met3 straps (2 per net per side) from
  the VCCD/VSSD ring rails in filler gaps to the first core
  PDN grid strap, block-via via3/via4 stacks at both
  landings (dbSBox cut shapes are dropped by streamout;
  block vias stream out as cut geometry, verified in GDS).
  Wrapper models VCCD/VSSD as single common core nets.
  NOT proven: Magic extraction still keeps the four ring
  segments separate from the core nets (LVS netlists do not
  match, 8 unmatched segment nets VCCD/VSSD per side), and
  the in-flow IR/PSM check fails connectivity on VCCD
  (deferred violations, documented in pad_cfg.tcl). Power
  pads are not yet proven connected to the core.
- Magic illegal overlap 51 (IO maglef abstraction, not
  waived). Magic DRC not run to completion this run
  (skipped on resume; dieA_padring14 count 8,683 stands).
  RC extraction completed this run; in-flow STA still ws inf
  (blackbox pad clock), no timing claim. GDS final/gds
  sha256
  29bceb4e2a75871c9fe36f5040d883043c0af667652c830cc8e8bad7d0162e1d;
  KLayout GDS sha256
  2dc5ab1daa0ea75c7aa675f16c915dc1c2396692e60190a92dd35a589ee9d3e3.
- Still open: 1 x m2.2 (south bridge_rx), PDN extraction/LVS
  join, Magic abstraction DRC/illegal overlap, DFT/CDC,
  equivalence not proven, PHY/SerDes, photonic measurement,
  packaging quote, ball map/substrate, ESD signoff, bridge
  electrical contract.
