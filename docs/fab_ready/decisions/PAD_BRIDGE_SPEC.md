# Pad / Serial Bridge Specification — 24–32 Pad Wirebond Variant (DRAFT)

Status: **draft for decision. No pad ring, package, bridge RTL, or
measured link exists under this specification; no fab-ready claim.**
Role-neutral: no personal, company, or partner names.

Tags: **[RTL]** true of the staged RTL today · **[SPEC]** requirement
of this draft, to be implemented/verified · **[ASSUMPTION]** planning
value, replace before relying on it · **[TBD]** open, owner is the
project lead unless stated otherwise.

Sources: `ADDRESS_MAP_BAR_SPEC.md` (Phase 2, steps 13–14),
host-interface specification, pad-strategy brief, PCIe carrier
next-steps document (all Dec 2026 programme drafts).

## 1. Scope and governing choices

- **[SPEC]** Lot-of-five packaged parts use a **reduced-pin serialising
  host bridge: 24–32 pads total, wirebond assembly**. The bridge
  carries host MMIO transactions to the on-die AXI4-Lite/MMIO fabric
  (see `HOST_TOPOLOGY_SPEC.md`); it is a control/staging path, not the
  optical datapath and not a substitute for SerDes/PHY.
- **[SPEC]** The same core floorplan must be **extendable to a full
  parallel pad-out without refloorplanning the core** (section 5).
  This is a hard constraint of this draft and it has a cost: the die
  outline and pad-ring sites are reserved for the full ring even
  though only 24–32 sites are bonded in the lot of five. A
  core-limited shrunken die would be smaller, but it would *not*
  satisfy the no-refloorplan requirement; do not claim both.
- **[RTL]** What sits behind the pads today: AXI4-Lite slave
  (32-bit address/data, single outstanding), exact 4 KB decode
  windows at `0x1000_0000` (accelerator CSR + host registers),
  `0x2000_0000` (2-channel DMA), `0x3000_0000` (peripheral dividers
  only), one level-sensitive active-high `irq_o`. No serial bridge,
  no pad ring/ESD/seal ring, and no PCIe endpoint exist in this RTL.
- **[ASSUMPTION]** Full pad-out size for reservation purposes:
  ~190 pad cells / 4.4 × 4.4 mm die, of which ~154 are signals
  enumerated from the parallel AXI top port list. These figures come
  from programme tasking, not from a controlled pin list, and they
  exclude optical PHY macro pads/bumps, which are additional to
  every option. **[TBD]** recount from a real pin list before any
  floorplan is frozen (section 9).

## 2. Pad budget (32-pad baseline, 24-pad floor)

**[SPEC]** Baseline allocation is 32 pads. The 24-pad floor is
reached only by depopulating the marked optional group *and* proving
the reduced power/ground count against a real power budget — never
by assuming it.

| # | Pad | Dir | Notes |
|---|---|---|---|
| 1 | `CLK_IN` | in | Core/host clock input (section 6) |
| 2 | `RST_N` | in | Async-assert, sync-deassert (section 6) |
| 3 | `IRQ` | out | Level, active-high **[RTL]** semantics; carrier bridge converts to MSI-X |
| 4–7 | `BR_TX_P/N`, `BR_RX_P/N` | diff | Serial bridge pairs; electrical standard **[TBD]** (section 4) |
| 8–9 | `UART_TX`, `UART_RX` | out/in | Optional group A; no UART datapath in RTL today **[RTL]** |
| 10–13 | `DBG_SCK`, `DBG_MOSI`, `DBG_MISO`, `DBG_CS_N` | mixed | Optional group A; debug/config serial port, protocol **[TBD]** |
| 14–17 | `TEST_MODE`, `SCAN_EN`, `SCAN_IN`, `SCAN_OUT` | mixed | Retained in all variants; scan chain design **[TBD]** |
| 18–19 | `GPIO0`, `GPIO1` / straps | mixed | Optional group A; boot-mode straps sampled at reset **[TBD]** |
| 20–22 | `VDD_CORE` ×3 | power | Count **[ASSUMPTION]** pending power budget |
| 23–26 | `VSS` ×4 | ground | Shared core/IO return **[ASSUMPTION]**; split if SSO analysis requires |
| 27–28 | `VDD_IO` ×2 | power | IO rail, voltage **[TBD]** with pad library |
| 29–30 | `VSS_IO` ×2 | ground | IO return |
| 31 | `VDD_AUX` | power | Reserved analog/PHY-adjacent rail; may be no-connect in lot of five only if the power plan says so in writing |
| 32 | `VSS_AUX` | ground | Reserved analog return |

- 32-pad baseline = rows 1–32. 24-pad floor = baseline minus
  optional group A (8 pads: UART, debug serial, GPIO/straps).
  Depopulating group A removes the only out-of-band debug path;
  **[SPEC]** that trade must be recorded as a decision, not taken
  silently to hit a number.
- **[SPEC]** Every pad in the table occupies a site that also exists
  in the full pad-out ring, at the same coordinates and in the same
  ring order for common signals (section 5). No lot-of-five-only pad
  positions.
- **[TBD]** Pad pitch, cell width, corner cells, ESD structure,
  seal ring, scribe, and wirebond pad opening/metal rules — all from
  the foundry pad library under NDA; none are stated here because
  none have been confirmed. Note the arithmetic from the pad brief:
  190 pads on a 4.4 mm side need ≤ ~92.6 µm single-row pitch; at
  100 µm pitch the full ring needs a ≥ 4.75 mm side. The reservation
  in section 5 must use the *confirmed* pitch, not the assumed one.
- **[TBD]** Package: cavity/body size, lead count, substrate or
  leadframe, thermal path, fibre-egress interaction. Wirebond is
  specified; wire material/diameter, loop profile, and bond-pad
  metallurgy follow the assembly house's qualified process, to be
  quoted — no values invented here.
- **[SPEC]** Optical PHY / photonic-die electrical interfaces are
  **outside** this 24–32 count. If a PHY macro lands on the same die,
  its pads/bumps and power/ground are additional and this budget
  must be re-issued; the current count must never be quoted as
  including them.

## 3. What the bridge must carry

**[SPEC]** Transaction semantics are those of the existing fabric,
serialised — the bridge must not invent a second register model:

- 32-bit aligned, 32-bit MMIO read/write to the exact 4 KB windows
  (`0x1000_0000`, `0x2000_0000`, `0x3000_0000` bases). Full byte
  strobe only; partial-strobe, misaligned, and unmapped accesses
  return an error completion equivalent to AXI SLVERR, with no
  state change **[RTL rules, carried through]**.
- Single outstanding transaction in the lot of five, matching the
  AXI4-Lite frontend **[RTL]**. Posted-write flushing by read-back
  (address-map spec §2.2) must work through the bridge: a read
  completion guarantees all prior writes from the same source are
  visible on-die.
- `IRQ` is a dedicated pad, not a bridge message, so interrupt
  latency and level semantics do not depend on link state. The
  carrier bridge samples the level and generates the single MSI-X
  message (host topology spec §5). **[SPEC]** If the link is down,
  `IRQ` must still assert; software must be able to distinguish
  link-down from no-interrupt via bridge status on the carrier side.
- DMA data movement is **not** carried as a separate bridge channel
  in the lot of five: operand/result staging goes through MMIO
  writes/reads or through the on-die DMA engine under firmware
  control (host topology spec §6). Any future bridge DMA channel is
  a new specification, not an extension assumed here.

## 4. Serial link requirements

- **[ASSUMPTION]** Rate class: ≥ 1 Gb/s effective payload. Basis is
  arithmetic only, from the pad brief: operand staging per operation
  is 8,192 b (16×256 b vector + 16×256 b matrix), i.e. ~82 µs/op at
  100 Mb/s vs ~8.2 µs/op at 1 Gb/s, vs ~10 µs for parallel 32 b AXI
  at 25 MHz. A UART/SPI-class link would dominate staging and is
  rejected for the data path. **No link has been built or measured;
  no bandwidth or latency claim is made.**
- **[TBD]** Electrical standard (differential signalling type,
  common-mode, termination, ESD tolerance, cable/board reach to the
  carrier bridge), encoding (e.g. 8b/10b vs scrambled), clocking
  (embedded vs forwarded), and whether the process pad library can
  support the chosen IO at the target rate. If it cannot, the rate
  assumption falls and section 1 must be revisited — this is the
  single largest technical risk in the 24–32 pad option.
- **[SPEC]** Framing must provide: transaction type (read/write),
  32-bit address, 32-bit data, sequence/echo field so a completion
  can be matched to its request, and CRC or equivalent integrity
  check. A corrupted frame must produce an error completion or a
  retry — never a silent wrong-address write.
- **[SPEC]** Flow control / backpressure: the die must be able to
  stall a request while busy (e.g. DMA CPU-stall handoff in
  progress, host topology spec §6) without dropping it, up to a
  bounded timeout **[TBD value]** after which the carrier side
  reports a distinct link/timeout error to the driver.
- **[SPEC]** Link bring-up: defined training/idle pattern, lock
  indication readable from the carrier side, loopback mode for
  board-level test, and error counters (CRC errors, retries,
  timeouts) readable over the debug path or bridge status registers.
  Counters are required for lot-of-five acceptance evidence; a link
  that merely "works" without counters is not acceptable evidence.
- **[SPEC]** Reset/resync: asserting `RST_N` or losing link lock
  must return both ends to a known state with no partially-applied
  write. A write is either completed on-die and acknowledged, or
  reported failed; the ambiguous middle case must be detectable by
  software (sequence field + read-back of SCRATCH/STATUS).

## 5. Extendability to full pad-out without refloorplan

**[SPEC]** All of the following are required; together they are what
"extendable without refloorplan" means in this draft:

1. **Die outline and ring sites reserved.** Floorplan uses the full
   ring outline (section 1 assumption, replaced by confirmed pitch).
   Unbonded sites in the lot of five are filled with dummy/ESD-only
   cells or left as qualified empty sites per foundry rules
   **[TBD which]** — never with core logic.
2. **Core placement frozen relative to the ring.** Accelerator,
   host core, DMA, and SRAM macro placements, and the power-grid
   trunk topology, are identical in both variants. The grid is sized
   for the full pad-out current/SSO case **[TBD from power budget]**,
   not just the 24–32 pad case, so adding pads does not require
   re-gridding.
3. **Parallel interface preserved at the ring boundary.** The full
   AXI4-Lite signal set (~140 signals with clock/reset/IRQ, per the
   pad brief reconstruction **[ASSUMPTION]**) is routed to a
   pad-ring boundary mux. In the lot of five the mux selects the
   serial bridge; in the full variant it selects the parallel pads.
   The bridge is a wrapper around the fabric, never woven into it.
4. **Common-signal identity.** Clock, reset, IRQ, test/scan, and
   power/ground pads keep name, position, and electrical type across
   variants, so package/carrier work for common nets carries over.
5. **Two-configuration verification.** Both pad configurations are
   run through DRC/LVS/ESD checks and timing signoff on the same
   core database; the delta is confined to the ring and mux select.
   If a change touches core placement, it is by definition a
   refloorplan and must be reported as breaking this requirement.
6. **Package consequence stated plainly.** The lot-of-five wirebond
   package only needs to bond 24–32 sites, but the die inside it is
   full-ring-sized. Package selection must not assume a shrunken die;
   conversely, the full variant needs a larger package/substrate
   with ~190 escapes — that package is **[TBD]** and is not designed
   under this draft.

**Conflict to record:** earlier pad-brief framing presented option B
(24–32 pads) as letting the die shrink to core/PHY-limited size
(~2.3 mm square-equivalent at the evidenced 5.448 mm² core area).
That benefit is **given up** by the no-refloorplan requirement
above. The remaining B benefits are package/escape simplicity,
fewer bonds (assembly-yield odds in a lot of five), and cleaner
carrier routing — not die area. Decision owner to confirm this
trade explicitly.

## 6. Power, clock, reset

- **[TBD]** Power budget: no product power budget exists. The only
  evidenced figure is the int8 core alone (tens of mW class), which
  says nothing about host core, SRAM, bridge IO, PHY, laser, or
  thermal tuning. Pad counts in section 2 are placeholders until a
  budget with named allocations exists; IR-drop and electromigration
  must be proven for the 24–32 pad case *with* the bridge IO
  switching, and re-proven for the full ring.
- **[SPEC]** Sequencing: IO rail and core rail order, ramp limits,
  and brown-out behaviour follow the pad library / process rules
  **[TBD values]**; `RST_N` is held asserted until rails and clock
  are stable. The carrier must never train the serial link against
  a half-powered die (interlock with carrier power-good).
- **[RTL]** Clock: current digital closure point is 25 MHz for the
  standalone int8 die (setup closes all corners; hold disposition
  and residual slew/cap still open — not full signoff). **[SPEC]**
  `CLK_IN` is a single-ended core/host clock input; no PLL is
  assumed on-die. The carrier/bridge owns clock generation and
  conditioning. No faster host clock may be assumed until the
  integrated host top is separately closed. Bridge link clocking
  (section 4) is a separate domain requiring proper CDC (async
  FIFO) into the core domain — no single-clock shortcut.
- **[RTL]** Reset: `rst_ni` async-assert / sync-deassert, deassert
  synchroniser in the pad top; clock must run ≥ 2 cycles after
  deassert before AXI ready is expected. Soft reset via HOST_CTRL
  bit1 has the limited scope and 6-step software sequence defined in
  the address-map spec §6; the pad/bridge layer must not add a
  second, different reset semantics.

## 7. Test and bring-up (lot of five)

- **[SPEC]** Retained test access (section 2 rows 14–17) is the
  minimum: test-mode entry, scan enable/in/out. Scan chain
  architecture, coverage target, and ATPG flow are **[TBD]**;
  without them, lot-of-five failures cannot be localised and the
  4-of-5 first-pass yield target in programme documents is
  unmeasurable. Boundary scan (JTAG) is **[TBD]** — if required, it
  consumes pads from optional group A or breaks the 32 cap; decide
  before the pin list freezes.
- **[SPEC]** Known-good-die strategy before wirebond + fibre attach:
  wafer-level probe of power/clock/reset/IRQ/bridge loopback and
  SCRATCH/DEVICE_ID readback (`0x4E434530`) **[RTL identity]** as
  the minimum screen, so assembly effort is not spent on dead dies.
  Probe pad requirements (if different from bond pads) are **[TBD]**
  with the assembly/test provider.
- **[SPEC]** Acceptance per packaged part, criteria written before
  first power-on: continuity/bond integrity, rail currents vs
  budget, clock/reset behaviour, link lock + error counters at zero
  over a stated soak, DEVICE_ID/SCRATCH, one bit-exact accelerator
  operation vs simulation vectors, IRQ assert/clear, DMA copy check.
  Same test on all five; results reported per part, yield scored
  honestly against the pre-written criteria.
- **[ASSUMPTION]** Observability limit accepted: with 24–32 pads,
  internal bus activity is visible only through the bridge and
  firmware. Debug firmware hooks (host topology spec §8) are
  therefore part of the test plan, not an afterthought.

## 8. Verification gates for this specification

| Gate | Evidence required | Status |
|---|---|---|
| P1 Pin list | Enumerated signal/power/test list; 24–32 and ~190 counts recounted | Open — no controlled pin list exists |
| P2 Pad library | Foundry pitch/ESD/corner/seal/wirebond rules in writing | Open |
| P3 Power budget | Named allocations → P/G pad count, IR/EM analysis | Open |
| P4 Bridge RTL + TB | Framing/CRC/timeout/resync simulated vs fabric; error injection | Open — no bridge RTL |
| P5 Link electrical | IO standard proven supportable in process at target rate (simulation/quote) | Open — largest risk, §4 |
| P6 Two-config floorplan | Same core DB, both rings, DRC/LVS/ESD + timing each | Open |
| P7 Package/assembly | Wirebond package selected, bond diagram, quoted lot-of-five flow | Open |
| P8 Acceptance criteria | Written before first power-on (§7) | Open |

No gate may be marked passed on the basis of the standalone int8
die's results; those numbers do not cover any pad/bridge/host top.

## 9. Open TBDs (consolidated)

1. Confirmed pad pitch/library and resulting full-ring die outline.
2. Power budget → final P/G counts and rail voltages/sequencing.
3. Serial link electrical standard, encoding, clocking, rate proof.
4. Bridge timeout value; debug serial protocol; strap encoding.
5. Scan/ATPG and boundary-scan decision (pad-count consequence).
6. Package selection and assembly/test provider inputs (bond
   diagram, known-good-die screen, thermal path).
7. PHY/photonic pad addition — re-issue of this budget when the
   optical route lands.
8. Decision-owner confirmation of the §5 trade: no-refloorplan
   reservation given up die-shrink benefit of the 24–32 option.
