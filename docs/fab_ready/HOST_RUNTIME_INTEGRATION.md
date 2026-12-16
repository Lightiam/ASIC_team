# Host Runtime Integration Interface — Phase 2 Step 14 (DRAFT)

Status: draft interface notes. No runtime code exists against this
device yet; nothing here is measured. Role-neutral: the consumer is
referred to generically as the host runtime.

Locked topology (2026-12-15): RV32I host core, AXI4-Lite/MMIO,
one MSI-X vector, DMA CPU-stall handoff, PCIe Gen5 carrier bridge
(lot of five), single 64-bit BAR0 64 KiB, on-die endpoint deferred.
None of that path exists in RTL/hardware yet.

## Boundary [PROPOSED]

- The runtime **never touches MMIO directly**. It calls the driver
  API (`nce_drv_*`); the driver owns BAR mapping, IRQ, DMA mapping,
  reset, and the busy/done contract in `ADDRESS_MAP_BAR_SPEC.md`.
  This keeps one owner for W1C races, soft-reset sequencing, and
  32-bit DMA address checks.
- Scheduling/routing/topology decisions stay in the runtime on the
  host. Firmware v1 has no scheduler, no queue in hardware, and no
  descriptor ring: one synchronous job at a time in the skeleton,
  with pipelining (up to 3 executes in flight [RTL]) exposed later
  only behind an in-flight-tracking driver revision.
- Capability discovery first: runtime queries `nce_caps_t` at
  attach and must degrade honestly — today `dma_addr_bits=32`,
  `has_sram_window=0`, `has_descriptors=0`, 2 DMA channels,
  4 IRQ sources on **1 MSI-X vector** (`irq_vectors=1`),
  `bar0_size=64 KiB` (single 64-bit BAR0). No SerDes/photonics capability is reported because
  none is integrated; the runtime must not advertise optical paths
  from this device until Phase 3/4 evidence exists.

## Interface surface (v1 skeleton)

| Runtime need | Driver call | Notes |
|---|---|---|
| attach/detach | `nce_drv_bind/unbind` | probe checks DEVICE_ID + SCRATCH; reset on bind |
| capabilities | `nce_drv_caps` | above; cache per device, re-query after reset |
| submit compute | `nce_drv_submit_sync(cmd, timeout, out[8])` | COMMAND word encoding owned by CSR spec; operand load precedes it |
| move operands/results | `nce_drv_dma_copy_sync(ch, src, dst, bytes, timeout)` | streaming map/sync/unmap inside; bytes multiple of 4 |
| completion events | one MSI-X vector → `nce_drv_irq` returns source bits | runtime demultiplexes bits to job/DMA completions; polling fallback identical semantics |
| recovery | `nce_drv_reset` | spec s6 sequence; runtime must fail/requeue in-flight jobs itself — reset does not replay them |

## Memory model [PROPOSED]

- Runtime allocates host buffers, driver maps them streaming-style
  per transfer (spec s3). Buffers must be 4-byte aligned, length a
  multiple of 4; bus address must fit 32 bits or the driver
  bounce-buffers / fails with a clear error — never truncates.
- No pinned/registered memory pool in v1, no peer-to-peer, no
  device-resident tensors (no SRAM window). Every job is:
  DMA operands in → COMMAND → wait done → read accumulators/DMA out.
  Runtime cost model must use measured numbers once hardware/
  carrier exists; word-at-a-time DMA gives no bandwidth basis for
  scheduling claims today.

## Events, errors, timeouts

- Done, DMA-done, and error are distinct source bits; error fails
  the job and requires reset-or-quiesce before reuse (spec s5).
- Every wait takes a timeout. On timeout the runtime marks the
  device suspect, calls reset, and re-probes caps before scheduling
  new work; it does not retry a COMMAND blindly (accumulators may
  hold partial results).
- Clear-while-busy produces no done event [RTL]; runtime must not
  wait for completion of a job it cancelled via reset/clear.

## Open items before this is real

1. User-space ABI (ioctl/shared-memory ring vs in-kernel only) —
   not defined; do not invent until target OS is chosen.
2. Async submission + completion queue once driver tracks
   in-flight jobs; backpressure semantics vs pipeline depth 3.
3. Multi-device enumeration/identity (serial, topology) — no
   serial register exists in RTL today.
4. Descriptor/DMA revision (D2/D6) and SRAM window (D3) change the
   memory model; caps flags gate runtime use of each.
5. Telemetry: counters exist in CSR (`0x014..0x01C`, lane flags);
   runtime exposure format TBD, read-only, no thermal/power data
   exists to expose.
