# Host Interface Integration — Phase 2 (AXI top)

**Date:** Dec 14, 2026 · **Status:** integration skeleton + sim evidence,
**not fab-ready, draft PR, nothing merged** · **Base:** main after PR #15
(reset-tree fix) · **Predecessor:** `HOST_INTERFACE_SPEC.md` (Phase 1:
`lr_host_if_skeleton.v`, 28-check TB)

> This does **not** claim the full photonic accelerator is fab-ready.
> SerDes/PHY, pad ring/ESD, packaging/fibre attach, SRAM macros/window,
> PCIe and PLL/clock conditioning remain open. The standalone int8 die's
> bounded status is unchanged. No bandwidth claim is made for the
> word-at-a-time DMA.

## 1. What Phase 2 adds

| File | Role |
|---|---|
| `rtl/host_if/lr_axi_backend_router.v` | Address router between `nce_axi4lite_frontend`'s backend valid/ready interface and two slaves: existing `nce_axi_csr_backend` (unchanged) and the host interface. |
| `rtl/host_if/lr_host_if_integrated.v` | Host registers evolved from the Phase 1 skeleton: IRQ, 2-channel register-descriptor DMA with stall interlock, UART/SPI/I2C divider storage. No duplicate ID/CONTROL/COMMAND registers. |
| `rtl/top/nce_axi_host_if_top.sv` | New top: frontend → router → {CSR backend → command core (unchanged datapath), host_if}; busy/done/error glue; `irq_o`, `cpu_stall_o`, DMA memory-port pins. `nce_axi_int8_top` is untouched. |
| `tb/host_if/tb_lr_host_if_integration.v` | Self-checking TB: router + host_if behind a mock frontend-backend interface and mock CSR backend/memory. |
| `scripts/run_host_if_integration.sh` | Integration TB + skeleton regression + full-top elaboration vs real RTL list. |

## 2. Address map (backend address = AXI address)

| Address | Target |
|---|---|
| `0x0000_0000..0x0000_0FFF` | Legacy HAL window → CSR backend unchanged (offsets `0x000..0x138`; backend errors on unmapped offsets). Existing HAL/`nce_regs.h` keep working. |
| `0x1000_0000..0x1000_0138` | Accelerator region alias → CSR backend at offset, **except** host registers below. |
| `0x1000_0028` IRQ_STATUS (W1C) | `[0]` accel done `[1]` DMA ch0 `[2]` DMA ch1 `[3]` error |
| `0x1000_002C` IRQ_ENABLE (RW) | per-source enable, same order |
| `0x1000_0030` SCRATCH (RW) | bring-up |
| `0x1000_0034` HOST_CTRL (RW) | `[0]` IRQ master enable, `[1]` soft reset (W1, control only) |
| `0x1000_0038` HOST_STATUS (W1C) | `[0]` busy (RO), `[1]` done sticky, `[2]` error sticky |
| `0x2000_0000 + ch*0x40` | DMA channel: SRC/DST/LEN_WORDS/CTRL/STATUS (Phase 1 §4.2) |
| `0x3000_0000/0040/0080` | UART/SPI/I2C divider storage only (no datapath/pins) |
| anything else | Error → AXI SLVERR, no state change. Includes the future SRAM window (`0x0` region above the legacy window) until SRAM is chosen (D3). |

Offsets `0x028..0x038` were verified free in `nce_axi_csr_backend.sv`
(LAST_ERROR `0x024`, next VECTOR_CONFIG `0x040`). They must be added to
the RTL source of truth for `gen_regs.py` and `nce_regs.h` regenerated —
never hand-edited (gate G3). Note the Phase 1 proposal put IRQ_STATUS at
`0x028` and IRQ_ENABLE at `0x02C`; that is preserved. SCRATCH/HOST_CTRL/
HOST_STATUS occupy the next free offsets; CONTROL/STATUS extension bits
(Phase 1 D4) are **not** used, avoiding any change to backend decode.

## 3. Start / busy / done semantics (decision)

There is **no separate START register**. Writing COMMAND (`0x010`, the
existing backend contract, with its `cmd_ready` backpressure) is the
start. Top glue derives:

- `busy = busy_q | execute_issue`, `busy_q` set on `execute_issue`,
  cleared on `accumulator_update`;
- done pulse = `accumulator_update & busy_q` → HOST_STATUS done sticky +
  IRQ_STATUS[0];
- error pulse = `cmd_valid & cmd_ready & cmd_error` → error sticky +
  IRQ_STATUS[3].

This avoids a second start path diverging from the command decoder.
Assumption to verify (gate G4): at most one execute is outstanding, so a
1-bit busy is sufficient; if the decoder can overlap executes, busy must
become a counter. Software flow: stage operands (existing VECTOR/MATRIX
commit path or DMA), write COMMAND, poll HOST_STATUS or wait for `irq_o`,
read ACCUMULATOR0-7, W1C done/IRQ.

## 4. Router concurrency contract

Frontend read/write paths are independent; host_if is single-port. If both
are presented, the write is granted and `read_ready` is held low that
cycle (the frontend holds its AR buffer — no loss, deterministic order).
Host/error transactions complete in one cycle, so host_if sees
`mmio_valid` for exactly one cycle per transaction. Accelerator
transactions pass ready/error through unchanged, including COMMAND
backpressure. Misaligned, partial-strobe (host region), unmapped and
write-to-RO accesses error with no state change. Sticky IRQ/status bits
are set-dominant over same-cycle W1C.

DMA: programming SRC/DST/LEN then CTRL.START asserts `cpu_stall_o`
(DMA-busy interlock; a real host core, if added, is held) until all
pending/active channels finish. One channel at a time, ch0 priority,
word-at-a-time abstract req/rsp memory port. Zero length or memory error
aborts with error sticky + IRQ_STATUS[3] and releases the stall.
Descriptor chains remain reserved/not implemented.

## 5. Simulation evidence (Dec 14, 2026)

Run on the primary EDA host (primary EDA host) via SSH, Icarus Verilog 14.0 in the
`hpretl/iic-osic-tools:2026.12` OrbStack container (no native iverilog on
the Mac), authored Phase 2 files only:

- `tb_lr_host_if_integration`: **PASS, 56 checks, 0 errors** — legacy
  window + region alias routing bit-exact, COMMAND routing under
  backpressure completing exactly once, host registers, busy/done/error
  IRQ + W1C, unmapped/SRAM-window/misaligned/partial-strobe errors with
  no state change, divider storage, DMA ch0 8-word + ch1 4-word copies
  bit-exact with stall assert/release, zero-length and memory-error
  abort (no spurious write), simultaneous read+write serialization,
  soft-reset clearing.
- `tb_lr_host_if_skeleton` regression: **PASS, 28 checks, 0 errors**.
- Only warnings: iverilog `@*` array-sensitivity notes (pre-existing in
  the skeleton, same in the integrated module).

**Scope of evidence:** the TB mocks the frontend backend interface and
the CSR backend contract; it does not simulate the real frontend, CSR
backend, command core or datapath, and the new top has not been
elaborated against the real RTL in this run. Claims beyond the
router/host_if behaviour above are not supported yet.

## 6. Remaining integration gates

- **G1 — Real-RTL compile + AXI-level TB:** run
  `scripts/run_host_if_integration.sh` step 3 (full-top elaboration vs
  real RTL) and extend `tb_nce_axi_int8_top.sv` (or add a host_if variant)
  driving AXI transactions through the real frontend → router → backend +
  host_if, incl. SLVERR checks and a real DOT4 command → done/IRQ →
  accumulator readback. Then Verilator lint + Yosys synth check, following
  `run_axi_int8_top.sh`.
- **G2 — CI wiring:** add host_if regressions to `.github/workflows/test.yaml`
  (today CI runs only the Tiny Tapeout cocotb test; AXI/host regressions
  are not in CI). Workflow-file writes may need the project lead's manual paste
  (GitHub App lacks workflows permission, per PR #14).
- **G3 — HAL:** add `0x028..0x038` + DMA/peripheral regions to the
  `gen_regs.py` source of truth, regenerate `nce_regs.h`, HAL smoke test.
- **G4 — Busy semantics:** confirm single-outstanding execute in the
  command decoder/register MAC core; counter if overlapping. Confirm
  `accumulator_update` pulses exactly once per execute, incl. error and
  clear/flush paths (register/accumulator clear while busy).
- **G5 — Decisions carried from Phase 1:** D1 on-chip RV32I vs carrier
  host (is `cpu_stall_o` a real core hold or bridge interlock?),
  D2 PCIe-native/burst DMA for rev 2, D3 SRAM window size/base mapping,
  D5 UART/SPI/I2C on-die vs carrier-side (pins/pads), D6 descriptor
  chains, D7 IRQ delivery (legacy pin vs MSI stub).
- **G6 — Hardening:** no synthesis/timing/area numbers exist for the new
  top; it must be hardened as its own top (router/host_if in the timing
  path to CSR) before any signoff language. Existing int8 GDS results do
  not cover this top.

## 7. Non-goals

No change to `nce_axi_int8_top`, CSR backend, command core or datapath.
No SRAM, SerDes/PHY, PCIe, pad ring/ESD, PLL, or peripheral datapath.
Nothing merged; merge decision is the project lead's after G1.
