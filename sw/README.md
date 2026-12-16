# Host firmware / driver (Phase 2, draft)

Role-neutral software contract for the locked host topology
(2026-12-15): RV32I host core, AXI4-Lite/MMIO fabric, **one MSI-X
vector**, DMA with CPU-stall handoff, PCIe Gen5 bridge on the
carrier for the lot of five, **single 64-bit BAR0 (64 KiB)**,
on-die PCIe endpoint deferred. See
`docs/fab_ready/ADDRESS_MAP_BAR_SPEC.md`,
`docs/fab_ready/HOST_RUNTIME_INTEGRATION.md`, and
`docs/fab_ready/decisions/HOST_TOPOLOGY_SPEC.md`.

## Contents

- `firmware/include/nce_host.h`, `firmware/src/nce_host.c` —
  bare-metal HAL: probe (DEVICE_ID + SCRATCH), 6-step soft reset,
  single-vector IRQ handle (W1C loop, demultiplex by IRQ_STATUS),
  submit/wait, DMA start/wait with alignment, 32-bit-address, and
  transfer-wrap checks, BAR/MMIO offset bounds helper.
- `driver/include/nce_driver.h`, `driver/src/nce_driver.c` —
  OS-agnostic driver core over platform ops (map the single BAR0,
  streaming DMA map/sync, request exactly one MSI-X vector).
  No invented PCI IDs. OS binding is stubbed behind the ops and
  returns ENOSYS until a target OS and carrier are chosen.
- `firmware/tests/test_nce_host.c` — host-side mock-MMIO test.

## Test (mock only)

```sh
gcc -std=c11 -Wall -Wextra -Werror \
  -Isw/firmware/include -Isw/driver/include \
  sw/firmware/src/nce_host.c sw/driver/src/nce_driver.c \
  sw/firmware/tests/test_nce_host.c -o /tmp/test_nce_host
/tmp/test_nce_host
# PASS test_nce_host (mock MMIO only, not RTL/hardware)
```

Covers: probe, submit to accumulators, exactly one IRQ request,
single-vector demux of all sources, W1C set-dominant race, DMA
copy, unaligned / zero-length / bad-channel / >4 GB / wrapping DMA
rejection, BAR bounds (decoded windows only; reserved holes and
MSI-X table/PBA rejected), reset, and zero out-of-window MMIO
accesses in the mock.

## What this is not

Not RTL simulation, not hardware evidence, not a bandwidth,
compliance, or fab-ready claim. The RV32I core, carrier bridge,
BAR, and MSI-X path do not exist in RTL or hardware yet.

## Blockers

1. OS binding: target OS, PCI IDs, probe/remove, IRQ registration,
   DMA mapping API, user ABI.
2. Carrier: bridge device selection and written confirmation of
   single BAR0 with in-BAR MSI-X table/PBA, one vector, and
   level-to-message re-arm behaviour.
3. RTL integration: RV32I core and memory system, ownership mux,
   mailbox ABI, serial pad bridge wrapper, then validation against
   RTL simulation and on hardware.
