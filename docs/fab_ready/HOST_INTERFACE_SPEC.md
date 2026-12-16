# the project Host Interface Specification (draft for review)

**Date:** Dec 14, 2026 · **Status:** proposal + skeleton RTL, **not fab-ready,
not integrated, nothing merged** · **Repo:** https://github.com/Lightiam/ASIC_team
(inspected at main `0704f1c` via GitHub connector) · **Inputs:**
`the project_Host_Interface_SRAM_Note_John_Davis_Dec2026.md`,
`~/memory/topics/asic-eda.md`. Mac hold/slew repair untouched.

> This spec does **not** claim the full photonic accelerator is fab-ready.
> SerDes/PHY, pad ring/ESD, packaging/fibre attach, and PCIe remain open
> (see §9). The standalone int8 die's bounded status (25 MHz setup closure
> all corners, DRC/LVS clean, I/O hold −0.085 ns and slew open, draft PRs
> #9/#10 unmerged) is unchanged by anything here.

## 1. What already exists in the repo (facts, Dec 14 inspection)

| Piece | Reality in repo |
|---|---|
| AXI top | `rtl/top/nce_axi_int8_top.sv` (310 lines): AXI4-Lite slave → CSR backend → command decoder → 16×256b vector + 16×256b matrix regs → 8-lane INT8 DOT4 → 8× FP32 accumulators. Header says a future chip/pad top will wrap it with pads, clock/reset conditioning, and "the selected external transport interface" — i.e. transport is explicitly undecided in RTL. Also `nce_axi_mixed_precision_top.sv`, `nce_core_cluster.sv`, `nce_tensor_compute_subsystem.sv`, `nce_tensor_shared_compute_subsystem.sv`, `nce_x2_tfln_node.sv`. |
| AXI frontend | `rtl/bus/nce_axi4lite_frontend.sv`: single-outstanding AXI4-Lite, independent AW/W buffering, stable B/R under backpressure, OKAY/SLVERR, and a clean backend valid/ready interface (`write_valid_o/ready_i/addr/data/strb/error_i`, same for read). Other CSR blocks: conv3x3, systolic GEMM, tiled GEMM, tensor compute, plus `nce_axi4lite_master_adapter.sv`. |
| Command core | `rtl/core/nce_int8_command_core.sv`: `cmd_valid_i/cmd_ready_o`, opcode DOT4_MAC `4'h4`, precision INT8X4, `cmd_accept_o/cmd_error_o/cmd_error_code_o`, 256b accumulator out. GEMM and mixed-precision command cores/decoders also exist (`rtl/core/`, `rtl/control/`). No start/busy/done pin-level handshake at the top — control is via COMMAND/STATUS CSRs. |
| Register map | `sw/hal/include/lightrail/nce_regs.h`, **generated from `rtl/bus/nce_axi_csr_backend.sv`** by `sw/hal/tools/gen_regs.py`: span `0x000..0x138`, DEVICE_ID `0x4E434530` ('NCE0'), VERSION, CONTROL `0x008`, STATUS `0x00C` (cmd_ready/operand_valid/accum_valid/flags/last_error…), COMMAND `0x010`, counters, VECTOR_* `0x040..0x080`, MATRIX_* `0x0A0..0x0E0`, ACCUMULATOR0-7 `0x100..0x11C`, masks/flags to `0x138`. 32-bit aligned, full byte strobe required. Header states plainly: **no PCIe, no BAR, no thermal/laser/HBM/ECC registers**. |
| HAL | `sw/hal/` `MmioBackend` over a caller-provided base pointer (mmap/UIO/FPGA bridge); opens no device itself. |
| DMA / IRQ / UART / SPI / I2C | **None in RTL.** Code search: `dma`/`irq` in `.sv` = 0 hits; UART only in PCB/model scripts; SPI hits are unrelated. No interrupt output pin on any top. |
| PCIe | Deferred in `docs/spec/ARCHITECTURE.md`; mentioned only in docs/HAL/shim comments. No RTL. |
| Testbenches | `tb/unit/` (~41) incl. `tb_nce_axi4lite_frontend.sv`, `tb_nce_axi_csr_backend.sv`; `tb/integration/` (~26) incl. `tb_nce_axi_int8_top.sv`, `tb_nce_int8_command_core.sv`. Per-block `scripts/run_*.sh` (iverilog `-g2012`). |
| CI | `.github/workflows/{test,gds,docs,jekyll-gh-pages}`. `test.yaml`: ubuntu-24.04, installs iverilog + cocotb, runs Tiny Tapeout `test/` make only — the AXI/command-core `scripts/run_*.sh` regressions are **not** in CI. |

**Key reconciliation:** the external advisor note proposes "no AXI, no multi-master
arbiter in the first revision" (RV32I core → MMIO → accelerator). The repo
already has a working, tested AXI4-Lite control path and a generated HAL.
Ripping that out would discard verified work. This spec therefore keeps
AXI4-Lite as the **external** control transport for rev 1 and adopts the
note's pattern **inside** the chip: a simple single-cycle MMIO fabric with
top-nibble region decode, start/busy/done, and 2-channel CPU-stall DMA,
sitting behind the existing AXI frontend's backend interface — and reusable
unchanged behind a future on-chip RV32I core if one is added. One register
map serves both hosts.

## 2. Architecture

```
 PCIe Gen5 x16 carrier / FPGA / SoC host          (transport: OPEN, §9)
        │  AXI4-Lite (existing frontend)  ── or ──  on-chip RV32I MMIO
        ▼
 ┌──────────────────── lr_host_if (this spec) ────────────────────┐
 │ region decode addr[31:28] · start/busy/done · IRQ · 2ch DMA    │
 │ cpu_stall_o ──► host core hold        irq_o ──► host / MSI stub │
 └──────┬──────────────┬──────────────────┬───────────────────────┘
        ▼              ▼                  ▼
  accel CSR +     DMA engine ──►    UART/SPI/I2C
  command core    SRAM window       (divider-set, no PLL)
  (existing,      (external mem
   unchanged)      port adapter)
```

Rules: single clock domain for host_if + accelerator control in rev 1;
single outstanding MMIO transaction; no multi-master arbitration (DMA
ownership is by CPU stall, §5); accelerator datapath untouched.

## 3. Address regions (top-nibble decode)

Full 32-bit address; decode on `addr[31:28]` only, per the external advisor note.
When reached via AXI4-Lite, the integrator maps the slave base so that the
accelerator region lands at a 256 MB-aligned window, or (preferred for
compatibility) the AXI backend presents offsets and a base-region constant
is OR'd in — decision D3, §9. **Within the accelerator region, existing
`nce_regs.h` offsets `0x000..0x138` are preserved** so the HAL keeps working.

| Region `addr[31:28]` | Block | Notes |
|---|---|---|
| `0x0` | SRAM window | External; DMA + host access. Size/aliasing TBD with SRAM macro choice. Skeleton returns error (not implemented). |
| `0x1` | Accelerator CSR | Existing map §4.1 + new host_if regs in free offsets. |
| `0x2` | DMA | 2 channels, stride `0x40`, §4.2. |
| `0x3` | Peripherals | UART `+0x000`, SPI `+0x040`, I2C `+0x080` sub-blocks, §4.3. |
| `0x4..0xF` | Reserved | Access → error (AXI SLVERR / mmio_error). |

Access rules (all regions): 32-bit aligned only; writes need full strobe
`4'b1111` (matches HAL today); misaligned, partial-strobe, unmapped, or
write-to-RO → error response, no state change. Reads of write-only fields
return 0. Reserved bits read 0, ignore on write.

## 4. Register map

### 4.1 Accelerator region (`0x1xxxxxxx`) — existing + additions

Existing offsets are **unchanged** (DEVICE_ID `0x000` RO 'NCE0', VERSION
`0x004`, CONTROL `0x008`, STATUS `0x00C`, COMMAND `0x010`, counters
`0x014..0x024`, VECTOR_* `0x040..0x080`, MATRIX_* `0x0A0..0x0E0`,
ACCUMULATOR0-7 `0x100..0x11C`, masks/flags `0x120..0x138`; see
`nce_regs.h`, which remains generated — new regs must be added to the RTL
source of truth and regenerated, never hand-edited in the header).

New host_if registers go in currently-free offsets (skeleton implements
these; final offsets to be confirmed against CSR backend decode — D4):

| Offset | Name | Access | Bits |
|---|---|---|---|
| `0x008` | CONTROL (extend) | RW | existing bits TBD from backend; proposed add: `[8]` START (W1 pulse), `[9]` IRQ_EN (master), `[10]` SOFT_RESET (W1) |
| `0x00C` | STATUS (extend) | RO/W1C | existing bits 0..12; proposed add `[16]` BUSY, `[17]` DONE sticky (W1C), `[18]` ERROR sticky (W1C) |
| `0x028` | IRQ_STATUS | W1C | `[0]` accel done, `[1]` DMA ch0 done, `[2]` DMA ch1 done, `[3]` any error |
| `0x02C` | IRQ_ENABLE | RW | per-source enable, same bit order |
| `0x030` | SCRATCH | RW | bring-up / link test |

Skeleton note: `host_if/lr_host_if_skeleton.v` implements a **standalone**
subset (ID/VERSION/CTRL/STATUS/CMD/IRQ/SCRATCH at `0x00..0x1C`) so it can be
simulated without the CSR backend. Integration must merge it into the
backend map above, not instantiate both decoders on the same region.

### 4.2 DMA region (`0x2xxxxxxx`), channel stride `0x40`

Per channel `n` at `0x2000_0000 + n*0x40`:

| Offset | Name | Access | Meaning |
|---|---|---|---|
| `+0x00` | SRC_ADDR | RW | byte address, 4-byte aligned |
| `+0x04` | DST_ADDR | RW | byte address, 4-byte aligned |
| `+0x08` | LEN_WORDS | RW | 32-bit words; 0 = error on start |
| `+0x0C` | CTRL | RW | `[0]` START (W1 pulse), `[1]` IRQ_EN (future per-ch) |
| `+0x10` | STATUS | RO/W1C | `[0]` BUSY (pending or active), `[1]` DONE sticky, `[2]` ERROR sticky |
| `+0x14` | DESC_NEXT | RW | **reserved**: descriptor-chain pointer, not in skeleton (§5) |
| `+0x18..0x3C` | — | — | reserved |

### 4.3 Peripheral region (`0x3xxxxxxx`)

UART `+0x000`, SPI `+0x040`, I2C `+0x080`. Rev-1 contract per the note:
simple MMIO slaves, divider-set bit rates from the core clock, **no PLL
dependency**. Skeleton implements divider registers only
(`+0x00` DIV per block); data/status/FIFO registers and pins are future
work and must be spec'd before RTL. Baud/bit-rate = `clk / (DIV+1)` is the
proposed convention (D5).

## 5. Handshakes and DMA protocol

**Accelerator:** host writes operands (existing VECTOR/MATRIX staging or
DMA into SRAM), writes COMMAND, then CONTROL.START. `accel_start_o` pulses
one cycle; BUSY (`accel_busy_i`) asserts until the command core completes;
`accel_done_i` pulse sets DONE sticky + IRQ_STATUS[0]. START while BUSY is
rejected and sets ERROR sticky (no queueing in rev 1). Host polls STATUS or
waits for IRQ, reads ACCUMULATOR*, clears DONE/IRQ by W1C. This wraps, and
does not replace, the command core's `cmd_valid/cmd_ready` handshake.

**DMA descriptor/stall protocol (rev 1, register descriptors):**
1. Host programs SRC/DST/LEN_WORDS, writes CTRL.START.
2. Channel becomes BUSY (pending). `cpu_stall_o` asserts immediately and
   stays asserted while any channel is pending or active — the host core
   is held, DMA owns the memory port, no arbitration exists to verify.
3. Engine runs one channel at a time (ch0 priority if both pending; the
   other remains pending/BUSY). Per word: read request → wait response →
   write request → wait response → advance SRC/DST by 4, decrement count.
   Memory port is abstract req/rsp (`valid/ready`, `rsp_valid/error`) so
   SRAM, AXI-master, or PCIe adapters can be attached later.
4. On completion: DONE sticky + IRQ bit; on memory error or LEN=0:
   ERROR sticky + IRQ_STATUS[3], transfer aborts, stall releases.
5. `cpu_stall_o` deasserts only when no channel is pending or active.
   Host must not issue MMIO to SRAM/DMA regions while stalled (it can't —
   it's held); accelerator CSR access during DMA is likewise excluded in
   rev 1 by construction.

**Descriptor chains** (DESC_NEXT pointing to `{src,dst,len,next}` in SRAM)
are reserved but **not** in the skeleton: rev 1 is one register descriptor
per start. Adding chains is a contained FSM extension once SRAM exists.

**Throughput honesty:** word-at-a-time req/rsp DMA is a correctness vehicle,
not a bandwidth story. It cannot feed a 400G-class photonic link; burst/
AXI-full or PCIe-native DMA is a rev-2 decision (D2), and no bandwidth
claim should be made from this block.

## 6. Interrupt

Single level-sensitive active-high `irq_o` =
`IRQ_EN(master) & |(IRQ_STATUS & IRQ_ENABLE)`. Sticky status bits are
set-dominant over W1C clears in the same cycle (no lost completions).
Sources: accel done, DMA ch0/ch1 done, any error. No MSI/MSI-X in rev 1 —
if the carrier is PCIe, `irq_o` feeds the bridge's legacy/MSI stub (D2).

## 7. Reset and clock

- One core clock for host_if/DMA/peripheral dividers; no PLL in this block.
  Clock generation/conditioning belongs to the future chip/pad top (as the
  existing top header already states). Target is the int8 die's 25 MHz
  closure point until a faster host clock is separately closed — do not
  assume the reference design's 91 MHz.
- `rst_ni` active-low, asynchronous assert / synchronous deassert
  (deassert synchronizer in pad top). Reset clears all control/status/IRQ/
  DMA state and divider registers; SRAM contents undefined.
- SOFT_RESET (CONTROL) clears sticky/IRQ/DMA-pending and idles the engine;
  it does not reset the accelerator datapath or SRAM (separate existing
  register/accumulator clear paths remain).
- No clock-domain crossing in rev 1. UART/SPI/I2C pins, when added, need
  input synchronizers; a PCIe/SerDes clock domain, when added, needs a
  proper CDC FIFO — explicitly out of scope here.

## 8. Verification plan

Skeleton TB (`host_if/tb_lr_host_if_skeleton.v`, self-checking, mock
accelerator + mock memory) covers: ID/scratch, RO-write error, unmapped
region error, misaligned error, peripheral divider storage, start→busy→
done→IRQ→W1C, DMA ch0 8-word copy with stall assert/release and data
check, DMA ch1 4-word copy, zero-length DMA error. **It has not been run:**
this VM has no iverilog/verilator/yosys (checked Dec 14) and heavy installs
were out of scope. Run where the repo toolchain exists:

```
iverilog -g2012 -Wall -s tb_lr_host_if_skeleton -o /tmp/tb_host_if.vvp \
  host_if/lr_host_if_skeleton.v host_if/tb_lr_host_if_skeleton.v
vvp /tmp/tb_host_if.vvp   # expect: PASS ... 0 errors
```

Before integration, additionally required:
1. Same TB passing in CI — add a `scripts/run_host_if.sh` following the
   existing `run_axi_*.sh` pattern and wire AXI/host_if regressions into
   `test.yaml` (today CI runs only the Tiny Tapeout cocotb test).
2. AXI-level TB: existing `tb_nce_axi_int8_top.sv` extended with
   start/done/IRQ/DMA sequences through the real frontend (SLVERR checks).
3. Negative tests: start-while-busy, DMA memory-error abort, W1C-vs-set
   same-cycle, soft-reset mid-DMA, back-to-back channel queueing.
4. Assertions (SVA or TB checks): stall never drops mid-transfer; IRQ
   implies sticky bit set; no MMIO state change on error response.
5. Lint/synthesis sanity (Verilator lint + Yosys) on the Mac/PC EDA hosts —
   **not** while the hold/slew repair is running; coordinator to schedule.
6. HAL regeneration (`gen_regs.py`) + a HAL-level smoke test against the
   new offsets; header diff reviewed, never hand-edited.

## 9. Open decisions

- **D1 — AXI vs MMIO (the external advisor question):** recommendation is
  AXI4-Lite externally (already built/tested/HAL-generated) + MMIO fabric
  internally (this spec), rather than the note's pure RV32I+MMIO or a rip-
  out. Needs project lead/external advisor confirmation: is an on-chip RV32I host core
  actually planned for the first packaged lot of five, or is the host the
  PCIe carrier? That answer decides whether `cpu_stall_o` stalls a real
  core or is simply a DMA-busy interlock for the bridge.
- **D2 — PCIe-native DMA day 1?** Recommendation: no for rev 1 (no PCIe RTL
  exists; word DMA + stall is the verified-feed path), but the abstract
  memory port must not preclude a PCIe/AXI-full burst engine in rev 2.
  If partner/end-customer ROI discussions require host-memory DMA
  bandwidth numbers, that requirement must be stated explicitly — this
  block provides none.
- **D3 — Region base mapping** through the AXI slave (256 MB window vs
  offset+constant) and final SRAM window size once SRAM macros are chosen.
- **D4 — Final offsets** for IRQ/SCRATCH and CONTROL/STATUS extension bits
  vs the CSR backend's existing decode; regenerate `nce_regs.h`.
- **D5 — Peripheral scope:** are UART/SPI/I2C needed on the first die at
  all (pins/pads cost), or FPGA/carrier-side only? Divider convention and
  FIFO depth if yes.
- **D6 — Descriptor chains** vs register descriptors only; burst length
  and outstanding-transaction count for rev 2.
- **D7 — Interrupt delivery** on the carrier (legacy pin vs MSI stub) and
  error-reporting contract to host software.

## 10. Deliverables in this piece

- `HOST_INTERFACE_SPEC.md` (this file)
- `host_if/lr_host_if_skeleton.v` — synthesizable Verilog skeleton:
  MMIO slave + region decode + start/busy/done + 2ch DMA stall FSM + IRQ +
  peripheral divider storage. Clearly marked skeleton; no datapath change.
- `host_if/tb_lr_host_if_skeleton.v` — self-checking TB (not yet run; no
  simulator in this VM — see §8).

Not pushed to GitHub; coordinator integrates on one branch/PR. Nothing
merged, Mac hardening untouched, no fab-ready claim.
