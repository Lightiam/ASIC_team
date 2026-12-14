# Phase C step 3 — FP32 accumulator pipeline contract
Dec 14, 2026. Standalone int8 accelerator `nce_axi_int8_top`, SKY130.
Branch `feat/phasec-accumulator-pipeline` off `feat/harden-int8-top` (5be5382).
PR #8 config untouched, nothing merged.

## Why
local3 slow-corner setup WNS −4.34 ns at 40 ns; top 50 paths all FP32
accumulator feedback: `accumulator_q` → combinational decode/align/addsub/
normalize/round-pack → `accumulator_q` in one cycle (~110 logic cells).

## Change (one variable)
`nce_fp32_accumulator` becomes a two-stage pipelined adder:
- Stage 1 (accept cycle): special-case detect, decode, align, raw add/sub.
  Raw sign/exponent/significand/exact-zero and the special result/flags are
  registered.
- Stage 2 (next cycle): normalize, round-pack, special-result mux; result
  commits to `accumulator_q`, sticky flags and `accumulator_valid_o` update.

Numerics are unchanged: same submodules, same order, same rounding. FP
addition is sequential — no reassociation, no partial sums, no forwarding
that would recombine stage-2 and stage-1 logic in one cycle.

## Latency / throughput contract
- Accept: an addend is accepted when `in_valid_i && in_ready_o`.
- `in_ready_o = rst_ni && !clear_i && !pipe_valid` — ready is low for the
  one cycle an accepted add is in stage 2, because the next dependent
  accumulation needs the committed accumulator value.
- Latency: accepted addend commits 2 clock edges after acceptance
  (was 1). `accumulator_o` always shows the last committed value;
  `accumulator_valid_o` means at least one add has committed and does not
  deassert while a later add is in flight.
- Throughput: one dependent accumulation per 2 cycles sustained
  (was 1 per cycle). This is the explicit trade for closing 25 MHz.
- Sticky flags update at commit, with the result they belong to.
- `clear_i` (synchronous, priority over acceptance) also flushes an
  in-flight stage-2 add: accumulator, valid, flags and pipe all zero.
- MAC lane: DOT4 stage holds its value while the accumulator is busy;
  `in_ready_o` deasserts accordingly. Input-accept to accumulator-visible
  latency is 3 edges (was 2); sustained throughput 1 DOT4 per 2 cycles.
  `accumulator_update_o` pulses in the first cycle the new committed
  value is visible (delayed one cycle vs before).
- SIMD8/register/command cores inherit the lane ready/valid timing;
  exec acceptance stalls the same way. No start/busy/done interface exists
  above this — `accumulator_update_o` is a CSR status pulse, now aligned
  to commit visibility.
- Other `nce_fp32_accumulator` users (BF16/BF24/mixed lanes) inherit the
  ready-stall contract; their cycle models are out of step-3 scope and
  must be updated before those tops are re-verified.

## Verification gates
- Bit-exact RTL sim vs updated golden models (accumulator, MAC lane,
  SIMD8, register MAC core, command core) before hardening.
- Hardening on Mac, local3 config, STA per corner at 40 ns; claim 25 MHz
  only if slow corner closes. DRC/LVS/antenna/slew reported separately.
- IIC-OSIC-TOOLS 2026.12 IR-drop/current-density checks on the new GDS.
- Stop if backend/regfile write-data becomes critical; SRAM is step 4.
