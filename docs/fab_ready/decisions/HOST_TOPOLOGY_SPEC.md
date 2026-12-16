# Host Topology Specification — RV32I Host Core, Carrier PCIe Bridge, Single BAR0 (DRAFT)

Status: **draft for decision. The RV32I core, carrier bridge, BAR,
and MSI-X path specified here do not exist in RTL or hardware; no
fab-ready, bandwidth, or compliance claim.** Role-neutral: no
personal, company, or partner names.

Tags: **[RTL]** true of the staged RTL today · **[SPEC]** requirement
of this draft · **[ASSUMPTION]** planning value · **[TBD]** open,
owner is the project lead unless stated otherwise.

Sources: `ADDRESS_MAP_BAR_SPEC.md` (Phase 2, steps 13–14; the
4-vector / 64 KiB proposal this draft revises — see §10),
host-interface specification, PCIe carrier next-steps document,
`PAD_BRIDGE_SPEC.md` (companion draft).

## 1. Topology

```
Host CPU
   │  PCIe Gen5 (x16 target [ASSUMPTION], train-down for bring-up)
   ▼
Carrier bridge device  ── terminates PCIe, owns BAR0 + MSI-X table,
   │                      translates BAR offsets, samples IRQ pad
   │  serial pad bridge (24–32 pads, wirebond; PAD_BRIDGE_SPEC)
   ▼
On-die:  bridge wrapper ── ownership mux ── AXI4-Lite / MMIO fabric
                              ▲                    │
                        RV32I host core     ┌──────┼──────────┐
                        (firmware)      accel CSR   DMA    peripherals
                                        + host regs 2ch    (dividers)
```

- **[SPEC]** Lot of five: **PCIe Gen5 bridge on the carrier**; the
  **on-die PCIe endpoint is deferred** to a later product revision.
  Rationale carried from the carrier document: a 32 GT/s PHY is not
  a plausible block in the current 130 nm-class digital process
  **[ASSUMPTION — to be evidenced/refuted by written IP/process
  answers]**, and a merchant bridge/FPGA endpoint inherits most
  endpoint compliance. Bridge device selection is **[TBD]**; no
  vendor, price, or feature is asserted here. The BAR/DMA/interrupt
  contract in this spec must be identical if/when the endpoint moves
  on-die, so host software does not fork.
- **[SPEC]** **Single 64-bit BAR0** is the only BAR advertised
  (BAR1 consumed as its upper half; BAR2–5 unused). No SRAM BAR, no
  separate MSI-X BAR, no expansion ROM in the lot of five.
- **[SPEC]** **One MSI-X vector** (one "line") for all interrupt
  sources; the handler demultiplexes via IRQ_STATUS (§5).
- **[SPEC]** On-die **RV32I host core** running firmware owns the
  accelerator during normal operation; the external host reaches the
  die through BAR0 → carrier bridge → serial pad bridge. Ownership
  arbitration between firmware and external host is specified in §3
  because the existing fabric has no multi-master arbiter **[RTL]**.

## 2. What exists today vs what is new

**[RTL]** Staged today (Dec 15 real-RTL slice, simulation gate still
open): AXI4-Lite slave, 32-bit address/data, single outstanding;
exact 4 KB decode windows (`addr[27:12] == 0`, else SLVERR) at
`0x1000_0000` accelerator CSR `0x000..0x138` + host registers
(`0x028` IRQ_STATUS, `0x02C` IRQ_ENABLE, `0x030` SCRATCH, `0x034`
HOST_CTRL, `0x038` HOST_STATUS), `0x2000_0000` DMA (2 channels,
stride `0x40`, SRC/DST/LEN_WORDS/CTRL/STATUS), `0x3000_0000`
peripheral divider storage only (UART/SPI/I2C, no datapath);
DEVICE_ID `0x4E434530`, VERSION `0x00010000`; one level-sensitive
active-high `irq_o` = master-enable & |(IRQ_STATUS & IRQ_ENABLE),
sticky W1C, set-dominant over same-cycle clear; COMMAND write is
the start, completes at issue, busy is an in-flight counter, done
fires once when the last execute lands; soft-reset scope and the
6-step software reset sequence per address-map spec §6.

**New under this draft (none exists):** RV32I core and its memory
system, ownership mux, serial bridge wrapper, carrier bridge and
its BAR0 translation, MSI-X generation, firmware, OS driver binding.
Each is gated in §9. In particular:

- **[SPEC]** "AXI4" in this topology means the existing
  **AXI4-Lite-compatible CSR path** plus the DMA abstract memory
  port. Full AXI4 burst behaviour on the CSR path is *not* claimed
  and must not be coded against; a burst DMA revision is a separate
  future decision.
- **[TBD]** RV32I configuration: extensions (M/C/Zicsr etc.),
  privileged architecture, interrupt controller, timer, debug
  module, boot ROM vs SRAM-loaded firmware, instruction/data SRAM
  sizes and macro choice. Note: the standalone int8 die needed no
  SRAM macros; the host core almost certainly does — that is new
  macro, floorplan, and timing work, not a reuse claim.
- **[ASSUMPTION]** Single core clock domain for host core + fabric +
  accelerator control, no PLL dependency, divider-set peripheral
  rates. Clock target is the int8 die's 25 MHz closure point until
  the integrated host top is separately closed; do not assume a
  faster reference-design clock.

## 3. Ownership: firmware vs external host

The fabric accepts one master at a time **[RTL: no arbiter]**. This
draft therefore specifies an ownership token rather than an arbiter:

- **[SPEC]** After hard reset, the **external host owns** the fabric
  (bring-up/debug mode): BAR0 accesses reach the CSR/DMA/peripheral
  windows directly, exactly as the existing firmware/driver skeleton
  assumes. The RV32I core is held in reset or parked **[TBD which]**
  until firmware is loaded and released.
- **[SPEC]** Firmware load path **[TBD]**: via BAR0 mailbox window
  (§4) into instruction SRAM, or boot ROM. Whichever is chosen,
  load-then-release must be verifiable (checksum/version readback)
  before ownership transfers.
- **[SPEC]** On release, **firmware owns** the fabric. External BAR0
  accesses to CSR/DMA windows then return a distinct busy/error
  completion (never silently queue, never corrupt an in-flight
  operation); the mailbox/status window and the reset path remain
  externally accessible at all times so a hung firmware can always
  be recovered by the host.
- **[SPEC]** Ownership transfer back to external (debug/recovery)
  only via the defined reset sequence (address-map spec §6 plus
  core hold), never by racing the token.
- **Conflict to record:** this makes the direct-CSR BAR map a
  bring-up/recovery ABI and the mailbox the normal-operation ABI.
  The existing driver skeleton implements only the direct map. The
  mailbox ABI (command format, buffer ownership, completion
  semantics) is **[TBD]** and must be specified before driver work
  beyond bring-up; do not let both ABIs grow independently.

## 4. Address map draft

### 4.1 On-die MMIO map (RV32I and bridge wrapper see the same map)

Existing windows unchanged **[RTL]**; new regions are **[SPEC]**
draft allocations in previously reserved space, exact 4 KB decode,
holes error — the anti-aliasing rule of the staged RTL is the model
for every new window:

| Address | Window | Contents |
|---|---|---|
| `0x1000_0000..0x1000_0FFF` | accel+host 4 KB | CSR `0x000..0x138`, host regs `0x028..0x038` **[RTL]** |
| `0x2000_0000..0x2000_0FFF` | DMA 4 KB | 2 channels, stride `0x40` **[RTL]** |
| `0x3000_0000..0x3000_0FFF` | peripherals 4 KB | Divider storage only **[RTL]** |
| `0x4000_0000..0x4000_0FFF` | mailbox/bridge 4 KB | **[SPEC]** doorbell, ownership status, firmware version/checksum, bridge error counters mirror. Register-level definition **[TBD]** |
| `0x5000_0000..` | instruction/data SRAM | **[TBD]** base/size with macro choice; exact decode, no aliasing |
| `0x6000_0000..` | boot ROM (if any) | **[TBD]**; omit if SRAM-load only |
| legacy `0x0000_0000` window | — | CSR-only alias in RTL; **not exposed** to BAR0 or firmware as a second path (host regs do not decode there **[RTL]**) |
| anything else | — | SLVERR / bus error, no state change |

Access rules inherited **[RTL]**: 32-bit aligned, full strobe,
reads never clear state, W1C stickies set-dominant, write-only
action bits read back 0/master-only — no blind read-modify-write.

### 4.2 BAR0 map (single 64-bit BAR0, 64 KiB retained)

**[SPEC]** BAR0 is 64-bit, non-prefetchable, **64 KiB** — the size
from the existing proposal is retained so offsets, the firmware
skeleton (`NCE_BAR0_SIZE 0x10000`), and reserved-space layout carry
over unchanged; only the MSI-X vector count changes (§10). The
carrier bridge translates BAR offsets to on-die addresses:

| BAR0 offset | Size | Translates to | Contents |
|---|---|---|---|
| `0x0000..0x0FFF` | 4 KB | `0x1000_0000` | CSR + host regs (external-owner mode) |
| `0x1000..0x1FFF` | 4 KB | `0x2000_0000` | DMA channels |
| `0x2000..0x2FFF` | 4 KB | `0x3000_0000` | Peripheral dividers |
| `0x3000..0x3FFF` | 4 KB | `0x4000_0000` + bridge-local | Mailbox/ownership/bridge status **[SPEC; was "endpoint-local reserved" in the prior proposal — now defined, register detail TBD]** |
| `0x4000..0x4FFF` | 4 KB | bridge-local | MSI-X table, **1 vector** (16 B used) |
| `0x5000..0x5FFF` | 4 KB | bridge-local | MSI-X PBA |
| `0x6000..0xFFFF` | 40 KB | — | Reserved; must error/UR, never alias |

- **[TBD]** Whether the selected bridge device can place the MSI-X
  table/PBA inside the same BAR as MMIO at these offsets, and its
  alignment requirements. If it cannot, the single-BAR0 requirement
  and the device choice conflict and one must yield — this is a
  selection criterion, checked in writing before the device is
  chosen, not discovered at enumeration.
- **[ASSUMPTION]** Unmapped BAR accesses complete as Unsupported
  Request (reads often all-ones); driver treats all-ones as
  device-gone/error, never as data. Exact behaviour follows the
  bridge device.
- Config space **[TBD]**: vendor/device ID allocation (own vs
  sublicensed — never invented), class code, subsystem IDs, PCIe /
  MSI-X / AER / power-management capabilities. SR-IOV out of scope
  **[ASSUMPTION]**. Link target Gen5 x16 **[ASSUMPTION]** with
  train-down to lower speed/width for bring-up; sustained payload
  requirement (full-duplex 400G-class vs staging/control) is
  **[TBD]** and sizes the bridge DMA question in §6 — the carrier
  document's 1.26× raw-bandwidth headroom arithmetic stands as the
  warning, and no throughput is claimed here.

## 5. Interrupts: one MSI-X vector

- **[RTL]** Sources: IRQ_STATUS bit0 accelerator done, bit1 DMA ch0
  done, bit2 DMA ch1 done, bit3 error; per-source IRQ_ENABLE;
  HOST_CTRL master enable; single level `irq_o` pad.
- **[SPEC]** The carrier bridge converts `irq_o` level assertion
  into **one MSI-X message**. Masking is two-level: MSI-X vector
  mask (bridge/OS) and on-die IRQ_ENABLE/master (device). The
  bridge must not emit repeated messages for a held level faster
  than the handler can clear the source; exact edge/level
  conversion and re-arm behaviour is **[TBD with bridge device]**
  and is a named test case (no lost completion under masking, no
  interrupt storm on a stuck source).
- **[SPEC]** Handler contract (unchanged from address-map spec §4,
  now load-bearing for *every* source since there is one vector):
  read IRQ_STATUS; if zero, return not-ours; W1C exactly the bits
  read; dispatch per bit; re-read and loop until zero or a bounded
  count, then mask and defer. HOST_STATUS done/error stickies are
  cleared by the completion path, not the raw handler. Polling
  remains fully supported; bring-up polls first, enables IRQ second.
- **Cost of one vector, stated plainly:** DMA completions, compute
  done, and errors all wake the same handler/CPU; per-source MSI-X
  masking and affinity are unavailable; a chatty error source can
  starve the others unless firmware/driver rate-limits via
  IRQ_ENABLE. Accepted for the lot of five in exchange for the
  simplest bridge contract; revisit only with measured interrupt
  rates, not speculation.

## 6. DMA and the CPU-stall handoff

- **[RTL]** On-die DMA: 2 channels, register-programmed (no
  descriptors, no scatter-gather), one channel active at a time
  (ch0 priority), word-at-a-time over an abstract req/rsp memory
  port, 32-bit SRC/DST, LEN in 32-bit words, 4-byte alignment,
  zero-length and re-START-while-pending are errors (sticky + IRQ
  bit3). **No bandwidth claim.**
- **[SPEC]** CPU-stall handoff: when firmware starts a channel,
  `cpu_stall` holds the RV32I core while any channel is pending or
  active; DMA owns the memory port; no arbitration exists to verify.
  Stall releases only when no channel is pending/active, including
  on error abort. While stalled, firmware issues no MMIO — by
  construction. External BAR0 accesses during a stall follow §3
  (busy/error completion), they do not preempt the DMA.
  **[TBD]** confirm `cpu_stall` semantics against the staged
  integrated RTL in simulation (gate H1); the skeleton spec defines
  it, the address-map spec does not mention it — that gap must be
  closed by evidence, not by this draft.
- **[SPEC]** Two DMA planes, never conflated:
  1. *On-die DMA* (above): SRAM ↔ accelerator staging under
     firmware, CPU-stall handoff.
  2. *Host-memory movement*: the carrier bridge / host driver moves
     data between host memory and the die via BAR0 MMIO staging
     (external-owner mode) or mailbox buffers (firmware mode).
     There is **no host-address DMA engine** in the lot of five:
     no descriptor ring in host memory, no 64-bit host addressing,
     no IOMMU interaction on-die. If the bridge device offers its
     own DMA engine, using it is **[TBD]** and changes the driver
     contract; it must not be assumed.
- Consequences **[SPEC]**: host buffers for any future 32-bit DMA
  programming must be reachable below 4 GB bus address or
  bounce-buffered; driver checks at map time, never truncates.
  Streaming mappings with explicit sync for operand/result buffers;
  coherent allocation reserved for future descriptor rings that do
  not exist. Error mid-transfer aborts with no partial-length
  report — whole buffer undefined, re-run or fail the job.
- **[TBD]** Memory-port adapter contract for SRAM attachment
  (response timing, reset-dropped responses, request retention in
  WAIT states per the staged TB) must be re-specified for the real
  SRAM macro, not inherited silently.

## 7. Clock, reset, power (topology level)

- **[SPEC]** Domains: PCIe/bridge domain (carrier), serial-link
  domain, on-die core domain. Crossings via async FIFOs; PERST#
  holds bridge and die in reset until rails/clocks stable; FLR and
  hot-reset behaviour defined in the firmware/driver contract
  **[TBD detail]**, including return of DMA + accelerator +
  ownership token to the external-owner reset state.
- **[RTL]** On-die reset: async-assert/sync-deassert; soft reset
  limited scope + 6-step sequence (address-map spec §6). Firmware
  must implement the same sequence internally; there is one reset
  contract, not a firmware one and a driver one.
- **[TBD]** Power/thermal envelope for carrier + die (slot power
  class, aux power, rails, sensors, throttle/shutdown contract).
  No allocation is stated here; the carrier document §3 gate stands:
  no layout until a sourced one-page envelope exists.

## 8. Firmware and driver implications

Firmware (RV32I, new):
- Boot, self-test (DEVICE_ID/SCRATCH, SRAM march **[TBD scope]**),
  version/checksum publication in mailbox, ownership release,
  command loop over mailbox, DMA staging with CPU-stall handoff,
  IRQ handling on-die (poll or core interrupt **[TBD]**), watchdog
  and hang recovery to external-owner state, debug hooks for
  lot-of-five bring-up (pad spec §7 observability limit).
- Firmware is part of the acceptance evidence: version recorded per
  part in lot-of-five test reports.

Driver (host OS, extends existing skeleton):
- Probe: BAR0 map, DEVICE_ID/VERSION check, SCRATCH write/read,
  all-ones = device-gone. One MSI-X vector request; fallback
  **[TBD]** if MSI-X unavailable (MSI 1-vector or INTx via bridge —
  decide with bridge device; skeleton currently assumes none).
- Two modes matching §3: direct-map bring-up mode (existing
  skeleton, mock-tested only) and mailbox normal mode (**[TBD]**
  ABI). Timeouts on every wait; on timeout, mark device suspect,
  reset, re-probe before reuse; never blindly retry a COMMAND
  (accumulators may hold partial results); clear-while-busy yields
  no done — do not wait for one.
- No invented PCI IDs, no bandwidth-based scheduling assumptions;
  runtime cost model uses measured numbers only once hardware
  exists.

## 9. Verification gates

| Gate | Evidence required | Status |
|---|---|---|
| H1 Real-RTL sim | Staged host slice simulated incl. `cpu_stall`, W1C-vs-set, soft-reset-mid-DMA, start-while-busy, DMA error abort | Open (Mac/EDA-host gate) |
| H2 RV32I integration | Core + SRAM + fabric simulated; firmware boots, owns fabric, runs bit-exact operation | Open — no core RTL selected |
| H3 Ownership | External↔firmware transfer, busy/error completions, hung-firmware recovery, reset from every state | Open |
| H4 Bridge contract | Written bridge-device answers: single BAR0 with in-BAR MSI-X table/PBA, 1 vector, level→message conversion, FLR/AER behaviour | Open — no device chosen, no enquiry sent |
| H5 Serial link | Pad-spec gates P4/P5 (protocol TB, electrical proof) | Open |
| H6 Driver/firmware | Mock tests + on-RTL (emulation/FPGA **[TBD vehicle]**) + on-hardware bring-up: enumeration, BAR, MSI-X masking/storm, DMA, bit-exact op | Open — skeleton mock PASS only |
| H7 Timing/signoff | Integrated host top closed separately; standalone int8 numbers not inherited | Open |
| H8 Lot acceptance | Same pre-written test on all five parts (pad spec §7), ≥4/5 first-pass target scored honestly | Open |

## 10. Conflicts with existing proposals (explicit)

1. **MSI-X vectors: 1 (this draft) vs 4 (address-map spec §4).**
   The prior proposal reserved table space for 4 vectors, one per
   source bit, so DMA completions need not wake the compute path.
   This draft specifies one vector: simpler bridge contract, but
   demultiplexing, masking granularity, and affinity are lost (§5).
   Table/PBA offsets (`0x4000`/`0x5000`) are unchanged, so reverting
   to 4 vectors later needs no BAR relayout — only bridge/driver
   change. Decision owner to confirm 1 is intended, since the
   reservation already pays for 4.
2. **BAR0 size: 64 KiB retained — no conflict in size.** 40 KiB of
   the BAR is reserved hole. Shrinking to 16/32 KiB would save host
   address space but move the MSI-X offsets and invalidate the
   skeleton constants for no functional gain at lot-of-five scale;
   retained deliberately. The real conflicts are with the carrier
   document's §6.1 sketch (BAR0 1–4 MB class, separate MSI-X BAR,
   optional prefetchable BAR2 SRAM): **superseded by single-BAR0**
   here. If a future SRAM aperture is needed, it must fit the
   reserved BAR0 space or this spec must be re-issued — BAR2 must
   not silently reappear.
3. **DMA model:** carrier document §6.2 requirements (host-memory
   descriptor rings, 64-bit addresses, doorbell/completion) are
   **deferred**, replaced for the lot of five by register DMA +
   CPU-stall on-die and MMIO/mailbox staging from the host (§6).
   Any sustained-payload requirement that needs host DMA bandwidth
   reopens this immediately; word-at-a-time DMA provides no such
   numbers.
4. **Interrupt mapping:** carrier document §6.3 (MSI-X 1:1 to
   sources incl. thermal) is superseded by one vector (§5); there
   is also no thermal source in RTL to map.
5. **Host core:** host-interface spec left RV32I as an open
   question (external AXI host vs on-chip core). This draft takes
   the on-chip-core branch *and* keeps the external path, which
   creates the ownership problem solved in §3 — new RTL and a new
   mailbox ABI that neither prior document specified.
6. **Older host-interface details superseded:** top-nibble-only
   decode (aliasing), CONTROL.START/SOFT_RESET bit proposals, and
   SRAM-at-`0x0` region in the Dec 14 host spec are replaced by the
   staged exact-window decode, COMMAND-as-start, HOST_CTRL, and §4.1
   allocations here. Where documents disagree, staged RTL +
   address-map spec win.

## 11. Open TBDs (consolidated)

1. Bridge device selection + written H4 answers; MSI-X fallback.
2. RV32I configuration, SRAM/ROM sizes and macros, firmware load.
3. Mailbox ABI register-level definition; ownership park/reset
   mechanics.
4. Sustained host payload sentence (sizes bridge/DMA decisions).
5. Config-space IDs/capabilities; FLR/hot-reset/AER contract.
6. Power/thermal envelope; carrier form factor/slot/aux decisions.
7. `cpu_stall` confirmation in staged RTL simulation (H1).
8. Decision-owner confirmation: one MSI-X vector (§10.1) and
   single-BAR0 supersession of the carrier §6.1 sketch (§10.2).
