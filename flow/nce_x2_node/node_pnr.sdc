# Block-level constraints for nce_x2_tfln_node (dual node screening).
# Same convention as flow/nce_int8/int8.sdc: 40 ns clock, I/O delays 10%
# of period, min delay 0.5 ns, no false paths. Placeholder until PHY /
# carrier timing is fixed; never weakened to make a number pass.
create_clock -name clk_i -period 40.0 [get_ports clk_i]
set_clock_uncertainty 0.25 [get_clocks clk_i]
set_clock_transition  0.15 [get_clocks clk_i]
set_input_delay  -clock clk_i -max 4.0 [all_inputs -no_clocks]
set_output_delay -clock clk_i -max 4.0 [all_outputs]
set_input_delay  -clock clk_i -min 0.5 [all_inputs -no_clocks]
set_output_delay -clock clk_i -min 0.5 [all_outputs]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin Y [all_inputs -no_clocks]
set_load 0.05 [all_outputs]
set_timing_derate -early 0.95
set_timing_derate -late  1.05

# PNR-only, same levers as int8 flow: max_transition repair target and
# min input-delay tightening. Signoff SDC above is unchanged.
set_max_transition 1.0 [current_design]
set_input_delay -clock clk_i -min -1.1 [all_inputs -no_clocks]
