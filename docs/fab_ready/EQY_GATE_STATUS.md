# Equivalence gate (EQY) — status: NOT PROVEN, not PASS

**Date:** 18 December 2026 (overnight run, 17–18 Dec).
Scope: RTL vs synthesized netlist for `nce_die_top` (Die A core top),
plus RTL vs post-PnR netlist separately below. Equivalence is
**not proven**. It is also not a demonstrated FAIL of the design:
no counterexample was decoded to a reachable state. Dual/full
photonic product is NOT fab-ready regardless of this gate.

## Method (bounded equiv subsets, matching fix)

- Gold: 29 RTL files from `flow/nce_die/config_padband.json`, top
  `nce_die_top`, `splitnets`, boundary registers removed.
- Gate (synth): `dieA_padband1` synthesis netlist, sha256
  `21d16cfd8ad14b2829968a20c17376570d8aecf2fc27c6fe6e64a97ed717e846`
  (byte-identical to `dieA_core2` synthesis output), flop techmap to
  `$_DFF_P_` / `$_DFF_PN0_` / `$_DFF_PN1_`, boundary registers removed.
- Boundary lemma, reproduced: 134/140 falling-edge boundary bits
  enumerated in the gate netlist (D = corresponding primary input,
  CLK = dedicated inverter of `clk_i`, no reset/enable); the 6 prot
  bits are absent in gate and unused downstream in both designs.
  Downstream proof for every boundary-input sequence plus this
  enumeration is the composition route.
- Init scope: both transforms end with `zinit -all`. Any proof is
  equivalence from the zero-initialized state for every input
  sequence (`rst_ni` included), composed with the boundary
  enumeration. Not power-up X-state equivalence.
- `equiv_make` with the matching fix: 12,840 matched wire names,
  **12,782 `$equiv` cells**. Each cell was attempted in bounded
  chunks (`scripts/eqy_bounded_sweep.py`: external per-chunk
  timeout, bisect timed-out chunks to singletons, exact
  proved/failed/timeout counts; a failed cell means the prover did
  not prove it, not demonstrated inequivalence).
- Do not set `RUN_EQY` in the LibreLane config: the 3.0.17 image
  has no `make` and no `bitwuzla`, and the generic script fails on
  the falling-edge boundary registers. Host EQY 0.71 segfaults in
  the partition phase on this design; EQY partitioning also drops
  `$assume` cells, so `fminit` reset assumptions do not reach
  partitions. Full EQY re-partition was not rerun: partition
  workdir was 10–26 GB in prior attempts and host free disk was
  11–20 GiB during this run, with a padring flow running in
  parallel (not disturbed; equivalence jobs were `nice`d, max
  2–3 parallel).

## Results: RTL vs synthesized netlist

### equiv_simple seq 1 (all matched cells)

- **11,786 proved / 393 failed / 603 hard-unattempted** of 12,782.
- The 603 hard cells are MAC datapath pipe/stage signals
  (`stage_fp32_q` 247, `pipe_special_result_q` 167,
  `pipe_raw_significand_q` 149, `pipe_raw_exponent_q` 40).
  Representative single cell (`stage_fp32_q[16]`, one lane) timed
  out at 60 s seq 1, 90 s seq 1 `-short`, 180 s seq 3, 180 s
  seq 3 `-short`, and 180 s seq 1 `-nogroup`. Chunked attempts on
  this region timed out and were bisected; these 603 are recorded
  as unknown, not proved and not failed.
- The 393 seq-1 failures concentrate in don't-care-style cones:
  MAC pipe/accumulator flags 225, serializer `shift_q` bits 40–95
  (73), `backend_write_data/addr/strb` 48, `fe_write_addr[12..31]`
  20, `adp_rdata` 18, adapter control 7, and output bits
  `s_axi_bresp_o[0]` / `s_axi_rresp_o[0]` 2. All other primary
  output bits proved at seq 1 (conditional on matched cutpoints).

### equiv_simple seq 2 / seq 3 / seq 4 on the 393 failures

- seq 2: **8 proved / 385 failed**.
- seq 3: **225 proved / 168 failed**. The 225 are exactly the MAC
  pipe/accumulator group (pipeline flush depth 3).
- seq 4 on the remaining 168: **0 proved / 168 failed**.
- Remaining 168: `shift_q` 73, `backend_write_*` 48,
  `fe_write_addr` 20, `adp_rdata` 18, adapter control 7,
  `bresp_o[0]`/`rresp_o[0]` 2. These are idle-cycle don't-care
  signals (data/address/resp/shift bits differ when the
  corresponding valid/frame condition is inactive); strict
  matched-signal equivalence for them is not expected to close at
  any unroll depth, and no reachable-state inequivalence is
  claimed from these failures.
- `equiv_induct` seq 4 and seq 8 on the 393: **0 proved / 345**
  attempted in the first batch (seq-1 failure subset), all failed.
  Its weak definition (no divergence after N cycles of equal
  observable points) is noted; it did not help here.

### Blacklist (don't-care cutpoint removal) iteration

Toy-validated semantics: blacklisting a don't-care internal signal
removes it as a cutpoint assumption; downstream cells must then
prove through the actual gold/gate logic, at seq 1 or deeper
unroll. An inequivalent toy still failed at every seq.

- Blacklist v1 (345 seq-1 failures + 603 hard = 948 signals,
  11,834 matched remain), seq 1: **9,251 proved / 2,579 failed /
  4 timeout**. Downstream datapath registers fail at seq 1 in this
  design, as expected; a representative register-bank cell
  (`registers_q[0][0]`) **proved at seq 3/4/6/8** in the blacklist
  design, while the idle don't-care data signal itself failed at
  seq 3/4/6.
- Blacklist v2 (168 seq-3 failures + 603 hard = 771 names;
  `bresp_o[0]`/`rresp_o[0]` port bits are not removed by the
  blacklist mechanism and remain matched, so 12,013 matched
  remain): seq 1: **9,262 proved / 2,751 failed / 0 timeout**. Seq 3 on its 2,751 failures was attempted bounded and did not close: chunked runs timed out (chunk 32 at 180 s, chunk 16 at 120 s, chunk 4 at 45 s; joint SAT construction is superlinear in chunk size), and single-cell runs recorded **0 proved / 17 failed / 16 timeout (25 s budget) of the first 33 attempted** before the sweep was stopped to yield the host. The remaining blacklist-design failures are downstream datapath/host-interface signals whose seq-3 cones are SAT-hard in this tool.

### ABC dsec (inductive sequential CEC, whole design)

`yosys-abc dsec -v -T 3600` on boundary-removed AIGER gold/gate (284 inputs, 114 outputs; miter 25,233 latches, 497,888 nodes): latch correspondence 40.77 s in the prior run / 47.71 s here, fraiging to 306,019 nodes in 269.81 s, K-step 2,293.50 s, then **global conflict limit (5,000,000) exceeded; networks UNDECIDED at 2,622.29 s**. No verdict.

## Results: RTL vs post-PnR netlist (separate gate)

- Gate: `dieA_padband1/final/nl/nce_die_top.nl.v` (49 MB,
  856,681 cells incl. 638,485 decap, 77,332 fill, 52,466 tap,
  1,179 diode, 11,597 delay gates; physical-only cells deleted
  for the formal transform, delay/clock buffers kept as identity
  logic under the formal cell models).
- Boundary enumeration in post-PnR netlist: **134/140** bits found
  by Q name (98 gold-named, 36 alias-named), D traced through
  1–2 buffer stages to the corresponding primary input, CLK traced
  through an 8-stage chain to inverted `clk_i`, no reset/set;
  the other 12,567 flops trace to positive `clk_i`. Flop total
  12,701, identical to synthesis. The 6 missing bits are the same
  unused prot bits.
- `equiv_make` RTL vs post-PnR: **12,782 `$equiv` cells**, same
  matched wire order as synthesis.
- seq 1 on the 12,179 non-hard cells: **11,786 proved / 393 failed**, per-cell results identical to the synthesis-gate seq-1 classification on the same 12,179 cells (0 differing cells).
  Seq 3 on the 393 failures: **225 proved / 168 failed**, per-cell identical to the synthesis gate. The 603 hard MAC cells were not attempted post-PnR.
- Post-PnR equivalence is therefore also **not proven**, and a
  synthesis proof alone would not have proven it.

## Maximal proven subset and exact blocker

Proven (conditional on matched cutpoints, zero-init scope,
boundary lemma): 11,786 cells at seq 1 plus 225 more at seq 3
(synthesis gate), boundary registers 134/140 enumerated in both
synth and post-PnR netlists. Not proven: full RTL-vs-synth
equivalence, RTL-vs-post-PnR equivalence, power-up X-state
equivalence.

Exact blockers, in order:

1. 603 hard MAC datapath cells: SAT cone hardness in
   `equiv_simple` (ezsat) at every tried seq/option/budget.
2. 168 idle don't-care signals: strict signal equivalence is the
   wrong formulation; closure needs don't-care-aware proof
   (blacklist + downstream seq-3-style proof for every downstream
   consumer, including serializer frame-length behaviour and
   resp-bit idle behaviour), or a sequential LEC tool with
   don't-care/X-optimism handling.
3. EQY partition route: host partition segfault, container
   partition workdir vs free disk, `$assume` dropping.
4. ABC `dsec` whole-design: UNDECIDED at 2,622 s, conflict limit exceeded (above).

A licensed sequential LEC tool (commercial equivalence checker
with datapath abstraction, FSM recoding, and don't-care handling)
is the named route if the blacklist/downstream proof and ABC
routes do not close. No design bug is demonstrated by any result
above; equally, no equivalence PASS is claimed.
