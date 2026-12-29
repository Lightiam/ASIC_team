# nce_die_chip — prepared Chip-flow config, NOT RUN

Status: **prepared artefact only. No placement, no run, no GDS.
Pad/ESD/seal gate remains FAIL/null. NOT fab-ready.**

`config_chip_prepared.json` encodes the frozen serial-bridge ring
allocation from `docs/fab_ready/PIN_ALLOCATION_G02.md`: 49 ring
cells (11 direct signal, 4 bridge differential, 6 DFT reserve,
24 clamped power/ground, 4 corners), die 2413 × 2424 µm, core
offset 271 µm/side (210.965 µm pad height + 60 µm edge/seal
placeholder; the earlier 250 µm reserved band is 21 µm short for
this pad cell).

## Blockers before this config can run

1. Wrapper RTL `rtl/top/nce_die_chip_top.sv` does not exist:
   `nce_die_top` + integrated bridge (`rtl/host_if/lr_pad_bridge.v`,
   sim-proven against a mock slave only, byte-stream ports) + 49
   ring cell instantiations with tie-offs, DMA port tied off,
   DFT reserve tied off. Differential bridge IO cell not selected;
   a general-purpose pad cell is not claimed as differential IO.
2. sky130A supplies no `PAD_*` Chip-flow defaults and no
   `KLAYOUT_SEALRING_SCRIPT`; `PAD_FAKE_SITES` and every `PAD_*`
   value here are design-supplied and unverified (same status as
   the standalone chip config). Seal ring is owned/specified by
   the frame/foundry route; do not hand-draw one.
3. VDDA/VSSA handling unconfirmed (package tie assumption);
   pad tie-off values unconfirmed against frame rules; PDN straps
   must terminate on VCCD/VSSD pads inside the seal (core
   VPWR/VGND naming vs pad rails unresolved in flow).
4. No chip SDC: signoff constraints must be the adopted
   boundary-timing contract with pad-cell liberty arcs, gated on
   the adoption STA in `INTERFACE_BOUNDARY_TIMING_SPEC.md` §4.3.
   The 0.5 ns placeholder must not be carried into a chip run as
   if it were a pad contract.
5. EDA host must be reachable and verified free (no flow already
   running) before starting; archive the dieA_padband1 evidence
   untouched — a ring run never overwrites it.

## Run sequence once unblocked

1. Generate wrapper RTL from the allocation CSV; lint + two-instance
   sim regression (PASS 81) + bridge sim (13 checks) unchanged.
2. LibreLane Chip flow on the primary EDA host, new run tag,
   stop rules: memory block, DRT/timing plateau, or >~2 h without
   stage progress.
3. Evidence table to fill from the run, worst per corner:
   9-corner setup/hold slack + violation counts, slew/cap/fanout/
   antenna/DRT, Magic + KLayout DRC, LVS, XOR, IR on VCCD/VSSD,
   power per corner vs 260 mW/die core-top limit (pad/IO power
   reported separately, not hidden inside it), GDS size + sha256,
   checker verdict including pad_ring/esd/seal lines.
   Standard tail of every padring run, after the evidence above is
   collected into the run directory: run
   `scripts/run_padring_evidence.sh <run-id> <run-dir> [gds]`, which
   writes the run's manifest.txt (provenance: git state, tool and
   PDK versions, container image, config and GDS hashes) and
   run_summary.txt (per-gate PASS/FAIL; missing evidence is a FAIL).
   The wrapper's exit code is the run's evidence verdict -- a run is
   not recorded as passing while it exits non-zero. Worked example:
   flow/nce_die_chip/runs/dieA_padring15/ (retroactive record).
4. ESD/latch-up and seal-ring checks per the frame/foundry route;
   equivalence per `docs/fab_ready/EQY_GATE_STATUS.md` (BLOCKED
   until the custom-script route lands).
5. Commit config + evidence direct to main only if the run proves
   them; name-scan clean; verify remote main tip after push.

Budget: no spend authorised by this artefact; quote-stage only.
