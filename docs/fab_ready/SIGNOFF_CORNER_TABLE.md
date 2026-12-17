# Signoff corner table — standalone int8 die (current: boundary registering, lever R)

Evidence only. No percentages. Hold/setup/slew/cap/antenna/DRC/LVS
for this standalone digital top are proven below; this is not a
fab-ready claim for the integrated photonic accelerator (no pad
ring/ESD/seal ring proof, no PHY/driver selected, no photonic
measurement, no packaging partner/quote, DFT not started).

## Current run: holdR_bndreg (full flow, 2026-12-16)

Structural fix: AXI payload inputs (AWADDR/AWPROT, WDATA/WSTRB,
ARADDR/ARPROT) are boundary-registered on the falling clock edge in
`rtl/top/nce_axi_int8_top.sv`; VALID/READY stay direct rising-edge
signals, no handshake cycle added, payload must be stable by the
falling edge, clk_i duty cycle near 50%. Signoff SDC
(`flow/nce_int8/int8.sdc`) unchanged: min input delay 0.5 ns.
PnR SDC keeps the lever-Q PnR-only min input-delay override
(-1.1 ns, tightening only). Post-route STA, worst slack per corner,
all 9 corners from the run metrics:

| Corner | Setup slack (ns) | Hold slack worst incl. I/O (ns) | Hold violations | Reg-to-reg hold slack (ns) |
|---|---:|---:|---:|---:|
| max_ss_100C_1v60 | +6.3100 | +0.8606 | 0 | +0.8606 |
| max_tt_025C_1v80 | +17.1467 | +0.3186 | 0 | +0.3186 |
| max_ff_n40C_1v95 | +16.8999 | +0.0885 | 0 | +0.0885 |
| nom_ss_100C_1v60 | +6.6482 | +0.8481 | 0 | +0.8481 |
| nom_tt_025C_1v80 | +16.9703 | +0.3162 | 0 | +0.3162 |
| nom_ff_n40C_1v95 | +16.7441 | +0.0873 (worst hold) | 0 | +0.0873 |
| min_ss_100C_1v60 | +7.0141 | +0.8340 | 0 | +0.8340 |
| min_tt_025C_1v80 | +16.8753 | +0.3079 | 0 | +0.3079 |
| min_ff_n40C_1v95 | +16.6515 | +0.0928 | 0 | +0.0928 |

Hold is positive at every corner, 0 violations (was 375 at lever Q,
negative in 6 of 9 corners, input-port only). Setup closes at every
corner; worst setup is max_ss. Setup slack at tt/ff corners is now
bounded by the half-cycle boundary-to-frontend paths (~17 ns),
still large against the 40 ns period.

Other gates for this run: slew 0, cap 0, fanout 0, antenna 0/0,
detailed-route violations 0, Magic DRC 0, KLayout DRC 0, XOR 0,
LVS error 0, IR drop worst 0.228 mV, power 26.81 mW, GDS produced
(224 MB, sha256
20f24c23d8c4657646ae4b5e3aa45741f26b8bef7cecbc9e9e920d340a933bc8).
Hold buffers 9977 (was 14832 at lever Q).
Simulation: AXI top 66 checks PASS, frontend 1006 transactions
PASS, CSR backend 48 checks PASS (testbench drives payload after
the rising edge, matching the boundary-register contract).

Machine-readable form: `scripts/signoff/example_metrics_leverr.json`
(overall still FAIL: pad ring / ESD / seal ring not evidenced,
power limit not set).

## Retired figures — do not cite as current

- Lever Q (full flow 2026-12-16): PnR-only min input delay -1.1 ns,
  RTL unchanged; hold -0.3506 ns max_tt, -0.1467 ns max_ss,
  negative in 6 corners, 375 hold violations, input-port only;
  setup +4.7293 ns max_ss; slew/cap/antenna/DRT/DRC/LVS/XOR 0;
  IR 0.160 mV. Superseded by boundary registering above.
  Machine-readable: `scripts/signoff/example_metrics_leverq.json`.
- Lever P (merged PR #36, main 5779ed3): PnR-only min input
  delay -0.3 ns; hold -0.3700 ns max_tt, -0.1848 ns max_ss,
  negative in 6 corners, 415 hold violations; setup
  +4.6947 ns max_ss. Superseded by lever Q, then lever R.
  Machine-readable: `scripts/signoff/example_metrics_leverp.json`.
- Iteration N: hold -0.6652 ns max_ss, setup +4.6922 ns max_ss,
  IR 0.161 mV. Superseded.
- phasec4: hold -0.085 ns, setup +4.211 ns max_ss, slew 5987.
  Superseded long before lever P; retained only as the signoff-guard
  false-PASS fixture (`example_metrics_phasec4.json`).
