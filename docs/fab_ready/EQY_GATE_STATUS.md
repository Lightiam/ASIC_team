# Equivalence gate (EQY) — status: BLOCKED, not PASS

**Date:** 17 December 2026. Scope: RTL vs synthesized netlist for
`nce_die_top` (Die A core top). This gate is BLOCKED. It is not a
PASS, and it is also not a demonstrated FAIL (no proven
inequivalence). Dual/full photonic product is NOT fab-ready
regardless of this gate.

## Evidence (prior bounded attempts, dieA_core2 netlist)

- In-flow EQY was skipped: no `RUN_EQY` key in
  `flow/nce_die/config.json`; resolved `RUN_EQY: false`. The
  LibreLane 3.0.17 EQY step is experimental and expects a custom
  script; the generic script "fails in a number of scenarios".
- Generic-script replica (gold = 29 VERILOG_FILES, gate = synthesis
  netlist, 228 partitions): **54/228 partitions proved** (sat/PDR),
  156 ERROR, 8 base-case FAIL, 10 UNKNOWN at timebox.
  - ERROR cause: generated strategies run `formalff -clk2ff`, which
    aborts on the falling-edge boundary registers (clock used with
    opposite polarity). Those registers are the structural hold
    fix and must not be removed to please the tool.
  - FAIL cause: 8 accumulator partitions fail the base case under
    undefined init (`-set-init-undef`) — a counterexample at an
    unreachable initial state, not proof of a functional bug, and
    not to be ignored either. The generic script has no reset/init
    sequence handling.
  - UNKNOWN: link/memory cones where depth-5 sat is insufficient
    and PDR did not finish; memory partitions skip sat entirely.
- `clk2fflogic` variant was worse (48 proved / 24 failed / 89 error
  / 67 unknown at timebox; host partition phase segfaulted).
  Clock-as-data destroys partition tractability here.
- In-flow route is also blocked mechanically: the LibreLane
  3.0.17 image has no `make` and no `bitwuzla` (verified in-image),
  so `RUN_EQY: true` would error after ~25 min of partitioning.
  That config change was therefore not committed.
- Scope limit: even a passing run of this setup proves RTL vs
  synthesis netlist only. RTL vs post-PnR netlist (CTS/resizer
  buffers, antenna diodes, fill/tap) is a separate unproven item;
  DRC/LVS/XOR clean on the GDS does not substitute for it.

## Why no rerun in this change

The primary EDA host rejected this session's SSH key, so host
busy/free state is unknown and no run was started blind. Independently,
rerunning the generic script unchanged is not a credible route:
both bounded variants above already characterise its failure modes.

## Credible closure route (in order)

1. Custom `EQY_SCRIPT` with reset/init handling: constrain init to
   post-reset state (or prove from a reset sequence) so the 8
   accumulator base-case counterexamples are decided honestly.
2. Negedge strategy that isolates the boundary registers: prove
   the falling-edge register bank as its own partition/lemma
   (half-cycle behaviour stated explicitly), keep the rest of the
   design on `clk2ff`. Do not convert the whole design with
   `clk2fflogic`.
3. Memory handling: abstract or cut the register-bank/accumulator
   memories with stated assumptions, or use a sequential CEC tool
   that handles them; record every cut as an assumption in the
   result, not as proof.
4. Toolchain: make + bitwuzla available where the solve runs
   (host solve worked; in-flow image does not), per-partition
   timeouts in the generated strategies so PDR cannot grind
   unbounded, partition count and proved/error/fail/unknown
   reported exactly as above.
5. Then, separately, post-PnR netlist equivalence or a recorded
   decision on what LVS/XOR + synthesis equivalence jointly cover.

Until then: equivalence is **unproven**. Sim evidence (two-instance
PASS 81, regressions) and synthesis checkers (unmapped 0, latches 0)
stand as what they are and are not equivalence proof.
