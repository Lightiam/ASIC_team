#!/usr/bin/env python3
"""Generate the Die A pad-ring allocation and chip wrapper (gate G-02).

Source of truth: the frozen logical pin list of nce_die_top
(docs/fab_ready/DIE_TOP_PINLIST.md, 264 signal pins). Every logical pin
gets exactly one disposition in each of two physical realisations that
share one allocation table:

  lot     -- serial-bridge wirebond ring, 53 ring cells on the kept
             2413 x 2424 um die outline, 250 um/side band.
  product -- bump array on the product substrate, same dispositions,
             DMA and PHY lanes as bumps, host AXI serialised.

Outputs (repo-relative):
  rtl/top/nce_die_chip_top.sv          pad-ring wrapper (lot ring)
  flow/nce_die_chip/config.json        LibreLane Chip-flow config
  flow/nce_die_chip/pin_list.csv       ring order as placed
  docs/fab_ready/DIE_A_PAD_ALLOCATION.csv  all 264 logical pins + added

This is a design artefact for gate G-02. It does not make the dual-die
product fab-ready: DFT, PHY/SerDes,
photonics, packaging and the product bump library are not proven.
See docs/fab_ready/DIE_A_PAD_ALLOCATION.md.
"""
import csv
import io
import json
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")

# (name, width, direction, group, lot disposition, product disposition)
# direction is from the die top's point of view.
SIGNALS = [
    ("clk_i", 1, "in", "clock_reset_role", "pad", "bump"),
    ("rst_ni", 1, "in", "clock_reset_role", "pad", "bump"),
    ("role_host_i", 1, "in", "clock_reset_role", "pad", "bump"),
    ("s_axi_awaddr_i", 32, "in", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_awprot_i", 3, "in", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_awvalid_i", 1, "in", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_awready_o", 1, "out", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_wdata_i", 32, "in", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_wstrb_i", 4, "in", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_wvalid_i", 1, "in", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_wready_o", 1, "out", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_bresp_o", 2, "out", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_bvalid_o", 1, "out", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_bready_i", 1, "in", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_araddr_i", 32, "in", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_arprot_i", 3, "in", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_arvalid_i", 1, "in", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_arready_o", 1, "out", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_rdata_o", 32, "out", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_rresp_o", 2, "out", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_rvalid_o", 1, "out", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("s_axi_rready_i", 1, "in", "host_axi", "serialised_bridge", "serialised_bridge"),
    ("irq_o", 1, "out", "status", "pad", "bump"),
    ("cpu_stall_o", 1, "out", "status", "pad", "bump"),
    ("mem_req_valid_o", 1, "out", "dma", "tie_off_unused", "bump"),
    ("mem_req_write_o", 1, "out", "dma", "tie_off_unused", "bump"),
    ("mem_req_addr_o", 32, "out", "dma", "tie_off_unused", "bump"),
    ("mem_req_wdata_o", 32, "out", "dma", "tie_off_unused", "bump"),
    ("mem_req_ready_i", 1, "in", "dma", "tie_off_unused", "bump"),
    ("mem_rsp_valid_i", 1, "in", "dma", "tie_off_unused", "bump"),
    ("mem_rsp_rdata_i", 32, "in", "dma", "tie_off_unused", "bump"),
    ("mem_rsp_error_i", 1, "in", "dma", "tie_off_unused", "bump"),
    ("link_tx_o", 1, "out", "link", "pad", "phy_internal"),
    ("link_rx_i", 1, "in", "link", "pad", "phy_internal"),
    ("link_busy_o", 1, "out", "link", "pad", "bump"),
    ("link_timeout_o", 1, "out", "link", "pad", "bump"),
    ("link_crc_error_o", 1, "out", "link", "pad", "bump"),
    ("link_dropped_o", 1, "out", "link", "pad", "bump"),
]

# Direct pads in the lot ring, by side. South faces the carrier/host
# edge, east faces the companion-die / optical edge, north carries the
# test reserve, west the debug reserve. The product bump map keeps the
# same edge association for the PHY lane region (east).
PAD_SIDE = {
    "clk_i": "south", "rst_ni": "south", "role_host_i": "south",
    "irq_o": "south", "cpu_stall_o": "south",
    "link_tx_o": "east", "link_rx_i": "east", "link_busy_o": "east",
    "link_timeout_o": "east", "link_crc_error_o": "east",
    "link_dropped_o": "east",
}

# Added pins, not in the 264: test reserve (DFT design not started;
# pads placed so ring length, ESD and seal are proven with the final
# slot count, function is loopback only and is not a DFT claim).
TEST_PINS = [
    ("test_mode", "in", "north"),
    ("scan_en", "in", "north"),
    ("scan_in", "in", "north"),
    ("scan_out", "out", "north"),
    ("jtag_tck", "in", "west"),
    ("jtag_tms", "in", "west"),
    ("jtag_tdi", "in", "west"),
    ("jtag_tdo", "out", "west"),
]

# Added pins, not in the 264: serial bridge endpoint (host access).
# South/carrier edge, CMOS levels, UART-style 8N1 idle-high at
# clk_i/16 (see rtl/host_if/lr_bridge_endpoint.v). Electrical
# standard beyond the pad cell itself is not claimed.
BRIDGE_PINS = [
    ("bridge_rx", "in", "south"),
    ("bridge_tx", "out", "south"),
]

# Power/ground pads, clamped variants only (ESD clamp in the pad).
# (rail key, cell, pad port name, sides with one pad each)
# Totals: VCCD 8, VSSD 8, VDDIO 4, VSSIO 4, VDDA 2, VSSA 2 = 28.
POWER = [
    ("vccd", "sky130_ef_io__vccd_lvc_clamped_pad", "VCCD_PAD",
     ["south", "south", "east", "east", "north", "north", "west", "west"]),
    ("vssd", "sky130_ef_io__vssd_lvc_clamped_pad", "VSSD_PAD",
     ["south", "south", "east", "east", "north", "north", "west", "west"]),
    ("vddio", "sky130_ef_io__vddio_hvc_clamped_pad", "VDDIO_PAD",
     ["south", "east", "north", "west"]),
    ("vssio", "sky130_ef_io__vssio_hvc_clamped_pad", "VSSIO_PAD",
     ["south", "east", "north", "west"]),
    ("vdda", "sky130_ef_io__vdda_hvc_clamped_pad", "VDDA_PAD",
     ["east", "north"]),
    ("vssa", "sky130_ef_io__vssa_hvc_clamped_pad", "VSSA_PAD",
     ["east", "north"]),
]

# Added product-only allocation (bumps, no lot pad): PHY lanes
# 2x200G PAM-4 per direction baseline (fallback 4x100G doubles the
# lane pairs), reference clock, PHY control reserve, power scaling.
# Optical I/O is on the photonic bridge, not on this die: zero bumps,
# east-edge keep-out only.
PRODUCT_ADDED = [
    ("phy_tx_p[1:0]", 2, "out", "phy_lane", "reserved_no_pad", "bump"),
    ("phy_tx_n[1:0]", 2, "out", "phy_lane", "reserved_no_pad", "bump"),
    ("phy_rx_p[1:0]", 2, "in", "phy_lane", "reserved_no_pad", "bump"),
    ("phy_rx_n[1:0]", 2, "in", "phy_lane", "reserved_no_pad", "bump"),
    ("phy_refclk_p", 1, "in", "phy_lane", "reserved_no_pad", "bump"),
    ("phy_refclk_n", 1, "in", "phy_lane", "reserved_no_pad", "bump"),
    ("phy_ctrl[7:0]", 8, "inout", "phy_lane", "reserved_no_pad", "bump"),
    ("vdd_core_bump[15:0]", 16, "power", "power", "pad_x8", "bump"),
    ("vss_core_bump[15:0]", 16, "power", "power", "pad_x8", "bump"),
    ("vdd_io_bump[7:0]", 8, "power", "power", "pad_x4", "bump"),
    ("vss_io_bump[7:0]", 8, "power", "power", "pad_x4", "bump"),
    ("vdd_aux_phy_bump[7:0]", 8, "power", "power", "pad_x2", "bump"),
    ("vss_aux_phy_bump[7:0]", 8, "power", "power", "pad_x2", "bump"),
]

# Unwrapped GPIO: 80x197.965 um, same height/pin geometry as the
# power and filler cells. The wrapped variant is 13 um taller with
# ring pins offset +13 um, which breaks connect_by_abutment against
# filler cells (PAD-0002, run dieA_padring5).
GPIO_CELL = "sky130_ef_io__gpiov2_pad"
CORNER_CELL = "sky130_ef_io__corner_pad"
RING_RAILS = ["AMUXBUS_A", "AMUXBUS_B", "VDDA", "VSSA", "VSWITCH",
              "VDDIO_Q", "VCCHIB", "VDDIO", "VCCD", "VSSIO", "VSSD",
              "VSSIO_Q"]
SIDES = ["south", "east", "north", "west"]


def direct_pads():
    """(core net, pad port, instance, direction, side) for lot pads."""
    out = []
    for name, width, direction, group, lot, _ in SIGNALS:
        if lot == "pad":
            assert width == 1
            base = name[:-2] if name.endswith(("_i", "_o")) else name
            if name == "rst_ni":
                base = "rst_n"
            out.append((name, f"pad_{base}", f"u_pad_{base}",
                        direction, PAD_SIDE[name]))
    for name, direction, side in TEST_PINS + BRIDGE_PINS:
        out.append((name, f"pad_{name}", f"u_pad_{name}", direction, side))
    return out


def power_pads():
    """(instance, cell, pad port, side, rail key)."""
    out = []
    counters = {}
    for rail, cell, port, sides in POWER:
        for side in sides:
            i = counters.get((rail, side), 0)
            counters[(rail, side)] = i + 1
            out.append((f"u_pad_{rail}_{side}_{i}", cell,
                        f"pad_{rail}_{side}_{i}", side, rail))
    return out


def interleave(signal_insts, power_insts):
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


def side_lists(pads, powers):
    lists = {}
    for side in SIDES:
        sig = [inst for _, _, inst, _, s in pads if s == side]
        pwr = [inst for inst, _, _, s, _ in powers if s == side]
        lists[side] = interleave(sig, pwr)
    return lists


def gen_rtl(pads, powers):
    lines = []
    a = lines.append
    a("// " + "-" * 75)
    a("// nce_die_chip_top -- pad-ring wrapper for nce_die_top (gate G-02).")
    a("// GENERATED by scripts/gen_die_pad_ring.py -- do not hand-edit.")
    a("//")
    a(f"// Lot ring: {len(pads)} signal/test pads ({GPIO_CELL},")
    a(f"// 80 x 197.965 um) + {len(powers)} clamped power pads (75 um wide)")
    a("// + 4 corner pads, on the kept 2413 x 2424 um die outline with a")
    a("// 250 um/side band (core 1913 x 1924 um). Of the 264 logical")
    a("// pins, 11 leave the die as pads; host AXI (152) is serialised")
    a("// behind the bridge endpoint (bridge_rx/bridge_tx pads, south,")
    a("// UART-style 8N1 idle-high at clk_i/16, framed MMIO core in")
    a("// rtl/host_if/lr_pad_bridge.v) and DMA (101) is tied off unused")
    a("// in the lot -- both dispositions are in the allocation table")
    a("// (docs/fab_ready/DIE_A_PAD_ALLOCATION.md), shared with the")
    a("// product bump map. DFT is not started: test pads are loopback")
    a("// reserve only. Host access is live only in host role")
    a("// (role_host_i=1); in target role the endpoint is disabled and")
    a("// the die is reached across the die-to-die link. NOT fab-ready.")
    a("// " + "-" * 75)
    a("")
    a("`timescale 1ns/1ps")
    a("`default_nettype none")
    a("")
    a("module nce_die_chip_top (")
    ports = [f"    inout  wire {port}" for _, port, _, _, _ in pads]
    ports += [f"    inout  wire {port}" for _, _, port, _, _ in powers]
    a(",\n".join(ports))
    a(");")
    a("")
    a("    // Ring-internal supply/ESD rails, one net per side.")
    a("    // Abutment connects each side segment; the corner")
    a("    // overlay does not extend rails to the row ends, so")
    a("    // segments are NOT joined at the corners in layout")
    a("    // (run dieA_padring10: extraction had 4 segments per")
    a("    // rail vs 1 common schematic net, LVS net diff 35).")
    a("    // Modelling one common net per rail was the LVS root")
    a("    // cause, so auxiliary rails stay per-side. VCCD/VSSD")
    a("    // are the exception alongside VSSIO: they are modelled")
    a("    // as the single core PDN nets of the same name, and the")
    a("    // met3 straps in pad_cfg.tcl join each side segment")
    a("    // to the first PDN grid strap inside the core edge,")
    a("    // joining the four segments through the core grid. If")
    a("    // strap does not land, LVS net diff returns -- that is")
    a("    // the check that the strap is real, not a waiver.")
    for side in SIDES:
        for rail in RING_RAILS:
            if rail not in ("VSSIO", "VCCD", "VSSD"):
                a(f"    wire {rail.lower()}_ring_{side};")
    a("    wire VCCD;  // core PDN net, strapped to ring segments")
    a("    wire VSSD;  // core PDN net, strapped to ring segments")
    a("    // VSSIO is the exception: its inner-edge bar")
    a("    // (offset 173.75-197.965 um) segments meet at the")
    a("    // four inner corners after row alignment, and")
    a("    // pad_cfg.tcl adds a met4 strap square at each")
    a("    // inner corner so the contact is an overlap, not")
    a("    // a point touch. One common net matches layout.")
    a("    wire vssio_ring;")
    a("")
    a("    wire tie_hi = 1'b1;")
    a("    wire tie_lo = 1'b0;")
    a("")
    a("    // Core-side nets for padded signals.")
    for name, _, _, _, _ in pads:
        a(f"    wire {name};")
    a("")
    a("    // Host AXI (152) behind the bridge endpoint: framed MMIO")
    a("    // over bridge_rx/bridge_tx. Bridge AXI master outputs are")
    a("    // registered on the rising edge and held until handshake,")
    a("    // so payload is stable by the falling edge -- the die-top")
    a("    // boundary-register contract is met by construction.")
    a("    wire [31:0] axi_awaddr, axi_wdata, axi_araddr;")
    a("    wire        axi_awvalid, axi_awready, axi_wvalid, axi_wready;")
    a("    wire [3:0]  axi_wstrb;")
    a("    wire [1:0]  axi_bresp, axi_rresp;")
    a("    wire        axi_bvalid, axi_bready;")
    a("    wire        axi_arvalid, axi_arready, axi_rvalid, axi_rready;")
    a("    wire [31:0] axi_rdata;")
    a("    wire        bridge_busy;")
    a("    wire [15:0] bridge_cnt_ok, bridge_cnt_crc, bridge_cnt_axi;")
    a("    wire [15:0] bridge_cnt_timeout, bridge_cnt_framing;")
    a("    wire [15:0] bridge_cnt_overrun;")
    a("    lr_bridge_endpoint #(.CLKS_PER_BIT(16)) u_bridge (")
    a("        .clk_i(clk_i), .rst_ni(rst_ni),")
    a("        .enable_i(role_host_i),")
    a("        .bridge_rx_i(bridge_rx), .bridge_tx_o(bridge_tx),")
    a("        .m_axi_awaddr_o(axi_awaddr),")
    a("        .m_axi_awvalid_o(axi_awvalid),")
    a("        .m_axi_awready_i(axi_awready),")
    a("        .m_axi_wdata_o(axi_wdata),")
    a("        .m_axi_wstrb_o(axi_wstrb),")
    a("        .m_axi_wvalid_o(axi_wvalid),")
    a("        .m_axi_wready_i(axi_wready),")
    a("        .m_axi_bresp_i(axi_bresp),")
    a("        .m_axi_bvalid_i(axi_bvalid),")
    a("        .m_axi_bready_o(axi_bready),")
    a("        .m_axi_araddr_o(axi_araddr),")
    a("        .m_axi_arvalid_o(axi_arvalid),")
    a("        .m_axi_arready_i(axi_arready),")
    a("        .m_axi_rdata_i(axi_rdata),")
    a("        .m_axi_rresp_i(axi_rresp),")
    a("        .m_axi_rvalid_i(axi_rvalid),")
    a("        .m_axi_rready_o(axi_rready),")
    a("        .cnt_frames_ok_o(bridge_cnt_ok),")
    a("        .cnt_crc_err_o(bridge_cnt_crc),")
    a("        .cnt_axi_err_o(bridge_cnt_axi),")
    a("        .cnt_timeout_o(bridge_cnt_timeout),")
    a("        .cnt_framing_err_o(bridge_cnt_framing),")
    a("        .cnt_overrun_o(bridge_cnt_overrun),")
    a("        .busy_o(bridge_busy)")
    a("    );")
    a("")
    a("    // DMA tied off unused in the lot; outputs kept observable")
    a("    // through the test signature so synthesis does not prune")
    a("    // the cones. Bridge counters join the signature too.")
    a("    wire        dma_req_valid, dma_req_write;")
    a("    wire [31:0] dma_req_addr, dma_req_wdata;")
    a("    wire        test_signature =")
    a("        dma_req_valid ^ dma_req_write ^ bridge_busy ^")
    a("        (^dma_req_addr) ^ (^dma_req_wdata) ^")
    a("        (^bridge_cnt_ok) ^ (^bridge_cnt_crc) ^")
    a("        (^bridge_cnt_axi) ^ (^bridge_cnt_timeout) ^")
    a("        (^bridge_cnt_framing) ^ (^bridge_cnt_overrun);")
    a("    // Test loopback only (DFT not started). tck/tms/scan_en")
    a("    // enter asymmetrically so LVS pin matching cannot")
    a("    // permute them (run dieA_padring10 swapped tck/tms).")
    a("    assign scan_out = test_mode")
    a("        ? (scan_in ^ test_signature ^ scan_en) : scan_in;")
    a("    assign jtag_tdo = test_mode")
    a("        ? (jtag_tdi ^ jtag_tck) : jtag_tms;")
    a("")
    def rails_for(side):
        return ", ".join(
            f".{r}(vssio_ring)" if r == "VSSIO"
            else f".{r}({r})" if r in ("VCCD", "VSSD")
            else f".{r}({r.lower()}_ring_{side})"
            for r in RING_RAILS)
    a("    // Per-pad ESD tie nets: control pins tie to the pad's own")
    a("    // TIE_HI_ESD/TIE_LO_ESD outputs, not core tie cells, so no")
    a("    // tie net crosses the ring (run dieA_padring8: core tie")
    a("    // routing in the edge channel caused the only KLayout DRC")
    a("    // errors, 3x m2.2 at the north scan pads).")
    for _, _, inst, _, _ in pads:
        a(f"    wire {inst}_tie_hi, {inst}_tie_lo;")
    a("")
    for core_net, port, inst, direction, side in pads:
        a(f"    // {side}: {core_net} ({direction})")
        a(f"    {GPIO_CELL} {inst} (")
        a(f"        .PAD({port}),")
        hi, lo = f"{inst}_tie_hi", f"{inst}_tie_lo"
        if direction == "in":
            a(f"        .IN({core_net}), .IN_H(), .OUT({lo}),")
            a(f"        .OE_N({hi}), .INP_DIS({lo}),")
            a(f"        .DM({{{lo}, {lo}, {hi}}}),")
        else:
            a(f"        .IN(), .IN_H(), .OUT({core_net}),")
            a(f"        .OE_N({lo}), .INP_DIS({hi}),")
            a(f"        .DM({{{hi}, {hi}, {lo}}}),")
        a(f"        .HLD_H_N({hi}), .HLD_OVR({lo}),")
        a(f"        .ENABLE_H({hi}), .ENABLE_INP_H({hi}),")
        a(f"        .ENABLE_VDDA_H({hi}), .ENABLE_VSWITCH_H({hi}),")
        a(f"        .ENABLE_VDDIO({hi}), .IB_MODE_SEL({lo}),")
        a(f"        .VTRIP_SEL({lo}), .SLOW({lo}),")
        a(f"        .ANALOG_EN({lo}), .ANALOG_SEL({lo}),")
        a(f"        .ANALOG_POL({lo}),")
        a("        .PAD_A_NOESD_H(), .PAD_A_ESD_0_H(), .PAD_A_ESD_1_H(),")
        a(f"        .TIE_HI_ESD({hi}), .TIE_LO_ESD({lo}),")
        a(f"        {rails_for(side)}")
        a("    );")
    a("")
    port_of_cell = {cell: port for _, cell, port, _ in POWER}
    for inst, cell, port, side, rail in powers:
        a(f"    // {side}: {rail} power (clamped, ESD in pad)")
        a(f"    {cell} {inst} (")
        a(f"        .{port_of_cell[cell]}({port}),")
        a(f"        {rails_for(side)}")
        a("    );")
    a("")
    a("    // Corner and filler cells are inserted by the pad-ring")
    a("    // placer (PAD_CORNER / PAD_FILLERS), not instantiated here:")
    a("    // the corner cell has no synthesis blackbox in the flow")
    a("    // and the placer owns rail continuity at the corners.")
    a("")
    a("    nce_die_top u_die (")
    conns = [
        ".clk_i(clk_i)", ".rst_ni(rst_ni)", ".role_host_i(role_host_i)",
        ".s_axi_awaddr_i(axi_awaddr)", ".s_axi_awprot_i(3'b0)",
        ".s_axi_awvalid_i(axi_awvalid)",
        ".s_axi_awready_o(axi_awready)",
        ".s_axi_wdata_i(axi_wdata)", ".s_axi_wstrb_i(axi_wstrb)",
        ".s_axi_wvalid_i(axi_wvalid)", ".s_axi_wready_o(axi_wready)",
        ".s_axi_bresp_o(axi_bresp)", ".s_axi_bvalid_o(axi_bvalid)",
        ".s_axi_bready_i(axi_bready)",
        ".s_axi_araddr_i(axi_araddr)", ".s_axi_arprot_i(3'b0)",
        ".s_axi_arvalid_i(axi_arvalid)",
        ".s_axi_arready_o(axi_arready)",
        ".s_axi_rdata_o(axi_rdata)", ".s_axi_rresp_o(axi_rresp)",
        ".s_axi_rvalid_o(axi_rvalid)", ".s_axi_rready_i(axi_rready)",
        ".irq_o(irq_o)", ".cpu_stall_o(cpu_stall_o)",
        ".mem_req_valid_o(dma_req_valid)",
        ".mem_req_write_o(dma_req_write)",
        ".mem_req_addr_o(dma_req_addr)",
        ".mem_req_wdata_o(dma_req_wdata)",
        ".mem_req_ready_i(tie_lo)", ".mem_rsp_valid_i(tie_lo)",
        ".mem_rsp_rdata_i(32'b0)", ".mem_rsp_error_i(tie_lo)",
        ".link_tx_o(link_tx_o)", ".link_rx_i(link_rx_i)",
        ".link_busy_o(link_busy_o)",
        ".link_timeout_o(link_timeout_o)",
        ".link_crc_error_o(link_crc_error_o)",
        ".link_dropped_o(link_dropped_o)",
    ]
    a(",\n".join(f"        {c}" for c in conns))
    a("    );")
    a("")
    a("")
    a("endmodule")
    a("")
    a("`default_nettype wire")
    a("")
    return "\n".join(lines)


# Blackbox declarations for the pad cells: the open PDK Verilog model
# has no gpiov2_pad_wrapped module and the Chip flow does not
# auto-blackbox PAD_* cells (verified: synthesis fails with
# "Module ... is not part of the design" without these). Pin lists
# and directions are from the PDK LEF (sky130_ef_io.lef).
PAD_CELL_PINS = {
    GPIO_CELL: [
        ("AMUXBUS_A", "inout"), ("AMUXBUS_B", "inout"),
        ("ANALOG_EN", "input"), ("ANALOG_POL", "input"),
        ("ANALOG_SEL", "input"), ("DM", "input[2:0]"),
        ("ENABLE_H", "input"), ("ENABLE_INP_H", "input"),
        ("ENABLE_VDDA_H", "input"), ("ENABLE_VDDIO", "input"),
        ("ENABLE_VSWITCH_H", "input"), ("HLD_H_N", "input"),
        ("HLD_OVR", "input"), ("IB_MODE_SEL", "input"),
        ("IN", "output"), ("IN_H", "output"), ("INP_DIS", "input"),
        ("OE_N", "input"), ("OUT", "input"), ("PAD", "inout"),
        ("PAD_A_ESD_0_H", "inout"), ("PAD_A_ESD_1_H", "inout"),
        ("PAD_A_NOESD_H", "inout"), ("SLOW", "input"),
        ("TIE_HI_ESD", "output"), ("TIE_LO_ESD", "output"),
        ("VCCD", "inout"), ("VCCHIB", "inout"), ("VDDA", "inout"),
        ("VDDIO", "inout"), ("VDDIO_Q", "inout"), ("VSSA", "inout"),
        ("VSSD", "inout"), ("VSSIO", "inout"), ("VSSIO_Q", "inout"),
        ("VSWITCH", "inout"), ("VTRIP_SEL", "input"),
    ],
}
for _rail, _cell, _port, _sides in POWER:
    PAD_CELL_PINS[_cell] = [
        ("AMUXBUS_A", "inout"), ("AMUXBUS_B", "inout"),
        (_port, "inout"),
    ] + [(r, "inout") for r in RING_RAILS]


def gen_blackbox():
    lines = [
        "// Pad-cell blackbox declarations for synthesis (gate G-02).",
        "// GENERATED by scripts/gen_die_pad_ring.py; pin lists from",
        "// the open PDK LEF. Layout views come from PAD_LEFS/GDS.",
        "",
    ]
    for cell, pins in PAD_CELL_PINS.items():
        lines.append("(* blackbox *)")
        decls = []
        for name, direction in pins:
            if direction == "input[2:0]":
                decls.append(f"    input wire [2:0] {name}")
            else:
                decls.append(f"    {direction} wire {name}")
        lines.append(f"module {cell} (")
        lines.append(",\n".join(decls))
        lines.append(");")
        lines.append("endmodule")
        lines.append("")
    return "\n".join(lines)


# Verilog closure: config_padband files plus the wrapper.
VERILOG_FILES = [
    "dir::../../rtl/link/nce_tfln_pkg.sv",
    "dir::../../rtl/core/nce_int8_dot4.sv",
    "dir::../../rtl/core/nce_int18_to_fp32.sv",
    "dir::../../rtl/core/nce_fp32_decode.sv",
    "dir::../../rtl/core/nce_fp32_add_special.sv",
    "dir::../../rtl/core/nce_fp32_addsub_raw.sv",
    "dir::../../rtl/core/nce_fp32_align.sv",
    "dir::../../rtl/core/nce_fp32_normalize.sv",
    "dir::../../rtl/core/nce_fp32_round_pack.sv",
    "dir::../../rtl/core/nce_fp32_add.sv",
    "dir::../../rtl/core/nce_fp32_accumulator.sv",
    "dir::../../rtl/core/nce_int8_mac_lane.sv",
    "dir::../../rtl/core/nce_int8_simd8_mac.sv",
    "dir::../../rtl/memory/nce_regfile_16x256.sv",
    "dir::../../rtl/memory/nce_register_banks.sv",
    "dir::../../rtl/control/nce_int8_command_decoder.sv",
    "dir::../../rtl/core/nce_int8_register_mac_core.sv",
    "dir::../../rtl/core/nce_int8_command_core.sv",
    "dir::../../rtl/bus/nce_axi4lite_frontend.sv",
    "dir::../../rtl/bus/nce_axi4lite_master_adapter.sv",
    "dir::../../rtl/bus/nce_axi_csr_backend.sv",
    "dir::../../rtl/host_if/lr_host_if_integrated.v",
    "dir::../../rtl/host_if/lr_axi_backend_router.v",
    "dir::../../rtl/host_if/lr_pad_bridge.v",
    "dir::../../rtl/host_if/lr_bridge_endpoint.v",
    "dir::../../rtl/top/nce_axi_host_if_top.sv",
    "dir::../../rtl/link/nce_tfln_serializer.sv",
    "dir::../../rtl/link/nce_tfln_deserializer.sv",
    "dir::../../rtl/link/nce_tfln_link_initiator.sv",
    "dir::../../rtl/link/nce_tfln_link_target.sv",
    "dir::../../rtl/top/nce_die_top.sv",
    "dir::../../rtl/top/nce_die_chip_top.sv",
    "dir::../../rtl/top/nce_die_pad_blackbox.v",
]



# GPIO pad origins along each row (um, placer-deterministic
# for the frozen allocation, run dieA_padring11 final DEF)
# and stub-pin centres within the 80 um pad (LEF pin rects
# at y=-2.035). If the allocation or pad order changes,
# recompute origins from a placement DEF before trusting
# the obstructions below.
GPIO_ORIGINS = {
    # South recomputed for 13 pads (bridge_rx/tx added): placer
    # spacing 68 um, first origin 293 um (floor of 293.5), then
    # width+68 steps over the interleaved signal/power order.
    # Verify against the padring-stage DEF on the next run and
    # correct here if the placer rounds differently.
    "south": [293, 584, 875, 1166, 1457, 1748, 2039],
    "north": [301, 618, 935, 1252],
    "west": [336, 709, 1082, 1455],
    "east": [288, 561, 834, 1107, 1380, 1653],
}
GPIO_PIN_CENTRES = [
    0.71, 3.49, 5.535, 6.26, 12.885, 16.44, 22.485, 26.73,
    28.62, 30.88, 31.945, 35.59, 38.52, 45.375, 46.03,
    49.985, 62.56, 63.355, 66.965, 68.6, 76.6, 77.74,
    78.745, 78.805, 79.405, 79.815,
]
# ENABLE_H centre: the only stub excluded from strip gaps
# (see met2_edge_obstructions history).
GPIO_ENABLE_H_CENTRE = 35.59

# South shoulder-guard candidates (dieA_padring16). The one
# measured m2.2 marker on the padring15 GDS of record is at
# south origin 1748 (u_pad_bridge_rx), pin centre 49.985 --
# measured from the GDS geometry; see met2_edge_obstructions.
SHOULDER_GUARD_MEASURED_PIN = (1748, 49.985)
# Candidate selection: "A" guards the measured pin only (the
# only placement justified by the measured count of 1, taken
# over all four pad bands of the GDS of record); "B" guards
# every south stub pin and exists as a comparison candidate
# only. Default A; PAD_GUARD_CANDIDATE=B regenerates the
# candidate-B variant config and nothing else changes.
SHOULDER_GUARD_CANDIDATE = os.environ.get("PAD_GUARD_CANDIDATE", "A")
# Access-channel half-width under the guards (fix directed
# 2026-12-31): as first committed in 4918d8a the channel was
# c +/- 0.13 (0.26 um wide). A minimum met2 wire (0.14) with
# 0.14 spacing to each guard edge needs 0.42 um, so no met2
# wire could legally run in a 0.26 channel; each pin's only
# access was from below y 24.14 onto the 0.26 x 0.14 stem.
# The channel is opened to c +/- 0.21 (0.42 um): a centred
# minimum wire then keeps exactly 0.14 spacing to both guard
# edges over the full guard height. A bottom taper was
# rejected: the wire must reach the stem top (y 24.28),
# exactly where a taper is narrowest, recreating the
# blockage at the contact end. This arithmetic does NOT
# prove the widened channel stays m2.2-clean -- a foreign
# wire jogging in the channel is a router outcome, proven
# only by the padring16 DRT + KLayout rerun and that run's
# south-pin opens/unrouted counts.
SHOULDER_GUARD_CHANNEL_HALF = 0.21


def _shoulder_guard_pins():
    if SHOULDER_GUARD_CANDIDATE == "B":
        return [(o, c) for o in GPIO_ORIGINS["south"]
                for c in GPIO_PIN_CENTRES]
    return [SHOULDER_GUARD_MEASURED_PIN]


def met2_edge_obstructions():
    """Met2 strip over the pad stub-tip zone, with a 0.7 um
    gap at every stub pin except ENABLE_H.

    History: no obstruction -> 11x m2.2 (dieA_padring10,
    horizontal tie wire notching a stub head, which is wider
    in GDS than the LEF pin rect); band below the tips ->
    22x m2.2 (dieA_padring11); band covering the whole stub
    zone -> detailed routing plateaued at ~850-1200
    violations (dieA_padring12/13, stopped), because stub
    pins lost met2 access; 1 um tip strip with a 0.7 um gap
    at every stub pin -> 6x m2.2 (dieA_padring14), all at
    ENABLE_H (centre 35.59): the router jogged through the
    gap and notched the ENABLE_H head (edge pair at
    origin+35.72). DM[0]-only gaps were tried next
    (dieA_padring15): detailed routing plateaued at ~190
    violations, all met2 obstruction shorts against the
    per-pad tie nets, which route along the edge channel
    to reach the stub pins and need the per-pin gaps as
    access points. So gaps return at every stub pin.
    ENABLE_H gap history (dieA_padring15): no ENABLE_H gap
    anywhere -> DRT plateau 6 unique obstruction shorts
    (north scan_in/out, west jtag x4); north/west gaps ->
    plateau 1 (south cpu_stall); east alone blocked with
    the widened strip -> plateau 6 (all east ENABLE_H).
    Every side needs the ENABLE_H gap for DRT; the widened
    strip is what must keep horizontal met2 out of the
    edge channel and prevent the m2.2 head notches.
    South strip y22.4-25.4 (tips 24.0, DM[0] head ends
    24.545), north y2397.4-2400.4, west x18.4-21.4,
    east x2390.6-2393.6. Met1/met3 are unobstructed.
    """
    obs = []
    # Strip widened to 3 um (dieA_padring15: 1 um strip,
    # DRT clean but KLayout m2.2 x9, tie wires running
    # along the edge channel notching stub heads east x6
    # and south x3; the wider strip forces horizontal
    # met2 out of the channel, per-pin gaps keep access).
    strips = {
        "south": ("x", 22.4, 25.4, 2413),
        "north": ("x", 2397.4, 2400.4, 2413),
        "west": ("y", 18.4, 21.4, 2424),
        "east": ("y", 2390.6, 2393.6, 2424),
    }
    for side, (axis, lo, hi, extent) in strips.items():
        gaps = sorted(
            origin + centre
            for origin in GPIO_ORIGINS[side]
            for centre in GPIO_PIN_CENTRES)
        pos = 0
        for centre in gaps:
            g1, g2 = round(centre - 0.35, 3), round(centre + 0.35, 3)
            if g1 > pos:
                if axis == "x":
                    obs.append(["met2", pos, lo, g1, hi])
                else:
                    obs.append(["met2", lo, pos, hi, g1])
            pos = max(pos, g2)
        if pos < extent:
            if axis == "x":
                obs.append(["met2", pos, lo, extent, hi])
            else:
                obs.append(["met2", lo, pos, hi, extent])
    # South shoulder guards (dieA_padring16 candidates, NOT
    # yet rerun): padring15's single remaining m2.2 was
    # measured directly on the streamed GDS of record
    # (KLayout space_check(0.14) on met2, this VM): exactly
    # 1 marker in the south band, bbox (1797.793, 24.21)-
    # (1797.855, 24.342), and -- measured the same way on
    # 2027-01-01 -- 0 markers in the north, west and east
    # bands. The full count of this class on the GDS of
    # record is 1. The pair is a routed tie wire's top edge
    # at y 24.21 passing 0.085 um under a stub head's slanted
    # shoulder. The head was identified from the GDS geometry
    # itself, not from a name: stem x 1797.855-1798.115 at
    # y 24.0-24.28 (0.26 um wide, centre 1797.985), shoulder
    # slanting out to x 1797.590-1798.360 (0.77 um wide) at
    # y 24.545. In generator coordinates that is south origin
    # 1748 (u_pad_bridge_rx), pin centre 49.985. NOTE: the
    # padring15 DRC summary names the ENABLE_H head, but the
    # generator's named ENABLE_H centre is 35.59, which sits
    # at x 1783.59 on this pad and carries NO marker; guard
    # placement follows the measured geometry, and the
    # discrepancy is recorded in the run record. The per-pin
    # gap (±0.35) lets a tie jog into the shoulder zone beside
    # the stem; guards fill the gap at the shoulder heights
    # (y 24.14-24.685 = head top 24.545 + 0.14 spacing, down
    # to stem top 24.28 - 0.14) except the stem's access
    # channel (SHOULDER_GUARD_CHANNEL_HALF below), so a tie
    # can still rise through the channel to the pin but
    # cannot jog under the shoulder.
    # Candidate A (default) guards the one measured pin
    # only -- the only placement justified by the measured
    # count of 1 (repo rule: no transform without a named
    # mismatch). Candidate B guards every south stub pin;
    # it is committed as a comparison candidate only and is
    # NOT justified by the count. DRT risk is real (see
    # history above); neither candidate is proven until a
    # padring16 run shows DRT 0 and KLayout m2.2 0 in the
    # same run, with the south-pin opens/unrouted counts
    # read from that run's summary.
    for origin, centre in _shoulder_guard_pins():
        c = origin + centre
        g1, g2 = round(c - 0.35, 3), round(c + 0.35, 3)
        ch1 = round(c - SHOULDER_GUARD_CHANNEL_HALF, 3)
        ch2 = round(c + SHOULDER_GUARD_CHANNEL_HALF, 3)
        obs.append(["met2", g1, 24.14, ch1, 24.685])
        obs.append(["met2", ch2, 24.14, g2, 24.685])
    return obs


def gen_config(lists):
    cfg = {
        "//": ("LibreLane Chip-flow pad ring for nce_die_chip_top "
               "(gate G-02). GENERATED by scripts/gen_die_pad_ring.py. "
               "Die outline kept at 2413x2424 um, core 1913x1924 um, "
               "250 um/side band: pad height 197.965 um + 20 um edge "
               "spacing + ~32 um inner channel. Knobs copied from the "
               "proven dieA_padband1 config; PAD_* values are "
               "design-supplied (the open PDK config provides no "
               "Chip-flow defaults and no KLayout seal-ring script; "
               "flow/nce_die_chip/sealring.py wraps the PDK Magic "
               "seal-ring generator, outer edge on the die outline). "
               "NOT fab-ready. See docs/fab_ready/"
               "DIE_A_PAD_ALLOCATION.md."),
        "meta": {"version": 2, "flow": "Chip"},
        "DESIGN_NAME": "nce_die_chip_top",
        "PDK": "sky130A",
        "STD_CELL_LIBRARY": "sky130_fd_sc_hd",
        "CLOCK_PERIOD": 40.0,
        "CLOCK_PORT": "pad_clk",
        "VERILOG_FILES": VERILOG_FILES,
        "PNR_SDC_FILE": "dir::chip_pnr.sdc",
        "SIGNOFF_SDC_FILE": "dir::chip.sdc",
        "FP_SIZING": "absolute",
        "DIE_AREA": [0, 0, 2413, 2424],
        "CORE_AREA": [250, 250, 2163, 2174],
        "FP_CORE_UTIL": 15,
        "PL_TARGET_DENSITY_PCT": 40,
        "GRT_ADJUSTMENT": 0.4,
        "GRT_ALLOW_CONGESTION": True,
        "GRT_ANTENNA_REPAIR_JUMPER_ONLY": True,
        "DRT_ANTENNA_REPAIR_ITERS": 8,
        # Slew/cap repair margins: run dieA_padring8 left 13 slew
        # + 1 cap violations at max_ss on one weak mux net with
        # antenna diodes (slew 1.567 vs 1.495 limit). PnR repair
        # margins only; signoff limits unchanged. Post-GPL margin
        # stays at the proven 45/20 (60/40 killed repair_design
        # in run dieA_padring9); the increase is post-GRT only.
        "DESIGN_REPAIR_MAX_SLEW_PCT": 45,
        "DESIGN_REPAIR_MAX_CAP_PCT": 20,
        "GRT_DESIGN_REPAIR_MAX_SLEW_PCT": 40,
        "GRT_DESIGN_REPAIR_MAX_CAP_PCT": 40,
        "GRT_RESIZER_HOLD_SLACK_MARGIN": 0.05,
        "PL_RESIZER_HOLD_SLACK_MARGIN": 0.1,
        "RSZ_CORNERS": [
            "nom_tt_025C_1v80", "nom_ss_100C_1v60", "nom_ff_n40C_1v95",
            "max_ss_100C_1v60", "max_tt_025C_1v80", "max_ff_n40C_1v95",
        ],
        "VDD_NETS": ["VCCD"],
        "GND_NETS": ["VSSD"],
        # No PDN core ring. Without any strap the VCCD/VSSD
        # power pads were dead w.r.t. the core (runs to
        # dieA_padring14). PDN_CORE_RING + CONNECT_TO_PADS was
        # tried first (run dieA_padring15): pdngen drew the
        # ring but no pad straps, and check_power_grid reported
        # every rail shape unconnected, also with met3 straps
        # landing on the ring. The pad_cfg.tcl met3 straps
        # instead land directly on the first PDN grid strap
        # inside each core edge, joining the four per-side
        # ring segments through the core grid. Wrapper models
        # VCCD/VSSD as the single core nets, so LVS verifies
        # the join.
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
        "PAD_EDGE_SPACING": 20.0,
        # Custom pad placement: rows shifted to corner
        # inner-edge alignment (see pad_cfg.tcl header).
        # Without it every ring rail is misaligned at the
        # corners and the corner VSSIO stub shorts into the
        # VCCHIB rail (run dieA_padring10).
        "PAD_CFG": "dir::pad_cfg.tcl",
        # Met2 obstructions in the outer edge channel, one
        # band per side, leaving a 1 um gap at the pad pin
        # stub tips and a 6 um routing channel inside the
        # seal. Run dieA_padring10 KLayout DRC: 11x m2.2,
        # all pin-access notches where a horizontal met2
        # tie wire partially overlapped a DM[0] stub head
        # (head wider than the LEF pin rect). The band
        # forces horizontal met2 away from stub heads;
        # vertical pin access crosses the 1 um gap, and
        # met1/met3 remain free in the channel.
        # South/north rows sit at y=26.035 / 2397.965 after
        # alignment (stub tips 24.0 / 2400.0, seal inner
        # edge 6 / 2418); east/west columns at x=2193 /
        # 22.035 (stub tips 2393.0 / 20.0, seal 2407 / 6).
        # Run dieA_padring11 (1 um gap at stub tips) still
        # gave 22 m2.2: horizontal met2 ran in the gap and
        # notched against the stub sides below the DM[0]
        # head. Bands now cover the stub-tip/head zone
        # (south y24.0-24.83, north 2399.17-2400, west
        # x20-20.83, east 2392.17-2393) so pin access is
        # via met1/met3 onto the stub inside the pad edge,
        # and horizontal met2 stays in the 6 um channel
        # inside the seal.
        "ROUTING_OBSTRUCTIONS": met2_edge_obstructions(),
        "DRT_SAVE_DRC_REPORT_ITERS": 8,
        # Identical same-side power pads are permutable in
        # LVS; signal pins are not (see netgen_setup.tcl).
        "NETGEN_SETUP": "dir::netgen_setup.tcl",
        # Density deck shipped in the PDK but not wired by
        # default; it reads $top_cell, the step passes
        # topcell, so define both. Filler generation remains
        # unset in this PDK (density is checked, not fixed).
        "KLAYOUT_DENSITY_RUNSET":
            "pdk_dir::libs.tech/klayout/drc/met_min_ca_density.lydrc",
        "KLAYOUT_DENSITY_DEFINES": {"top_cell": "nce_die_chip_top"},
        "KLAYOUT_DENSITY_THREADS": 4,
        # In-flow KLayout DRC at 10 threads stalled >70 min
        # on the sealed GDS (run dieA_padring10); 4 threads
        # bounds memory on the EDA host.
        "KLAYOUT_DRC_THREADS": 4,
        # Place IO terminals on the pad ports, else global
        # placement fails on unplaced top-level ports (GPL-0326,
        # run dieA_padring6).
        "PAD_PLACE_IO_TERMINALS": [
            GPIO_CELL + "/PAD",
        ] + [cell + "/" + port for _, cell, port, _ in POWER],
        "PAD_SITE_NAME": "sky130_ef_io_site",
        "PAD_CORNER_SITE_NAME": "sky130_ef_io_corner_site",
        "PAD_FAKE_SITES": {
            "sky130_ef_io_site": [1.0, 197.965],
            # Corner site must match the corner cell (200x204 um):
            # the placer subtracts corner-site width/height from
            # each side; a 1 um width overflows the IO row
            # (PAD-0119, run dieA_padring4).
            "sky130_ef_io_corner_site": [200.0, 204.0],
        },
        "PAD_LEFS": [
            "pdk_dir::libs.ref/sky130_fd_io/lef/sky130_ef_io.lef",
            "pdk_dir::libs.ref/sky130_fd_io/lef/sky130_fd_io.lef",
        ],
        # fd_io first: ef_io cells reference fd_io overlay cells,
        # and Magic errors on undefined subcells if ef_io is read
        # first (run dieA_padring7, stage 59).
        "PAD_GDS": [
            "pdk_dir::libs.ref/sky130_fd_io/gds/sky130_fd_io.gds",
            "pdk_dir::libs.ref/sky130_fd_io/gds/sky130_ef_io.gds",
        ],
        "PAD_VERILOG_MODELS": [
            "pdk_dir::libs.ref/sky130_fd_io/verilog/sky130_ef_io.v",
        ],
        # Pad liberty for signoff STA (dieA_padring16 candidate,
        # NOT yet rerun in the full flow): the flow loaded no
        # pad liberty, so the pad was a blackbox to STA and the
        # clock had to be defined at u_pad_clk/IN with pad delay
        # excluded. The PDK's gpiov2 liberty names its cell
        # sky130_ef_io__gpiov2_pad_wrapped, not the plain cell
        # this design instantiates, so it cannot be loaded
        # directly. The arc stub in pad_arc/ declares the plain
        # cell with the PAD->IN NLDM blocks copied verbatim
        # from that PDK file (tt corner, the only one published
        # at this design's 1.80 V / 3.30 V); see its header for
        # provenance and the OpenSTA mini-design proof (clock
        # at the port propagates, 1.30 ns pad delay, identical
        # to the wrapped liberty). The tt arc is used at every
        # corner, a stated approximation. PnR SDC keeps the
        # proven IN-pin clock root for CTS. Candidate until a
        # padring16 signoff STA run shows propagated reg-to-reg
        # paths with the pad arc in the path.
        "EXTRA_LIBS": [
            "dir::pad_arc/sky130_ef_io__gpiov2_pad_arc.lib",
        ],
        "PAD_SPICE_MODELS": [
            "pdk_dir::libs.ref/sky130_fd_io/spice/sky130_fd_io.spice",
        ],
        "PAD_CDLS": [
            "pdk_dir::libs.ref/sky130_fd_io/cdl/sky130_ef_io.cdl",
        ],
        # Pad macros have optional outputs (IN_H, analog ESD taps,
        # TIE_HI/LO_ESD; IN on output pads) intentionally left
        # unconnected -- 36 critical disconnected pins otherwise
        # (run dieA_padring7, stage 48). Signal/power pins are all
        # connected; this ignores only the macro optional pins.
        "IGNORE_DISCONNECTED_MODULES": [
            "sky130_fd_sc_hd__conb_1",
            GPIO_CELL,
        ] + [cell for _, cell, _, _ in POWER],
        # Magic reads the full PDK IO GDS libraries and reports
        # library-cell errors (unclosed boundary, cell placed on
        # itself) that are not in this design; with error capture
        # on, streamout is fatal after "GDS Write Complete"
        # (runs dieA_padring7/8). Capture off; the log is still
        # archived and DRC/LVS/XOR check the result.
        "MAGIC_CAPTURE_ERRORS": False,
        # IO cells are PDK library cells: blackbox them for Magic
        # DRC (maglef views) and abstract them for SPICE extraction.
        # Without this, Magic DRC flattens IO internals (1,129,231
        # library-internal errors, run dieA_padring8) and extraction
        # fragments the abutment ring rails per side (LVS 59).
        # KLayout DRC still checks the full merged GDS.
        "MAGIC_DRC_MAGLEFS": [
            "pdk_dir::libs.ref/sky130_fd_io/maglef/" + cell + ".mag"
            for cell in [GPIO_CELL, CORNER_CELL]
            + [cell for _, cell, _, _ in POWER]
            + ["sky130_ef_io__com_bus_slice_20um",
               "sky130_ef_io__com_bus_slice_10um",
               "sky130_ef_io__com_bus_slice_5um",
               "sky130_ef_io__com_bus_slice_1um"]
        ],
        "MAGIC_EXT_ABSTRACT_CELLS": ["sky130_ef_io__.*"],
        "KLAYOUT_SEALRING_SCRIPT": "dir::sealring.py",
        "RUN_KLAYOUT_DRC": True,
        "RUN_LINTER": True,
        "RUN_LVS": True,
        # Corner cells are metal-only rail overlays with no
        # connected pins in the schematic (placer-inserted,
        # disconnected in the pnl) and extract to no device
        # under IO abstraction, so netgen reports the four
        # instances unmatched (run dieA_padring11: nets
        # 84708 = 84708, pins equivalent, device diff = the
        # 4 corners only). Ignoring the class models exactly
        # that; every other cell is compared.
        "LVS_IGNORE_CELLS": ["sky130_ef_io__corner_pad"],
        "RUN_MAGIC_DRC": True,
        "LINTER_INCLUDE_PDK_MODELS": True,
    }
    return cfg


def gen_pin_list(pads, powers, lists):
    order = {}
    for side in SIDES:
        for i, inst in enumerate(lists[side]):
            order[inst] = (side, i)
    buf = io.StringIO()
    w = csv.writer(buf)
    w.writerow(["pad_port", "instance", "cell", "core_signal",
                "direction", "side", "position_on_side"])
    for core_net, port, inst, direction, side in pads:
        w.writerow([port, inst, GPIO_CELL, core_net, direction,
                    side, order[inst][1]])
    for inst, cell, port, side, rail in powers:
        w.writerow([port, inst, cell, rail, "power", side,
                    order[inst][1]])
    for corner in ["sw", "se", "ne", "nw"]:
        w.writerow(["", f"u_pad_corner_{corner}", CORNER_CELL, "",
                    "corner", corner, ""])
    return buf.getvalue()


def gen_allocation_csv():
    buf = io.StringIO()
    w = csv.writer(buf)
    w.writerow(["pin", "bit", "direction", "group",
                "lot_wirebond", "product_bump", "in_264"])
    total = 0
    for name, width, direction, group, lot, product in SIGNALS:
        for bit in range(width):
            pin = name if width == 1 else f"{name}[{bit}]"
            w.writerow([pin, bit if width > 1 else "", direction,
                        group, lot, product, "yes"])
            total += 1
    assert total == 264, total
    for name, direction, side in TEST_PINS:
        w.writerow([name, "", direction, "test_reserve",
                    f"pad_{side}", "bump", "no"])
    for name, direction, side in BRIDGE_PINS:
        w.writerow([name, "", direction, "bridge_endpoint",
                    f"pad_{side}", "bump", "no"])
    for name, width, direction, group, lot, product in PRODUCT_ADDED:
        w.writerow([name, "", direction, group, lot, product, "no"])
    return buf.getvalue()


def main():
    pads = direct_pads()
    powers = power_pads()
    lists = side_lists(pads, powers)
    outputs = {
        "rtl/top/nce_die_chip_top.sv": gen_rtl(pads, powers),
        "rtl/top/nce_die_pad_blackbox.v": gen_blackbox(),
        "flow/nce_die_chip/config.json":
            json.dumps(gen_config(lists), indent=2) + "\n",
        "flow/nce_die_chip/pin_list.csv":
            gen_pin_list(pads, powers, lists),
        "docs/fab_ready/DIE_A_PAD_ALLOCATION.csv": gen_allocation_csv(),
    }
    for rel, content in outputs.items():
        path = os.path.join(ROOT, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(content)
        print(f"wrote {rel}")
    widths = {}
    for side in SIDES:
        w = 2 * 200.0
        for inst in lists[side]:
            w += 75.0 if "_pad_v" in inst and inst not in \
                [p[2] for p in pads] else 80.0
        widths[side] = w
    print(f"signal/test pads {len(pads)} power pads {len(powers)} "
          f"corners 4 total {len(pads) + len(powers) + 4}")
    for side in SIDES:
        print(f"{side}: {len(lists[side])} pads")


if __name__ == "__main__":
    main()
