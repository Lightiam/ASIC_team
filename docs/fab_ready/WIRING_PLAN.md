# Full photonic chip — wiring plan (partner-neutral)

Evidence-only. NOT fab-ready. No date forces a gate.

## Chain
Host -> PCIe Gen5 x16 carrier bridge (single 64-bit BAR0, 1 MSI-X)
-> carrier power/clock/reset -> 24-32 pad serial bridge (wirebond)
-> RV32I host core + AXI4/MMIO + DMA CPU-stall
-> int8 accelerator core + SRAM/regfile
-> lane CDC FIFO (`rtl/link/lr_lane_cdc_fifo.sv`) + FEC/framing contract (TBD)
-> merchant licensed PHY, 2x200G PAM-4 per direction, fallback 4x100G
-> commercial driver die -> TFLN modulator, 1550 nm C-band, bias pads
-> edge coupler / fibre attach.
RX reverse: fibre -> photodiode -> TIA -> PHY RX -> CDC -> core.
Control: bias, thermal, external CW laser first, DFT/JTAG.

## Evidence today (2026-12-16)
- Digital core post-route: setup +4.6947 ns max_ss; slew/cap/antenna/
  DRT/DRC/LVS/XOR 0; IR 0.159 mV. Hold -0.3700 ns max_tt,
  -0.1848 ns max_ss (PnR-only min input delay -0.3 ns; signoff SDC
  unchanged). Hold negative in 6 corners: NOT full signoff.
  Quote worst per corner from the whole corner table; superseded
  figures must not go external.
- Bridge/host/firmware: simulation/mock evidence only.
- PHY/driver: no part selected, no quote. Enquiry is partner-neutral,
  not sent; recipient is an owner decision.
- Photonics: enquiry sent-waiting; no dies, no measurement.
  Open questions: measurement above 50 GHz, reference chips with lot.
- Packaging: enquiry sent-waiting; no partner engaged, no quote.
  This is the critical path for any conditional slot decision.
- Integrated chip: pad ring/ESD/seal ring, DFT, CDC/RDC report,
  EM/current-density: not proven. Board gates blocked (schematic,
  ERC, parity, BOM/AVL, pinout, power tree, lane/clock map, DFM).
- Budget: only hard anchor is the foundry-hold cap already recorded;
  PHY NRE, packaging, carrier unquoted. Envelope is an owner decision.

## Execution order
1. Hold >= 0 all corners, other gates held, signoff SDC unchanged.
2. Lane CDC + interface contract (this change starts the CDC block).
3. Pad ring/ESD/seal, DFT architecture, EM with real power budget.
4. PHY/driver selection only on written quote + interface contract.
5. Photonic measurement, then layout to foundry kit.
6. Packaging quote + pre-written acceptance test, lot of five.
7. Integrated layout, archived tapeout set, independent rerun,
   written go/no-go. Only then pay fabrication and submit.

## Owner-only decisions
Ball-map signoff; rail/lane/clock/reset allocation; 24 vs 32 pads;
budget envelope; PHY/driver recipient; packaging engagement;
any hold waiver (none granted).
