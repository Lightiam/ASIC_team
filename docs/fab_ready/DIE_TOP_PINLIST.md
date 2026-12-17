# Product die top — frozen logical pin list

Status: logical pin list frozen for the product die top
(`rtl/top/nce_die_top.sv`), the single die instantiated twice in the
dual-die product. This is a logical (RTL) pin list, not a pad ring,
ball map, or package assignment: pad/ESD/seal, clock generation, PHY,
photonics, and packaging are not proven and not claimed here. The die
is not fab-ready.

## Role strap

The identical die serves both sides of the product. `role_host_i` is a
static strap, stable before reset release, never changed in operation:

| `role_host_i` | Role | Host AXI slave | Link endpoint active |
|---|---|---|---|
| 1 | host side | live | initiator |
| 0 | target side | inert (READY/BVALID/RVALID low) | target |

Address bit 22 (`DIE_SELECT_BIT`) on the host side routes each
transaction to the local core (0) or across the link to the far die
(1). The bit is cleared before tunnelling; below it, both dies present
the identical CSR register map.

## Pins

| Pin | Dir | Width | Role behaviour | Notes |
|---|---|---|---|---|
| `clk_i` | in | 1 | both | duty cycle near 50% (boundary-register contract) |
| `rst_ni` | in | 1 | both | async assert, sync deassert inside the core; run clock >= 2 cycles after release before expecting AXI ready |
| `role_host_i` | in | 1 | strap | see above |
| `s_axi_awaddr_i` | in | 32 | host only | payload boundary-registered on falling edge: stable by falling edge of the VALID cycle |
| `s_axi_awprot_i` | in | 3 | host only | boundary-registered |
| `s_axi_awvalid_i` | in | 1 | host only | tie low in target role |
| `s_axi_awready_o` | out | 1 | host only | held low in target role |
| `s_axi_wdata_i` | in | 32 | host only | boundary-registered |
| `s_axi_wstrb_i` | in | 4 | host only | boundary-registered |
| `s_axi_wvalid_i` | in | 1 | host only | tie low in target role |
| `s_axi_wready_o` | out | 1 | host only | held low in target role |
| `s_axi_bresp_o` | out | 2 | host only | |
| `s_axi_bvalid_o` | out | 1 | host only | held low in target role |
| `s_axi_bready_i` | in | 1 | host only | tie low in target role |
| `s_axi_araddr_i` | in | 32 | host only | boundary-registered |
| `s_axi_arprot_i` | in | 3 | host only | boundary-registered |
| `s_axi_arvalid_i` | in | 1 | host only | tie low in target role |
| `s_axi_arready_o` | out | 1 | host only | held low in target role |
| `s_axi_rdata_o` | out | 32 | host only | |
| `s_axi_rresp_o` | out | 2 | host only | |
| `s_axi_rvalid_o` | out | 1 | host only | held low in target role |
| `s_axi_rready_i` | in | 1 | host only | tie low in target role |
| `irq_o` | out | 1 | both | level, active high, from the local core host interface |
| `cpu_stall_o` | out | 1 | both | DMA-busy interlock from the local core |
| `mem_req_valid_o` | out | 1 | both | DMA memory port, abstract req/rsp; adapter external |
| `mem_req_write_o` | out | 1 | both | |
| `mem_req_addr_o` | out | 32 | both | |
| `mem_req_wdata_o` | out | 32 | both | |
| `mem_req_ready_i` | in | 1 | both | tie low if DMA unused |
| `mem_rsp_valid_i` | in | 1 | both | boundary-registered on falling edge with rdata/error: stable by falling edge of the response cycle; tie low if DMA unused |
| `mem_rsp_rdata_i` | in | 32 | both | boundary-registered, see mem_rsp_valid_i |
| `mem_rsp_error_i` | in | 1 | both | boundary-registered, see mem_rsp_valid_i; tie low if DMA unused |
| `link_tx_o` | out | 1 | both | die-to-die serial framing lane to the external PHY / photonic bridge; line idles at zero |
| `link_rx_i` | in | 1 | both | die-to-die serial framing lane from the external PHY / photonic bridge |
| `link_busy_o` | out | 1 | both | initiator status in host role, target status in target role |
| `link_timeout_o` | out | 1 | host only | held low in target role |
| `link_crc_error_o` | out | 1 | both | active endpoint's CRC error indication |
| `link_dropped_o` | out | 1 | target only | held low in host role |

## Explicitly not in this pin list

- Power/ground, pad ring, ESD, seal ring: not designed yet.
- Clock generation / PLL, reset conditioning beyond the core contract.
- PHY / SerDes lanes: `link_tx_o` / `link_rx_i` are the single-bit
  digital framing lane. Lane count, line rate, and the electrical /
  optical interface belong to the PHY and photonic bridge, which are
  not in this RTL. The framing layer carries one bit per clock; that
  is a simulation-proven digital contract, not a bandwidth claim.
- Test access (scan / BIST / JTAG): not started.
- Package ball assignment: not started.
