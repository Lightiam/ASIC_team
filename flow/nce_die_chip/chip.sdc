# ----------------------------------------------------------------------------
# Chip-level constraints for nce_die_chip_top (Die A pad-ring wrapper).
#
# Signoff SDC. The clock is defined on the pad_clk PORT and
# propagates through the pad cell's liberty timing arc to the
# core (dieA_padring16 candidate, NOT yet rerun): EXTRA_LIBS
# in the generated config loads the arc stub in pad_arc/
# (the PDK's own PAD->IN NLDM blocks, copied verbatim; the
# PDK liberty names a _wrapped cell this design does not
# instantiate), so the pad is no longer a blackbox to signoff
# STA and pad insertion delay is INCLUDED in numbers produced
# with this SDC. The stub mechanism is proven at mini-design
# level (OpenSTA, 2026-12-31: port clock propagates, 1.30 ns
# pad delay at tt, identical to the PDK wrapped liberty).
# History: up to padring15 the flow loaded no
# pad liberty, so the clock had to be defined at u_pad_clk/IN
# and pad delay was excluded (run dieA_padring7: a port clock
# without the arc did not propagate; CTS found 0 clock nets).
# The PnR SDC keeps the proven IN-pin root for CTS. Only the
# tt pad arc exists at this design's voltages in this PDK
# version, so the tt pad arc is used at every corner -- a
# stated approximation. No timing number from this SDC is a
# claim until a padring16 signoff STA run shows propagated
# reg-to-reg paths with the pad arc in the path.
# I/O delays are placeholders carried from the block-level die.sdc
# convention (max 4.0 ns, min 0.5 ns on a 40 ns clock), applied at
# the pad ports; no package or board timing budget exists yet.
# They are not weakened relative to die.sdc. No false paths; the
# reset pad stays constrained like the block level.
# ----------------------------------------------------------------------------

create_clock -name clk_i -period 40.0 [get_ports pad_clk]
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
