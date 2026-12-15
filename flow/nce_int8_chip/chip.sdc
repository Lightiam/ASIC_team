# -----------------------------------------------------------------------------
# Chip-level constraints for nce_int8_chip_top (pad-ring wrapper).
#
# DRAFT / UNVERIFIED: no Chip-flow run has been made with this file.
# The clock now enters through a gpiov2 pad, so the clock port is the
# pad itself (pad_clk); pad insertion delay is inside the IO cell
# liberty and must be picked up by STA from PAD_LIBS once those are
# wired correctly (see docs/fab_ready/PAD_RING_ESD.md, blocker B-1).
# I/O delays below are placeholders carried over from the block-level
# int8.sdc convention (10% of period); a real board/package timing
# budget does not exist yet and must replace them before signoff.
# No false paths; rst pad stays constrained like the block level.
# -----------------------------------------------------------------------------

create_clock -name pad_clk -period 40.0 [get_ports pad_clk]
set_clock_uncertainty 0.25 [get_clocks pad_clk]
set_clock_transition  0.15 [get_clocks pad_clk]

set_input_delay  -clock pad_clk -max 4.0 [all_inputs -no_clocks]
set_output_delay -clock pad_clk -max 4.0 [all_outputs]
set_input_delay  -clock pad_clk -min 0.5 [all_inputs -no_clocks]
set_output_delay -clock pad_clk -min 0.5 [all_outputs]

set_load 0.05 [all_outputs]

set_timing_derate -early 0.95
set_timing_derate -late  1.05
