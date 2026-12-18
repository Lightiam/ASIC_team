# Netgen LVS setup for nce_die_chip_top (gate G-02).
# Sources the PDK setup unchanged, then declares the top-level
# pins of identical same-side, same-rail power pads permutable.
# Two clamped pads of the same cell on the same side connect
# between the same per-side rail segment nets and two distinct
# top-level pad ports; swapping the two identical pads is a
# true symmetry, and netgen otherwise reports the arbitrary
# matching order as unmatched pins (run dieA_padring10:
# 21 of 23 unmatched pins were such permutations; the other
# two were the symmetric jtag_tck/jtag_tms loopback, fixed in
# the wrapper RTL instead of permuted here, because signal
# pins must match by name). No other pins are permuted.
# PDK_ROOT is not in the LVS step environment; derive the PDK
# setup path from PAD_CDLS, which the step does export.
set pdk_setup [regsub {libs\.ref/sky130_fd_io/cdl/sky130_ef_io\.cdl$} \
    [lindex $::env(PAD_CDLS) 0] {libs.tech/netgen/sky130A_setup.tcl}]
source $pdk_setup

foreach pair {
    {pad_vccd_south_0 pad_vccd_south_1}
    {pad_vccd_east_0 pad_vccd_east_1}
    {pad_vccd_north_0 pad_vccd_north_1}
    {pad_vccd_west_0 pad_vccd_west_1}
    {pad_vssd_south_0 pad_vssd_south_1}
    {pad_vssd_east_0 pad_vssd_east_1}
    {pad_vssd_north_0 pad_vssd_north_1}
    {pad_vssd_west_0 pad_vssd_west_1}
} {
    lassign $pair pin_a pin_b
    permute "-circuit1 nce_die_chip_top" $pin_a $pin_b
    permute "-circuit2 nce_die_chip_top" $pin_a $pin_b
}
