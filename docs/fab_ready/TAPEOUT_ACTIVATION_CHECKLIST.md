# Tapeout Activation Checklist

Integrated, partner-neutral checklist for activating a tapeout once
fabrication is found and funded. This document is the single gate list
to work through at activation time. It does not, by itself, make any
design fab-ready: a gate is closed only by the named evidence.

## 1. Claims kept separate

Never merge these three claims in status, submissions, or external
wording. Evidence for one is not evidence for another.

| Claim | Current state | What it does not prove |
|---|---|---|
| Shuttle tile (`tt_um_nce_neural_engine`) | Submission-ready as a shuttle tile | Standalone-die signoff; full-product readiness |
| Standalone int8 die | GDS produced; hold/setup/slew/cap/antenna/DRC/LVS proven post-route (see §3); **timing gates proven, still not a fab-ready integrated product** | Shuttle-tile status; full photonic product readiness |
| Full photonic accelerator (incl. SerDes/PHY, driver, photonics, packaging) | **Not fab-ready**: no PHY/driver selected, no photonic measurement, no packaging partner/quote, no integrated chip | Anything about the tile or the standalone die |

## 2. Status vocabulary and rules

Use only these states, each with evidence or a named blocker and owner.
No readiness percentages.

- `PROVEN` — named evidence exists and is archived (report, log, quote,
  measurement, signed document) with date and configuration.
- `SENT-WAITING` — enquiry/request sent; reply outstanding.
- `NOT SENT` — drafted or planned, not yet sent.
- `NOT STARTED` — work not begun.
- `BLOCKED` — cannot proceed; blocker and its owner named.
- `DECISION` — awaiting a decision from the project decision owner.

Rules:

1. Quote timing from the whole corner table for one named
   configuration, worst value per corner. Retire superseded numbers
   explicitly; never quote a single improving corner as the result.
2. Never weaken a signoff constraint to make a number pass. Any
   place-and-route-only constraint is labelled as such beside the
   result it improved, with the unchanged signoff result still shown.
3. No hold/setup waiver is assumed. A waiver, if ever used, is a
   written `DECISION` with rationale, affected paths, and risk owner.
4. Role terms only in this repository: foundry partner, packaging
   partner, PHY supplier, customer, project decision owner. No
   personal, company, or partner names in files, filenames, commit
   messages, or pull-request text. Essential technical names
   (process, standards, tools) are excepted.
5. Draft pull requests only for checklist updates until reviewed.
   No merge, external send, or spend is authorised by this document.

## 3. Current evidence snapshot (standalone int8 die)

Configuration: lever R boundary registering (2026-12-16, full flow
run holdR_bndreg) — AXI payload inputs registered on the falling
clock edge, VALID/READY direct rising-edge; signoff SDC unchanged
at 0.5 ns min input delay, PnR-only override -1.1 ns kept. Full
9-corner table: docs/fab_ready/SIGNOFF_CORNER_TABLE.md.

| Item | Result | State |
|---|---|---|
| Worst hold, nom_ff corner | +0.0873 ns | PROVEN — hold >= 0 |
| Hold across corners | Positive all 9 corners, 0 violations | PROVEN for standalone top |
| Worst setup, max_ss corner | +6.3100 ns | PROVEN for this config |
| Slew / capacitance / antenna / detailed-route violations | 0 / 0 / 0 / 0 | PROVEN for this config |
| DRC / LVS / XOR | 0 / 0 / 0 | PROVEN for this config; rerun required at activation (§12) |
| IR drop | 0.228 mV | PROVEN for this config |
| GDS | Produced, sha256 20f24c23d8c4657646ae4b5e3aa45741f26b8bef7cecbc9e9e920d340a933bc8 | PROVEN produced; archive still required (§11) |
| Host real-RTL checks | 252-check PASS | PROVEN (see §7 for remaining host gates) |
| Pad-bridge simulation | PASS, 13 checks, mock slave | PROVEN sim only; not silicon, not a pad ring |
| Host firmware/driver | Mock-MMIO PASS only | BLOCKED for real-hardware claim |
| DFT | Not started | NOT STARTED |
| CDC / EM analysis | Blocked | BLOCKED |

Superseded figures (do not quote): lever Q hold -0.3506 ns max_tt,
lever P -0.3700 ns max_tt, Iteration N hold -0.6652 ns max_ss, and
-0.085 ns / setup +4.211 ns from earlier configurations.

## 4. Activation sequence

When fabrication funding/route is secured, work in this order. Do not
skip to submission packaging while an earlier gate is open.

1. Freeze target: which claim (§1) is being taped out, on which
   process/route, with which blocks included/excluded. Record it.
2. Close digital signoff (§5) on the frozen configuration.
3. Close physical completeness: pad ring, ESD, seal ring (§6).
4. Close DFT, CDC/RDC, EM/IR, power (§6).
5. Close host and carrier integration (§7).
6. Close PHY/driver and photonics (§8) — full product only.
7. Close packaging (§9) and commercial gates (§10).
8. Build submission package, hash and archive (§11).
9. Independent rerun of DRC/LVS/XOR and timing on the archived GDS (§12).
10. Readiness review and written go/no-go (§13). Only then submit/pay.

## 5. Gate A — Digital signoff (whole corner table)

Owner: physical design lead, unless noted.

| # | Gate | Evidence required to close | State / blocker |
|---|---|---|---|
| A1 | Frozen configuration named (top, process/PDK, route, included/excluded blocks, flow config, constraint set) | Config record archived with the run | DECISION at activation |
| A2 | Setup ≥ 0 in every signoff corner | Whole corner table, worst per corner, archived report | PROVEN for lever-P config (+4.6947 ns worst, max_ss); re-prove on frozen config |
| A3 | Hold ≥ 0 in every signoff corner, signoff SDC unchanged | Whole corner table, worst per corner, archived report | BLOCKED — -0.370 ns max_tt, -0.1848 ns max_ss, negative in 6 corners |
| A4 | Hold-repair iteration completed without weakening signoff constraints | New corner table + diff of constraints showing signoff SDC unchanged; PnR-only levers labelled | BLOCKED on A3; next tightening needs decision-owner go-ahead |
| A5 | Slew, capacitance, antenna, detailed-route violations = 0 | Archived post-route reports | PROVEN for lever-P config; re-prove on frozen config |
| A6 | Clocking: PLL/clock source, jitter budget, clock-tree signoff | Clock spec + STA assumptions archived | NOT STARTED for standalone/full product |
| A7 | SRAM/memory macros: selected, characterised, timing/area/power in signoff (vs flop regfile) | Macro datasheets/models + STA/LVS inclusion proof | DECISION — macro vs regfile still open |
| A8 | Lint, synthesis, formal/equivalence (RTL vs netlist) clean | Archived tool reports | NOT STARTED / to archive |
| A9 | CI guard runs the regression + signoff checks on the submission branch | Workflow present on branch and a green run linked | BLOCKED — regression job still absent from CI; owner: decision owner to land workflow change |
| A10 | No superseded timing numbers in any submission or external text | Checklist §3 figures used; old figures struck through/retired | PROVEN in this document; re-check at activation |

## 6. Gate B — Physical completeness, DFT, CDC/RDC, EM/IR, power

Owners: physical design lead (B1–B5), DFT lead (B6–B8),
verification lead (B9), power lead (B10–B12).

| # | Gate | Evidence required to close | State / blocker |
|---|---|---|---|
| B1 | Pad ring: 24–32 pad serial bridge, wirebond, lot-of-five route | Pad list/pinlist frozen, pad-ring layout, bond diagram, pad-cell datasheets | DECISION locked on route (24–32 pads, serial bridge, wirebond); layout NOT STARTED |
| B2 | ESD: pad ESD cells, clamp strategy, ESD rules for target process | ESD plan + DRC/ESD-rule report clean | NOT STARTED |
| B3 | Seal ring and scribe/reticle requirements for target route | Seal-ring layout + foundry-partner design-rule checklist signed | NOT STARTED; needs foundry-partner rules |
| B4 | Floorplan/die size, aspect ratio, keep-outs for photonics and fibre attach (full product) | Frozen floorplan drawing with keep-outs | NOT STARTED for integrated die |
| B5 | Antenna, density, metal-fill, CMP rules clean | Archived DRC sub-reports = 0 | Partially PROVEN (antenna 0, lever-P config); density/fill NOT STARTED |
| B6 | DFT: scan insertion, coverage target met | Scan report with stuck-at/transition coverage numbers | NOT STARTED |
| B7 | BIST for memories/functional blocks where required | BIST architecture + coverage report | NOT STARTED |
| B8 | JTAG/test access: TAP, boundary scan, test-mode pin plan within pad budget | JTAG spec + pinlist allocation (counts against B1 pad budget) | NOT STARTED |
| B9 | CDC/RDC: all clock/reset domain crossings analysed, synchronisers verified | CDC/RDC tool report clean or waivers as written DECISIONs | BLOCKED |
| B10 | EM/current density: signal and power-grid EM clean at target frequency/temperature | EM report per layer/via, worst-case margins | BLOCKED |
| B11 | IR drop within budget on frozen config, all modes | IR report (lever-P config: 0.159 mV) re-proven on frozen config | PROVEN for lever-P config; re-prove |
| B12 | Power budget: static + dynamic per block, thermal envelope, supply sequencing | Power table with assumptions; package thermal check (§9) | NOT STARTED |

## 7. Gate C — Host interface and carrier

Owner: host lead.

Locked architecture: RV32I host core, AXI4, MMIO control
(start/busy/done), one MSI-X interrupt, DMA with CPU-stall handoff;
carrier board bridges to PCIe Gen5 with a single 64-bit BAR0.

| # | Gate | Evidence required to close | State / blocker |
|---|---|---|---|
| C1 | Host core + AXI4 + MMIO register map frozen | Address-map/BAR spec archived; RTL matches spec | Spec PROVEN in repo docs; freeze DECISION at activation |
| C2 | DMA CPU-stall handoff semantics verified (incl. reprogramming mid-transfer safety) | Directed + constrained-random tests, archived log | Partially PROVEN (252-check real-RTL PASS); mid-transfer lock/contract still open |
| C3 | Single MSI-X interrupt path verified end to end | Test log: raise, mask, clear, spurious-interrupt handling | NOT STARTED end-to-end |
| C4 | PCIe Gen5 carrier bridge: link training, single 64-bit BAR0 enumeration | Carrier design + enumeration log on real hardware or FPGA prototype | NOT STARTED on hardware |
| C5 | Firmware/driver against real RTL/hardware (not mock) | Driver test log on prototype/silicon | BLOCKED — mock-MMIO PASS only |
| C6 | Boot/reset sequence, error handling, timeout/recovery contract | Written contract + tests | NOT STARTED |
| C7 | Host throughput/latency measured vs accelerator demand | Benchmark report with method | NOT STARTED |

## 8. Gate D — PHY/driver and photonics (full product only)

Owners: PHY lead (D1–D4), photonics lead (D5–D8).
No supplier names in this repository; refer to "PHY supplier" and
"foundry partner" only.

Locked targets: merchant licensed PHY, 2×200G PAM-4, fallback
4×100G; 1550 nm optical interface.

| # | Gate | Evidence required to close | State / blocker |
|---|---|---|---|
| D1 | PHY selected (2×200G PAM-4; fallback 4×100G) with licence terms | Written quote + licence terms archived outside repo; selection DECISION recorded | NOT SENT / no selection — BLOCKED for full product |
| D2 | Driver (laser/modulator) selected and matched to PHY + photonics | Datasheet + link-budget calculation | NOT STARTED |
| D3 | SerDes/PHY integration: bumps/pads, power, reference clock, jitter, channel model | Integration plan + signal-integrity simulation | NOT STARTED |
| D4 | Compliance plan for the chosen interface standard | Test plan naming standard, limits, equipment | NOT STARTED |
| D5 | Photonic devices: modulator/detector design frozen for target process | Layout + simulation vs process design kit | NOT STARTED for integrated die |
| D6 | Photonic measurement: >50 GHz bandwidth demonstrated on reference/test chips | Measurement report: setup, calibration, raw data, device IDs | NOT STARTED — no measurement exists |
| D7 | Reference chips / stock test dies characterised (loss, Vπ or equivalent, responsivity, dark current as applicable) | Characterisation report per device | SENT-WAITING — foundry-partner enquiry sent; no data yet |
| D8 | Optical link budget closed at 1550 nm end to end (source → modulator → fibre → detector → PHY) | Link-budget table with margins | NOT STARTED |
| D9 | Fibre attach / optical packaging interface defined (alignment tolerance, attach process) | Interface spec agreed with packaging partner | BLOCKED — no packaging partner yet (§9) |

## 9. Gate E — Packaging (lot of five)

Owner: packaging lead.

Locked route: wirebond, lot of five packaged units, acceptance =
at least 4 of 5 units passing the agreed acceptance tests.

| # | Gate | Evidence required to close | State / blocker |
|---|---|---|---|
| E1 | Packaging partner selected for wirebond + fibre attach | Written quote + capability statement archived outside repo | BLOCKED — no partner/quote |
| E2 | Package chosen: substrate/leadframe, pad/bond diagram matches B1 | Package drawing + bond diagram signed | NOT STARTED |
| E3 | Acceptance tests defined for 4-of-5 criterion (electrical, optical, functional) | Written acceptance spec with pass limits per unit | NOT STARTED |
| E4 | Assembly flow: die attach, wirebond, fibre attach, lid/encapsulation, handling/ESD controls | Process flow from packaging partner | NOT STARTED |
| E5 | Thermal/mechanical: power dissipation vs package, fibre strain relief | Thermal calculation + mechanical drawing | NOT STARTED |
| E6 | Test board / socket / optical test fixture ready before packaged units return | Fixture design + bring-up plan | NOT STARTED |
| E7 | Schedule: assembly + test turnaround inside MPW/shuttle window (§10) | Dated schedule from packaging partner | BLOCKED on E1 |

## 10. Gate F — Commercial and MPW hold

Owner: project decision owner.

| # | Gate | Evidence required to close | State / blocker |
|---|---|---|---|
| F1 | Fabrication route found and priced (shuttle/MPW/dedicated) for the frozen claim (§1) | Written quote: price, die size/quantity, schedule, design-rule deck version | SENT-WAITING in part; no complete route priced |
| F2 | MPW hold decision by 31 Jan 2027: hold only if (a) photonic layout clean and (b) packaging quote in hand; otherwise release the slot | Written hold/release decision with both conditions checked | DECISION — conditions not yet met |
| F3 | Budget anchor: CHF 10,000 is authorised for the foundry hold only, and is a hard cap for that item | Hold invoice ≤ CHF 10,000 or new DECISION | PROVEN as a limit; no spend yet |
| F4 | Everything beyond the hold is quote-stage only until a budget envelope is set | Quotes archived; envelope DECISION recorded before any commitment | DECISION — envelope TBD |
| F5 | Licence/IP terms for PHY and any third-party IP cleared for tapeout and sale | Licence documents reviewed; restrictions listed | NOT STARTED (depends on D1) |
| F6 | Export/compliance and end-customer requirements checked for the route | Written check with owner and date | NOT STARTED |
| F7 | Payment terms, cancellation/reschedule terms, and respin cost understood | Quote terms summary archived | NOT STARTED |

## 11. Gate G — Submission package, GDS hash and archive

Owner: physical design lead.

| # | Gate | Evidence required to close | State / blocker |
|---|---|---|---|
| G1 | Submission package manifest completed (template §14) | Manifest file listing every submitted file, version, size, hash | NOT STARTED |
| G2 | Final GDS hashed (SHA-256) and hash recorded in manifest and review (§13) | Hash value + command/tool used | NOT STARTED for submission GDS |
| G3 | Archive bundle: GDS, netlist, constraints, corner table, DRC/LVS/XOR reports, config record, this checklist with states | Archive location + bundle hash recorded outside repo if large | NOT STARTED |
| G4 | Fallback: previous known-good GDS archived with hash/config/reports before any fix iteration overwrites it | Archived fallback bundle | NOT STARTED |
| G5 | Naming scan: no personal/company/partner names in submitted filenames, docs, commit messages, PR text | Scan output archived; role terms only | PROVEN for this document; repeat at activation |
| G6 | Foundry-partner submission checklist (their format, layers, naming, paperwork) completed | Their checklist signed/dated | BLOCKED — route not selected (F1) |

## 12. Gate H — Independent rerun on the archived GDS

Owner: verification lead (independent of the run owner where possible).

| # | Gate | Evidence required to close | State / blocker |
|---|---|---|---|
| H1 | DRC rerun on the exact archived GDS (hash matches G2) = 0 | Fresh DRC report citing GDS hash | NOT STARTED |
| H2 | LVS rerun on the exact archived GDS = 0 | Fresh LVS report citing GDS hash | NOT STARTED |
| H3 | XOR / layout-vs-layout check vs reference = 0 | Fresh XOR report | NOT STARTED |
| H4 | Timing rerun (whole corner table) on extracted parasitics of archived GDS | Corner table; setup/hold worst per corner ≥ 0 | BLOCKED on A3 |
| H5 | Any discrepancy vs §3 snapshot explained in writing before submission | Discrepancy note or "none" statement | NOT STARTED |

## 13. Gate I — Readiness review and go/no-go

Owner: project decision owner.

| # | Gate | Evidence required to close | State / blocker |
|---|---|---|---|
| I1 | Review held with gates A–H states tabled; every BLOCKED/NOT STARTED item named with owner | Dated review record | NOT STARTED |
| I2 | Claim being submitted restated (§1) and matched to evidence; no borrowed evidence across claims | Review record statement | NOT STARTED |
| I3 | Risks accepted in writing (each open item: risk, impact, mitigation, owner) or submission deferred | Risk list signed | NOT STARTED |
| I4 | Go/no-go decision recorded with date, GDS hash (G2), route, and spend authorised | Signed decision record | DECISION at activation |
| I5 | Post-submission plan: bring-up, acceptance (§9 E3), failure analysis, respin trigger | Written plan | NOT STARTED |

Go criteria (all required): A2–A5 PROVEN on frozen config; B1–B3,
B6–B12 PROVEN or written risk acceptance under I3; C1–C3 PROVEN;
for the full product also D1–D9 and E1–E7 PROVEN or risk-accepted;
F1–F4 closed; G1–G6 complete; H1–H5 clean; I4 = GO.
Anything else is NO-GO or an explicitly risk-accepted exception —
never a silent pass.

## 14. Submission package manifest (template)

Copy this table into the submission record at activation; one row per
file actually submitted.

| File | Purpose | Version/date | Size (bytes) | SHA-256 |
|---|---|---|---|---|
| `<top>.gds` | Final layout | | | |
| `<top>.netlist` | Gate-level netlist for LVS | | | |
| `constraints.sdc` | Signoff constraints (unchanged set) | | | |
| `corner_table.md` | Whole corner table, worst per corner | | | |
| `drc_report.txt` | DRC rerun on archived GDS (H1) | | | |
| `lvs_report.txt` | LVS rerun on archived GDS (H2) | | | |
| `xor_report.txt` | XOR check (H3) | | | |
| `pad_list.csv` | Frozen 24–32 pad list / bond diagram ref | | | |
| `config_record.md` | Frozen configuration (A1) | | | |
| `checklist_snapshot.md` | This checklist with gate states at submission | | | |
| `go_no_go.md` | Signed readiness decision (I4) with GDS hash | | | |

## 15. Update protocol

- Update gate states in this file by draft pull request; cite the
  evidence (report name/date/hash) in the same change.
- When a number improves, replace the whole corner table and mark the
  old figures superseded — do not edit a single corner in isolation.
- Keep §1 claim separation and §2 rules unchanged unless the project
  decision owner records a DECISION to change them.
