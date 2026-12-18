# Pin allocation G-02 — 264 logical pins, serial-bridge lot and product bump array

**Date:** 17 December 2026
**Status: allocation FROZEN as a table; pad/ESD/seal NOT placed, gate
still FAIL/null. Dual/full photonic product NOT fab-ready.**
Role-neutral; technology-first. Every number is labelled PROVEN
(measured/in RTL/in a named run), DERIVED (arithmetic shown), TARGET
(requirement to prove) or ASSUMPTION (planning value to replace).

Controlling machine-readable table: `pin_allocation_g02.csv` (same
directory). Every one of the 264 logical signal pins has exactly one
disposition in each route. Added physical pins (bridge pairs, PHY
lanes, test reserve, power/ground, corners) are listed separately in
the same CSV — they are not part of the 264.

## 1. Source count (reconciled)

Frozen logical pin list `DIE_TOP_PINLIST.md` / `rtl/top/nce_die_top.sv`
(widths summed, DERIVED): clock/reset/strap 3 + host AXI slave 152
(AW 37, W 38, B 4, AR 37, R 36) + status (irq, cpu_stall) 2 + DMA
memory port 101 (req 67, rsp 34) + link/status 6 = **264 signal
pins**. Hardening metrics quoting 266 IO include the two supply
terminals (VPWR/VGND); 264 + 2 = 266 reconciles both counts. Power,
test and PHY pins were never in either count and are added in §3–4.

Core evidence this builds on (PROVEN, core top only, placeholder SDC):
dieA_padband1, die 2.413 × 2.424 mm, core 1.913 × 1.924 mm with a
250 µm/side band reserved only (padcells 0), hold worst +0.0969 ns
min_ff, setup worst +5.2787 ns max_ss, 0 violations 9 corners,
slew/cap/fanout/antenna/DRT/DRC/LVS/XOR 0, power 140.78 mW nom_tt /
205.20 mW worst vs the accepted 260 mW/die core-top limit, sim PASS
81 ideal loopback. None of that is a pad, package or product claim.

## 2. Band decision — 250 µm does NOT hold for the open-PDK pad cell; die does NOT need to grow

Open-PDK baseline cells (PROVEN sizes from PDK LEF, recorded in
`PAD_RING_ESD.md`): signal pad `sky130_ef_io__gpiov2_pad_wrapped`
80 × 210.965 µm; clamped power pads 75 × 197.965 µm; corner
200 × 204 µm. Edge/seal spacing placeholder 60 µm (ASSUMPTION,
`PAD_EDGE_SPACING` in the existing chip config; real value comes
from the frame/foundry owner).

- Required band (DERIVED): 210.965 + 60 = **270.965 µm/side → 271 µm**.
- Reserved band is 250 µm: **21 µm short**. Keeping 250 µm would
  leave only 39.035 µm for seal/edge (DERIVED: 250 − 210.965), which
  no frame owner has approved. Do not assume it.
- **Decision: keep die outline 2.413 × 2.424 mm, shrink the core to
  a 271 µm/side band** (core 1.871 × 1.882 mm, CORE_AREA
  [271, 271, 2142, 2153]). Cell area implied by dieA_padband1 is
  ≈1.150 mm² (31.24% of 3.681 mm², DERIVED), so utilisation becomes
  ≈32.7% (DERIVED) — inside the accepted 200–320 µm band range.
  Growing the die to preserve the current core (≈2.455 × 2.466 mm,
  +3.5% area, DERIVED) is rejected: it buys nothing at this density.
- This decision is for the wirebond ef_io baseline. For the product
  bump array there is no selected bump/ESD library, so no band width
  is claimed to "hold" there; if an ef_io-class ESD ring is retained
  under bumps, the same 271 µm applies until a qualified library
  replaces it.
- Perimeter capacity at 80 µm pitch (DERIVED): floor((2413−400)/80)
  = 25 cells/side, ≈100 cells total including power and corners.
  A full 264-pin perimeter pad-out needs ≈5.9 mm sides once power
  and corners are added — rejected, as before.

The 271 µm floorplan invalidates dieA_padband1 physical evidence for
the ringed die: STA (9 corners, worst per corner), IR/EM, DRC/LVS/
XOR/antenna must be re-earned with the ring in place. No number
above transfers.

## 3. Route A — serial-bridge lot of five (wirebond, de-risk only)

Disposition of the 264 (DERIVED from CSV): direct pads 11
(clk, rst, role strap, irq, cpu_stall, link tx/rx/busy/timeout/crc/
dropped), serialised behind the bridge 152 (all host AXI; tie-off
behaviour in target role unchanged), tie-off 101 (DMA port:
req outputs unconnected internally, rsp inputs tied low; operand/
result staging goes through MMIO in this lot). 11 + 152 + 101 = 264.

Added physical ring cells: bridge differential pairs 4
(BR_TX_P/N, BR_RX_P/N; electrical standard TBD — a gpiov2 cell is
not claimed as a differential IO), DFT reserve slots 6 (function
freezes with the DFT architecture; tied off until then), power/
ground 24 (VCCD 8 = 2/side, VSSD 8 = 2/side, VDDIO 4 = 1/side,
VSSIO 4 = 1/side; clamped variants only, so every side has ESD
clamp coverage for both domains), corners 4.
**Ring total 49 cells** (11 + 4 + 6 + 24 + 4), vs ≈100-cell
perimeter capacity — fits with fillers (`com_bus_slice`) keeping
ring rails continuous. Side assignment (frozen in the prepared
config): south clk/rst/strap/BR_RX + 6 power, east link tx/rx/
BR_TX + 6 power, north irq/cpu_stall/link status + 6 power, west
DFT reserve + 6 power. Widest side ≈960 µm of cells vs 2013 µm
available between corners (DERIVED) — escape and bond-angle room
is not the constraint; rail continuity and filler insertion are.

Power-pad count check: worst core current 205.20 mW / 1.8 V =
114.0 mA, nominal 140.78 / 1.8 = 78.2 mA (DERIVED, default-activity
estimate, core only). Across 8 VCCD pads that is 14.3 mA/pad worst
(DERIVED), well under a 50–100 mA/pad ASSUMPTION — the count is set
by distribution, IR and ESD clamp placement, not DC current. IO
domain current is undefined until package/load exist. VDDA/VSSA
must not float: package tie to VDDIO/VSSIO is an ASSUMPTION still
to confirm (blocker B-3 in `PAD_RING_ESD.md`).

Note on the earlier 32-pad pin list (`PAD_BRIDGE_PINLIST.csv`):
that list counted bonded package pins with placeholder power counts
and no link-status/cpu_stall/role pads. This allocation supersedes
it as the ring-cell count (49 cells); how many are bonded in a given
package remains a packaging decision. Do not quote 32 as the ring
size.

Bridge status (PROVEN sim only): digital bridge core passes 13
checks against a mock AXI slave; it is not integrated into
`nce_die_top`, has no electrical PHY, and its byte-stream ports do
not yet connect to BR_TX/BR_RX pads. That integration is a
prerequisite for the wrapper RTL in §5, not a detail.

## 4. Route B — dual-die product (bump array on product substrate)

Same 264-pin source, two sub-routes; the choice is a recorded
decision for the packaging/substrate partner selection, not assumed
here.

**B-full (substrate pad-out):** direct bumps 11, substrate bumps
253 (AXI 152 + DMA 101 to carrier bridge / memory adapter on the
substrate). Added: PHY lanes baseline 2×200G/dir = 8 bumps
(2 TX pairs + 2 RX pairs; fallback 4×100G/dir needs 16), refclk
pair 2, DFT reserve 6, power/ground bumps 72 (VCCD 16, VSSD 16,
VDDIO 8, VSSIO 8, PHY supply reserve 8+8, aux reserve 4+4; PHY
power unknown, reserves are TARGET placeholders).
**Total 352 bumps** (baseline lanes). Bump-field fit on
2.413 × 2.424 mm (DERIVED, square field, no keep-out/escape
allowance): 150 µm pitch → 16×16 = 256, does not fit; 125 µm →
19×19 = 361, fits by count only with no margin for keep-outs,
escape or depopulation; 100 µm → 24×24 = 576, fits with margin.
So B-full holds the die outline only if a ≤125 µm-pitch bump
process and substrate escape are qualified — unproven, quote-stage.

**B-serialised (recommended default):** same disposition as Route A
(11 direct, 152 serialised, 101 tie-off) plus PHY 8, refclk 2,
bridge pairs 4, DFT 6, power/ground 72 = **103 bumps**. Fits a
150 µm field (256) and a 200 µm field (144) by count (DERIVED),
leaving depopulation/escape margin, and keeps the lot-of-five ring
a subset of the product interface. Cost: bridge integration on-die
and MMIO-rate host access, as in Route A; DMA remains MMIO-staged
unless a future adapter is specified.

Fallback lanes (4×100G/dir) add 8 bumps to either sub-route
(B-full 360, B-serialised 111; DERIVED) — B-full at 125 µm then
fits by one bump position, i.e. does not fit in practice.
16-WDM is roadmap and reserves no bumps here.

Ball map (2500-ball-class board), substrate stackup/escape, bump
metallurgy and underfill are packaging-partner artefacts; none is
started or quoted. SerDes lane bumps must meet the skew/jitter/
channel TARGETs in `INTERFACE_BOUNDARY_TIMING_SPEC.md` §3 — a bump
count fit is not a signal-integrity claim.

## 5. Placement attempt — NOT RUN, exact blockers, prepared config

No pad/ESD/seal placement was run in this change, and none is
claimed. Blockers, each evidenced:

1. **EDA host unreachable from this session.** The primary EDA host
   (Mac, `~/ASIC_reset`) rejected this session's SSH key
   (permission denied, same as the interface-spec session earlier
   today). Whether a flow is already running there is therefore
   **unknown**; starting or duplicating a run blind would risk
   overwriting evidence. No run was started.
2. **No wrapper RTL for this allocation.** `nce_die_top` +
   bridge integration + 49 ring cells does not exist as a top.
   The existing `nce_int8_chip_top` wrapper is for the standalone
   154-pad top, was never run, and its PAD values are unverified —
   not reused here.
3. **Chip-flow library gaps (PROVEN, `PAD_RING_ESD.md` §4–5):**
   sky130A supplies no `PAD_*` Chip-flow defaults and no
   `KLAYOUT_SEALRING_SCRIPT`; ef_io LEF declares no SITE
   (`PAD_FAKE_SITES` is design-supplied); seal ring is supplied/
   specified by the frame/foundry owner — hand-drawing one is
   rejected. Differential bridge IO cell: none selected.
4. **PDN/timing unknowns:** core straps must terminate on VCCD/
   VSSD pads inside the seal (core VPWR/VGND vs pad-rail naming
   unresolved in flow), pad liberty arcs must enter STA before any
   tCO claim, VDDA/VSSA handling unconfirmed (B-3).

Prepared artefact: `flow/nce_die_chip/config_chip_prepared.json`
+ `flow/nce_die_chip/README.md` — Chip flow, 271 µm band floorplan,
frozen PAD_SOUTH/EAST/NORTH/WEST instance lists matching §3,
PAD_LEFS/GDS/MODELS from the baseline config, padband knobs
unchanged otherwise. It is explicitly not runnable until the
wrapper RTL exists and the host is reachable; the README lists the
run sequence and the evidence table to fill (9-corner setup/hold
worst per corner, slew/cap/antenna/DRT/DRC/LVS/XOR, power vs
260 mW, GDS hash). Budget: no spend; quote-stage only within the
$60k lot envelope / $10k pre-round cap.

## 6. Boundary timing and equivalence (status, not re-litigated)

- Interface/boundary timing spec is FROZEN v1.0 on main
  (`INTERFACE_BOUNDARY_TIMING_SPEC.md`): duty 45–55% TARGET,
  source tCO 1.5–12 ns TARGET, die tCO 1.5–8.0 ns TARGET, carrier
  skew ≤1.0 ns and propagation 0.5–2.0 ns TARGET, SerDes skew/
  jitter/BER TARGETs with the baseline jitter shortfall stated.
  Adoption replaces the 0.5 ns placeholder with 2.0 ns guaranteed
  external minimum and retires the PnR-only −1.1 ns override in the
  same change, gated on the §4.3 STA re-run (9 corners + 0.5 ns
  sensitivity). That STA has not run (blocker 1 above); signoff SDC
  still carries the placeholder, labelled. Targets are not
  measurements.
- Equivalence (EQY): **BLOCKED, not PASS** — see
  `EQY_GATE_STATUS.md`. Generic script proved 54/228 partitions;
  negedge boundary flops and undefined-init handling block the
  rest; in-flow image lacks make/bitwuzla. No rerun was attempted
  blind on an unreachable host, and the generic script must not be
  rerun unchanged expecting a different result.

## 7. Remaining gates (evidence or blocker, owner)

- PROVEN: 264-pin disposition table (both routes), band arithmetic,
  perimeter/bump count fits, core-top timing/power/sim (core only).
- BLOCKED: pad/ESD/seal placement (host access, wrapper RTL,
  Chip-flow/seal library gaps, differential IO cell); EQY;
  boundary-spec adoption STA; PHY/driver selection; photonic
  measurement; packaging/ball-map quote.
- NOT STARTED: DFT architecture (slots reserved only), CDC/RDC
  report for PHY/bridge crossings, ESD/latch-up check, seal-ring
  generation/check, substrate design.
- YOUR CALL: B-full vs B-serialised product route; frame/foundry
  route that owns seal ring and edge spacing (271 µm assumption);
  VDDA/VSSA tie decision.

**Dual/full photonic remains NOT fab-ready.** Standalone die,
Die A core top and dual product claims stay separate; this
allocation closes the table, not the ring.

## 8. Placement update — 17 Dec 2026 evening (supersedes §5 status)

Pad/ESD ring placement has now run on the primary EDA host:
run `dieA_padring8`, LibreLane Chip flow, wrapper
`nce_die_chip_top`, 51-cell ring (19 signal/test + 28 power +
4 corners) on the kept 2413 × 2424 µm outline, 250 µm band
(unwrapped GPIO 197.965 µm + 20 µm edge + 32 µm channel).
Evidence, STA corner table, DRC/LVS disposition and the
allocation differences vs §3–4 above (bridge pairs, DFT count,
aux pads, 250 vs 271 µm band, product bump route) are recorded
in `DIE_A_PAD_ALLOCATION.md` §6–6a. Headline: ring placed and
routed, antenna/DRT/XOR 0, KLayout DRC 3 m2.2 errors, Magic DRC
and LVS BLOCKED on IO-cell abstraction (not waived), seal ring
not placed (no PDK script), STA clean on the pruned wrapper with
pad delay excluded. Gate G-02 remains open; dual/full photonic
remains NOT fab-ready.
