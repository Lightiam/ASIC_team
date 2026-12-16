# photonics foundry partner Stock-Die Measurement Plan

For the initial lot of bare TFLN modulator dies (4-8 MZMs per die,
5x10 mm stock, 127 um pitch 0-degree edge coupling, GSG 65 um pads /
100 um pitch, no attached fibres, no monitor photodiodes on stock dies).

## Principle
The foundry has not validated large-signal 400G PAM4 on these dies.
Claims follow measurement order: passive and small-signal first,
large-signal only with a real driver and calibrated test access.

## Stage 1 — Incoming / passive
- Die inspection, facet quality, pad continuity.
- Insertion loss per MZM path, extinction ratio at DC bias sweep.
- Vpi (DC and low-frequency), bias point stability, drift over 1 hour.
- Straight waveguide / coupler reference loss if passive dies included.

## Stage 2 — Small-signal RF
- S21 electro-optic bandwidth with calibrated GSG probing, de-embedded.
- S11 return loss, electrode termination check.
- Compare against foundry small-signal data; flag outliers per die/MZM.

## Stage 3 — Large-signal (only after Stage 1-2 pass)
- Driver: commercial PAM4 modulator driver rated for TFLN
  (e.g. MACOM MAOM-022404 class, >120 GHz) or lab AWG + RF amplifier
  with documented swing at the die pads.
- NRZ eye at increasing baud (e.g. 50, 100, 200 Gbaud steps as equipment
  allows), then PAM4 eye, extinction, TDECQ-style metrics where applicable.
- BER vs received power if a suitable receiver is available; otherwise
  state eye-only results as eye-only.

## Packaging dependency
Bare dies need carrier mounting and fibre attach before Stage 1 optical
measurements are repeatable. Quote fibre attach + carrier + test as one
lot-of-five package (e.g. AIM Photonics TAP or equivalent) before dies
arrive. Record attach loss per channel as part of Stage 1.

## Pass criteria for MPW decision
- At least 4 of 5 packaged links measurable end-to-end (first-pass yield).
- Vpi and EO bandwidth within foundry-stated range on majority of MZMs.
- Written decision on CLN-Core vs CLN-Plus with foundry recommendation
  before committing to the custom MPW slot.

## Reporting
Per die, per MZM: loss, ER, Vpi, S21 bandwidth, bias drift, attach loss.
No aggregate "400G validated" claim unless Stage 3 PAM4 data supports it.
