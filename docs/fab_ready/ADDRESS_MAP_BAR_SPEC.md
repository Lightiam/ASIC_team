# Address Map / BAR Specification — Phase 2, Steps 13–14 (DRAFT)

Status: **draft for review. Not simulated against a PCIe endpoint
(none exists in this RTL), no fab-ready claim.** Role-neutral: no
personal, company, or partner names. Every statement is labelled
**[RTL]** (true of the staged RTL today), **[LOCKED]** (decision of
2026-12-15, see `decisions/HOST_TOPOLOGY_SPEC.md`), **[PROPOSED]**
(recommendation, needs a decision), or **[ASSUMPTION]** (assumed for
planning; verify before relying on it).

**Locked topology (2026-12-15):** RV32I host core; AXI4-Lite/MMIO
fabric (full AXI4 burst on the CSR path is not claimed); **one MSI-X
vector** for all interrupt sources; DMA with CPU-stall handoff;
PCIe Gen5 bridge on the carrier for the lot of five; **single
64-bit BAR0, 64 KiB**; on-die PCIe endpoint deferred. The RV32I
core, carrier bridge, BAR, and MSI-X path do not exist in RTL or
hardware yet — this spec is the software contract they must meet.

Sources: staged `nce_axi_host_if_top` / `lr_axi_backend_router` /
`lr_host_if_integrated` (Dec 15 real-RTL slice, not yet simulated —
gate G1), generated register header (CSR span `0x000..0x138`,
47 registers), Phase 2 plan steps 13–15.

## 1. What exists today [RTL]

- AXI4-Lite slave, 32-bit address, 32-bit data. **No PCIe endpoint,
  no BAR, no MSI/MSI-X, no SRAM window in this RTL.** A BAR is a
  property of a future endpoint/carrier bridge, not of this top.
- Exact 4 KB decode windows (Dec 15 aliasing fix, staged): a region
  decodes only when `addr[27:12] == 0`. Everything else returns
  SLVERR. Before the fix, top-nibble-only decode aliased every
  register every 4 KB across each 256 MB region
  (e.g. `0x1000_1028` reached IRQ_STATUS); that behaviour is a bug,
  not a feature software may use.
- Current AXI map:

  | AXI address | Window | Contents |
  |---|---|---|
  | `0x0000_0000..0x0000_0FFF` | legacy 4 KB | accelerator CSR `0x000..0x138` only; host registers do **not** decode here (`0x028` is SLVERR) |
  | `0x1000_0000..0x1000_0FFF` | accel+host 4 KB | CSR alias at `+0x000..+0x138`, plus host regs `+0x028` IRQ_STATUS, `+0x02C` IRQ_ENABLE, `+0x030` SCRATCH, `+0x034` HOST_CTRL, `+0x038` HOST_STATUS |
  | `0x2000_0000..0x2000_0FFF` | DMA 4 KB | 2 channels, stride `0x40`: `+0x00` SRC, `+0x04` DST, `+0x08` LEN_WORDS, `+0x0C` CTRL (bit0 START), `+0x10` STATUS. Offsets `>= 0x80` error |
  | `0x3000_0000..0x3000_0FFF` | peripherals 4 KB | divider storage only: `+0x000` UART, `+0x040` SPI, `+0x080` I2C. No peripheral datapath exists |
  | anything else | — | SLVERR |

- Consequence [RTL]: mapping this 1:1 needs an AXI window reaching
  `0x3000_0FFF`, i.e. a **≥768 MB aperture** (1 GB as a power-of-two
  BAR) to reach ~15 registers outside the CSR block. That is the
  D-legacy decision; this spec proposes not to ship it (section 2).
- Access rules [RTL]: 32-bit aligned addresses only; host/DMA/
  peripheral writes require full byte strobe `4'b1111`, otherwise
  SLVERR. (One CSR path accepts a partial strobe for CONTROL clear
  in the staged TB; software must not rely on partial strobes —
  the driver/firmware in this slice always uses full-word access.)
  Unmapped offsets inside a window also SLVERR. Reads of write-only
  action bits (DMA CTRL, HOST_CTRL bit1) return 0 / master-enable
  only; do not read-modify-write them blindly (section 6).
- Identity [RTL]: DEVICE_ID `0x000` reads `0x4E434530` ("NCE0"),
  VERSION `0x004` reads `0x00010000`. No thermal, laser, HBM, or ECC
  registers exist; software must not probe for them.

## 2. BAR layout [LOCKED]

### 2.1 Compact BAR0, bridge-translated

- **BAR0: 64 KiB, 64-bit, non-prefetchable, MMIO only [LOCKED].**
  It is the only BAR advertised; one BAR is enough for all control. 64 KiB (vs the 16 KiB actually decoded)
  leaves room for an MSI-X table/PBA and growth without re-laying
  out the map; BAR sizes are power-of-two and this is still small
  enough to place below 4 GB on any host.
- The endpoint/carrier bridge **translates** BAR offsets to the
  existing AXI region addresses, so no RTL decode change is needed
  for v1 and the staged TB stays valid:

  | BAR0 offset | Size | Translates to AXI | Contents |
  |---|---|---|---|
  | `0x0000..0x0FFF` | 4 KB | `0x1000_0000` | CSR `0x000..0x138` + host regs `0x028..0x038` (single canonical window; legacy `0x0` AXI window not exposed) |
  | `0x1000..0x1FFF` | 4 KB | `0x2000_0000` | DMA channels (stride `0x40`, 2 ch) |
  | `0x2000..0x2FFF` | 4 KB | `0x3000_0000` | peripheral dividers |
  | `0x3000..0x3FFF` | 4 KB | — (endpoint-local) | reserved: endpoint/bridge control (link, MSI-X masking mirror) — **no RTL exists; do not define registers here until the endpoint is chosen** |
  | `0x4000..0x4FFF` | 4 KB | — (bridge-local) | MSI-X table, **1 vector** (16 B used) [LOCKED, section 4] |
  | `0x5000..0x5FFF` | 4 KB | — (bridge-local) | MSI-X PBA [LOCKED] |
  | `0x6000..0xFFFF` | 40 KB | — | reserved, must return error/UR, never alias |

- Reserved space must **not alias** the decoded windows. The 4 KB
  exact-window rule [RTL] is the model: decode is exact, holes
  error. On PCIe an unmapped BAR access typically completes as
  Unsupported Request (reads often return all-ones); **[ASSUMPTION]**
  exact completion behaviour depends on the endpoint — driver must
  treat all-ones reads as device-gone/error, never as valid data.
- **BAR1: unused** (consumed as the upper half of 64-bit BAR0).
  **BAR2–5: unused [LOCKED]** — no SRAM BAR, no separate MSI-X BAR,
  no expansion ROM in the lot of five. No SRAM exists in current
  RTL; any future SRAM aperture needs a re-issued spec, it must not
  be advertised from reserved BAR0 space.
- Alternative considered and **not recommended**: 1 GB BAR0 mapping
  the AXI regions 1:1. Zero bridge translation, but wastes host
  address space, may fail placement on hosts with small MMIO
  windows, and bakes a decode accident into the software ABI.
- Alternative for later: compact the RTL router itself (host regs in
  the legacy window, DMA/peripherals at `+0x1000/+0x2000`) and drop
  bridge translation. Cleaner long-term, but it changes merged
  decode behaviour and the staged TB; only with an explicit
  decision and TB update. The BAR0 offsets above are chosen so
  software sees the **same map either way** — that is the point of
  fixing the BAR layout now.

### 2.2 Alignment and access contract [PROPOSED, from RTL rules]

- All MMIO accesses 4-byte aligned, 32-bit, full strobe. No 8/16/64
  -bit MMIO, no burst MMIO, no read side effects except where a
  register is documented W1C/sticky (reads never clear anything
  [RTL]).
- Ordering: a write to COMMAND/DMA CTRL is the start action
  [RTL]. Software must ensure operand/parameter writes are visible
  before the start write: same-BAR writes from one thread are
  ordered by the interconnect in practice, but **[ASSUMPTION]** the
  portable contract is: after programming operands, read back a
  register (e.g. SCRATCH or STATUS) before the start write if the
  platform posts writes. The firmware skeleton does this read-back.
- Posted-write flushing on IRQ disable/reset paths: read back
  HOST_CTRL/IRQ_ENABLE after masking, before assuming IRQs are off.

## 3. DMA windows and contract

[RTL] today: 2 channels, register-programmed (no descriptors, no
scatter-gather), one channel active at a time (channel 0 priority
when both pending), word-at-a-time over an abstract req/rsp memory
port. **No bandwidth claim.** SRC/DST are 32-bit addresses,
LEN is in **32-bit words** (not bytes), both addresses must be
4-byte aligned, zero length is an error, re-START of a
pending/active channel is an error (error sticky + IRQ bit 3, no
state change). SRC/DST/LEN are latched when the channel activates;
rewriting them while pending changes what will run — software must
not (RTL lock vs software contract is an open decision; the driver
skeleton enforces software-side exclusion per channel).

Implications for a PCIe carrier [PROPOSED/ASSUMPTION]:

- DMA addresses are **bus addresses** the endpoint issues. With
  32-bit SRC/DST [RTL], host buffers must be reachable below 4 GB
  bus address, or the bridge must provide a translation window, or
  the driver must bounce-buffer. **[ASSUMPTION]** No IOMMU
  translation is assumed; if the host enables one, the driver must
  use the OS DMA-mapping API and program the resulting bus address.
  A 64-bit DMA revision (plan D2) removes this constraint; until
  then it is a hard driver requirement, checked at map time.
- No BAR is involved in DMA data movement; BARs are host→device
  MMIO only. Do not expose host memory through a BAR.
- **CPU-stall handoff [LOCKED]:** DMA is synchronous in v1 — the
  host CPU programs a channel and stalls/waits for completion
  (poll or the single MSI-X vector); no async queue, no descriptor
  ring, no in-flight DMA tracking is claimed. The driver skeleton's
  `nce_drv_dma_copy_sync` is exactly this contract.
- **Coherent vs streaming [PROPOSED]:** use
  streaming mappings with explicit sync for operand/result buffers
  (map → device reads/writes → sync/unmap → CPU reads), and reserve
  coherent allocation only for future descriptor rings (plan D6),
  which do not exist yet. Rationale: buffers are large, one-shot,
  and streaming avoids permanently uncached allocations. On a
  cache-coherent PCIe host the sync may be a no-op in practice, but
  the driver API must still call it — portability over assumption.
  If the carrier instead attaches via a non-coherent on-chip bus,
  streaming sync becomes load-bearing; the API shape already
  covers it.
- Completion: DMA STATUS done/error bits (W1C) + IRQ bits 1/2
  (done) / 3 (error) [RTL]. Error mid-transfer aborts the channel
  with no partial-length report [RTL] — software must treat the
  whole buffer as undefined on error and re-run or fail the job.
- Memory-port contract for the bridge/adapter [RTL, from staged TB]:
  response no earlier than the cycle after the request handshake;
  an outstanding response across soft reset is dropped; request
  valid drops in WAIT states, so the adapter must remember the
  request. Any PCIe DMA engine replacing this port (D2) must
  re-specify this contract, not inherit it silently.

## 4. Interrupts [RTL] and one MSI-X vector [LOCKED]

- [RTL] One level-sensitive, active-high `irq_o` pin. Sources in
  IRQ_STATUS/IRQ_ENABLE: bit0 accelerator done, bit1 DMA ch0 done,
  bit2 DMA ch1 done, bit3 error (command error, DMA error, invalid
  DMA start). `irq_o = HOST_CTRL.irq_master_en & |(IRQ_STATUS &
  IRQ_ENABLE)`. Status bits are sticky, W1C, and **set-dominant
  over a same-cycle W1C** — a completion racing a clear is not lost,
  but software must re-read IRQ_STATUS after clearing and loop
  until zero (the driver skeleton does).
- [LOCKED] PCIe delivery: **MSI-X with exactly one vector** for all
  four sources (table at BAR0 `0x4000`, 16 B used; PBA at `0x5000`).
  The carrier bridge converts the level `irq_o` into one MSI-X
  message; the handler demultiplexes via IRQ_STATUS. None of this
  exists in RTL; the bridge owns MSI-X table storage, masking, and
  message generation, and must not emit repeated messages for a
  held level faster than the handler can clear the source (exact
  edge/level conversion is **[TBD with the bridge device]** — a
  named test case: no lost completion under masking, no interrupt
  storm on a stuck source). Fallback if MSI-X is unavailable on the
  chosen bridge (MSI 1-vector or INTx) is **[TBD]**, not assumed.
  Cost, stated plainly: DMA completions, compute done, and errors
  all wake the same handler/CPU; per-source masking/affinity are
  unavailable. Accepted for the lot of five; revisit only with
  measured interrupt rates.
- [LOCKED] IRQ handler contract (now load-bearing for every
  source, since there is one vector): read IRQ_STATUS once; if zero,
  return not-ours (shared INTx case); W1C exactly the bits read;
  dispatch per bit; re-read and repeat until zero or a bounded
  iteration count, then mask via IRQ_ENABLE and defer to a thread/
  workqueue. Never clear bits that were not read. HOST_STATUS
  done/error stickies are cleared separately (W1C bits 1/2) by the
  completion path, not the raw IRQ handler, so pollers and IRQ
  waiters see the same event.

## 5. Busy / done / error semantics [RTL, staged fix]

- Writing COMMAND (`0x010`) is the start; there is no START bit.
  The COMMAND write **completes at issue, not at completion**:
  executes pipeline (operand → MAC → accumulator, up to 3 in
  flight), so back-to-back COMMAND writes overlap. A rejected
  command returns SLVERR and pulses the error path.
- Busy is an in-flight counter (staged fix): HOST_STATUS bit0 is 1
  while any execute is in flight. Done (HOST_STATUS bit1 sticky +
  IRQ bit0) fires **once**, when the last in-flight execute updates
  the accumulators. Only then are ACCUMULATOR0–7 final. Reading
  accumulators while busy returns intermediate values — legal
  electrically, meaningless architecturally; driver must not.
- Clear-while-busy: CONTROL register/accumulator clear flushes the
  pipeline, forces busy to 0, and **no done fires for flushed
  executes** [RTL staged]. Software that clears must not then wait
  for done; it must W1C stale done/error stickies itself.
- Error: HOST_STATUS bit2 sticky + IRQ bit3; STATUS (`0x00C`) and
  LAST_ERROR (`0x024`) / counters (`0x014..0x01C`) carry detail.
  Error does not by itself stop other in-flight executes
  **[ASSUMPTION — verify in G1 sim]**; driver treats error as
  job-failed and quiesces before reuse.
- Polling is fully supported (HOST_STATUS/IRQ_STATUS readable at
  any time, including during DMA [RTL]); IRQ is an optimisation,
  not a correctness requirement. Firmware bring-up should poll
  first, enable IRQ second.

## 6. Soft reset [RTL] and required sequence [PROPOSED]

- [RTL] HOST_CTRL (`0x1000_0034` AXI / BAR0 `0x034`) bit1 is a W1
  soft-reset pulse; bit0 is IRQ master enable and is written in the
  same access — **write `0b11` to reset while keeping IRQs enabled,
  `0b10` to reset with IRQs masked.** Soft reset clears: IRQ_STATUS,
  HOST_STATUS done/error stickies, DMA pending/done/error, and idles
  the DMA engine (wins over same-cycle DMA/accel events, staged
  fix). It does **not** clear: accelerator CSR/operands/
  accumulators, busy counter, SCRATCH, divider registers,
  IRQ_ENABLE, or DMA SRC/DST/LEN programming.
- Consequence: soft reset alone does not quiesce the accelerator.
  A done pulse from an execute issued before the reset can arrive
  after it and set done/IRQ again. [PROPOSED] Required driver
  sequence: (1) mask IRQ_ENABLE + master, read back; (2) soft reset
  (`0b10`); (3) CONTROL accumulator/register clear to flush
  in-flight executes (busy → 0); (4) W1C IRQ_STATUS `0xF` and
  HOST_STATUS `0x6`; (5) verify HOST_STATUS == 0 and DMA STATUS
  idle on both channels; (6) reprogram, unmask. The firmware
  skeleton implements exactly this (`nce_soft_reset`).
- [PROPOSED RTL follow-up, decision]: make soft reset also flush
  the busy counter / command pipeline so step (3) is belt-and-braces
  rather than load-bearing. Until then the sequence above is the
  contract. Hard reset (`rst_ni`) remains async-assert,
  sync-deassert; clock must run ≥2 cycles after deassert before
  AXI ready is expected [RTL].

## 7. What this spec deliberately does not define

PCIe endpoint choice/vendor, link width/speed negotiation, SerDes/
PHY, SRAM size/base (D3), descriptor format (D6), burst DMA (D2),
peripheral datapaths (D5: dividers only), power/thermal management,
and any register not in the generated header. Inventing any of
these now would create a false ABI. Each gets defined when its
decision lands, inside the reserved BAR0 space above.

## 8. Locked decisions and remaining open items

Locked 2026-12-15 (do not re-open in code or docs without a new
decision record): single 64-bit BAR0, 64 KiB, bridge-translated;
BAR1 upper half, BAR2–5 unused; **one MSI-X vector**; RV32I host
core; AXI4-Lite/MMIO fabric; DMA CPU-stall handoff; PCIe Gen5
bridge on the carrier for the lot of five; on-die endpoint
deferred. The earlier 4-vector reservation and BAR2-SRAM options
in this spec are superseded.

Still open (blockers, not assumptions):

1. Carrier bridge device selection + written answers: single BAR0
   with in-BAR MSI-X table/PBA at `0x4000`/`0x5000`, one vector,
   level-to-message conversion/re-arm, FLR/AER behaviour, MSI-X
   fallback. If the device cannot place table/PBA in this BAR, the
   single-BAR0 requirement and the device choice conflict.
2. OS binding: target OS, PCI IDs (never invented), probe/remove,
   IRQ registration, DMA mapping API, user ABI. The driver core is
   OS-agnostic behind platform ops returning ENOSYS until then.
3. RTL integration: RV32I core + memory system, ownership mux
   (firmware vs external host), mailbox ABI, serial pad bridge
   wrapper — none exists; direct-CSR BAR map is the bring-up ABI.
4. DMA coherency confirmation against the chosen carrier, and
   accept 32-bit DMA addresses with bounce/translation until a
   64-bit DMA revision.
5. Soft-reset scope: extend RTL soft reset to flush the accelerator
   pipeline/busy, or keep the 6-step software sequence (section 6)
   as the contract. DMA reprogramming: software exclusion (current
   skeleton) vs RTL lock while pending/active.
