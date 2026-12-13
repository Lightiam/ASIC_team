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
