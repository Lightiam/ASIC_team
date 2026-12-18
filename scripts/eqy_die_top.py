#!/usr/bin/env python3
"""Generate equivalence-checking artefacts for nce_die_top RTL vs netlist.

Decomposition
-------------
The only falling-edge registers in the RTL are the input boundary
registers in rtl/top/nce_die_top.sv (140 bits, no reset).  In the
synthesized netlist they are dfxtp cells clocked by dedicated inverters
of clk_i.  Formal strategies that use formalff -clk2ff abort when one
clock is used with both polarities, so both designs are transformed:
boundary registers are removed and their Q signals become shared
per-bit primary inputs.  Equivalence of the boundary registers
themselves is checked by enumeration in this script (same D primary
input, inverted clk_i, no reset/enable in either design; the 6 prot
bits are absent in the gate netlist because they are unused
downstream).  Downstream equivalence for every boundary-input sequence
plus boundary equivalence gives full equivalence.

Matching
--------
Gold flop Q wires are vectors, gate flop Q wires are per-bit, and
flattening the formal cell models renames gate Q wires.  Two changes
fix matching: `splitnets` in the gold script, and a techmap (written
next to the generated scripts) mapping the three flop cell types to
fine-grained $_DFF_P_ / $_DFF_PN0_ / $_DFF_PN1_ cells so gate Q wire
names survive flattening.  With both, equiv_make finds 12,782 $equiv
cells (12,840 matched wire names) instead of 257.

Init scope
----------
Both scripts end with `zinit -all`.  Any proof from these artefacts is
equivalence from the zero-initialized state for every input sequence
(rst_ni included), composed with the boundary enumeration.  It is not
power-up X-state equivalence for non-reset state.

Generated files (in --out)
--------------------------
boundary_report.txt        boundary enumeration result
flop_techmap.v             flop cell techmap rules
nce_die_top_synth_custom.eqy   EQY config (pdr, bitwuzla, sat)
gold_only.ys / gate_only.ys    transform pre-runs (stat)
equiv_gold.ys / equiv_gate.ys  transform + write_rtlil
equiv_simple.ys            equiv_make + equiv_simple + equiv_status

Run notes (observed 2026-12-17, host yosys/eqy 0.71, container 0.62)
--------------------------------------------------------------------
- Host EQY 0.71 segfaults in the partition phase on this design;
  partition in the LibreLane 3.0.17 container (eqy -f -m), then solve
  on the host with `make -C <workdir> -f strategies.mk -k -j 4`.
  Do not use `eqy -c` on the host: it re-partitions and segfaults.
  The container image has no make and no bitwuzla.
- EQY partition phase took 44-59 min under load and a 10-26 GB
  workdir; check disk before starting.
- equiv_simple has no per-cell timeout and can grind on individual
  cones; run it bounded externally and count success/failed lines.
- Do not set RUN_EQY in the LibreLane config: the in-flow generic
  script fails on the boundary registers and the image lacks
  make/bitwuzla.
"""
import argparse
import hashlib
import json
import pathlib
import re

# RTL boundary registers: Q signal -> (D primary input, width)
BOUNDARY = [
    ("awaddr_bnd_q", "s_axi_awaddr_i", 32),
    ("awprot_bnd_q", "s_axi_awprot_i", 3),
    ("wdata_bnd_q", "s_axi_wdata_i", 32),
    ("wstrb_bnd_q", "s_axi_wstrb_i", 4),
    ("araddr_bnd_q", "s_axi_araddr_i", 32),
    ("arprot_bnd_q", "s_axi_arprot_i", 3),
    ("mem_rsp_valid_bnd_q", "mem_rsp_valid_i", 1),
    ("mem_rsp_rdata_bnd_q", "mem_rsp_rdata_i", 32),
    ("mem_rsp_error_bnd_q", "mem_rsp_error_i", 1),
]

FLOP_TECHMAP = """\
(* techmap_celltype = "sky130_fd_sc_hd__dfxtp_2" *)
module _TECHMAP_REPLACE_dfxtp (Q, CLK, D);
    input CLK, D;
    output Q;
    $_DFF_P_ _TECHMAP_REPLACE_ (.C(CLK), .D(D), .Q(Q));
endmodule
(* techmap_celltype = "sky130_fd_sc_hd__dfrtp_2" *)
module _TECHMAP_REPLACE_dfrtp (Q, CLK, D, RESET_B);
    input CLK, D, RESET_B;
    output Q;
    $_DFF_PN0_ _TECHMAP_REPLACE_ (.C(CLK), .R(RESET_B), .D(D), .Q(Q));
endmodule
(* techmap_celltype = "sky130_fd_sc_hd__dfstp_2" *)
module _TECHMAP_REPLACE_dfstp (Q, CLK, D, SET_B);
    input CLK, D, SET_B;
    output Q;
    $_DFF_PN1_ _TECHMAP_REPLACE_ (.C(CLK), .R(SET_B), .D(D), .Q(Q));
endmodule
"""


def bitname(sig, width, i):
    return sig if width == 1 else f"{sig}[{i}]"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default=str(pathlib.Path.home() / "ASIC_reset"))
    ap.add_argument("--netlist", default=None,
                    help="synthesized netlist (default: dieA_padband1 run)")
    ap.add_argument("--formal-pdk", required=True,
                    help="formal_pdk.v from eqy.formal_pdk_proc")
    ap.add_argument("--config", default="flow/nce_die/config_padband.json")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    repo = pathlib.Path(args.repo)
    netlist = pathlib.Path(args.netlist) if args.netlist else (
        repo / "flow/nce_die/runs/dieA_padband1/06-yosys-synthesis"
        / "nce_die_top.nl.v")
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)

    expected = {}
    for q, d, w in BOUNDARY:
        for i in range(w):
            expected[bitname(d, w, i)] = bitname(q, w, i)

    txt = netlist.read_text()
    sha = hashlib.sha256(txt.encode()).hexdigest()
    cells = []
    for m in re.finditer(r"(sky130_fd_sc_hd__\w+) (_\d+_) \((.*?)\);",
                         txt, re.S):
        pins = dict(re.findall(r"\.(\w+)\(([^)]*)\)", m.group(3)))
        pins = {k: v.strip().strip("\\").strip() for k, v in pins.items()}
        cells.append((m.group(1), m.group(2), pins))

    inv_clk_nets = {p["Y"] for t, n, p in cells
                    if re.match(r"sky130_fd_sc_hd__inv_\d+$", t)
                    and p.get("A") == "clk_i"}
    boundary_cells = [(t, n, p) for t, n, p in cells
                      if t.startswith("sky130_fd_sc_hd__dfxtp")
                      and p.get("CLK") in inv_clk_nets]

    report = [f"netlist {netlist}",
              f"netlist sha256 {sha}",
              f"inverter-of-clk_i nets: {len(inv_clk_nets)}",
              f"boundary dfxtp cells on inverted clk_i: "
              f"{len(boundary_cells)}"]
    seen_d, problems, gate_bits = {}, [], []
    for t, n, p in boundary_cells:
        d, q = p.get("D"), p.get("Q")
        if d not in expected:
            problems.append(f"unexpected D {d} cell {n}")
            continue
        if d in seen_d:
            problems.append(f"duplicate D {d}")
        seen_d[d] = n
        gold_q = expected[d]
        if not re.match(r"_\d+_$", q) and q != gold_q \
                and q != f"u_host_frontend.{d}":
            problems.append(f"Q name mismatch D={d} Q={q} "
                            f"expected {gold_q}")
        gate_bits.append((n, q, gold_q, d))

    missing = sorted(set(expected) - set(seen_d))
    report.append(f"expected boundary bits (RTL): {len(expected)}")
    report.append(f"present in gate: {len(seen_d)}")
    report.append(f"missing in gate: {missing}")
    for sig in ["s_axi_awprot_i", "s_axi_arprot_i"]:
        occ = len(re.findall(re.escape(sig), txt))
        report.append(f"{sig} occurrences in netlist text: {occ}")
    report.append(f"problems: {problems if problems else 'none'}")
    assert not problems, problems
    assert set(missing) == {f"s_axi_awprot_i[{i}]" for i in range(3)} | \
        {f"s_axi_arprot_i[{i}]" for i in range(3)}, missing
    assert len(gate_bits) == 134

    cfg = json.loads((repo / args.config).read_text())
    rtl_paths = [str((repo / "flow/nce_die"
                      / f.replace("dir::", "")).resolve())
                 for f in cfg["VERILOG_FILES"]]
    assert len(rtl_paths) == 29, len(rtl_paths)

    gold_lines = [
        "read_verilog -formal -sv " + " ".join(rtl_paths),
        "hierarchy -top nce_die_top",
        "proc",
        "prep -top nce_die_top -flatten",
        "memory_map",
        "async2sync",
    ] + [f"delete w:{q} %ci1 t:$dff %i"
         for q, d, w in BOUNDARY if "prot" not in q] + [
        "cd nce_die_top",
    ]
    for q, d, w in BOUNDARY:
        if "prot" in q:
            continue
        gold_lines.append(f"rename {q} {q}_int")
        for i in range(w):
            b = bitname(q, w, i)
            src = f"{q}_int" if w == 1 else f"{q}_int[{i}]"
            gold_lines += [f"add -input {b} 1",
                           f"connect -set {src} {b}"]
    gold_lines += ["splitnets", "zinit -all"]

    techmap_path = out / "flop_techmap.v"
    gate_lines = [
        f"read_verilog -formal -sv {args.formal_pdk} {netlist}",
        "hierarchy -top nce_die_top",
        f"techmap -map {techmap_path}",
        "proc",
        "prep -top nce_die_top -flatten",
        "memory_map",
        "async2sync",
    ] + [f"delete w:{qwire} %ci1 t:$_DFF_P_ %i"
         for n, qwire, gold_q, d in gate_bits] + [
        "cd nce_die_top",
    ]
    for n, qwire, gold_q, d in gate_bits:
        int_name = gold_q.replace("[", "_int[") if "[" in gold_q \
            else gold_q + "_int"
        gate_lines += [f"rename {qwire} {int_name}",
                       f"add -input {gold_q} 1",
                       f"connect -set {int_name} {gold_q}"]
    gate_lines.append("zinit -all")

    eqy = ["[gold]"] + gold_lines + ["", "[gate]"] + gate_lines + [
        "",
        "[collect nce_die_top]",
        "solo *accumulator_update_o*",
        "",
        "[strategy pdr]",
        "use sby",
        "timeout 240",
        "engine abc pdr -rfi",
        "",
        "[strategy bitwuzla]",
        "use sby",
        "timeout 240",
        "depth 10",
        "engine smtbmc bitwuzla",
        "",
        "[strategy sat]",
        "use sat",
        "depth 5",
        "",
    ]

    techmap_path.write_text(FLOP_TECHMAP)
    (out / "nce_die_top_synth_custom.eqy").write_text("\n".join(eqy))
    (out / "boundary_report.txt").write_text("\n".join(report) + "\n")
    (out / "gold_only.ys").write_text("\n".join(gold_lines) + "\nstat\n")
    (out / "gate_only.ys").write_text("\n".join(gate_lines) + "\nstat\n")
    (out / "equiv_gold.ys").write_text(
        "\n".join(gold_lines) + f"\nwrite_rtlil {out}/equiv_gold.il\n")
    (out / "equiv_gate.ys").write_text(
        "\n".join(gate_lines) + f"\nwrite_rtlil {out}/equiv_gate.il\n")
    (out / "equiv_simple.ys").write_text("\n".join([
        f"read_rtlil {out}/equiv_gold.il",
        "rename nce_die_top gold",
        f"read_rtlil {out}/equiv_gate.il",
        "rename nce_die_top gate",
        "equiv_make gold gate equiv",
        "hierarchy -top equiv",
        "equiv_simple",
        "equiv_status",
        "",
    ]))
    print("\n".join(report))
    print("wrote artefacts to", out)


if __name__ == "__main__":
    main()
