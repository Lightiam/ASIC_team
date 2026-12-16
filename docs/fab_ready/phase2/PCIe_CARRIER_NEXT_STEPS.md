# PCIe Gen5 x16 carrier — architecture, requirements and next steps
## Phase 2, step 15 (prepare-only)

**Date:** 15 December 2026 · **Status: DRAFT for decision. No schematic,
no layout, nothing ordered, nothing sent, no spend authorised.**
Role-neutral document: no personal, company or partner names; essential
technical names only.

**Finish line:** full photonic accelerator, fab-ready, including
SerDes/PHY and photonics. No negotiation, no rush. A step is done only
when its exit evidence exists, is archived with hashes, and is signed
off by the decision owner. Step 15 exit (per plan): *complete
schematic/layout, resolve the laminate/fab blocker, fab + bring-up
plan.* This document is the architecture/requirements input to that
step — it is not itself schematic, layout, or bring-up evidence.

**Claim split — never blurred:**

1. Shuttle tile — submission-ready. Not the product.
2. Standalone int8 die — GDS produced, 25 MHz setup closes all
   corners, DRC/LVS clean; hold disposition and residual slew/cap
   still open. Not full signoff, not fab-ready, and its numbers do
   not cover any host/PCIe top.
3. Full photonic product — **NOT fab-ready.** Optical SerDes/PHY is a
   behavioural stub, no validated 400G PAM4, no packaging partner
   selected, pad strategy undecided.

**Tagging rule:** every number below is **[EVIDENCED]** (in the repo /
programme record), **[ASSUMPTION]** (working value to design against
until replaced), or **[TO VERIFY]** (must be copied from the governing
specification, datasheet or written quote — never designed to from
memory). No prices are stated anywhere: every cost must come from a
written quote.

---

## 1. Where step 15 actually stands

| Item | State | Tag |
|---|---|---|
| Existing PCB artefact | Stackup/outline skeleton, **0 footprints, 0 tracks, 0 holes**, empty BOM/CPL | [EVIDENCED] `pcb/FAB_NOTES.md` |
| Existing board geometry | 420 × 350 mm, 32 copper layers, 4.54 mm thick, 0.30 mm through-via (15.1:1) | [EVIDENCED] `pcb/FAB_NOTES.md`, `docs/STACKUP-DECISION.md` |
| Laminate blocker as recorded | Specified ultra-low-loss laminate (Megtron-7 class, Dk ~3.3, Df ≤0.002 at 20 GHz) is not offered by the low-cost fab first considered; 32-layer/4.54 mm build is outside that fab's process regardless of material | [EVIDENCED] |
| Laminate retraction | "Megtron-7 is a functional requirement" was **retracted**: the die-to-die span is optical (zero-copper datapath); the real copper span is die package to photonic-die electrical transition, ~15 mm allowance, which FR-4 clears with ≥2.2× margin in the pre-layout model | [EVIDENCED] retraction sections in both files above |
| PCIe RTL / endpoint | None. Host register map states plainly: no PCIe, no BAR. Transport is explicitly undecided in the RTL top | [EVIDENCED] `docs/fab_ready/HOST_INTERFACE_SPEC.md` |
| Host interface | AXI4-Lite control path + generated HAL; internal MMIO/DMA/IRQ integrated top exists; real-RTL testbench staged, simulation evidence still gated | [EVIDENCED] |
| Optical SerDes/PHY | Behavioural stub only; make-vs-license undecided; lane tier/framing/FEC/wavelength unfrozen | [EVIDENCED] |
| Pad strategy | Undecided: A full pad-out vs B reduced-pin serialising bridge vs C hybrid (§8) | [EVIDENCED] `docs/fab_ready/phase0/PAD_STRATEGY_BRIEF.md` |

### 1.1 The skeleton is not the carrier — say this plainly

The existing 420 × 350 mm, 32-layer, 4.54 mm skeleton **cannot become
a PCIe add-in card**: it has no edge connector, no bracket, and it is
roughly 2.5× the length and 3× the height of the form factor assumed
in §2, at roughly 3× a standard card thickness. What transfers to
step 15 is only (a) the pre-layout loss/PDN modelling method, (b) the
hybrid-stackup idea, and (c) the retraction lesson — *budget the
copper span that actually exists*. The carrier is a **new board
design**, and step 15 progress must be scored that way (§10), not as
"finishing" the skeleton.

### 1.2 Two different SerDes problems — do not conflate

- **Optical PHY** (Phase 3): drives the photonic die, PAM4-class
  baud, make-vs-license undecided. This is the product's hard analog
  problem.
- **PCIe PHY** (this document): 32 GT/s NRZ per lane to the host.
  A solved problem *in merchant silicon and licensed IP*, but not
  solved *here*: no endpoint, controller, or PHY exists in the
  programme today, and a 32 GT/s PHY is not a plausible block in the
  current 130 nm-class digital process **[ASSUMPTION — to be
  evidenced or refuted by written IP/process answers, §4]**.

Choosing a PCIe endpoint route (§4) does not decide the optical PHY,
and vice versa. They share only power, thermal, clocking discipline,
package escapes and board area.

---

## 2. Form-factor and lane assumptions (FHHL)

**[ASSUMPTION — decision owner to confirm or replace]** Full-height,
half-length (FHHL) add-in card, x16 edge connector, single- or
dual-slot width **[TO DECIDE]**. Working envelope ~168 mm long ×
~111 mm tall **[TO VERIFY against the current PCIe CEM specification
before any outline is drawn — connector finger geometry, bracket,
keep-outs, component-height limits on both sides, and the x16
connector pinout are copied from the CEM spec, not from memory]**.

| Parameter | Working value | Tag |
|---|---|---|
| Link | PCIe Gen5, x16, 32 GT/s/lane NRZ, 128b/130b | [ASSUMPTION] target |
| Raw bandwidth | 16 × 32 × 128/130 = **504.1 Gb/s ≈ 63.0 GB/s per direction** | [EVIDENCED arithmetic] |
| Optical payload context | 400 Gb/s class = ~79% of raw PCIe bandwidth; headroom 1.26× **before** TLP/header, flow-control, DMA descriptor and host-memory overhead | [EVIDENCED arithmetic] |
| Sustained DMA throughput | Unknown. Depends on MPS/MRRS, outstanding requests, descriptor design, host/IOMMU. **No throughput claim until measured** | [TO MEASURE] |
| Fallback modes | Train down to Gen4/Gen3 and/or x8/x4 for bring-up de-risking; product claim stays Gen5 x16 only when measured at Gen5 x16 | [ASSUMPTION] requirement |
| Bifurcation | Not required rev 1 (single endpoint) | [TO DECIDE] |
| Lane polarity / reversal | Endpoint must support polarity inversion; lane reversal if the chosen IP/bridge supports it (eases escape routing) | [TO VERIFY per IP] |
| Differential impedance | 85 Ω class for PCIe pairs | [TO VERIFY vs CEM/base spec + fab coupon] |
| Channel loss budget | Edge-connector-to-endpoint span on an FHHL card is a *different copper span* from the 15 mm die-to-photonic transition: working routing allowance 50–120 mm **[ASSUMPTION]**, loss budget and equalisation assumptions copied from the base spec / chosen PHY channel model | [TO VERIFY] |

**Consequence of the 1.26× headroom:** if the product must sustain
400 Gb/s of host traffic in each direction simultaneously, PCIe Gen5
x16 is necessary but not obviously sufficient once overhead lands.
The requirements freeze must state the *sustained host payload* the
carrier is sized for (full-duplex 400G, half-duplex, burst, or
control-plus-staging only) — that one sentence sizes the DMA engine,
the endpoint buffer memory, and whether the host bridge (pad option
B, §8) is even on the data path. **[TO DECIDE — gates §4 and §6]**

---

## 3. Power and thermal envelope

No product power budget exists yet **[EVIDENCED]** — the only measured
figure is the int8 core alone (tens of mW class), which says nothing
about PHY, driver/TIA, laser, thermal tuning or carrier logic. The
carrier must therefore be designed to an *envelope with named
allocations*, filled in only from datasheets/quotes.

| Item | Working assumption | Tag |
|---|---|---|
| Slot power | Design to the CEM slot limit for the chosen card class (75 W class for x16 graphics-style cards is the usual working figure) | [TO VERIFY vs CEM] |
| Auxiliary power | Decide: none (slot-only), or one aux connector (6-/8-pin class, or 12VHPWR-class) if the envelope exceeds slot power. Aux connector choice is a customer/chassis compatibility decision, not just electrical | [TO DECIDE] |
| Rails from slot | 12 V, 3.3 V, 3.3 Vaux (wake/standby domain) | [TO VERIFY vs CEM] |
| On-card rails | Core, PHY analog, PHY digital, IO, laser, thermal-tuning, clocking, bridge/FPGA rails — voltages/currents/sequencing all follow the §4 endpoint choice and optical PHY choice | [TO DECIDE] |
| Protection | eFuse / hot-swap limiting, inrush control, over-current per rail, reverse/over-voltage handling per CEM | [ASSUMPTION] requirement |
| Sequencing | Rail order + reset release tied to PERST# (§5); power-good interlocks so the endpoint never trains on a half-powered ASIC | [ASSUMPTION] requirement |
| PDN split | Board PDN carries the low-frequency envelope only; package + on-die decoupling carry the rest. (Prior modelling found a 24 µΩ-class target unachievable on-board, ~296× over across DC–100 MHz with thousands of capacitors — that model was for the skeleton board, but the split conclusion transfers) | [EVIDENCED method; numbers TO RE-MODEL for carrier] |
| Thermal | FHHL heatsink/vapour-chamber envelope within single/dual-slot width; chassis airflow assumption (LFM and inlet temperature) stated explicitly; fibre egress and bend radius must survive the heatsink design | [ASSUMPTION + TO DECIDE slot width] |
| Thermal sensing | On-card temperature sensors (endpoint, ASIC/package, photonic die, laser) readable over BAR/I2C, with a defined throttle/shutdown contract in firmware | [ASSUMPTION] requirement |
| Laser safety | If a laser source is on-card: interlock, enable sequencing, and applicable eye-safety classification are requirements inputs, not afterthoughts | [TO DECIDE — depends on optical architecture] |

**Gate:** no layout until a one-page power/thermal envelope exists
with each allocation sourced (datasheet, quote, or labelled
assumption) and the total compared against slot (+ aux) limit.

---

## 4. Endpoint IP — make-vs-license options (generic)

No vendor is named and no price is estimated. Each option is scored
only on written answers: Gen5 x16 evidence (measured silicon /
simulation / roadmap), channel model, power, package, deliverables,
licence terms, compliance support, schedule, exit/second-source.

| Option | Shape | Strengths | Costs / risks |
|---|---|---|---|
| **A. Licensed endpoint controller + PHY IP on the product ASIC** | PCIe endpoint integrated on-die | Cleanest product; one package; DMA can be native | PHY IP availability in a suitable process is unproven here; likely forces a process change off the current 130 nm-class flow (digital respin, new PDK/pad libraries); licence + compliance burden; longest path |
| **B. Merchant bridge/FPGA endpoint on the carrier** | Carrier device terminates PCIe, presents AXI/serial/local-bus to the ASIC | Fastest to a training link; endpoint compliance largely inherited; ASIC pad strategy B/C (§8) aligns naturally; de-risks host software early | Carrier BOM, power and area; bridge bandwidth/latency ceiling; second toolchain/firmware; product cost structure carries a merchant device |
| **C. Merchant endpoint bridge ASIC (PCIe-to-local-bus)** | Fixed-function bridge chip on carrier | Simpler than FPGA, no bitstream; predictable | Fixed feature set (BAR sizes, DMA capability, MSI-X count may not fit §6); single-source risk; availability lifecycle |
| **D. In-house controller RTL + licensed PHY** | Own TL/DL logic, bought PHY | Control over DMA/BAR semantics | Compliance, interoperability and errata burden is ours; needs named designers who have shipped PCIe at Gen5 — **not currently evidenced**; verification cost is the real price |
| **E. Retimer only** | Signal-conditioning device in the channel | Helps channel loss on long routes | **Not an endpoint** — solves nothing alone; only an adjunct to A–D if the channel budget demands it |
| **F. Sequenced** | B or C for bring-up/lot-of-five, A for product integration later | Measured link + host software early; integration decision made with data | Two carrier designs; must keep BAR/DMA contract (§6) identical across both so software does not fork |

**Recommendation criteria (in order):** measured Gen5 x16 silicon
evidence > simulation > roadmap; sustained DMA throughput vs the §2
payload sentence; total quoted cost + schedule to a training link;
power/area vs §3 envelope; process/package consequences for the
ASIC; compliance/interop support; single-source/exit risk;
testability (loopback, lane margining, error counters, PRBS).

**Exact questions for the decision owner:**

> 1. Is FHHL confirmed, single- or dual-slot, slot-power-only or aux?
> 2. What sustained host payload must the carrier carry (the §2
>    sentence)?
> 3. Endpoint route: A, B, C, D, or F-sequenced — and may written
>    enquiries be sent, to which named recipients, with what
>    attachments? (Nothing is sent without explicit approval.)
> 4. Is a process change for the ASIC acceptable if option A requires
>    it, knowing it interacts with the optical PHY decision?

---

## 5. Clocking and reset

| Signal / domain | Requirement | Tag |
|---|---|---|
| REFCLK | 100 MHz differential from slot, HCSL/LP-HCSL class termination; SSC (down-spread) tolerance required of the endpoint; jitter mask copied from base spec / PHY datasheet | [TO VERIFY] |
| REFCLK architecture | Common-clock vs separate-clock (SRIS/SRNS) decided with the endpoint IP; if a clock buffer/PLL regenerates REFCLK for multiple devices, its jitter contribution is budgeted, not assumed free | [TO DECIDE] |
| Optical PHY reference | Separate reference domain from PCIe REFCLK; phase-noise/jitter budget follows the optical lane tier (UI 10–80 ps across tiers) — PCIe clocking success evidences nothing here | [TO DECIDE with optical PHY] |
| Core/host clock | Current digital closure point is 25 MHz; carrier must not assume a faster ASIC clock until separately closed. Clock generation/conditioning sits in the chip/pad top or carrier bridge, explicitly owned | [EVIDENCED + ASSUMPTION] |
| CDC | PCIe domain ↔ host/AXI domain ↔ optical domain crossings via proper async FIFOs; no rev-1 single-clock shortcut survives contact with a real endpoint | [ASSUMPTION] requirement |
| PERST# | Slot reset: endpoint and ASIC held in reset until rails + clocks stable; deassertion timing per CEM; fundamental reset, FLR, and hot-reset behaviours defined in firmware contract | [TO VERIFY vs CEM] |
| CLKREQ# / WAKE# / PRSNT# | Implement per CEM for the chosen card class; ASPM policy (L0s/L1, L1 substates) decided explicitly — default off for bring-up, on only with measured wake latency | [TO DECIDE] |
| SMBus / JTAG / sideband | Decide what is populated rev 1 (thermal sensors, bridge management, boundary scan) vs test-point only | [TO DECIDE] |
| Reset synchronisation | Async-assert / sync-deassert per domain, synchronisers in the pad top / bridge as already specified for the host interface | [EVIDENCED pattern] |

---

## 6. BAR, DMA and interrupt mapping to the host specification

### 6.1 The address-map problem that must be decided first

The integrated host top decodes regions at `0x1xxxxxxx` (accelerator
CSR), `0x2xxxxxxx` (DMA), `0x3xxxxxxx` (peripherals), with exact
4 KB windows **[EVIDENCED]**. Mapped naively into a BAR, that demands
a ≥768 MB host window to reach all three regions — wasteful, and on
some hosts unallocatable. Legacy CSR offsets `0x000..0x138`
(DEVICE_ID `0x4E434530`) do not decode at BAR offset 0 in the
integrated top **[EVIDENCED — D-legacy, still open]**.

**Proposed carrier contract [ASSUMPTION — decision owner to lock]:**

| BAR | Type | Contents |
|---|---|---|
| BAR0 | 64-bit, non-prefetchable, small (1–4 MB class) | CSR window: bridge/endpoint address-translation registers map BAR offsets onto the internal `0x1/0x2/0x3` regions (page/remap registers), so the internal map survives unchanged and the host window stays small. Legacy offsets reachable at a documented BAR offset for HAL compatibility |
| BAR2 | 64-bit, prefetchable | SRAM / staging window if the data path needs host-visible memory on-card; size follows SRAM decision. Omit if DMA-only |
| BAR (MSI-X) | 64-bit, non-prefetchable | MSI-X table + PBA, per endpoint IP requirements |
| Expansion ROM | — | Omit rev 1 unless a boot requirement appears |

Config space: vendor/device ID allocation (own ID vs sublicense —
**[TO DECIDE]**, never invented), class code, subsystem IDs,
PCIe capability, MSI-X, AER, power-management capability, lane
margining capability if supported. SR-IOV: out of scope rev 1
**[ASSUMPTION]**. Resizable BAR only if BAR2 exists and the endpoint
supports it.

### 6.2 DMA: current block is not PCIe DMA

The existing 2-channel register-descriptor DMA with CPU-stall
semantics is a correctness vehicle behind AXI **[EVIDENCED]**; it has
no host addresses, no descriptor ring in host memory, no IOMMU
interaction, and word-at-a-time throughput. The carrier contract
needs, as requirements (implementation follows §4 route):

- Descriptor ring(s) in host memory, 64-bit host addresses,
  doorbell + completion (MSI-X and/or write-back), defined ordering
  and memory-barrier contract for the driver.
- Read and write channels sized against the §2 payload sentence:
  outstanding requests, MPS/MRRS handling, max payload/read-request
  negotiation, tag management — all measured, not claimed.
- IOMMU/SMMU behaviour: device must operate behind an IOMMU;
  ATS/PRI only if a stated requirement appears.
- Error contract: DMA faults, PCIe AER events, and accelerator
  errors surface as distinct, countable, driver-visible events;
  FLR must return DMA + accelerator to a known state.
- The internal stall-DMA may remain as the ASIC-side staging engine
  behind the bridge; the host-facing DMA is a new block (in bridge,
  FPGA, or ASIC per §4). Software must see one contract either way.

### 6.3 Interrupts

Single level-sensitive `irq_o` today (accel done, DMA ch0/ch1, any
error) **[EVIDENCED]**. Carrier contract: MSI-X vectors mapped
1:1 to sources (accel done, DMA completion per channel/queue, error,
thermal), legacy INTx only as fallback if the endpoint forces it.
Sticky-status + W1C semantics already specified carry through; no
lost completions under MSI-X masking is a test case (§9).

---

## 7. Stackup and materials — alternatives to the blocked laminate

The blocker is a *fab-capability* blocker, not a physics verdict:
the specified ultra-low-loss laminate is not stocked by the fab
first considered, and the 32-layer/4.54 mm skeleton build is outside
that fab's process at any material **[EVIDENCED]**. For the carrier,
material selection is driven by the PCIe channel (§2: 16 GHz
Nyquist, 50–120 mm working span) plus package escape — a budget that
has not been run yet. Options are generic classes; Dk/Df values are
copied from the chosen fab's datasheet at frequency, with a measured
coupon, never from this document.

| Class | Character | When it wins | Watch-outs |
|---|---|---|---|
| Standard FR-4 | Lowest cost, every fab | Short endpoint placement, retimer assist, Gen4 fallback product | Loss at 16 GHz likely eats the channel budget over FHHL spans — prove by channel model, do not assume either way |
| Mid-/low-loss epoxy (FR-4 family, lower Df grades) | Incremental loss improvement, broad fab support | Endpoint placed close to connector; moderate span | Grade-to-grade variation; specify Dk/Df + resin content, not just family name |
| Ultra-low-loss laminate (Megtron-7 class and equivalents) | Dk ~3.3, Df ≤0.002 at 20 GHz class [EVIDENCED for the specified material] | Long spans, no retimer, margin for Gen5 eye | Specialist HDI fab required; quote + DFM review, not instant pricing; availability/lead time as quoted |
| PTFE / hydrocarbon-ceramic (Rogers-class) | Very low loss, stable Dk | RF-like sections, hybrid builds | Cost, lamination complexity, registration over large area; rarely whole-board for a carrier |
| **Hybrid stackup** | Ultra-low-loss dielectric only on the layers carrying PCIe/optical high-speed pairs; plane pairs and low-speed layers on standard material/thin core | Most of the loss benefit, less thickness/cost; prior skeleton analysis recovered ~0.8 mm and dropped via aspect ratio 15.1:1 → 12.4:1 at 4 high-speed layers [EVIDENCED method] | Lamination compatibility is the fab's call; layer count follows escape routing, not habit |

**Stackup requirements (any material):**

- Layer count from escape/routing study: x16 = 32 differential
  pairs + REFCLK + sideband, plus ASIC/bridge package escape.
  Working assumption 12–16 layers **[ASSUMPTION — replaced by the
  routing study]**; the skeleton's 32 layers do not transfer.
- Finished thickness and via aspect ratio inside the *chosen fab's*
  standard process (the skeleton's 15.1:1 through-via is the
  cautionary tale). Back-drilling or HDI microvias for stub control
  on Gen5 pairs **[TO DECIDE with fab]**.
- Copper roughness specified (VLP/HVLP class foil): prior analysis
  found the channel conductor-limited, so foil matters at least as
  much as laminate Df **[EVIDENCED method]**.
- Impedance-controlled pairs with fab coupon + TDR report as a
  deliverable; insertion-loss coupon at 16 GHz on first article.
- CTE / dimensional stability vs package and any substrate the
  photonic assembly mounts on; warpage limits for BGA assembly.
- Fab selection criteria: stocks the chosen laminate (or hybrid),
  HDI/back-drill capability, impedance coupon discipline, DFM
  review, quoted cost/lead time. **No fab is selected and no price
  is stated in this document.**

**Next action (no spend):** channel model (connector + via + trace +
package) for the three span/material combinations that matter,
using the endpoint vendor's channel model once §4 narrows. Material
locks after that model + fab DFM answers, not before.

---

## 8. Dependencies on pad and SerDes decisions

| Decision | If A (full pad-out, 190-cell / 4.4×4.4 mm) | If B (24–32 pad serialising bridge) | If C (hybrid 40–56) |
|---|---|---|---|
| Carrier routing | 154 signal nets to escape/route; SSO/ground-bounce analysis on-carrier; large package footprint | Few differential pairs; endpoint/bridge device does the work; cleanest SI | Bridge pairs + test/scan/GPIO; moderate escape |
| Endpoint placement | ASIC must sit where 154 nets can reach the bridge/FPGA — placement constrained | ASIC placement driven by optics/thermal, not host routing | As B, with test access preserved |
| Host bandwidth | Parallel AXI, lowest latency | Serial link must be ≥Gb/s class or operand staging dominates (~82 µs/op at 100 Mb/s vs ~8.2 µs at 1 Gb/s for the 8,192 b staging pattern [EVIDENCED arithmetic]) | As B |
| Bring-up observability | Direct pin access | Through bridge only — reserve test pads or accept blindness | Test/scan retained — best lot-of-five debug posture |
| Power integrity | Many P/G pads available | P/G count capped; IR/EM must be proven with PHY present | Generous P/G restored |

Pad figures are **[ASSUMPTION to verify against a real pin list]** in
the pad brief; the 154-signal / 190-cell count is enumerated from
the AXI top port list in the pad-ring document **[EVIDENCED]**, but
PHY macro pads/bumps are additional to every option and pad strategy
**cannot finally lock before the optical SerDes route and foundry
pad/ESD rules are known**.

**SerDes dependencies on the carrier:**

- Optical lane tier sets fibre count/pitch, bracket egress, driver/
  TIA placement, and how much high-speed copper exists between ASIC
  package and photonic die (~15 mm allowance today).
- Optical PHY power (pJ/bit × 400 Gb/s class) is the largest single
  unknown in the §3 envelope; carrier thermal design is provisional
  until a quoted/measured figure exists.
- Wavelength / interconnect-standard position affects optical
  egress and customer chassis assumptions, not PCIe — but both land
  on the same bracket and heatsink.
- Merchant/partner optical silicon (if that route wins) may arrive
  as a second large package on the carrier — area/power/escape must
  be reserved as an option until the route closes.

**Sequencing rule:** carrier *architecture* (this document) proceeds
now; carrier *layout* waits for §4 endpoint route + pad direction +
power envelope. Layout done before those three is likely redone.

---

## 9. Bring-up and test plan (staged, evidence-gated)

Each stage exits on recorded evidence, not on "it booted once."
Equipment access (protocol analyser/exerciser, BERT, high-bandwidth
scope, VNA, thermal chamber) is **[TO CONFIRM]** — no purchase is
assumed or authorised here.

| Stage | Content | Exit evidence |
|---|---|---|
| 0. Bare board | Continuity, impedance coupon TDR, insertion-loss coupon at 16 GHz, stackup cross-section if first article | Coupon reports vs §7 targets, archived |
| 1. Power | Rail voltages/ripple/sequencing vs PERST#, inrush, eFuse behaviour, thermal sensor readout | Scope captures + checklist signed |
| 2. Enumeration | Link trains on a known-good host; LTSSM log; negotiated width/speed; config space dump vs §6 contract; Gen4/x8 fallback verified | `lspci`-class dump + LTSSM trace archived |
| 3. Signal integrity | Receiver eye / lane margining at Gen5 x16, error counters over soak, REFCLK jitter measurement | Margining report; zero uncorrectable errors over stated soak duration |
| 4. CSR path | BAR read/write, DEVICE_ID, scratch, legacy-offset access, W1C/IRQ semantics, MSI-X delivery + masking | Driver-level test log, bit-exact vs host spec |
| 5. DMA | Host↔card transfers, descriptor ring, IOMMU on/off, throughput vs §2 payload sentence, error injection (bad descriptor, FLR mid-transfer) | Measured GB/s (stated MPS/MRRS/host), error-contract log |
| 6. Accelerator | Operand staging → command → done IRQ → accumulator readback, bit-exact vs simulation vectors; back-to-back commands; clear-while-busy | Bit-exact log; busy/done semantics match fixed RTL behaviour |
| 7. Optical link | End-to-end optical path at target baud vs pre-written eye/BER criteria; host→DMA→accelerator→optical completion | BER/eye report vs criteria written *before* the test |
| 8. System | Reboot, hot-plug (if claimed), D3hot/wake, ASPM if enabled, thermal soak at stated airflow/inlet, AER error handling | System test log; errata list opened |
| 9. Lot acceptance | Same acceptance test on each of the lot of five; ≥4/5 first-pass against pre-written criteria | Per-board reports; yield gate scored honestly |

Compliance testing (electrical, protocol, interoperability) is a
separate, later gate with its own lab/equipment decision; passing
bring-up is never presented as compliance.

---

## 10. Step 15 scoring and remaining gates

Two numbers, as elsewhere in the programme: **prep readiness**
(documents/decisions ready) and **exit-gate completion** (plan exit
evidence + sign-off). Prep is not progress toward fab-ready by
itself.

| Step 15 element | Prep | Exit | Basis |
|---|---|---|---|
| Architecture / requirements | ~60% | 0% | This document; §2 payload sentence, form factor, slot width unconfirmed |
| Endpoint route | ~25% | 0% | Options + criteria (§4); no enquiry sent, no written reply, no route chosen |
| Schematic | 0% | 0% | No schematic exists; skeleton has 0 components |
| Layout | 0% | 0% | No carrier outline/routing; skeleton geometry does not transfer (§1.1) |
| Laminate/fab blocker | ~40% | 0% | Blocker characterised + retraction recorded + alternatives (§7); no channel model, no fab selected, no quote |
| Fab + bring-up plan | ~35% | 0% | Staged plan (§9); equipment access, acceptance criteria, budget all open |
| **Step 15 overall** | **~25–30% prep** | **0% exit** | Up from ~5% (skeleton only) on prep; exit unchanged until schematic/layout/fab/bring-up evidence exists |

**Remaining gates, in dependency order:**

1. **G15-1 Decisions:** FHHL + slot width + aux power; §2 payload
   sentence; endpoint route (§4) or approval to send enquiries to
   named recipients.
2. **G15-2 Address contract:** BAR/DMA/IRQ contract (§6) locked,
   including D-legacy resolution; HAL/driver surface follows.
3. **G15-3 Power/thermal envelope:** one page, sourced allocations,
   vs slot (+ aux) limit (§3).
4. **G15-4 Channel model:** connector-to-endpoint loss budget per
   material class (§7); laminate + fab shortlist from written DFM
   answers; quotes obtained (spend only on explicit approval).
5. **G15-5 Pad direction:** A/B/C direction (final lock still waits
   on optical SerDes + foundry rules, §8) sufficient to place the
   ASIC package footprint.
6. **G15-6 Schematic:** endpoint, power, clocking/reset, ASIC/bridge
   interface, optical egress, test points; reviewed against §5/§6.
7. **G15-7 Layout:** stackup per §7, impedance control, escape,
   SI/PI simulation, DFM with chosen fab.
8. **G15-8 Fab + assembly:** only on explicit spend approval;
   coupon deliverables (§9 stage 0) in the order.
9. **G15-9 Bring-up:** §9 stages 1–9, evidence archived with hashes;
   acceptance criteria written before first power-on of the lot.

**Blockers if deferred:** host software and DMA contract cannot
freeze; lot-of-five packaged links have no host vehicle; optical
measurement has no carrier to land on. Conversely, layout before
G15-1…G15-5 is the expensive failure mode this document exists to
prevent.

---

## 11. Sources

Programme plan (30 steps, Phase 2 step 15); decision pack 15 Dec
2026 (D-01 SerDes, D-02 foundry, D-03 packaging, D-04 pad/host,
D-05 budget); product specification draft v0.1; pad strategy brief;
host interface specification; pad-ring/ESD document (154-signal /
190-cell enumeration); `pcb/FAB_NOTES.md` and
`docs/STACKUP-DECISION.md` including their retraction/correction
sections. No external sources were needed; no URLs guessed; no
vendor, price, or compliance claim asserted. PCIe electrical values
flagged [TO VERIFY] must be copied from the current base/CEM
specification and chosen-device datasheets before design use.
