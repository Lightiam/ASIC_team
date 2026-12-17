# Signoff corner table — standalone int8 die (current: lever P)

Evidence only. No percentages. This is not full signoff and not a
fab-ready claim for the integrated photonic accelerator.

## Current run: lever P (merged PR #36, main 5779ed3)

PnR-only min input delay override 0.5 ns -> -0.3 ns in
`flow/nce_int8/int8_pnr.sdc` for all non-clock inputs. Signoff SDC
(`flow/nce_int8/int8.sdc`) is unchanged at 0.5 ns; signoff STA still
measures against 0.5 ns. RTL unchanged.

| Corner | Setup slack (ns) | Hold slack, worst incl. I/O (ns) |
|---|---:|---:|
| max_ss | +4.6947 | -0.1848 |
| max_tt | not recorded in repo | -0.3700 (worst hold) |
| other corners | not recorded in repo | negative in 6 corners total; per-corner values not recorded in repo |

Other reported gates for this run: slew 0, cap 0, antenna 0/0,
detailed-route violations 0, DRC/LVS/XOR 0, IR drop worst 0.159 mV,
GDS produced. Hold is input-port only; register-to-register is clean.
Power for this run is not recorded in this repository.

Machine-readable form: `scripts/signoff/example_metrics_leverp.json`
(known-failing example; the checklist must FAIL on it: hold, power
missing, pad ring / ESD / seal ring not evidenced).

## Retired figures — do not cite as current

- Iteration N: hold -0.6652 ns max_ss, setup +4.6922 ns max_ss,
  IR 0.161 mV. Superseded by lever P above.
- phasec4: hold -0.085 ns, setup +4.211 ns max_ss, slew 5987.
  Superseded long before lever P; retained only as the signoff-guard
  false-PASS fixture (`example_metrics_phasec4.json`).

## Gap to close

The full per-corner table for lever P (all corners, setup and hold,
worst per corner) is not in this repository. Publishing it from the
run reports — not reconstructing it — is required before any external
timing claim. Until then, quote only the two hold corners and the one
setup corner above, with the PnR-only nature of the lever stated.
