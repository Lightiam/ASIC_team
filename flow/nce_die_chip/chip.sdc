# ----------------------------------------------------------------------------
# Chip-level constraints for nce_die_chip_top (Die A pad-ring wrapper).
#
# Signoff SDC. The clock is defined on the clock pad's core-side
# output pin (u_pad_clk/IN, the clk_i net), NOT on the pad_clk port:
# the pad cell is a blackbox with no liberty timing arc in this flow,
# so a clock defined on the port does not propagate to the core
# (run dieA_padring7: CTS found 0 clock nets, post-route STA had no
# reg-to-reg paths). Pad insertion delay is therefore EXCLUDED from
# every number produced with this SDC and must be added from the
# selected pad library before any signoff claim.
# I/O delays are placeholders carried from the block-level die.sdc
# convention (max 4.0 ns, min 0.5 ns on a 40 ns clock), applied at
# the pad ports; no package or board timing budget exists yet.
# They are not weakened relative to die.sdc. No false paths; the
# reset pad stays constrained like the block level.
# ----------------------------------------------------------------------------

create_clock -name clk_i -period 40.0 [get_pins u_pad_clk/IN]
set_clock_uncertainty 0.25 [get_clocks clk_i]
set_clock_transition  0.15 [get_clocks clk_i]

# Explicit list: OpenSTA SDC has no remove_from_collection, and
# pad_clk must not carry an input delay against its own clock.
set io_inputs [get_ports {pad_rst_n pad_role_host pad_link_rx \
    pad_test_mode pad_scan_en pad_scan_in \
    pad_jtag_tck pad_jtag_tms pad_jtag_tdi}]
set_input_delay  -clock clk_i -max 4.0 $io_inputs
set_output_delay -clock clk_i -max 4.0 [all_outputs]
set_input_delay  -clock clk_i -min 0.5 $io_inputs
set_output_delay -clock clk_i -min 0.5 [all_outputs]

set_load 0.05 [all_outputs]

set_timing_derate -early 0.95
set_timing_derate -late  1.05
