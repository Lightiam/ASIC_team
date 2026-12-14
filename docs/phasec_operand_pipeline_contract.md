# Phase C step 4 — operand pipeline contract
Dec 14, 2026. Standalone int8 accelerator `nce_axi_int8_top`, SKY130.
Branch `feat/phasec-operand-pipeline` off `feat/phasec-accumulator-pipeline`
(80d9077). PR #8 config untouched, nothing merged. Draft PR #9 is step 3.

## Why (evidence first)
phasec3 slow-corner setup WNS -5.02 ns at 40 ns. Accumulator feedback is
fixed (+2.95 ns); dominant class is regfile/backend operand path:
write_addr 168/200 top paths, write_lane_enable 24/200 (worst -5.02 ns).
Worst path trace: backend write_lane_enable flop -> write_commit/bypass
compare -> combinational 16x256 regfile read mux (write-through merged
data) -> DOT4 + INT18-to-FP32 -> MAC-lane stage register, all in one
cycle. The regfile read, bypass merge and MAC arithmetic are serialised
in a single cycle; SRAM macros alone would not break the bypass+MAC
portion, and macro placement is a larger change. Cheapest structural
fix first: register the operands.

## Change (one variable)
`nce_int8_register_mac_core` gains a one-entry elastic operand stage
between the register banks and the SIMD8 MAC:
- Accept cycle: vector/matrix operands are read combinationally from the
  regfiles (including same-cycle write-through bypass, unchanged) and
  captured into operand registers.
- Next cycle: captured operands drive DOT4/convert into the existing
  MAC-lane stage. No arithmetic, numerics or regfile semantics change.
- Regfile module, debug read ports, valid masks and operand_valid_o /
  operand_error_o (source-register validity, combinational) are
  unchanged, so decoder error handling is identical.

## Latency / throughput contract
- Accept: exec accepted when `exec_valid_i && exec_ready_o`;
  `exec_ready_o = operand_valid_o && !register_clear_i &&
  !accumulator_clear_i && (!operand_stage_valid || simd_ready)`.
  A new exec may refill the operand stage on the same edge its current
  operands are consumed by the SIMD stage.
- Latency: exec-accept to accumulator-visible is 4 edges (was 3 after
  step 3). `accumulator_update_o` still pulses in the first cycle the
  committed value is visible, one cycle later than step 3.
- Throughput: unchanged sustained rate — accumulator still accepts one
  dependent accumulation per 2 cycles; the operand stage absorbs the
  in-between cycle, so exec acceptance is not the limiter.
- Flush: register_clear_i or accumulator_clear_i flushes a captured
  operand that has not yet been consumed; exec_ready_o is low during
  either clear (as before). A DOT4 already in the MAC-lane stage is
  unaffected by register_clear_i (as before) and flushed by
  accumulator_clear_i (as before).
- Same-cycle write+exec forwarding is preserved at capture: the operand
  captured is the write-through merged value, exactly as previously
  consumed combinationally.

## Verification gates
- Bit-exact RTL sim vs updated golden models (register MAC core,
  command core, AXI top) before hardening.
- Hardening on Mac, local3 config, STA per corner at 40 ns; claim
  25 MHz only if slow corner closes. DRC/LVS/antenna/slew separately.
- IR-drop check on new GDS. Stop/report if a new class dominates;
  SRAM macros remain a separate later decision, not combined here.
