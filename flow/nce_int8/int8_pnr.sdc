# -----------------------------------------------------------------------------
# Block-level constraints for nce_axi_int8_top.
#
# Modelled on flow/nce_core_cluster/cluster.sdc. This top is a block, not a
# chip: a future padframe wrapper (Phase B) supplies pads, clock generation
# and reset conditioning. Inputs are therefore constrained as driven by
# same-die registers / a same-die AXI interconnect, outputs as captured by
# same-die registers.
#
# No false paths. In particular the async reset rst_ni and any CSR-derived
# soft-reset paths stay fully constrained; hiding recovery checks would make
# the report green without making the silicon better.
#
# Clock: 40.0 ns (25 MHz) starting point, matching CLOCK_PERIOD in
# config.json. The Tiny Tapeout sibling needed 35 ns on sky130_fd_sc_hd;
# this top is larger (FP32 accumulators, flop-mapped 16x256b register
# banks), so 40 ns is the honest first target. Tighten only from STA.
# -----------------------------------------------------------------------------

create_clock -name clk_i -period 40.0 [get_ports clk_i]
set_clock_uncertainty 0.25 [get_clocks clk_i]
set_clock_transition  0.15 [get_clocks clk_i]

# I/O delays: 10% of period (4.0 ns) each end, same convention as
# cluster.sdc. Covers flop clock-to-Q at ss corner plus routing.
set clk_in_delay   4.0
set clk_out_delay  4.0

set_input_delay  -clock clk_i -max $clk_in_delay  [all_inputs -no_clocks]
set_output_delay -clock clk_i -max $clk_out_delay [all_outputs]

# Minimum delays drive hold checks; smaller is more conservative.
set_input_delay  -clock clk_i -min 0.5 [all_inputs -no_clocks]
set_output_delay -clock clk_i -min 0.5 [all_outputs]

set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin Y \
    [all_inputs -no_clocks]
set_load 0.05 [all_outputs]

set_timing_derate -early 0.95
set_timing_derate -late  1.05

# PNR-only max_transition design rule (Dec 14 2026 slew path, Iter E).
# Signoff SDC (int8.sdc) is unchanged and not weakened; this file is
# int8.sdc plus the line below, tightening only the PNR repair target
# vs the liberty limit (~1.5 ns). Milder than the full PDK design
# rules tried and reverted in config //holdslew (0.75 ns + cap/fanout:
# slew 1162 but setup -1.874). Screening (LibreLane 3.0.17, Mac,
# to OpenROAD.STAPostPNR, tag slewE_mt10) vs reset1 baseline:
# setup max_ss +4.444 -> +5.878 ns, slew max_ss 4252 -> 508,
# cap 288 -> 59, antenna 3/3 -> 2/2, power 26.64 mW, DRT 0.
# Full signoff NOT claimed: slew/cap/hold violations remain.
set_max_transition 1.0 [current_design]

# PNR-only min input-delay tightening (hold lever, Dec 16 2026).
# Signoff SDC (int8.sdc) is unchanged: min input delay stays 0.5 ns
# there, so signoff STA still measures against 0.5 ns. This later
# PnR-only override replaces the 0.5 ns min input delay above with
# -1.1 ns for every non-clock input (rst_ni included: its removal
# check is the worst baseline hold path, -0.665 ns max_ss, with
# reg-to-reg hold clean). PnR hold repair therefore targets a
# requirement 1.6 ns stricter than signoff on input-port paths.
# Lever history: -0.3 ns (lever P) hold -0.3700 ns max_tt /
# -0.1848 ns max_ss; -1.1 ns (lever Q, full flow 2026-12-16)
# hold -0.3506 ns max_tt / -0.1467 ns max_ss, setup +4.7293 ns
# max_ss, slew/cap/antenna/DRT 0. Hold still negative in
# 6 corners, input-port only: NOT full signoff.
# Max input delay (4.0 ns) and output delays are untouched.
set_input_delay -clock clk_i -min -1.1 [all_inputs -no_clocks]

# Lever R (2026-12-16): structural boundary registering in the RTL
# (falling-edge AXI payload registers) closed hold with this PnR
# override kept: hold worst +0.0873 ns nom_ff, 0 violations all
# 9 corners, setup +6.3100 ns max_ss, slew/cap/antenna/DRT 0,
# full flow DRC/LVS/XOR 0. Signoff SDC still unchanged at 0.5 ns.
# Standalone-top timing gates proven; integrated product not
# fab-ready.
