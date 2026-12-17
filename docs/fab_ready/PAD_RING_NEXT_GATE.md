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
