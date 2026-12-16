# Pad strategy brief (Phase 0, step 4)

**For: the project lead (decision), the CTO recommending. Evidence
only — no decision taken.** Options: **A. Full 190-cell pad-out,
4.4 × 4.4 mm die** vs **B. Reduced-pin serialising host bridge,
24–32 pads.** A hybrid variant C is noted because A/B are not exhaustive.

**Provenance warning:** the 190-cell / 4.4 × 4.4 mm / 24–32-pad figures
come from the Phase 0 tasking, not from a pad list in the programme,
host spec, or partner packs read for this brief — no pin/bump map exists
yet (programme G-02: no pad ring, ESD, or seal ring on any die). They are
treated below as **[ASSUMPTION to verify against a real pin list]**.
First action either way: publish the actual signal list and recount.

## 1. Arithmetic (shown, assumptions labelled)

**Option A geometry:** 4.4 mm side → perimeter 17.6 mm; 190 pads →
17,600 µm / 190 = **92.6 µm pitch** if single-row, all four sides, no
corner/keep-out allowance. At 90 µm pitch max ≈196 pads; at 100 µm
pitch max 176 — **190 does not fit 4.4 mm at 100 µm pitch** (needs
4.75 mm side). So A implicitly assumes ≤~92 µm pad pitch (or staggered/
multi-row, or flip-chip bumps) from the foundry's qualified pad library
— **[TO CONFIRM with foundry, D-02]**, including ESD cell width, corner
cells, seal ring, scribe.
**Area:** 4.4 × 4.4 = **19.36 mm²** vs evidenced int8 die 5.448 mm²
(phasec4) / 5.329 mm² (reset-tree run) → pad ring makes the die
**~3.6× the core die area** (~28% core utilisation) before PHY macro,
host, or photonic control are added. Die cost, defect exposure, and
package size follow the 19.36 mm², not the core. (No cost figure: mask/
wafer pricing must be quoted, D-05.)
**Where 190 plausibly comes from [ASSUMPTION reconstruction]:** a
parallel AXI4-Lite-class interface alone is ~110 signals (AWADDR 32 +
WDATA 32 + WSTRB 4 + ARADDR 32 + RDATA 32 + handshake/response ≈ 140
with clk/reset/IRQ) plus peripherals (UART/SPI/I2C), test/scan, GPIO,
and power/ground pads (count derived from a power budget that does not
exist yet, G-10). Verify by enumeration; if wide operand staging
(vector/matrix) were pinned out directly, count would be far higher —
190 already assumes CSR-mediated access.

**Option B geometry:** 24–32 pads on the same perimeter = 550–733 µm
pitch — pads stop sizing the die; die size reverts to core/PHY-limited
(core ~2.3 mm square-equivalent at 5.448 mm², before integration).
Package can shrink; wirebond/flip-chip choice (G-02/G-06) gets easier;
fewer ESD structures, fewer package escapes, simpler carrier routing.
**Illustrative allocation [ASSUMPTION, to design]:** clk, reset, IRQ,
serial TX/RX differential pairs (4), UART (2), SPI (4) or I2C (2),
GPIO/test/scan (4–6), power/ground (6–10, from power budget). Total
24–32 only if power/ground and test fit — recount after G-10.
**Bridge throughput [ASSUMPTION examples]:** operand staging per op =
16×256 b vector + 16×256 b matrix = 8,192 b (repo CSR structure,
evidenced). At 100 Mb/s serial → ~82 µs/op staging; 1 Gb/s → ~8.2 µs;
parallel 32 b AXI at 25 MHz = 800 Mb/s raw → ~10 µs. So a ≥1 Gb/s-class
bridge need not bottleneck *this* staging pattern, but a slow
UART/SPI-class bridge would, and neither says anything about feeding a
400G photonic link — that path is SerDes/PHY (D-01), not the host
bridge. Bridge protocol, error handling, and firmware are new design +
verification either way; host_if skeleton (MMIO/DMA/IRQ, sim PASS 28
checks) sits behind either option unchanged.

## 2. Tradeoffs

| Dimension | A. Full 190-cell pad-out | B. Reduced-pin bridge (24–32) |
|---|---|---|
| Die size / cost driver | 19.36 mm² pad-limited [ASSUMPTION]; pays for empty silicon | Core/PHY-limited; smallest die/package |
| Host bandwidth/latency | Parallel AXI, lowest latency, no bridge protocol | Serialised; needs ≥Gb/s-class link or staging dominates [ASSUMPTION §1] |
| Design work | Pad ring/ESD/seal at ≤92 µm pitch; 190-cell timing/SSO/EM analysis; package escapes | Bridge RTL + protocol + firmware + verification; fewer pads to close |
| Signal integrity | 190 single-ended-class I/Os: SSO, ground bounce, carrier routing congestion | Few diff. pairs; cleaner SI; bridge link itself must close |
| Test/debug | Direct pin access to bus/peripherals; easier bring-up, scan, probing | Observability through bridge only unless test pads reserved — reserve them |
| Power integrity | Many P/G pads available (if allocated) | P/G count capped by 24–32 total; IR/EM must be proven, esp. with PHY |
| Packaging (G-06) | Large package, many escapes; wirebond count/yield risk in lot of five | Small package; better lot-of-five assembly yield odds |
| Schedule risk | Pad library/pitch availability gates floorplan (D-02) | Bridge design/verification gates host integration (G-03/G-08) |
| Product fit | Suits bench/dev die, direct FPGA/SoC attach | Suits packaged product on PCIe carrier (bridge/endpoint on carrier) |
| Reversibility | Shrinking later = new floorplan/package | Widening later = new floorplan/package; bridge IP reusable |

**Interaction with D-01/D-04 (decisive):** if SerDes/PHY is a hard macro
or merchant silicon, its high-speed pads/bumps and P/G are *additional*
to both counts and may re-size the die regardless — pad strategy cannot
finally lock before D-01/D-02. If host is PCIe carrier + bridge (H1/H3),
B aligns; if direct parallel attach to FPGA/SoC is a product
requirement, A (or C) is forced. That requirement is project lead/CTO's to state.

### C. Hybrid variant (for completeness)
Reduced bridge + reserved test/scan/GPIO + generous P/G, ~40–56 pads
**[ASSUMPTION range]**: keeps die core-limited, restores bring-up
observability and power integrity headroom. Costs a larger package than
B, far smaller than A. Include in scoring if test access matters for
the 4-of-5 yield demonstration (G-06/G-08 DFT).

## 3. Evidence needed before deciding

1. Real pin list enumerated from RTL tops + peripherals + test + P/G
   (recount 190 and 24–32; publish as controlled draft, G-02).
2. Foundry pad/ESD library: cell pitch/width, corner/seal rules,
   wirebond vs flip-chip, SSO/EM guidance (D-02 — quoted/NDA material,
   never in public repo).
3. Power budget (G-10) → P/G pad count for both options.
4. PHY macro pad/bump requirements once D-01 route is known.
5. Bridge link rate/protocol proposal + firmware cost if B/C; package
   quotes for A vs B/C footprints (D-03/D-05, as quoted only).

**Deferral cost:** G-02 pad ring, G-06 package, G-07 carrier footprint
all wait; floorplanning before this + D-01 is provisional.

## 4. Decision record (blank — the project lead's, the CTO recommending)

```
the CTO recommendation (A/B/C + rationale): _____________________
the project lead decision: _______________________________________________________
Pin list version recounted: __________________________________________
Pad pitch / technology confirmed with foundry: ______________________
Signed: Project lead __________  Date ______
```
