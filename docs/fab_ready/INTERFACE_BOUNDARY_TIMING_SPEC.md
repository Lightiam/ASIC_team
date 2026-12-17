# Interface / boundary timing specification — FROZEN v1.0

Status: **FROZEN v1.0, 2026-12-17.** This is the adopted interface contract
for the dual-die product (identical die instantiated twice, role strap
selects host/target). It supersedes the proposed boundary-timing draft of
the same date. Change control: any number below changes only by a new
version of this file plus the STA re-run in section 4; no silent edits, no
constraint weakened to make a result pass.

Labels on every number: **PROVEN** (measured / in RTL / in a named run),
**TARGET** (frozen requirement a selected part, carrier or source must
meet; not yet evidenced), **DERIVED** (arithmetic shown). Technology-first
and partner-neutral: no vendor, part or partner is named or implied; any
interchangeable part meeting section 3 qualifies.

**The dual/full photonic product is NOT fab-ready.** No PHY/driver is
selected, no photonic measurement exists, no pad/ESD/seal cells are
placed, no packaging partner or quote exists. This spec freezes the
contract those selections must meet; it proves none of them.

Two boundaries, never conflated:

- **Section 1–2, digital boundary:** 40 ns core-clock domain (25 MHz),
  pads / carrier / bridge. Nanosecond numbers.
- **Section 3, SerDes lane boundary:** 112 Gbaud-class PAM-4 lanes.
  Picosecond numbers, ~4,500x faster. The 1 bit/clock ideal-loopback
  simulation (33.3 Mb/s) proves framing only and says nothing about
  section 3.

---

## 1. Digital boundary — proven facts

- Core clock period 40 ns (25 MHz) in signoff SDC. PROVEN
  (`flow/nce_die/die.sdc`).
- Falling-edge boundary registers capture exactly these inputs (Class F):
  `s_axi_awaddr_i`, `s_axi_awprot_i`, `s_axi_wdata_i`, `s_axi_wstrb_i`,
  `s_axi_araddr_i`, `s_axi_arprot_i`, `mem_rsp_valid_i`,
  `mem_rsp_rdata_i`, `mem_rsp_error_i`. PROVEN in RTL
  (`rtl/top/nce_die_top.sv`). All other inputs (valid/ready control,
  strap, reset, `link_rx_i`) are Class R, rising-edge captured.
- Latest core-only hardening run `dieA_padband1`: post-route hold worst
  +0.0969 ns (min_ff), setup worst +5.2787 ns (max_ss), 0 violations all
  9 corners, slew/cap/antenna/DRT/DRC/LVS/XOR 0, GDS produced. PROVEN
  for the core top only, under the placeholder contract of section 4.1 —
  not a pad, carrier or product claim.
- Current SDC contract is a placeholder: I/O max delay 4.0 ns, min
  input/output delay 0.5 ns at signoff, plus a labelled PnR-only
  -1.1 ns min-input-delay override in `die_pnr.sdc` (repair pressure
  1.6 ns stricter than signoff; signoff STA still measures at 0.5 ns).
  PROVEN as files on main; the 0.5 ns value has no external source
  behind it. Section 4 replaces it.

## 2. Digital boundary — frozen contract (all TARGET unless labelled)

Reference: rising edge of the clock **at the die pad** = t = 0. Class F
capture edge is the falling edge of the same cycle; Class R capture is
the next rising edge.

### 2.1 Clock at the pad

| Parameter | Frozen value | Label |
|---|---|---|
| Period | 40 ns nominal | PROVEN (SDC) |
| Duty cycle at pad | 45–55% (falling edge 18–22 ns after rising) | TARGET |
| Period jitter, peak, at pad | <= 1.0 ns (2.5% of period) | TARGET |
| Clock-to-data skew at pad (carrier routing) | <= 1.0 ns | TARGET |
| Data-to-data skew at pad (carrier routing) | <= 1.0 ns | TARGET |

Duty cycle is a hard part of the contract: the falling edge is a capture
edge. At 45% duty the rising-to-falling half-cycle is 18 ns
(DERIVED: 0.45 x 40); every Class F budget below is checked against
18 ns. A clock source that cannot hold 45–55% **at the pad** (measured,
not datasheet-assumed) invalidates sections 2.2–2.3 and blocks carrier
freeze.

### 2.2 Input window and tCO (source side)

| Parameter | Frozen value | Derivation |
|---|---|---|
| Class F data stable by | t <= 16 ns after rising edge | TARGET: earliest falling edge 18 ns - 2 ns setup guard |
| Class F data held until | t >= 23 ns after rising edge | TARGET: latest falling edge 22 ns + 1 ns hold guard |
| Guaranteed stable window | 16–23 ns (7 ns wide) | DERIVED |
| Setup guard to falling edge | 2.0 ns | TARGET |
| Hold guard after falling edge | 1.0 ns | TARGET |
| External source tCO window (incl. its pad) | **1.5 ns <= tCO <= 12 ns** | TARGET: max = 16 - 2 carrier - 1 skew - 1 jitter; min = hold protection, section 4 |
| Carrier propagation, data | 0.5 ns <= delay <= 2.0 ns | TARGET allocation |
| Class R data stable by | t <= 36 ns (next rising 40 - 2 setup guard - 1 skew - 1 jitter) | TARGET/DERIVED |
| Class R data held until | t >= 41 ns (next rising 40 + 1 hold guard) | TARGET/DERIVED |

Half-cycle check (DERIVED): source tCO_max 12 + carrier 2 + skew 1 +
jitter 1 + setup guard 2 = 18 ns = worst-case half-cycle. The 12 ns
ceiling is an allocation the source must beat, not a prediction; the
core itself closes setup with +5.2787 ns slack in a full cycle (PROVEN,
section 1).

### 2.3 Output window and tCO (die side)

Outputs are launched on the rising edge for capture under the same
contract in both directions on both dies (identical part; strap gates
activity only).

| Parameter | Frozen value | Label |
|---|---|---|
| Die tCO window, clock pad to data pad | **1.5 ns <= tCO <= 8.0 ns** | TARGET; internal reg-to-pad path to be proven by STA with pad-cell arcs (section 4) |
| Output stable window guaranteed | 8–41.5 ns after launching rising edge | DERIVED: valid by 8, next change no earlier than 40 + 1.5 |
| Receiver check | worst arrival 8 + 2 carrier + 1 skew + 1 jitter = 12 ns <= 16 ns Class F deadline | DERIVED: 4 ns margin |

### 2.4 Setup/hold contract at the die boundary (summary)

| Class | Setup requirement | Hold requirement |
|---|---|---|
| F inputs | stable 2.0 ns before falling edge (by t=16 ns worst duty) | held 1.0 ns after falling edge (until t=23 ns worst duty) |
| R inputs | stable 2.0 ns before next rising edge | held 1.0 ns after next rising edge |
| Outputs | valid by t=8 ns (receiver setup met per 2.3) | no change before t=1.5 ns after any rising edge |
| Reset | async assert, sync deassert; recovery >= 2 ns, removal >= 1 ns to clock | TARGET |
| Role strap | static; stable >= 1 full clock (40 ns) before reset deassert; never toggles in operation | TARGET (RTL contract PROVEN) |
| IRQ | level, active-high; carrier converts to MSI-X; timing per tCO window only | RTL fact + TARGET |

### 2.5 Carrier skew budget (digital)

Carrier propagation assumption ~150 mm/ns (~6.7 ps/mm) in board/substrate
dielectric — replace with stackup data at carrier design. Against that,
the frozen 1.0 ns clock-to-data and data-to-data skew budgets and the
2.0 ns propagation ceiling are loose (DERIVED: 1 ns ~ 150 mm of length
mismatch): the digital carrier is **not** length-critical, and no carrier
design may spend this slack to excuse section 3 skew, which is three
orders of magnitude tighter. Evidence to close: carrier length/skew
report against 1.0 ns / 2.0 ns, duty cycle measured at the pad.

## 3. SerDes lane boundary — frozen selection criteria

Nothing in this section is measured. No PHY/driver is selected. Every
figure is a TARGET a candidate merchant PHY/driver part must meet or
refute line by line; a line it cannot meet is recorded as a spec change
(new version), never waived silently. Selection envelope frozen by
programme decision: **2x200G PAM-4 per direction baseline, 4x100G PAM-4
fallback, 1550 nm, merchant PHY/driver parts only (no licensed SerDes
IP) within the programme budget envelope; 16-WDM is roadmap only and
reserves no budget here.**

### 3.1 Lane rates and unit intervals (DERIVED)

Budgets are frozen at the worst-case baud envelope, so a part running a
lower overhead-inclusive baud still qualifies against the same
picosecond numbers (conservative).

| Configuration | Payload/lane | Baud envelope (PAM-4) | UI | Nyquist |
|---|---|---|---|---|
| Baseline 2x200G/dir | 200 Gb/s | <= 112 Gbaud | 8.93 ps | 56 GHz |
| Fallback 4x100G/dir | 100 Gb/s | <= 56 Gbaud | 17.86 ps | 28 GHz |

Clock-domain rule (frozen): the PHY/PCS clock domain is asynchronous to
the 25 MHz core domain; crossing is by async FIFO / rate matching at the
PHY/PCS boundary. No synchronous timing relationship between sections
1–2 and section 3 may be assumed in RTL, SDC or carrier design. CDC for
this crossing is not yet designed or proven — open gate, not a claim.

### 3.2 Skew budgets (TARGET)

| Skew | Frozen budget | Baseline UI | Allocation |
|---|---|---|---|
| Intra-pair (P vs N), total at receiver | <= 0.9 ps | 0.10 UI | die/PHY <= 0.3 ps; package/substrate <= 0.3 ps (~0.045 mm match at 6.7 ps/mm, DERIVED); carrier <= 0.3 ps (~0.045 mm, DERIVED) |
| Lane-to-lane, carrier length mismatch | <= 5 mm (~33 ps, DERIVED) | ~3.7 UI | requires PHY PCS deskew >= +/-50 ps — a selection confirmation item, not an assumed fact |
| TX-to-RX / direction skew | no budget | — | independent directions; no synchronous relationship assumed |

### 3.3 Jitter budget (TARGET, with the shortfall stated)

Total jitter at the receiver sampling point: **TJ <= 0.30 UI pp =
2.68 ps** at baseline (DERIVED: 0.30 x 8.93), at the BER operating point
of section 3.4. Method frozen so candidate data drops in directly:
deterministic jitter adds linearly, random jitter adds RSS,
TJ ~ DJ + 14 x RJ at BER 1e-12-class extrapolation (Q ~ 7).

| Contributor | Allocation | Type |
|---|---|---|
| PHY TX deterministic (ISI/DCD in PHY) | <= 0.08 UI (0.71 ps pp) | DJ |
| Package/substrate ISI + reflections | <= 0.05 UI (0.45 ps pp) | DJ |
| Carrier ISI + crosstalk | <= 0.07 UI (0.63 ps pp) | DJ |
| Optical/electrical interface discontinuity | <= 0.03 UI (0.27 ps pp) | DJ |
| DJ subtotal (linear) | <= 0.23 UI (2.05 ps pp) DERIVED | |
| PHY TX random jitter | <= 0.10 ps rms | RJ |
| Reference clock jitter, integrated (band set with PHY) | <= 0.10 ps rms (100 fs) | RJ |
| Supply-induced jitter (die+package PDN) | <= 0.05 ps rms | RJ |
| RJ subtotal (RSS) | 0.15 ps rms DERIVED: sqrt(0.10^2+0.10^2+0.05^2) | |

**Honest arithmetic: TJ ~ 2.05 + 14 x 0.15 = 4.15 ps > 2.68 ps target.
The baseline allocations FAIL as written.** Closing the gap requires, in
combination: total RJ <= ~0.045 ps rms at unchanged DJ (DERIVED:
(2.68-2.05)/14), or DJ cut, or the TJ/BER operating point restated
against the selected part's actual CDR jitter tolerance and pre-FEC
threshold (section 3.4). This negotiation is the point of freezing the
budget now. Fallback 4x100G doubles UI (0.30 UI = 5.36 ps DERIVED), so
the same picosecond allocations pass with margin — a quantified reason
the fallback exists. No jitter claim may be made externally from this
section.

### 3.4 BER / FEC selection criteria (TARGET)

| Criterion | Frozen requirement |
|---|---|
| Post-FEC BER | <= 1e-12, demonstrated by error counting over durations consistent with the math below |
| Pre-FEC BER operating threshold | 1e-4 class, exact value set by the selected FEC and stated in writing at selection |
| FEC | included in the merchant part or its companion device; overhead-inclusive baud must stay inside the section 3.1 envelope; latency stated at selection |
| PAM-4 eye | 3 stacked eyes; vertical opening / SNR / COM-style metric and level-linearity (RLM) stated at selection |
| Measurement sanity (DERIVED) | at 200 Gb/s, BER 1e-12 = 0.2 errors/s; zero-error proof at ~95% confidence needs ~3x10^12 bits ~ 15 s/lane; 1e-15 needs ~4.2 h/lane |

### 3.5 Channel / loss allocation at Nyquist (TARGET)

| Segment | Insertion loss @ 56 GHz baseline |
|---|---|
| Die bump + package/substrate escape | <= 3 dB |
| Carrier routing to optical/electrical interface | <= 6 dB |
| Connectors / interface discontinuities | <= 3 dB |
| Total placeholder | <= 12 dB — replaced by the selected part's proven channel budget at selection |
| Differential impedance | 100 ohm +/-10% through package and carrier |
| Return loss | TBD with package S-parameters — open |

56 GHz Nyquist implies short carrier reach with the optical interface
close to the die; carrier length is an output of this budget plus
stackup loss data, not an input to assume.

### 3.6 PHY/driver selection checklist (pass/fail per line)

A candidate part qualifies only with written evidence on every line;
"typical" datasheet values without conditions do not close a line.

1. Baud/modulation: PAM-4 at baseline envelope (<=112 Gbaud) and
   fallback (<=56 Gbaud), 1550 nm optical interface path, merchant part
   (no licensed SerDes IP), inside the programme budget envelope.
2. TX DJ/RJ and RX jitter tolerance mapped onto section 3.3, including
   how the 4.15 ps vs 2.68 ps gap closes at its FEC operating point.
3. PCS lane deskew range >= +/-50 ps (section 3.2) or a recorded spec
   change.
4. FEC type, pre/post-FEC BER thresholds, overhead baud, latency
   (section 3.4).
5. Proven channel loss budget vs section 3.5; equalisation (TX FFE,
   RX CTLE/DFE) stated.
6. Reference clock requirement (frequency, integrated jitter band)
   compatible with the 100 fs rms allocation, or a recorded change.
7. Electrical interface: swing into the modulator-driver load and into
   a standard load specified separately, coupling, common-mode,
   termination, supply rails/sequencing, ESD capacitance on high-speed
   pins.
8. Digital interface to the fabric: parallel width x clock = lane rate
   shown arithmetically; async FIFO / rate-matching boundary per
   section 3.1.
9. Testability: PRBS generation/checking, eye scan/margining, loopback,
   BER counters, PAM-4 level calibration.
10. Power in pJ/bit at baseline and fallback, area/package, second
    source or exit path (interchangeability is the point of this spec).

Evidence per element to close its allocation: die/bump ring — bump map,
escape simulation, PDN analysis vs 0.05 ps rms supply-jitter allocation;
package/substrate — EM-simulated then measured S-parameters and
length-match report vs sections 3.2/3.5; carrier — stackup loss/skew
simulation, TDR impedance, refclk phase-noise measurement vs 100 fs;
system — per-lane BER bathtub/eye at baseline and fallback, post-FEC
error counting per section 3.4 math.

## 4. Adoption: replacing the 0.5 ns placeholder and the -1.1 ns override

### 4.1 What changes, exactly

On adoption into the flow (gate in 4.2), signoff SDC encodes sections
2.2–2.4 directly and the placeholder dies:

- Inputs, max delay: external tCO_max + carrier max = **14.0 ns**
  (12 + 2, DERIVED), Class F referenced to the falling edge
  (`-clock_fall`), checked against the 18 ns worst-duty half-cycle;
  Class R referenced to the rising edge against the full 40 ns cycle.
  This replaces the blanket 4.0 ns max, which described a same-die
  source, not the frozen external contract.
- Inputs, min delay: external tCO_min + carrier min = **2.0 ns**
  (1.5 + 0.5, DERIVED). **This 2.0 ns is the number that replaces the
  0.5 ns placeholder**, as a guaranteed external minimum: the
  source/carrier must contractually never deliver data faster than
  2.0 ns after the launching edge. If a source cannot guarantee
  tCO_min >= 1.5 ns, hold is closed internally instead and that is
  recorded as a design decision — the constraint is not weakened
  silently.
- Outputs: max output delay = receiver setup guard + carrier max =
  **4.0 ns** (2 + 2, DERIVED; same value as today's placeholder, now
  with a derivation); min output delay = carrier min - receiver hold
  guard = **-0.5 ns** (0.5 - 1.0, DERIVED), against die tCO_min
  >= 1.5 ns to be proven by STA with pad-cell arcs.
- Duty-cycle corners are explicit in STA, not assumed 50%: setup corner
  clock waveform {0 18} (45% duty), hold corner waveform {0 22}
  (55% duty). Clock uncertainty must absorb the 1.0 ns skew + 1.0 ns
  jitter allocations not already in the delay numbers, or those
  allocations move into the delay numbers — one accounting, stated in
  the SDC header, never double-counted and never dropped.
- Port classes are explicit (Class F list in section 1); blanket
  `all_inputs`/`all_outputs` delay lines are retired with the
  placeholder.

### 4.2 The -1.1 ns PnR override: retired on adoption

The PnR-only -1.1 ns min-input-delay override exists only as repair
pressure against the 0.5 ns placeholder (1.6 ns stricter than signoff).
Once signoff min input delay is the frozen 2.0 ns external guarantee,
the override would sit 3.1 ns stricter than the contract it serves and
buys nothing: **it is deleted from `die_pnr.sdc` in the same change that
adopts section 4.1**, leaving the PnR-only `set_max_transition 1.0`
(which is unrelated and stays). The one re-justification path: if the
external tCO_min guarantee cannot be obtained, the override is retained
and re-labelled in-file as internal hold-closure pressure against a
0.5 ns (or lower) signoff minimum, with the unchanged signoff result
reported beside any number it improves. It is never presented as
signoff.

Note the honesty check: hold already closes at the 0.5 ns placeholder
(+0.0969 ns worst, PROVEN, section 1). Adopting 2.0 ns must therefore
never be quoted as a hold improvement; it is an external contract
statement. The adoption STA (4.3) reports both minima so no regression
is masked by the larger guaranteed minimum.

### 4.3 STA re-run required on adoption (config ready)

Adoption is gated on this re-run passing; until it passes, `die.sdc`
keeps the placeholder and this spec is frozen-but-not-yet-in-flow.
Run on the primary EDA host against the routed `dieA_padband1` database
(STA-only; no re-place/re-route unless STA fails), LibreLane 3.0.17,
sky130A / sky130_fd_sc_hd, `flow/nce_die/config_padband.json` knobs
unchanged except SDC:

1. New signoff SDC implementing 4.1 (Class F/R split, `-clock_fall`
   for Class F, max 14.0 / min 2.0 inputs, max 4.0 / min -0.5 outputs,
   duty-corner waveforms {0 18} setup / {0 22} hold, uncertainty
   accounting stated in header). PnR SDC = same minus the -1.1 ns line.
2. Post-route STA, all 9 corners, report worst setup/hold slack and
   violation counts per corner (whole table, worst per corner), plus
   slew/cap/fanout/antenna unchanged.
3. Sensitivity pass: same STA with min input delay forced back to
   0.5 ns, reported beside the 2.0 ns result (section 4.2 honesty
   check). Pass criterion: 0 setup/hold violations at 2.0 ns in all
   corners; the 0.5 ns sensitivity is reported, not gated.
4. If STA fails against this spec, the spec or the design changes in
   the open (new version); no constraint is weakened to pass.
5. On pass: commit SDC change + corner table update direct to main,
   delete the -1.1 ns override line, and mark this section ADOPTED
   with the run name and worst-corner numbers.

Pad-cell timing arcs are still absent (no pad ring placed), so even a
passing adoption STA proves the contract at the core-top boundary, not
at the pad. Die tCO window (2.3) closes only when pad cells exist and
their arcs are in STA, then by bench measurement on first silicon.

## 5. Open confirmations (selection-gated, owners by role)

1. Pad library: cell timing arcs, IO voltage, ESD — feeds 2.3/4.3.
2. External source/bridge tCO_min >= 1.5 ns guarantee in writing —
   feeds 4.1 hold contract.
3. Clock source duty 45–55% and jitter <= 1.0 ns at the pad — feeds 2.1.
4. PHY/driver selection against every line of 3.6, especially the
   section 3.3 jitter gap, deskew range, FEC thresholds, channel
   budget.
5. Carrier stackup: propagation velocity, loss/mm at 56/28 GHz —
   replaces 2.5/3.2 assumptions.
6. CDC design/proof for the PHY/PCS-to-core crossing (3.1).

Dates are gates, not a critical path; each gate closes by artefact or
evidence. **Dual/full photonic remains NOT fab-ready** until PHY/driver
selection, photonic measurement, pad/ESD/seal, packaging and the
section 4.3 adoption STA all close with evidence.
