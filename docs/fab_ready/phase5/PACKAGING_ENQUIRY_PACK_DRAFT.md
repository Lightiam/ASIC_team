# Packaging / fibre-attach enquiry pack — DRAFT, UNSENT

**Do not send** without project lead approval of the partner profile,
each recipient, and attachments. No partner is selected or engaged
yet, and no quotes or figures exist — this pack asks for capability
evidence and quoted cost/schedule; it asserts none. Role-neutral
wording throughout; sender identity is filled in only in a sent copy,
outside this repository.

Objective: five packaged end-to-end optical links, at least 4 of 5
passing the same pre-agreed acceptance test on first build.

## 1. Cover note (copy-ready once placeholders are filled)

Subject: Packaging and fibre-attach enquiry — lot of five photonic
links

Hello [name],

We are developing a photonic accelerator (thin-film lithium niobate /
PPLN photonics, PCIe Gen5 x16 carrier) and selecting a packaging and
fibre-attach partner for a first lot of five packaged end-to-end
optical links, targeting at least 4 of 5 working first-pass against
pre-agreed test criteria.

Where we honestly are: the full product is not fab-ready. The
photonics route is with a foundry partner under NDA, stock-die
measurement is being arranged, the SerDes/PHY route is under
evaluation, and several inputs a packager would normally want — final
pin/bump map, pad/bump technology, optical I/O geometry — are not
frozen yet (§2 lists known / target / TBD). We enquire now because
packaging is on the critical path: a tape-out without a packaging
route produces dies that cannot become the lot of five. We would
rather agree the profile, assembly flow, test approach and yield
definition early than hand over dies against an undefined process.

Could you answer §3 in writing, including capability evidence, what
you would need from us and by when, and cost and schedule as quoted
by you for the lot of five? If our inputs are too immature for a
quote, tell us exactly which input unblocks it — that is also a
useful answer.

[Sender name / title / contact — sent copy only]

## 2. Inputs: known / target / TBD

| Input | State |
|---|---|
| Objective | Lot of five packaged end-to-end optical links; ≥4 of 5 first-pass vs pre-written criteria |
| Photonic dies | TFLN/PPLN via foundry partner under NDA; stock dies first (bare, no fibres), custom MPW targeted 21 Mar 2027 — target, not confirmed |
| Product die target | 3 × 8 mm target; final size follows floorplan + PHY choice |
| Carrier | PCIe Gen5 x16 card; schematic/layout not complete, package footprint is an input |
| Pad/bump technology | **TBD** — ask partner what each option implies |
| Pin/bump map | **TBD** — controlled document once pad strategy is decided |
| Optical I/O geometry | **TBD** — edge vs grating, fibre count/pitch follow lane tier |
| Electrical interface / driver | **TBD** — SerDes/PHY route under evaluation |
| Thermal envelope | **TBD** — product power budget not yet set |
| Test access / known-good-die | **TBD** — define jointly so 4-of-5 is measurable |
| Digital die status | Standalone int8 die GDS, 25 MHz setup closed, DRC/LVS clean, slew/cap/antenna 0; hold disposition and pad ring open — capability evidence only |

## 3. Questions for the partner

Capability and profile:

1. Fibre-attach experience: method (edge/grating), alignment approach
   and tolerance, attach-loss distribution across a lot (not best
   die), fibre-array pitch/count limits, reworkability.
2. Die-attach technologies offered (wirebond, flip-chip, other) and
   recommendation for a photonic die plus electronic die(s) in one
   package; substrate/interposer options for high-speed escapes.
3. Evidence: comparable packaged photonic/optical lots built,
   quantities, measured yield — as evidenced by you, references if
   available.
4. Test capability: optical (insertion loss, extinction, eye/BER
   with whose driver/receiver), electrical continuity/functional,
   screening/burn-in if offered; test access needed designed in.
5. Known-good-die strategy: screening before photonic dies are
   committed to assembly, and who owns that test.
6. Thermal: design/simulation support, heat-spreader/lid options,
   power map needed from us.
7. Bare photonic die handling (facets, ESD, cleanliness), incoming
   inspection, per-die/link traceability for yield accounting.

Lot-of-five execution:

8. Proposed assembly flow for five links, step by step, with the
   point at which a failing link can still be reworked vs scrapped.
9. Yield definition proposed for "4 of 5 first-pass": what counts as
   a working link, measured how, at what stage — agreed in writing
   before dies arrive.
10. Schedule as quoted: receipt of dies/inputs to five tested
    packaged links, dependencies and long-lead items named.
11. Cost as quoted, itemised: NRE/tooling, per-unit assembly, fibre
    attach, test, and second-lot cost if the first passes.
12. Inputs needed from us, in what form and by when, and which §2
    TBDs block a firm quote.
13. Engagement terms: NDA (yours or ours), statement-of-work
    structure, IP/confidentiality handling for foundry-partner
    geometry shared under NDA, minimum quantities beyond five.

## 4. What we provide, and when

- Before NDA: this pack and the §2 table only.
- Under NDA: die geometry needed for package design, measurement
  plan, carrier constraints, draft test criteria. Foundry-kit
  material stays under its own NDA, shared only as that NDA permits.
- Never: other candidates' quotes, or unsigned commitments presented
  as signed.

## 5. Pre-send checklist (internal)

- [ ] Partner profile agreed before approaching candidates.
- [ ] Project lead approves each recipient and attachments.
- [ ] Candidate identity/contact verified from a known source.
- [ ] §2 TBDs still accurate on send date; none quietly upgraded.
- [ ] No price/date/yield figure added that a partner has not quoted.
- [ ] Sent copies and replies filed in the private archive, not this
      repository; comparison table updated from written replies only.
