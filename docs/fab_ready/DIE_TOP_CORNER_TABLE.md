# Corner table — product die top (nce_die_top, core only)

Evidence only. No percentages. This is core-only hardening of the
identical die instantiated twice for the dual-node product (role strap
selects host/target). It is not a fab-ready claim for the integrated
photonic product: no pad ring/ESD/seal band, no DFT, no PHY/SerDes
selected, no photonic measurement, no packaging or ball map.

## Current run: dieA_core2 (full flow, 2026-12-17)

Flow: LibreLane 3.0.17, `flow/nce_die/config.json`, sky130A /
sky130_fd_sc_hd, 40 ns clock. Flow exited 0, all checkers clear.
Equivalence check was skipped by its gating variable — not proven.

Structural fix in this commit: the DMA response inputs
(`mem_rsp_valid_i`, `mem_rsp_rdata_i`, `mem_rsp_error_i`) are
boundary-registered together on the falling clock edge in
`rtl/top/nce_die_top.sv`, same contract as the AXI payload inputs:
response stable by the falling edge of the response cycle, clk_i duty
cycle near 50%, no cycle of latency added. Signoff SDC
(`flow/nce_die/die.sdc`) unchanged: min input delay 0.5 ns, I/O max
4.0 ns, no false paths. PnR SDC (`flow/nce_die/die_pnr.sdc`) keeps
the PnR-only overrides, labelled in file: max_transition 1.0 and min
input-delay -1.1 ns (tightening only; signoff STA still measures
against 0.5 ns). Both SDCs are a placeholder contract until
PHY/carrier timing is fixed.

Post-route STA, worst slack per corner, all 9 corners:

| Corner | Setup slack (ns) | Setup vio | Hold slack (ns) | Hold vio | Slew vio | Cap vio |
|---|---:|---:|---:|---:|---:|---:|
| nom_tt_025C_1v80 | +15.8808 | 0 | +0.3072 | 0 | 0 | 0 |
| nom_ss_100C_1v60 | +4.5998 | 0 | +0.8626 | 0 | 0 | 0 |
| nom_ff_n40C_1v95 | +16.7362 | 0 | +0.0900 | 0 | 0 | 0 |
| min_tt_025C_1v80 | +15.9777 | 0 | +0.2983 | 0 | 0 | 0 |
| min_ss_100C_1v60 | +5.0020 | 0 | +0.8476 | 0 | 0 | 0 |
| min_ff_n40C_1v95 | +16.6486 | 0 | +0.0939 | 0 | 0 | 0 |
| max_tt_025C_1v80 | +15.7874 | 0 | +0.3146 | 0 | 0 | 0 |
| max_ss_100C_1v60 | +4.1955 (worst setup) | 0 | +0.8749 | 0 | 0 | 0 |
| max_ff_n40C_1v95 | +16.8380 | 0 | +0.0897 (worst hold) | 0 | 0 | 0 |

Hold is positive at every corner, 0 violations, but thin (~90 ps) in
the ff corners — no margin claim beyond the numbers. Setup closes at
every corner; worst setup is max_ss.

Other gates for this run: slew 0, cap 0, fanout 0 in all corners,
antenna violating nets/pins 0, detailed-route DRC errors 0, Magic
DRC 0, KLayout DRC 0, illegal overlap 0, XOR differences 0, LVS
error/device/net/pin diffs 0. Antenna-properties step warned on
6 input pins without gate info and 2 output pins without diffusion
info (pad/ESD gate still open). Floating nets 2, critical
disconnected pins 0.

Die 2.413 x 2.424 mm (5.851 mm2), utilization 20.81%, 171,693
stdcells, 12,701 sequential cells. GDS produced (243 MB, sha256
a0899fdb150e03c23ac22bd497f92f665ad9333f57126acf9d02465b70a09095);
run artifacts stay in the ignored `flow/nce_die/runs/` tree, not in
this repository.

IR (nom_tt): VPWR worst drop 35.08 mV, VGND worst drop 32.37 mV.
STA power 206.57 mW total for this core top (not product power; the
IR analysis stated 0.142 W — both reported as-is, not reconciled).
Power limit not set.

Simulation: two-instance product die top PASS 81 checks, 0 errors
(ideal link loopback; digital framing only, no bandwidth claim).

Machine-readable form: `scripts/signoff/example_metrics_diea_core2.json`
(overall still FAIL: pad ring / ESD / seal ring not evidenced,
power limit not set).

## Retired figures — do not cite as current

- dieA_core1 (full flow, same config, before the mem_rsp fix): hold
  worst -0.3188 ns max_tt, 136 hold violations, all on
  `mem_rsp_rdata_i` input paths, reg-to-reg clean; setup +4.936 ns
  max_ss; slew/cap/antenna/DRT/DRC/LVS/XOR 0. Superseded by
  dieA_core2 above.
