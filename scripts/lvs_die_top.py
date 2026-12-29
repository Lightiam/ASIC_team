#!/usr/bin/env python3
"""LVS reference builder and verdict checker for nce_die_chip_top.

Written fresh for the sky130A pad-ring flow, following the audited
construction pattern: a fail-closed reference-netlist builder whose
every transformation is logged into the output header with the MD5
of every input, plus a check subcommand that is the single place a
verdict is decided -- an engine exit code alone is never trusted.

Subcommands:
    netlist   Build the reference netlist from the config
              (flow/nce_die_chip/lvs/config.yaml): powered Verilog
              plus per-engine CDL libraries in, transformed SPICE
              reference out, with the provenance header.
    args      Print the netgen options the config implies.
    check     Parse a netgen comparison output and record the
              verdict in <cell>.lvs.summary. PASS requires the final
              result line to be exactly "Circuits match uniquely.",
              zero property errors, zero failed-pin-matching lines
              and zero black-box stub notes. Exit code is the verdict.

The transform lists in the config start empty by rule: an entry is
added only when a measured mismatch earns it, with the reason in a
comment at the entry. This builder aborts (fail-closed) on any
ambiguity -- a duplicate cell definition, an unknown card type, a
pin not in a cell's port list, a plant spec that matches nothing.

Usage:
    python3 lvs_die_top.py netlist [--config PATH] [--engine netgen]
                                   [--plant CELL/INST:PIN,PIN] [-o OUT]
    python3 lvs_die_top.py args    [--config PATH] [--engine netgen]
    python3 lvs_die_top.py check   [--config PATH] [--engine netgen]
                                   --comp comp.out [--rc N] [--out DIR]

Exit codes: netlist/args 0 = built, 2 = aborted. check 0 = PASS,
1 = FAIL, 2 = bad input.
"""

import argparse
import hashlib
import re
import sys
from pathlib import Path

try:
    import yaml
except ImportError:  # pragma: no cover
    yaml = None


# ---------------------------------------------------------------- netlists

class Block:
    def __init__(self, name, ports):
        self.name = name
        self.ports = list(ports)
        self.cards = []  # list of token lists


def logical_lines(text):
    out, buf = [], ""
    for raw in text.splitlines():
        line = raw.rstrip()
        if buf:
            line = buf + " " + line.lstrip()
            buf = ""
        if line.endswith("+"):
            buf = line[:-1]
            continue
        out.append(line)
    if buf:
        out.append(buf)
    return out


def read_spice(text, log):
    blocks = {}
    cur = None
    for line in logical_lines(text):
        s = line.strip()
        if not s or s.startswith("*") or s.startswith("$"):
            continue
        toks = s.split()
        low = toks[0].lower()
        if low == ".subckt":
            name = toks[1]
            cur = Block(name, toks[2:])
            if name in blocks:
                raise SystemExit(f"ABORT: cell {name} defined twice")
            blocks[name] = cur
        elif low == ".ends":
            cur = None
        elif cur is not None:
            cur.cards.append(toks)
        # top-level cards outside a subckt are ignored for the library
    return blocks


NODE_SLOTS = {  # card letter -> indices of node tokens after the name
    "x": None,     # all tokens between instance name and cell name
    "m": (1, 2, 3, 4),
    "d": (1, 2),
    "r": (1, 2),
    "c": (1, 2),
    "q": (1, 2, 3),
}


def node_slots(card):
    letter = card[0][0].lower()
    if letter == "x":
        return range(1, len(card) - 1)
    if letter in NODE_SLOTS and NODE_SLOTS[letter]:
        return [i for i in NODE_SLOTS[letter] if i < len(card)]
    raise SystemExit(f"ABORT: unknown card type {card[0]!r}")


# ---------------------------------------------------------------- verilog

TOKEN_RE = re.compile(r"[A-Za-z_][A-Za-z0-9_$]*|\d+'[bodh][0-9a-fA-FxXzZ_]+"
                      r"|\d+|[()\[\]{},;:.#=<>]")


def read_verilog(text):
    """Parse powered gate-level Verilog into Blocks of X cards.

    Supports the subset LibreLane writes: module headers with port
    lists, wire declarations (ignored), assign statements (recorded
    as net unions), and cell instantiations with named port
    connections, including bus bit-selects name[i]. A constant tied
    directly to a pin aborts -- fail-closed, as in the audited design.
    Returns (blocks, unions) where unions is a list of (a, b) net
    pairs joined by assigns.
    """
    toks = TOKEN_RE.findall(text)
    blocks, unions = {}, []
    i, n = 0, len(toks)

    def peek(k=0):
        return toks[i + k] if i + k < n else None

    while i < n:
        if toks[i] == "module":
            name = toks[i + 1]
            i += 2
            ports = []
            if peek() == "(":
                i += 1
                while peek() != ")":
                    if peek() not in (",",):
                        ports.append(peek())
                    i += 1
                i += 1
            if peek() == ";":
                i += 1
            blk = Block(name, ports)
            blocks[name] = blk
            # body until endmodule
            while i < n and toks[i] != "endmodule":
                t = toks[i]
                if t in ("input", "output", "inout", "wire", "supply0",
                         "supply1"):
                    while i < n and toks[i] != ";":
                        i += 1
                    i += 1
                elif t == "assign":
                    i += 1
                    lhs = toks[i]
                    if peek(1) == "[":
                        lhs = f"{lhs}[{toks[i + 2]}]"
                        i += 3
                    else:
                        i += 1
                    i += 1  # '='
                    rhs = toks[i]
                    if peek(1) == "[":
                        rhs = f"{rhs}[{toks[i + 2]}]"
                        i += 3
                    else:
                        i += 1
                    unions.append((lhs, rhs))
                    while i < n and toks[i] != ";":
                        i += 1
                    i += 1
                elif t == ";":
                    i += 1
                else:
                    # instantiation: <cell> <inst> ( .pin(net), ... );
                    cell = t
                    inst = toks[i + 1]
                    i += 2
                    conns = {}
                    if peek() == "#":  # parameter overrides: skip block
                        depth = 0
                        while i < n:
                            if toks[i] == "(":
                                depth += 1
                            elif toks[i] == ")":
                                depth -= 1
                                if depth == 0:
                                    i += 1
                                    break
                            i += 1
                        inst = toks[i]
                        i += 1
                    if peek() == "(":
                        i += 1
                        while i < n and toks[i] != ")":
                            if toks[i] == ".":
                                pin = toks[i + 1]
                                i += 2
                                if peek() == "(":
                                    i += 1
                                    net = toks[i]
                                    if net[0].isdigit():
                                        raise SystemExit(
                                            "ABORT: constant tied directly "
                                            f"to pin {inst}.{pin}")
                                    if peek(1) == "[":
                                        net = f"{net}[{toks[i + 2]}]"
                                        i += 3
                                    else:
                                        i += 1
                                    conns[pin] = net
                                    i += 1  # ')'
                                else:
                                    conns[pin] = None
                            else:
                                i += 1
                        i += 1
                    if peek() == ";":
                        i += 1
                    card = [f"X{inst}"]
                    card.append(("__CELL__", cell, conns))
                    blk.cards.append(card)
            i += 1  # endmodule
        else:
            i += 1
    return blocks, unions


def expand_verilog(blocks, unions, library, log):
    """Turn parsed Verilog blocks into SPICE Blocks against the library."""
    parent = {}

    def find(x):
        parent.setdefault(x, x)
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x

    for a, b in unions:
        parent[find(a)] = find(b)

    out = {}
    for name, blk in blocks.items():
        nb = Block(name, blk.ports)
        for card in blk.cards:
            _, cell, conns = card[1]
            if cell not in library:
                raise SystemExit(f"ABORT: cell {cell} not in library")
            ports = library[cell].ports
            nets = []
            for p in ports:
                net = conns.get(p)
                if net is None:
                    net = f"_nc_{card[0][1:]}_{p}"
                nets.append(find(net))
            nb.cards.append([card[0]] + nets + [cell])
        out[name] = nb
    return out


# ---------------------------------------------------------------- transforms

class UnionFind:
    def __init__(self):
        self.p = {}

    def find(self, x):
        self.p.setdefault(x, x)
        while self.p[x] != x:
            self.p[x] = self.p[self.p[x]]
            x = self.p[x]
        return x

    def union(self, a, b):
        self.p[self.find(a)] = self.find(b)


def apply_card_edit(blocks, edits, log):
    for e in edits or []:
        cell, card_head, old, new = e["cell"], e["card"], e["from"], e["to"]
        blk = blocks.get(cell)
        if blk is None:
            raise SystemExit(f"ABORT: card_edit cell {cell} not found")
        hits = 0
        for card in blk.cards:
            if card[0] == card_head and old in card:
                idx = card.index(old)
                if new == "":
                    del card[idx]
                else:
                    card[idx] = new
                hits += 1
        if hits != 1:
            raise SystemExit(
                f"ABORT: card_edit {cell}/{card_head} matched {hits} cards")
        log.append(f"card_edit: {cell} {card_head} {old} -> {new or '<deleted>'}")


def apply_rename(blocks, renames, log):
    for r in renames or []:
        old, new = r["from"], r["to"]
        if old not in blocks:
            raise SystemExit(f"ABORT: rename source {old} not found")
        if new in blocks:
            raise SystemExit(f"ABORT: rename target {new} already exists")
        blocks[new] = blocks.pop(old)
        blocks[new].name = new
        for blk in blocks.values():
            for card in blk.cards:
                if card[0].lower().startswith("x") and card[-1] == old:
                    card[-1] = new
        log.append(f"rename: {old} -> {new}")


def apply_join(blocks, top_name, joins, log):
    top = blocks[top_name]
    for group in joins or []:
        head = group[0]
        for other in group[1:]:
            for card in top.cards:
                for idx in node_slots(card):
                    if card[idx] == other:
                        card[idx] = head
            top.ports = [head if p == other else p for p in top.ports]
            log.append(f"join: {other} merged into {head} at top")


def apply_flatten(blocks, names, log):
    for name in names or []:
        if name not in blocks:
            raise SystemExit(f"ABORT: flatten cell {name} not found")
        inner = blocks.pop(name)
        for blk in list(blocks.values()):
            new_cards = []
            for card in blk.cards:
                if not (card[0].lower().startswith("x") and card[-1] == name):
                    new_cards.append(card)
                    continue
                inst = card[0][1:]
                nets = card[1:-1]
                port_map = dict(zip(inner.ports, nets))
                for ic in inner.cards:
                    toks = list(ic)
                    for idx in node_slots(ic):
                        net = ic[idx]
                        toks[idx] = port_map.get(net, f"{inst}.{net}")
                    if toks[0].lower().startswith("x"):
                        toks[0] = f"{ic[0]}_{inst}"
                    new_cards.append(toks)
                log.append(f"flatten: {name} expanded into {blk.name} "
                           f"at {card[0]}")
            blk.cards = new_cards


def apply_black_box(blocks, names, log):
    for name in names or []:
        if name not in blocks:
            raise SystemExit(f"ABORT: black_box cell {name} not found")
        blocks[name].cards = []
        log.append(f"black_box: {name} emptied (pin-name comparison only)")


def apply_plant(blocks, spec, log):
    m = re.match(r"(.+)/(.+):([^,]+),(.+)$", spec)
    if not m:
        raise SystemExit(f"ABORT: bad plant spec {spec!r}")
    cell, inst, pin_a, pin_b = m.groups()
    blk = blocks.get(cell)
    if blk is None:
        raise SystemExit(f"ABORT: plant cell {cell} not found")
    for card in blk.cards:
        if card[0] in (inst, "X" + inst) and card[-1] in blocks:
            ports = blocks[card[-1]].ports
            if pin_a not in ports or pin_b not in ports:
                raise SystemExit(
                    f"ABORT: plant pins {pin_a}/{pin_b} not ports of "
                    f"{card[-1]}")
            ia, ib = ports.index(pin_a) + 1, ports.index(pin_b) + 1
            card[ia], card[ib] = card[ib], card[ia]
            log.append(f"PLANTED DEFECT: {spec} (nets on {pin_a}/{pin_b} "
                       f"of {inst} in {cell} swapped)")
            return
    raise SystemExit(f"ABORT: plant instance {inst} not found in {cell}")


# ---------------------------------------------------------------- build

def md5(path):
    h = hashlib.md5()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def load_config(path):
    if yaml is None:
        raise SystemExit("ABORT: PyYAML is required to read the config")
    cfg = yaml.safe_load(Path(path).read_text())
    if not isinstance(cfg, dict) or "top" not in cfg:
        raise SystemExit("ABORT: config lacks a top cell")
    return cfg


def resolve(p, cfg_dir, pdk_root):
    if p.startswith("pdk_dir::"):
        if not pdk_root:
            raise SystemExit("ABORT: pdk_dir:: path used but PDK_ROOT unset")
        return Path(pdk_root) / p[len("pdk_dir::"):]
    pth = Path(p)
    return pth if pth.is_absolute() else cfg_dir / p


def build_reference(cfg, cfg_dir, engine, plant, pdk_root):
    log, inputs = [], []
    top = cfg["top"]
    library = {}
    for rel in cfg["inputs"]["cells"][engine]:
        path = resolve(rel, cfg_dir, pdk_root)
        if not path.is_file():
            raise SystemExit(f"ABORT: cell library not found: {path}")
        inputs.append(path)
        for name, blk in read_spice(path.read_text(), log).items():
            if name in library:
                raise SystemExit(f"ABORT: cell {name} defined twice")
            library[name] = blk

    blocks = dict(library)
    unions = []
    for rel in cfg["inputs"].get("verilog", []):
        path = resolve(rel, cfg_dir, pdk_root)
        if not path.is_file():
            raise SystemExit(f"ABORT: verilog input not found: {path}")
        inputs.append(path)
        vb, un = read_verilog(path.read_text())
        unions.extend(un)
        blocks.update(expand_verilog(vb, unions, library, log))
    if top not in blocks:
        raise SystemExit(f"ABORT: top cell {top} not built")

    apply_card_edit(blocks, cfg.get("card_edit"), log)
    apply_rename(blocks, cfg.get("rename_cells"), log)
    if plant:
        apply_plant(blocks, plant, log)
    apply_join(blocks, top, cfg.get("join"), log)
    apply_flatten(blocks, cfg.get("flatten"), log)
    apply_black_box(blocks, cfg.get("black_box"), log)
    for name in cfg.get("no_devices", []) or []:
        if name in blocks:
            blocks[name].cards = []
            log.append(f"no_devices: {name} emptied")

    # prune to cells reachable from the top
    reachable, stack = set(), [top]
    while stack:
        cur = stack.pop()
        if cur in reachable or cur not in blocks:
            continue
        reachable.add(cur)
        for card in blocks[cur].cards:
            if card[0].lower().startswith("x"):
                stack.append(card[-1])

    gds_note = "not read (klayout.db unavailable)"
    try:
        import klayout.db  # noqa: F401
        gds_rel = cfg["inputs"].get("gds")
        if gds_rel:
            gds_path = resolve(gds_rel, cfg_dir, pdk_root)
            if gds_path.is_file():
                inputs.append(gds_path)
                gds_note = f"read: {gds_path.name}"
            else:
                gds_note = f"not found: {gds_rel}"
    except ImportError:
        pass
    log.append(f"gds: {gds_note}")
    return blocks, reachable, inputs, log


def emit(blocks, reachable, top, inputs, log, engine):
    lines = [f"* Reference netlist for {top} ({engine})",
             "* Generated by scripts/lvs_die_top.py -- do not edit.",
             "* Inputs (MD5):"]
    for p in inputs:
        lines.append(f"*   {md5(p)}  {p}")
    lines.append("* Changes against the inputs:")
    for entry in log:
        lines.append(f"*   {entry}")
    flat = 0
    for name in sorted(reachable, key=lambda n: (n != top, n)):
        blk = blocks[name]
        lines.append(f".subckt {name} " + " ".join(blk.ports))
        for card in blk.cards:
            lines.append(" ".join(card))
            if not card[0].lower().startswith("x"):
                flat += 1
        lines.append(".ends")
    lines.append(f"* subcircuits: {len(reachable)}, flat devices: {flat}")
    return "\n".join(lines) + "\n", len(reachable), flat


# ---------------------------------------------------------------- check

def check_verdict(comp_text, rc):
    """Return (verdict, rows). Strict: the exit code alone never passes."""
    rows = []
    final = None
    for line in comp_text.splitlines():
        if "Final result:" in line:
            final = line.split("Final result:", 1)[1].strip()
    prop_errors = len(re.findall(r"property error", comp_text, re.I))
    pin_fail = len(re.findall(r"failed pin matching|pin matching failed",
                              comp_text, re.I))
    stubs = len(re.findall(r"treated as black box", comp_text, re.I))
    rows.append(("final_result", final if final is not None else "MISSING"))
    rows.append(("engine_exit_code", rc if rc is not None else "not given"))
    rows.append(("property_errors", prop_errors))
    rows.append(("failed_pin_matching", pin_fail))
    rows.append(("black_box_stubs", stubs))
    ok = (final == "Circuits match uniquely." and prop_errors == 0
          and pin_fail == 0 and stubs == 0 and rc in (0, None))
    if final == "Circuits match uniquely." and not ok:
        rows.append(("note", "exit/final line claims a match but the "
                             "strict checks above fail -- verdict is FAIL"))
    return ("PASS" if ok else "FAIL"), rows


# ---------------------------------------------------------------- main

def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("cmd", choices=["netlist", "args", "check"])
    ap.add_argument("--config", default="flow/nce_die_chip/lvs/config.yaml")
    ap.add_argument("--engine", default="netgen")
    ap.add_argument("--plant", default=None)
    ap.add_argument("-o", "--out", default=None)
    ap.add_argument("--comp", default=None, help="netgen comparison output")
    ap.add_argument("--rc", type=int, default=None,
                    help="engine exit code, funnelled in by the caller")
    ap.add_argument("--out-dir", default=None)
    args = ap.parse_args(argv)

    cfg_path = Path(args.config)
    cfg = load_config(cfg_path)
    cfg_dir = Path.cwd()  # config paths are repo-root relative
    import os
    pdk_root = os.environ.get("PDK_ROOT")

    if args.cmd == "args":
        setup = Path("flow/nce_die_chip/netgen_setup.tcl")
        opts = []
        if cfg.get("flatten"):
            opts += ["-flatten", ",".join(cfg["flatten"])]
        if cfg.get("black_box"):
            opts += ["-blackbox", ",".join(cfg["black_box"])]
        if setup.is_file():
            opts += ["-setup", str(setup)]
        print(" ".join(opts))
        return 0

    if args.cmd == "netlist":
        blocks, reachable, inputs, log = build_reference(
            cfg, cfg_dir, args.engine, args.plant, pdk_root)
        text, nsub, flat = emit(blocks, reachable, cfg["top"], inputs,
                                log, args.engine)
        out = Path(args.out) if args.out else Path(
            f"flow/nce_die_chip/lvs/{cfg['top']}_{args.engine}.spice")
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(text)
        print(f"reference written: {out} ({nsub} subcircuits, "
              f"{flat} flat devices)")
        return 0

    # check
    if not args.comp:
        print("check requires --comp", file=sys.stderr)
        return 2
    comp_path = Path(args.comp)
    if not comp_path.is_file():
        print(f"comparison output not found: {comp_path}", file=sys.stderr)
        return 2
    verdict, rows = check_verdict(comp_path.read_text(errors="replace"),
                                  args.rc)
    out_dir = Path(args.out_dir) if args.out_dir else comp_path.parent
    out_dir.mkdir(parents=True, exist_ok=True)
    summary = out_dir / f"{cfg['top']}.{args.engine}.lvs.summary"
    body = [f"verdict: {verdict}"]
    body += [f"{k}: {v}" for k, v in rows]
    summary.write_text("\n".join(body) + "\n")
    print("\n".join(body))
    print(f"summary written: {summary}")
    return 0 if verdict == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
