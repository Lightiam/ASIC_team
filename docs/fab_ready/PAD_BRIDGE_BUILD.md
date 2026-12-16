# Pad bridge build — evidence and blockers

Status words only: PROVEN / NOT STARTED / BLOCKED / YOUR CALL.
No percentages. Role-neutral.

## Built in this change
- `rtl/host_if/lr_pad_bridge.v` — digital bridge core: framed
  request/response (SOF, type, sequence, 32-bit address/data,
  CRC-8), write/read/loopback, single-outstanding AXI4-Lite master,
  bounded timeout, error counters (ok / CRC / bus / timeout).
  Byte-stream ports abstract the future serial PHY.
- `tb/host_if/tb_lr_pad_bridge.v` — mock AXI4-Lite slave (4 KB
  window, SLVERR elsewhere/misaligned), error injection.
- `scripts/run_pad_bridge.sh` — sim + lint/synth gate.
- `docs/fab_ready/PAD_BRIDGE_PINLIST.csv` — 32-pad baseline from
  the Dec 15 decision spec, 24-pad floor marked.

## Evidence
- PROVEN (sim, mock slave only): 13 checks PASS, 0 errors —
  write/read/loopback, CRC-corrupt frame rejected with no write,
  unmapped and misaligned return bus error, bad type rejected,
  stalled slave returns timeout, post-reset loopback.
- PROVEN: Verilator lint clean after unused-state removal;
  Yosys elaboration/synth check passes (generic cells only).

## Not proven / blockers
- BLOCKED: electrical link — signalling standard, encoding,
  clocking, rate, IO cell support in process. Largest risk.
- NOT STARTED: pad ring cells, ESD, seal ring, corner cells,
  package/bond diagram, chip-level DRC/LVS/timing.
- NOT STARTED: integration into host top (bridge AXI master to
  real fabric), CDC between link and core clock domains.
- BLOCKED: power budget — P/G pad counts in pin list are
  placeholders until named allocations exist.
- YOUR CALL: confirm no-refloorplan trade (full-ring die outline
  reserved, die-shrink benefit given up); 24 vs 32 pads
  (depopulating debug group); boundary-scan decision.
- Timeout recovery: after a bus timeout the bridge drops its
  valids; a slave that later completes may leave a stale response.
  Lot-of-five procedure is reset + read-back verify; a drain state
  is required before claiming robust recovery.

## Bounded claim
Bridge digital core works in simulation against a mock slave.
No pad, package, electrical link, or integrated chip exists.
Not fab-ready.
