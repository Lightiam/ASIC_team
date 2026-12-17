# Signoff corner table — standalone int8 die (current: lever Q)

Evidence only. No percentages. This is not full signoff and not a
fab-ready claim for the integrated photonic accelerator.

## Current run: lever Q (full flow, 2026-12-16)

PnR-only min input delay override 0.5 ns -> -1.1 ns in
`flow/nce_int8/int8_pnr.sdc` for all non-clock inputs. Signoff SDC
(`flow/nce_int8/int8.sdc`) is unchanged at 0.5 ns; signoff STA still
measures against 0.5 ns. RTL unchanged. One variable changed from
lever P (-0.3 ns). Post-route STA, worst slack per corner, all
9 corners from the run metrics:

| Corner | Setup slack (ns) | Hold slack worst incl. I/O (ns) | Hold violations | Reg-to-reg hold slack (ns) |
|---|---:|---:|---:|---:|
| max_ss_100C_1v60 | +4.7293 | -0.1467 | 41 | +0.8564 |
| max_tt_025C_1v80 | +23.0455 | -0.3506 (worst hold) | 88 | +0.2940 |
| max_ff_n40C_1v95 | +29.3155 | -0.2329 | 90 | +0.0731 |
| nom_ss_100C_1v60 | +4.9776 | +0.1350 | 0 | +0.8499 |
| nom_tt_025C_1v80 | +23.2547 | -0.1560 | 80 | +0.3034 |
| nom_ff_n40C_1v95 | +29.5896 | -0.0867 | 73 | +0.0772 |
| min_ss_100C_1v60 | +5.2379 | +0.3609 | 0 | +0.8436 |
| min_tt_025C_1v80 | +23.4497 | -0.0048 | 3 | +0.2986 |
| min_ff_n40C_1v95 | +29.8141 | +0.0280 | 0 | +0.0830 |

Hold is negative in 6 of 9 corners, input-port only;
register-to-register hold is clean at every corner (0 violations).
Setup closes at every corner; worst setup is max_ss.

Other gates for this run: slew 0, cap 0, antenna 0/0,
detailed-route violations 0, Magic DRC clear, KLayout DRC
clear, XOR clear, LVS clear (circuits match uniquely),
IR drop worst 0.160 mV,
power 26.43 mW, GDS produced.

Machine-readable form: `scripts/signoff/example_metrics_leverq.json`
(known-failing example; the checklist must FAIL on it: hold,
pad ring / ESD / seal ring not evidenced).

Diminishing return: moving the PnR-only override from -0.3 ns to
-1.1 ns improved worst hold by only 0.0194 ns (max_tt) and
0.0381 ns (max_ss). Further tightening of this lever alone is
unlikely to close hold; the remaining gap is structural
(input-port timing model vs internal clock insertion), to be
closed by wrapper integration constraints or boundary
registering, or dispositioned by a signed waiver. No waiver is
approved.

## Retired figures — do not cite as current

- Lever P (merged PR #36, main 5779ed3): PnR-only min input
  delay -0.3 ns; hold -0.3700 ns max_tt, -0.1848 ns max_ss,
  negative in 6 corners, 415 hold violations; setup
  +4.6947 ns max_ss; slew/cap/antenna/DRT/DRC/LVS/XOR 0;
  IR 0.159 mV. Superseded by lever Q above.
  Machine-readable: `scripts/signoff/example_metrics_leverp.json`.
- Iteration N: hold -0.6652 ns max_ss, setup +4.6922 ns max_ss,
  IR 0.161 mV. Superseded by lever P, then lever Q.
- phasec4: hold -0.085 ns, setup +4.211 ns max_ss, slew 5987.
  Superseded long before lever P; retained only as the signoff-guard
  false-PASS fixture (`example_metrics_phasec4.json`).
