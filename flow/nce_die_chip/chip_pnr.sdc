# ----------------------------------------------------------------------------
# PnR constraints for nce_die_chip_top: chip.sdc plus two labelled
# PnR-only tightening levers, copied from the proven dieA_padband1
# flow (die_pnr.sdc). Signoff chip.sdc is unchanged and not weakened;
# signoff STA still measures against min input delay 0.5 ns.
# Clock root is u_pad_clk/IN for the reason given in chip.sdc
# (blackbox pad, no liberty arc; pad delay excluded).
#   - set_max_transition 1.0: repair target vs the liberty limit.
#   - min input delay -1.1 ns: hold-repair pressure on input paths,
#     1.6 ns stricter than signoff. The falling-edge boundary
#     registers in the RTL are the structural hold fix; this override
#     is repair pressure only and must be reported beside any number
#     it improves.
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

set_max_transition 1.0 [current_design]
set_input_delay -clock clk_i -min -1.1 $io_inputs
