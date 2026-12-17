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
# -1.1 ns for every non-clock input (rst_ni included; lever P used
# -0.3 ns, lever Q tightens one further 0.8 ns step). PnR hold
# repair therefore targets a requirement 1.6 ns stricter than
# signoff on input-port paths. Q evidence (screening to
# OpenROAD.STAPostPNR, then resumed full flow, tag
# holdQ_mindelay11): hold WS improves every corner vs P, worst
# -0.370 -> -0.351 ns max_tt, -0.185 -> -0.147 ns max_ss, hold
# violations 415 -> 375, setup +4.729 ns max_ss, slew/cap/
# antenna/DRT/Magic+KLayout DRC/LVS/XOR 0, IR drop 0.160 mV,
# GDS produced. Lever is saturating (+4 timing-repair buffers
# vs P); hold remains negative in 6 corners, input-port only,
# reg-to-reg clean. Full signoff NOT claimed.
# Max input delay (4.0 ns) and output delays are untouched.
set_input_delay -clock clk_i -min -1.1 [all_inputs -no_clocks]
