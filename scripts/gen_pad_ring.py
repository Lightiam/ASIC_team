#!/usr/bin/env python3
"""Generate the SKY130 pad-ring wrapper for the standalone int8 die.

Source of truth for the pad list is the port list of nce_axi_int8_top
(rtl/top/nce_axi_int8_top.sv on main). Every core port bit gets exactly
one sky130_ef_io__gpiov2_pad_wrapped cell; power/ground use the clamped
ef_io pads; corners use sky130_ef_io__corner_pad.

Outputs (repo-relative):
  rtl/top/nce_int8_chip_top.sv
  flow/nce_int8_chip/config.json
  flow/nce_int8_chip/pin_list.csv

This is a *design* artefact for gap G-02 of FAB_READY_PROGRAMME.md.
It does not make the standalone die, let alone the full photonic
product, fab-ready: no pad-ring hardening run, DRC/LVS with the ring,
ESD/latch-up check, seal ring, or shuttle precheck has been run yet.
See docs/fab_ready/PAD_RING_ESD.md for blockers and the reduced-pin
alternative (154 signal pads is pad-limited and probably wrong for a
shuttle; it is generated here so the cost is explicit, not hidden).
"""
import csv
import io
import json
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")

# (core signal, width, direction) in nce_axi_int8_top port order.
# direction is from the core's point of view.
SIGNALS = [
    ("clk_i", 1, "in"),
    ("rst_ni", 1, "in"),
    ("s_axi_awaddr_i", 32, "in"),
    ("s_axi_awprot_i", 3, "in"),
    ("s_axi_awvalid_i", 1, "in"),
    ("s_axi_awready_o", 1, "out"),
    ("s_axi_wdata_i", 32, "in"),
    ("s_axi_wstrb_i", 4, "in"),
    ("s_axi_wvalid_i", 1, "in"),
    ("s_axi_wready_o", 1, "out"),
    ("s_axi_bresp_o", 2, "out"),
    ("s_axi_bvalid_o", 1, "out"),
    ("s_axi_bready_i", 1, "in"),
    ("s_axi_araddr_i", 32, "in"),
    ("s_axi_arprot_i", 3, "in"),
    ("s_axi_arvalid_i", 1, "in"),
    ("s_axi_arready_o", 1, "out"),
    ("s_axi_rdata_o", 32, "out"),
    ("s_axi_rresp_o", 2, "out"),
    ("s_axi_rvalid_o", 1, "out"),
    ("s_axi_rready_i", 1, "in"),
]

# Channel-grouped side assignment so each AXI channel stays on one edge
# (shorter package escape, no channel split across a corner).
#   south: clk/rst + AW      east: W
#   north: B + AR            west: R
SIDE_OF = {
    "clk_i": "south", "rst_ni": "south",
    "s_axi_awaddr_i": "south", "s_axi_awprot_i": "south",
    "s_axi_awvalid_i": "south", "s_axi_awready_o": "south",
    "s_axi_wdata_i": "east", "s_axi_wstrb_i": "east",
    "s_axi_wvalid_i": "east", "s_axi_wready_o": "east",
    "s_axi_bresp_o": "north", "s_axi_bvalid_o": "north",
    "s_axi_bready_i": "north",
    "s_axi_araddr_i": "north", "s_axi_arprot_i": "north",
    "s_axi_arvalid_i": "north", "s_axi_arready_o": "north",
    "s_axi_rdata_o": "west", "s_axi_rresp_o": "west",
    "s_axi_rvalid_o": "west", "s_axi_rready_i": "west",
}

# Power pads per side: 2x each rail. Clamped variants carry the ESD
# clamp between the rail pair; unclamped variants must not be used.
# VCCD/VSSD = 1.8 V core, VDDIO/VSSIO = 3.3 V IO/ESD ring.
POWER_PER_SIDE = [
    ("vccd", "sky130_ef_io__vccd_lvc_clamped_pad", "VCCD_PAD"),
    ("vssd", "sky130_ef_io__vssd_lvc_clamped_pad", "VSSD_PAD"),
    ("vddio", "sky130_ef_io__vddio_hvc_clamped_pad", "VDDIO_PAD"),
    ("vssio", "sky130_ef_io__vssio_hvc_clamped_pad", "VSSIO_PAD"),
]
POWER_REPEATS = 2
SIDES = ["south", "east", "north", "west"]

GPIO_CELL = "sky130_ef_io__gpiov2_pad_wrapped"
CORNER_CELL = "sky130_ef_io__corner_pad"

# Ring-internal rails: connected pad-to-pad by abutment in layout
# (OpenROAD connect_by_abutment), modelled here as common wires.
# VDDA/VSSA: no analog domain on this die. They are still ring rails
# and must not float; the package must tie VDDA->VDDIO, VSSA->VSSIO
# (open decision, see PAD_RING_ESD.md blocker B-3).
RING_RAILS = ["AMUXBUS_A", "AMUXBUS_B", "VDDA", "VSSA", "VSWITCH",
              "VDDIO_Q", "VCCHIB", "VDDIO", "VCCD", "VSSIO", "VSSD",
              "VSSIO_Q"]


def pad_bits():
    """Yield (core_net_expr, pad_port_name, inst_name, direction, side)."""
    for name, width, direction in SIGNALS:
        base = name[:-2] if name.endswith(("_i","_o")) else name  # rst_ni stays rst_n after [:-1] below
        base = base[:-1] if name == "rst_ni" else base
        if width == 1:
            yield name, f"pad_{base}", f"u_pad_{base}", direction, SIDE_OF[name]
        else:
            for bit in range(width):
                yield (f"{name}[{bit}]", f"pad_{base}_{bit}",
                       f"u_pad_{base}_{bit}", direction, SIDE_OF[name])


def power_pads():
    """Yield (inst_name, cell, pad_port_name, side)."""
    for side in SIDES:
        for rail, cell, port in POWER_PER_SIDE:
            for i in range(POWER_REPEATS):
                yield (f"u_pad_{rail}_{side}_{i}", cell,
                       f"pad_{rail}_{side}_{i}", side)


def interleave_power(signal_insts, power_insts):
    """Spread power pads evenly through a side's signal pads so ESD
    clamp / supply-rail impedance is uniform along the edge."""
    if not power_insts:
        return signal_insts
    step = max(1, len(signal_insts) // len(power_insts))
    out, p = [], 0
    for i, inst in enumerate(signal_insts):
        if p < len(power_insts) and i > 0 and i % step == 0:
            out.append(power_insts[p]); p += 1
        out.append(inst)
    out.extend(power_insts[p:])
    return out


def gen_rtl():
    bits = list(pad_bits())
    powers = list(power_pads())
    lines = []
    a = lines.append
    a("// " + "-" * 75)
    a("// nce_int8_chip_top -- SKY130 pad-ring wrapper for nce_axi_int8_top.")
    a("// GENERATED by scripts/gen_pad_ring.py -- do not hand-edit; edit the")
    a("// generator's pad table and re-run it.")
    a("//")
    a(f"// {len(bits)} signal pads (sky130_ef_io__gpiov2_pad_wrapped,")
    a("// 80 x 210.965 um) + "
      f"{len(powers)} clamped power pads (75 x 197.965 um)")
    a("// + 4 corner pads (200 x 204 um). Pad-limited die: 4.28 mm square")
    a("// before seal-ring/edge spacing, vs the 5.448 mm^2 core-only die.")
    a("// See docs/fab_ready/PAD_RING_ESD.md before using this for a shuttle:")
    a("// the full-AXI pad-out is the explicit-cost baseline, not a")
    a("// recommendation. NOT fab-ready; no ring DRC/LVS/ESD run yet (G-02).")
    a("// " + "-" * 75)
    a("")
    a("`timescale 1ns/1ps")
    a("`default_nettype none")
    a("")
    a("module nce_int8_chip_top (")
    ports = [f"    inout  wire {port}" for _, port, _, _, _ in bits]
    ports += [f"    inout  wire {port}" for _, _, port, _ in powers]
    a(",\n".join(ports))
    a(");")
    a("")
    a("    // Ring-internal supply/ESD rails (abutment-connected in layout).")
    for rail in RING_RAILS:
        a(f"    wire {rail.lower()};")
    a("")
    a("    // Core-side nets.")
    for name, width, _ in SIGNALS:
        if width == 1:
            a(f"    wire {name};")
        else:
            a(f"    wire [{width-1}:0] {name};")
    a("")
    a("    // Tie-offs for pad configuration. Input pads: DM=001 (input")
    a("    // only), OE_N=1, INP_DIS=0. Output pads: DM=110 (strong")
    a("    // push-pull), OE_N=0, INP_DIS=1. ENABLE_* held on; analog")
    a("    // path off; no hold/override. Values follow the gpiov2 user")
    a("    // guide modes; they still need confirmation against the")
    a("    // shuttle/foundry padframe rules (blocker B-2).")
    a("    wire tie_hi = 1'b1;")
    a("    wire tie_lo = 1'b0;")
    a("")
    rails = ", ".join(f".{r}({r.lower()})" for r in RING_RAILS)
    for core_net, port, inst, direction, side in bits:
        a(f"    // {side}: {core_net} ({direction})")
        a(f"    {GPIO_CELL} {inst} (")
        a(f"        .PAD({port}),")
        if direction == "in":
            a(f"        .IN({core_net}), .IN_H(), .OUT(tie_lo),")
            a("        .OE_N(tie_hi), .INP_DIS(tie_lo), .DM(3'b001),")
        else:
            a(f"        .IN(), .IN_H(), .OUT({core_net}),")
            a("        .OE_N(tie_lo), .INP_DIS(tie_hi), .DM(3'b110),")
        a("        .HLD_H_N(tie_hi), .HLD_OVR(tie_lo),")
        a("        .ENABLE_H(tie_hi), .ENABLE_INP_H(tie_hi),")
        a("        .ENABLE_VDDA_H(tie_hi), .ENABLE_VSWITCH_H(tie_hi),")
        a("        .ENABLE_VDDIO(tie_hi), .IB_MODE_SEL(tie_lo),")
        a("        .VTRIP_SEL(tie_lo), .SLOW(tie_lo),")
        a("        .ANALOG_EN(tie_lo), .ANALOG_SEL(tie_lo),")
        a("        .ANALOG_POL(tie_lo),")
        a("        .PAD_A_NOESD_H(), .PAD_A_ESD_0_H(), .PAD_A_ESD_1_H(),")
        a("        .TIE_HI_ESD(), .TIE_LO_ESD(),")
        a(f"        {rails}")
        a("    );")
    a("")
    port_of_cell = {cell: port for _, cell, port in POWER_PER_SIDE}
    for inst, cell, port, side in powers:
        a(f"    // {side}: power")
        a(f"    {cell} {inst} (")
        a(f"        .{port_of_cell[cell]}({port}),")
        a(f"        {rails}")
        a("    );")
    a("")
    for corner in ["sw", "se", "ne", "nw"]:
        a(f"    {CORNER_CELL} u_pad_corner_{corner} ({rails});")
    a("")
    a("    nce_axi_int8_top u_core (")
    conns = [f"        .{name}({name})" for name, _, _ in SIGNALS]
    a(",\n".join(conns))
    a("    );")
    a("")
    a("endmodule")
    a("")
    a("`default_nettype wire")
    a("")
    return "\n".join(lines), bits, powers


def side_lists(bits, powers):
    lists = {}
    for side in SIDES:
        sig = [inst for _, _, inst, _, s in bits if s == side]
        pwr = [inst for inst, _, _, s in powers if s == side]
        lists[side] = interleave_power(sig, pwr)
    return lists


def gen_config(lists):
    # Die sizing: widest side sets the square. Signal pad 80 um,
    # power pad 75 um, corner 200 um at each end of every side.
    widths = {}
    for side, insts in lists.items():
        w = 2 * 200.0
        for inst in insts:
            w += 75.0 if any(r in inst for r, _, _ in POWER_PER_SIDE) else 80.0
        widths[side] = w
    side_um = max(widths.values())
    edge = 60.0  # PAD_EDGE_SPACING placeholder for seal ring; B-4
    die = side_um + 2 * edge
    core_lo = edge + 211.0  # pad height (gpiov2 wrapped) + edge
    core_hi = die - core_lo
    cfg = {
        "//": ("LibreLane Chip-flow padframe for nce_int8_chip_top "
               "(G-02 baseline). GENERATED by scripts/gen_pad_ring.py. "
               "NOT run: sky130A PDK config supplies no PAD_* defaults "
               "and no KLAYOUT_SEALRING_SCRIPT, so every PAD_* value "
               "below is design-supplied and unverified until a Chip "
               "run + DRC/LVS with the ring passes. See "
               "docs/fab_ready/PAD_RING_ESD.md."),
        "meta": {"version": 2, "flow": "Chip"},
        "DESIGN_NAME": "nce_int8_chip_top",
        "PDK": "sky130A",
        "STD_CELL_LIBRARY": "sky130_fd_sc_hd",
        "CLOCK_PERIOD": 40.0,
        "CLOCK_PORT": "pad_clk",
        "VERILOG_FILES": [
            "dir::../../rtl/bus/nce_axi4lite_frontend.sv",
            "dir::../../rtl/bus/nce_axi_csr_backend.sv",
            "dir::../../rtl/control/nce_int8_command_decoder.sv",
            "dir::../../rtl/core/nce_fp32_accumulator.sv",
            "dir::../../rtl/core/nce_fp32_add.sv",
            "dir::../../rtl/core/nce_fp32_add_special.sv",
            "dir::../../rtl/core/nce_fp32_addsub_raw.sv",
            "dir::../../rtl/core/nce_fp32_align.sv",
            "dir::../../rtl/core/nce_fp32_decode.sv",
            "dir::../../rtl/core/nce_fp32_normalize.sv",
            "dir::../../rtl/core/nce_fp32_round_pack.sv",
            "dir::../../rtl/core/nce_int18_to_fp32.sv",
            "dir::../../rtl/core/nce_int8_command_core.sv",
            "dir::../../rtl/core/nce_int8_dot4.sv",
            "dir::../../rtl/core/nce_int8_mac_lane.sv",
            "dir::../../rtl/core/nce_int8_register_mac_core.sv",
            "dir::../../rtl/core/nce_int8_simd8_mac.sv",
            "dir::../../rtl/memory/nce_regfile_16x256.sv",
            "dir::../../rtl/memory/nce_register_banks.sv",
            "dir::../../rtl/top/nce_axi_int8_top.sv",
            "dir::../../rtl/top/nce_int8_chip_top.sv",
        ],
        "PNR_SDC_FILE": "dir::chip.sdc",
        "SIGNOFF_SDC_FILE": "dir::chip.sdc",
        "FP_SIZING": "absolute",
        "DIE_AREA": [0, 0, die, die],
        "CORE_AREA": [core_lo, core_lo, core_hi, core_hi],
        "VDD_NETS": ["VCCD"],
        "GND_NETS": ["VSSD"],
        "PAD_SOUTH": lists["south"],
        "PAD_EAST": lists["east"],
        "PAD_NORTH": lists["north"],
        "PAD_WEST": lists["west"],
        "PAD_CORNER": [CORNER_CELL],
        "PAD_FILLERS": [
            "sky130_ef_io__com_bus_slice_20um",
            "sky130_ef_io__com_bus_slice_10um",
            "sky130_ef_io__com_bus_slice_5um",
            "sky130_ef_io__com_bus_slice_1um",
        ],
        "PAD_EDGE_SPACING": edge,
        # ef_io LEF declares no SITE, so ICeWall needs fake sites.
        "PAD_SITE_NAME": "sky130_ef_io_site",
        "PAD_CORNER_SITE_NAME": "sky130_ef_io_corner_site",
        "PAD_FAKE_SITES": {
            "sky130_ef_io_site": [1.0, 210.965],
            "sky130_ef_io_corner_site": [1.0, 204.0],
        },
        "PAD_LEFS": [
            "pdk_dir::libs.ref/sky130_fd_io/lef/sky130_ef_io.lef",
            "pdk_dir::libs.ref/sky130_fd_io/lef/sky130_fd_io.lef",
        ],
        "PAD_GDS": [
            "pdk_dir::libs.ref/sky130_fd_io/gds/sky130_ef_io.gds",
            "pdk_dir::libs.ref/sky130_fd_io/gds/sky130_fd_io.gds",
        ],
        "PAD_VERILOG_MODELS": [
            "pdk_dir::libs.ref/sky130_fd_io/verilog/sky130_ef_io.v",
        ],
        "PAD_SPICE_MODELS": [
            "pdk_dir::libs.ref/sky130_fd_io/spice/sky130_fd_io.spice",
        ],
        "PAD_CDLS": [
            "pdk_dir::libs.ref/sky130_fd_io/cdl/sky130_ef_io.cdl",
        ],
        "RUN_LINTER": True,
        "LINTER_INCLUDE_PDK_MODELS": True,
    }
    return cfg, widths, die


def gen_pin_list(bits, powers, lists):
    order = {}
    for side in SIDES:
        for i, inst in enumerate(lists[side]):
            order[inst] = (side, i)
    buf = io.StringIO()
    w = csv.writer(buf)
    w.writerow(["pad_port", "instance", "cell", "core_signal",
                "direction", "side", "position_on_side"])
    for core_net, port, inst, direction, side in bits:
        w.writerow([port, inst, GPIO_CELL, core_net, direction,
                    side, order[inst][1]])
    for inst, cell, port, side in powers:
        w.writerow([port, inst, cell, port, "power", side,
                    order[inst][1]])
    for corner in ["sw", "se", "ne", "nw"]:
        w.writerow(["", f"u_pad_corner_{corner}", CORNER_CELL, "",
                    "corner", corner, ""])
    return buf.getvalue()


def main():
    rtl, bits, powers = gen_rtl()
    lists = side_lists(bits, powers)
    cfg, widths, die = gen_config(lists)
    outputs = {
        "rtl/top/nce_int8_chip_top.sv": rtl,
        "flow/nce_int8_chip/config.json": json.dumps(cfg, indent=2) + "\n",
        "flow/nce_int8_chip/pin_list.csv": gen_pin_list(bits, powers, lists),
    }
    for rel, content in outputs.items():
        path = os.path.join(ROOT, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(content)
        print(f"wrote {rel}")
    print(f"signal pads {len(bits)} power pads {len(powers)} corners 4 "
          f"total {len(bits) + len(powers) + 4}")
    for side in SIDES:
        print(f"{side}: {len(lists[side])} pads, {widths[side]:.0f} um")
    print(f"die (with edge spacing): {die:.0f} x {die:.0f} um "
          f"= {die * die / 1e6:.2f} mm^2")


if __name__ == "__main__":
    main()
