#!/usr/bin/env python3
"""Add the PDK seal ring to the chip GDS (gate G-02).

Invoked by LibreLane KLayout.SealRing with --input/--output/
--die-width/--die-height; PDK_ROOT and PDK are in the environment.
The open PDK ships a Magic seal-ring generator but no KLayout
seal-ring script, so this script runs that generator with the die
outline as the seal-ring outer edge (-outer: the ring occupies the
outer 6 um of the outline, inside the 20 um pad edge spacing) and
merges the generated advSeal cell into the top cell at (0, 0).
"""
import argparse
import os
import subprocess
import sys
import tempfile

import klayout.db as db


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", required=True)
    ap.add_argument("--output", required=True)
    ap.add_argument("--die-width", required=True, type=float)
    ap.add_argument("--die-height", required=True, type=float)
    args = ap.parse_args()

    pdk_root = os.environ["PDK_ROOT"]
    pdk = os.environ.get("PDK", "sky130A")
    generator = os.path.join(
        pdk_root, pdk, "libs.tech", "magic", "seal_ring_generator",
        "sky130_gen_sealring.py",
    )
    if not os.path.isfile(generator):
        sys.exit(f"seal ring generator not found: {generator}")

    layout = db.Layout()
    layout.read(args.input)
    top = layout.top_cell()
    if top is None:
        sys.exit("input GDS has no top cell")

    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(
            [sys.executable, generator,
             f"{args.die_width:g}", f"{args.die_height:g}", tmp,
             "-force", "-outer"],
            check=True,
        )
        seal_gds = os.path.join(tmp, "advSeal_6um_gen.gds")
        layout.read(seal_gds)

    seal = layout.cell("advSeal_6um_gen")
    if seal is None:
        sys.exit("advSeal_6um_gen cell missing after merge")
    top.insert(db.CellInstArray(seal.cell_index(), db.Trans()))
    layout.write(args.output)
    print(f"seal ring merged into {top.name}: bbox {top.bbox()}")


if __name__ == "__main__":
    main()
