# padring16 Candidate A — prepared run record

Prepared: 2027-01-01. Status: PREPARED RECORD — the padring16
Candidate A run has NOT run. Every slot below is either a verdict
carried from padring15 (named as such, valid for padring15 only) or
PENDING with the run that fills it named. No number in a pending
slot is estimated, borrowed or carried from another run.

Reporting rule: PROVEN only with named evidence; otherwise NOT
PROVEN / PENDING with the filling run named.

## Design of record

The design of record is the dual die at 2,413 x 2,424 um plus the
serial bridge in the lot wrapper. A sample pasted on 2027-01-01
(2,313.47 um2 synthesised cell area, 469 nets, 35 flops) is an old
tiny block, a different design entirely. Its numbers are not this
design's numbers and must never be quoted into this record or
confused with it.

## Candidate A

Candidate A is the candidate of record for the south m2.2 fix: the
shoulder guard on the one measured pin only (the u_pad_bridge_rx
pin whose stem centre is x 1797.985 in die coordinates; the m2.2
class count measured on the padring15 GDS of record is exactly 1,
die-wide across the pad bands), with the access channel widened to
0.42 um (c +/- 0.21) so a minimum met2 wire with 0.14 spacing each
side can reach the stem. Candidate B (guards on all south pins)
exists as an inert variant config only; it is not justified by the
measured count and is not the flow config.

## Blocker weighting for the lot of five

In order. The run record is blocked by these, and only these,
until the foundry-signoff stage:

  (a) Timing with a real clock at pad_clk and the pad-arc delay.
  (b) The LVS verdict on streamed GDS, against the 87-subcircuit
      baseline.
  (c) The m2.2 at south bridge_rx — evidenced on padring15 by
      KLayout, count exactly 1 — and the Magic DRC run still to
      take on the same GDS: on padring15 Magic DRC is a MISSING
      RUN (NOT RUN, not evidenced), not a failure and not a
      failing count.
  (d) Equivalence — NOT PROVEN.
  (e) The VCCD join for IR/PSM, in its live form (see the check
      table): the in-flow IR/PSM read from the ODB (OpenROAD
      PSM-0069) is unproven. The Dec 24 extraction artefact behind
      the older form of this item is closed and is not reopened
      here (see the check table).

Secondary — foundry-signoff stage, NOT lot-of-five blockers yet:
density, fill, power numbers, SPEF. They matter once there is a
foundry run to sign off; the record does not block on them.

## Report rules applied to this record

Directed 2027-01-01, enforced as hard gates in
scripts/signoff/run_summary.py (gates 13 and 14 below):

  - Every violation line prints a count. A violation line without
    a count is a FAIL / not evidenced, never a bare heading.
  - No run states "GDS generated" (or equivalent completion
    language) unless every check in the set carries a verdict.

## Check set

The gate set is padring15's check set as extended: the original
4/10 record, then 4/12 after the pad_arc and unconstrained-output
gates, now 14 tool gates plus the record-level checks listed after
the gates. Under the current tool the padring15 record itself
reads FAIL 6/14: its four original passes stand, and both new
report-rule gates pass on padring15's own text (its violation
lines carry counts; it makes no GDS completion claim). The
committed padring15 record is untouched.

Tool gates (scripts/signoff/run_summary.py):

 1. drc (KLayout count) — LOT BLOCKER (c).
    padring15: FAIL, count=1 — the single m2.2 at south
    bridge_rx. PENDING for padring16-A: the KLayout count from
    the candidate A run, after the measured-pin guard with the
    0.42 um channel. Filled by: the padring16 candidate A flow
    run (DRT + KLayout rerun). Prove-A terms: DRT 0 and m2.2 0
    in the same run.
 2. lvs — LOT BLOCKER (b).
    padring15: FAIL, verdict not evidenced (lvs_match null on
    purpose). The 87 is a subcircuit mismatch count from a
    stopped Dec 24 run, not a verdict. PENDING: a completed
    top-cell comparison on streamed GDS, read against that 87
    baseline. Filled by: the VM LVS runs, and the LVS of the
    padring16-A run itself. RUN ARRANGEMENT (2027-01-01 evening
    PT, Bola's directive): the chain watchdog (cron
    asic-lvs-chain-watch) was restarting the chain roughly every
    90 minutes from the first unfinished step and the baseline
    never completed inside one window, so the watchdog restart
    is DISABLED, the chain service is stopped, and ONE clean
    baseline netgen run (same baseline step, same SHA-verified
    inputs in ~/workspace/asic_lvs_inputs/) was started Fri
    2027-01-01 21:10:49 PT (Sat 2027-01-02 05:10:49 UTC) under
    systemd unit asic-lvs-baseline-once, with no restart and no
    window; netgen was verified running after the start. No
    counts have landed yet. LVS stays NOT PROVEN until a report
    file lands with counts in it. The one "chain done" line in
    the results file (2027-01-01 21:30 UTC, baseline 0/0) is
    VOID, per the chain's own correction line, and is not a
    result.
 3. setup_slack — LOT BLOCKER (a).
    padring15: FAIL, no per-corner slack evidence; no padring15
    timing claim exists. PENDING: setup slack from the
    padring16-A signoff STA with the clock rooted at pad_clk and
    the pad arc in the path, quoted two ways — at the tt pad
    delay [tt pad arc at all corners] and at a scaled worst-case
    pad delay. The scaling basis is NOT yet chosen; it is fixed
    when the STA run is set up, not invented here. padring8's
    +7.470 ns max_ss does not carry over and is not quoted.
    Filled by: the padring16-A signoff STA run.
 4. hold_slack — LOT BLOCKER (a).
    padring15: FAIL, no evidence, same cause as setup.
    PENDING: hold slack from the same padring16-A signoff STA,
    labelled [tt pad arc at all corners]. padring8's +0.098 ns
    min_ff does not carry over.
 5. antenna — padring15: PASS, count=0 (padring15 evidence;
    carried as padring15's verdict, not as candidate A's).
    PENDING for A: its own count from the candidate A run.
 6. slew — padring15: PASS, reported=0 (same carry rule).
    PENDING for A: its own per-corner counts.
 7. cap — padring15: FAIL, count not evidenced.
    PENDING for A: its own count.
 8. report:drc_klayout — padring15: PASS, present.
    PENDING for A: the candidate A run's report file.
 9. report:lvs_summary — padring15: FAIL, file missing.
    PENDING for A: the candidate A run's LVS summary file.
10. report:sta_summary — padring15: PASS, present (it records
    that no timing claim exists). PENDING for A: the candidate
    A run's STA summary, carrying the three structured evidence
    lines the pad_arc and unconstrained gates parse.
11. pad_arc — LOT BLOCKER (a), evidence half.
    padring15: FAIL, not evidenced (no arc existed). For
    candidate A the tie-off audit is DONE (all 21 gpiov2
    instances: IB_MODE_SEL and VTRIP_SEL tied LO, so the benign
    (!IB_MODE_SEL & !VTRIP_SEL) arc is the selected one; the
    negative-arc group needs VTRIP_SEL HI, which no instance
    has). PENDING: the padring16-A STA log must show that arc
    active and report_timing from pad_clk carrying ~1.3 ns of
    pad delay at tt. Filled by: the padring16-A signoff STA run.
12. unconstrained_outputs — padring15: FAIL, not evidenced.
    PENDING: the unconstrained output endpoint count from the
    padring16-A STA summary. If the count is nonzero, this
    record must state that the pad_arc stub models the clock
    path only (PAD->IN; no core->PAD arcs) and those pads'
    set_output_delay checks are not evidenced.
13. violation_counts (new, 2027-01-01 report rule) —
    padring15: PASS on its own text (2 violation lines, both
    counted). PENDING for A: every violation line in the
    candidate A record text carries a count.
14. gds_claim (new, 2027-01-01 report rule) —
    padring15: PASS (it makes no GDS completion claim).
    PENDING for A: this record may state GDS generated only
    when every check in this set carries a verdict.

Record-level checks (not tool gates; same evidence rule):

15. Magic DRC — LOT BLOCKER (c), second half, stated as a
    missing run (wording corrected 2027-01-01 evening PT).
    padring15: NOT RUN. Magic DRC was never run on padring15;
    its committed metrics carry no Magic count (the drc dict is
    KLayout only). This is a run still to take on the same GDS,
    status NOT RUN / not evidenced — it is NOT a failure, and
    there is no failing Magic count for padring15. The 8,683
    figure sometimes quoted was padring14's Magic count
    (historical only, from that ring's run); it is not a
    standing count and is not quoted as current in this record.
    The m2.2 half of blocker (c) is the opposite case:
    evidenced on padring15 by KLayout, count exactly 1, at
    south bridge_rx (gate 1). PENDING: the Magic DRC run on the
    padring15 GDS of record (the missing run), and a Magic
    count in the candidate A metrics (drc_violations.magic),
    printed as a count like every other violation line. Filled
    by: the Magic DRC run on the same GDS, and the padring16-A
    flow run's Magic DRC step.
16. DRT (detailed routing) — padring15: 0, stated in its DRC
    report text (carried as padring15 evidence). PENDING for A:
    DRT 0 in the candidate A run — half of the prove-A terms
    alongside m2.2 0 (gate 1).
17. Equivalence — LOT BLOCKER (d). State: NOT PROVEN. No EQY /
    formal verdict for the die top exists on record.
    PENDING: an equivalence verdict on the candidate A design.
    Filled by: the equivalence run for dieA_padring16 (RTL
    against the synthesised netlist of the candidate A flow
    run).
18. VCCD join for IR/PSM — LOT BLOCKER (e), stated precisely:
    the Dec 24 finding stands — the GDS-extracted netlist
    carries a single VCCD net and a single VSSD net, so the
    split nets seen in the earlier .mag-path extraction were an
    extraction artefact. That artefact is CLOSED; it is not an
    open blocker and is not reopened here. The live form of
    this blocker is the in-flow IR/PSM read from the ODB
    (OpenROAD PSM-0069): unproven. The join is NOT claimed
    proven. PENDING: the padring16-A in-flow IR/PSM run, with
    its worst IR number or an explicit PSM verdict recorded as
    a count/verdict, not a heading. Filled by: the padring16-A
    flow run's IR/PSM step.
19. Opens / unrouted nets on the south pins — new with the
    guard-channel fix (0.42 um channel). padring15: no such
    slot existed. PENDING: the counts read from the padring16-A
    run summary for the south pins. Filled by: the padring16
    candidate A flow run.

Foundry-signoff stage (secondary; recorded, not blocking):

20. Density, fill, power numbers, SPEF — no verdicts required
    for the lot-of-five record. padring15's DRC report text
    states density 0 for that run (carried as padring15
    information only). These become required, with counts and
    verdicts under the same report rules, when a foundry run is
    signed off.

## What fills this record, in order

 1. The LVS verdict — the one uninterrupted VM baseline run
    (started 2027-01-01 21:10:49 PT, watchdog restart disabled;
    see gate 2) against the 87 baseline, then repo-setup and
    repo+corner, then the padring16-A run's own LVS.
 2. The padring16 candidate A flow run — fills gates 1, 5-10,
    15, 16, 18, 19 and produces the signoff STA.
 3. The padring16-A signoff STA — fills gates 3, 4, 11, 12 and
    the two-way setup quote (scaling basis fixed at run setup).
 4. The equivalence run for dieA_padring16 — fills check 17.

Until those land: timing NOT PROVEN, LVS NOT PROVEN, m2.2 open
at count 1, equivalence NOT PROVEN, IR/PSM unproven. This record
states no GDS completion claim, per gate 14.
