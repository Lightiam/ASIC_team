// -----------------------------------------------------------------------------
// Product die top: one die of the dual-die product, instantiated twice.
//
// The same RTL (and, after hardening, the same GDS) is placed twice. A static
// role strap selects which side of the product this instance serves:
//
//   role_host_i = 1  host side. The host AXI4-Lite slave is live. Address
//                    bit DIE_SELECT_BIT routes each transaction either to
//                    the local compute core (bit = 0) or across the
//                    die-to-die link via the link initiator (bit = 1).
//                    The link target is held idle.
//   role_host_i = 0  target side. The host AXI4-Lite slave is inert
//                    (READY/BVALID/RVALID held low). The link target
//                    receives transactions across the link and drives the
//                    local compute core. The link initiator is held idle.
//
// role_host_i is a strap: it must be stable before reset is released and
// must not change during operation. Both link endpoints and the host
// interface exist in both roles; the strap only gates which of them is
// active, so the two instances are the identical part.
//
// Contents:
//   - host AXI4-Lite frontend (host interface) with falling-edge boundary
//     registers on the payload inputs, matching the payload-timing
//     contract of the hardened standalone top: payload stable by the
//     falling edge of the cycle in which VALID is asserted, clk_i duty
//     cycle near 50%. The DMA mem_rsp_* response inputs carry the same
//     contract (stable by the falling edge of the response cycle) and
//     are boundary-registered the same way; without that register the
//     mem_rsp_rdata_i input paths were the only hold violations in the
//     first hardening run of this top (136 violations, worst -0.319 ns
//     max_tt, reg-to-reg clean).
//   - local compute core with integrated host interface (interrupt, DMA
//     memory port, CPU-stall interlock): nce_axi_host_if_top, which wraps
//     the int8 command core and CSR register map unchanged.
//   - link initiator and link target (digital framing layer; the serial
//     lane pins go to the external PHY / photonic bridge, which is not
//     part of this RTL).
//
// Address map: below DIE_SELECT_BIT both dies present the identical CSR
// register map. The select bit is routing only and is cleared before a
// transaction is tunnelled across the link, because the far die CSR
// decode is exact-match.
//
// Ordering: the host frontend serialises transactions, so exactly one
// transaction is in flight at a time and the link needs no reordering.
//
// NOT claimed by this top: pad ring / ESD / seal, clock generation, PHY
// or SerDes, photonics, packaging, DFT. This is the logical die top for
// simulation and for the subsequent hardening run; it is not fab-ready.
// -----------------------------------------------------------------------------

`timescale 1ns/1ps
`default_nettype none

module nce_die_top #(
    // Address bit selecting local (0) versus far die across the link (1).
    parameter int unsigned DIE_SELECT_BIT = 22,

    // Cycles the link initiator waits for a response before retiring the
    // transaction with an error response.
    parameter int unsigned RESPONSE_TIMEOUT = 4096
) (
    input  logic         clk_i,
    input  logic         rst_ni,

    // Role strap: 1 = host/initiator side, 0 = target side.
    // Stable before reset release; do not change during operation.
    input  logic         role_host_i,

    // Host AXI4-Lite slave (live only when role_host_i = 1)
    input  logic [31:0]  s_axi_awaddr_i,
    input  logic [2:0]   s_axi_awprot_i,
    input  logic         s_axi_awvalid_i,
    output logic         s_axi_awready_o,

    input  logic [31:0]  s_axi_wdata_i,
    input  logic [3:0]   s_axi_wstrb_i,
    input  logic         s_axi_wvalid_i,
    output logic         s_axi_wready_o,

    output logic [1:0]   s_axi_bresp_o,
    output logic         s_axi_bvalid_o,
    input  logic         s_axi_bready_i,

    input  logic [31:0]  s_axi_araddr_i,
    input  logic [2:0]   s_axi_arprot_i,
    input  logic         s_axi_arvalid_i,
    output logic         s_axi_arready_o,

    output logic [31:0]  s_axi_rdata_o,
    output logic [1:0]   s_axi_rresp_o,
    output logic         s_axi_rvalid_o,
    input  logic         s_axi_rready_i,

    // Host-interface pins from the local core
    output logic         irq_o,          // level, active high
    output logic         cpu_stall_o,    // DMA-busy interlock

    // DMA memory port (abstract req/rsp; adapter is external).
    // Tie mem_req_ready_i / mem_rsp_valid_i low if unused.
    // mem_rsp_* must be stable by the falling edge of the response
    // cycle (boundary-register contract, see header).
    output logic         mem_req_valid_o,
    output logic         mem_req_write_o,
    output logic [31:0]  mem_req_addr_o,
    output logic [31:0]  mem_req_wdata_o,
    input  logic         mem_req_ready_i,
    input  logic         mem_rsp_valid_i,
    input  logic [31:0]  mem_rsp_rdata_i,
    input  logic         mem_rsp_error_i,

    // Die-to-die link serial lane (digital framing; external PHY /
    // photonic bridge sits beyond these pins). The line idles at zero.
    output logic         link_tx_o,
    input  logic         link_rx_i,

    // Link status, muxed by role: initiator status on the host side,
    // target status on the target side. link_timeout_o is host-side
    // only; link_dropped_o is target-side only; the inactive one is 0.
    output logic         link_busy_o,
    output logic         link_timeout_o,
    output logic         link_crc_error_o,
    output logic         link_dropped_o
);

    // -------------------------------------------------------------------------
    // Boundary registers on host payload inputs (falling edge), matching
    // the hardened standalone top contract. VALID/READY stay direct
    // rising-edge signals; no cycle of latency is added. No reset: the
    // frontend READY is low in reset and in target role, so stale payload
    // is never captured.
    // -------------------------------------------------------------------------

    logic [31:0] awaddr_bnd_q;
    logic [2:0]  awprot_bnd_q;
    logic [31:0] wdata_bnd_q;
    logic [3:0]  wstrb_bnd_q;
    logic [31:0] araddr_bnd_q;
    logic [2:0]  arprot_bnd_q;

    // DMA response boundary registers, same falling-edge contract.
    // The whole response (valid + data + error) is registered together
    // so the three stay coherent; the internal FSM still samples the
    // response on the same rising edge as before, so no cycle of
    // latency is added. No reset, matching the AXI payload registers:
    // the DMA FSM is held in reset until rst_ni releases and the
    // adapter must hold mem_rsp_valid_i low during reset.
    logic        mem_rsp_valid_bnd_q;
    logic [31:0] mem_rsp_rdata_bnd_q;
    logic        mem_rsp_error_bnd_q;

    always_ff @(negedge clk_i) begin
        awaddr_bnd_q <= s_axi_awaddr_i;
        awprot_bnd_q <= s_axi_awprot_i;
        wdata_bnd_q  <= s_axi_wdata_i;
        wstrb_bnd_q  <= s_axi_wstrb_i;
        araddr_bnd_q <= s_axi_araddr_i;
        arprot_bnd_q <= s_axi_arprot_i;

        mem_rsp_valid_bnd_q <= mem_rsp_valid_i;
        mem_rsp_rdata_bnd_q <= mem_rsp_rdata_i;
        mem_rsp_error_bnd_q <= mem_rsp_error_i;
    end

    // -------------------------------------------------------------------------
    // Host AXI4-Lite frontend (host interface)
    // -------------------------------------------------------------------------

    logic        host_write_valid;
    logic        host_write_ready;
    logic [31:0] host_write_addr;
    logic [2:0]  host_write_prot;
    logic [31:0] host_write_data;
    logic [3:0]  host_write_strb;
    logic        host_write_error;

    logic        host_read_valid;
    logic        host_read_ready;
    logic [31:0] host_read_addr;
    logic [2:0]  host_read_prot;
    logic [31:0] host_read_data;
    logic        host_read_error;

    logic        fe_awready;
    logic        fe_wready;
    logic [1:0]  fe_bresp;
    logic        fe_bvalid;
    logic        fe_arready;
    logic [31:0] fe_rdata;
    logic [1:0]  fe_rresp;
    logic        fe_rvalid;

    nce_axi4lite_frontend #(
        .ADDR_WIDTH (32),
        .DATA_WIDTH (32)
    ) u_host_frontend (
        .clk_i           (clk_i),
        .rst_ni          (rst_ni),

        .s_axi_awaddr_i  (awaddr_bnd_q),
        .s_axi_awprot_i  (awprot_bnd_q),
        .s_axi_awvalid_i (s_axi_awvalid_i & role_host_i),
        .s_axi_awready_o (fe_awready),

        .s_axi_wdata_i   (wdata_bnd_q),
        .s_axi_wstrb_i   (wstrb_bnd_q),
        .s_axi_wvalid_i  (s_axi_wvalid_i & role_host_i),
        .s_axi_wready_o  (fe_wready),

        .s_axi_bresp_o   (fe_bresp),
        .s_axi_bvalid_o  (fe_bvalid),
        .s_axi_bready_i  (s_axi_bready_i & role_host_i),

        .s_axi_araddr_i  (araddr_bnd_q),
        .s_axi_arprot_i  (arprot_bnd_q),
        .s_axi_arvalid_i (s_axi_arvalid_i & role_host_i),
        .s_axi_arready_o (fe_arready),

        .s_axi_rdata_o   (fe_rdata),
        .s_axi_rresp_o   (fe_rresp),
        .s_axi_rvalid_o  (fe_rvalid),
        .s_axi_rready_i  (s_axi_rready_i & role_host_i),

        .write_valid_o   (host_write_valid),
        .write_ready_i   (host_write_ready),
        .write_addr_o    (host_write_addr),
        .write_prot_o    (host_write_prot),
        .write_data_o    (host_write_data),
        .write_strb_o    (host_write_strb),
        .write_error_i   (host_write_error),

        .read_valid_o    (host_read_valid),
        .read_ready_i    (host_read_ready),
        .read_addr_o     (host_read_addr),
        .read_prot_o     (host_read_prot),
        .read_data_i     (host_read_data),
        .read_error_i    (host_read_error)
    );

    // Host slave pins are inert on the target side.
    assign s_axi_awready_o = fe_awready & role_host_i;
    assign s_axi_wready_o  = fe_wready  & role_host_i;
    assign s_axi_bresp_o   = fe_bresp;
    assign s_axi_bvalid_o  = fe_bvalid  & role_host_i;
    assign s_axi_arready_o = fe_arready & role_host_i;
    assign s_axi_rdata_o   = fe_rdata;
    assign s_axi_rresp_o   = fe_rresp;
    assign s_axi_rvalid_o  = fe_rvalid  & role_host_i;

    // -------------------------------------------------------------------------
    // Die selection: local core versus far die across the link
    // -------------------------------------------------------------------------

    logic write_targets_far;
    logic read_targets_far;

    assign write_targets_far = host_write_addr[DIE_SELECT_BIT];
    assign read_targets_far  = host_read_addr[DIE_SELECT_BIT];

    logic        local_write_valid;
    logic        local_write_ready;
    logic        local_write_error;
    logic        local_read_valid;
    logic        local_read_ready;
    logic [31:0] local_read_data;
    logic        local_read_error;

    logic        far_write_valid;
    logic        far_write_ready;
    logic        far_write_error;
    logic        far_read_valid;
    logic        far_read_ready;
    logic [31:0] far_read_data;
    logic        far_read_error;

    assign local_write_valid = host_write_valid & role_host_i
                             & !write_targets_far;
    assign far_write_valid   = host_write_valid & role_host_i
                             &  write_targets_far;

    assign local_read_valid  = host_read_valid & role_host_i
                             & !read_targets_far;
    assign far_read_valid    = host_read_valid & role_host_i
                             &  read_targets_far;

    assign host_write_ready  = write_targets_far ? far_write_ready
                                                 : local_write_ready;
    assign host_write_error  = write_targets_far ? far_write_error
                                                 : local_write_error;
    assign host_read_ready   = read_targets_far  ? far_read_ready
                                                 : local_read_ready;
    assign host_read_data    = read_targets_far  ? far_read_data
                                                 : local_read_data;
    assign host_read_error   = read_targets_far  ? far_read_error
                                                 : local_read_error;

    // The select bit is routing, not part of the far die register map:
    // clear it before tunnelling, or the far die exact-match CSR decode
    // returns an error for every far-die transaction.
    logic [31:0] far_write_addr;
    logic [31:0] far_read_addr;
    assign far_write_addr = host_write_addr
                          & ~(32'd1 << DIE_SELECT_BIT);
    assign far_read_addr  = host_read_addr
                          & ~(32'd1 << DIE_SELECT_BIT);

    // -------------------------------------------------------------------------
    // Local path: frontend backend interface -> AXI master adapter.
    // The adapter and the link target are the two possible masters of the
    // local core; the role strap selects exactly one of them, so no
    // dynamic arbitration is needed.
    // -------------------------------------------------------------------------

    logic [31:0] adp_awaddr;
    logic [2:0]  adp_awprot;
    logic        adp_awvalid;
    logic        adp_awready;
    logic [31:0] adp_wdata;
    logic [3:0]  adp_wstrb;
    logic        adp_wvalid;
    logic        adp_wready;
    logic [1:0]  adp_bresp;
    logic        adp_bvalid;
    logic        adp_bready;
    logic [31:0] adp_araddr;
    logic [2:0]  adp_arprot;
    logic        adp_arvalid;
    logic        adp_arready;
    logic [31:0] adp_rdata;
    logic [1:0]  adp_rresp;
    logic        adp_rvalid;
    logic        adp_rready;

    nce_axi4lite_master_adapter u_local_adapter (
        .clk_i           (clk_i),
        .rst_ni          (rst_ni),

        .write_valid_i   (local_write_valid),
        .write_ready_o   (local_write_ready),
        .write_addr_i    (host_write_addr),
        .write_data_i    (host_write_data),
        .write_strb_i    (host_write_strb),
        .write_error_o   (local_write_error),

        .read_valid_i    (local_read_valid),
        .read_ready_o    (local_read_ready),
        .read_addr_i     (host_read_addr),
        .read_data_o     (local_read_data),
        .read_error_o    (local_read_error),

        .m_axi_awaddr_o  (adp_awaddr),
        .m_axi_awprot_o  (adp_awprot),
        .m_axi_awvalid_o (adp_awvalid),
        .m_axi_awready_i (adp_awready),

        .m_axi_wdata_o   (adp_wdata),
        .m_axi_wstrb_o   (adp_wstrb),
        .m_axi_wvalid_o  (adp_wvalid),
        .m_axi_wready_i  (adp_wready),

        .m_axi_bresp_i   (adp_bresp),
        .m_axi_bvalid_i  (adp_bvalid),
        .m_axi_bready_o  (adp_bready),

        .m_axi_araddr_o  (adp_araddr),
        .m_axi_arprot_o  (adp_arprot),
        .m_axi_arvalid_o (adp_arvalid),
        .m_axi_arready_i (adp_arready),

        .m_axi_rdata_i   (adp_rdata),
        .m_axi_rresp_i   (adp_rresp),
        .m_axi_rvalid_i  (adp_rvalid),
        .m_axi_rready_o  (adp_rready)
    );

    // -------------------------------------------------------------------------
    // Link initiator (active on the host side) and link target (active on
    // the target side). The inactive endpoint sees an idle line (zero)
    // and its transmit output is not selected onto the pin.
    // -------------------------------------------------------------------------

    logic        init_tx;
    logic        init_busy;
    logic        init_timeout;
    logic        init_crc_error;

    nce_tfln_link_initiator #(
        .RESPONSE_TIMEOUT (RESPONSE_TIMEOUT)
    ) u_link_initiator (
        .clk_i            (clk_i),
        .rst_ni           (rst_ni),

        .write_valid_i    (far_write_valid),
        .write_ready_o    (far_write_ready),
        .write_addr_i     (far_write_addr),
        .write_data_i     (host_write_data),
        .write_strb_i     (host_write_strb),
        .write_error_o    (far_write_error),

        .read_valid_i     (far_read_valid),
        .read_ready_o     (far_read_ready),
        .read_addr_i      (far_read_addr),
        .read_data_o      (far_read_data),
        .read_error_o     (far_read_error),

        .tfln_tx_o        (init_tx),
        .tfln_rx_i        (role_host_i ? link_rx_i : 1'b0),

        .link_busy_o      (init_busy),
        .link_timeout_o   (init_timeout),
        .link_crc_error_o (init_crc_error)
    );

    logic [31:0] tgt_awaddr;
    logic [2:0]  tgt_awprot;
    logic        tgt_awvalid;
    logic        tgt_awready;
    logic [31:0] tgt_wdata;
    logic [3:0]  tgt_wstrb;
    logic        tgt_wvalid;
    logic        tgt_wready;
    logic [1:0]  tgt_bresp;
    logic        tgt_bvalid;
    logic        tgt_bready;
    logic [31:0] tgt_araddr;
    logic [2:0]  tgt_arprot;
    logic        tgt_arvalid;
    logic        tgt_arready;
    logic [31:0] tgt_rdata;
    logic [1:0]  tgt_rresp;
    logic        tgt_rvalid;
    logic        tgt_rready;

    logic        tgt_tx;
    logic        tgt_busy;
    logic        tgt_crc_error;
    logic        tgt_dropped;

    nce_tfln_link_target u_link_target (
        .clk_i            (clk_i),
        .rst_ni           (rst_ni),

        .tfln_rx_i        (role_host_i ? 1'b0 : link_rx_i),
        .tfln_tx_o        (tgt_tx),

        .m_axi_awaddr_o   (tgt_awaddr),
        .m_axi_awprot_o   (tgt_awprot),
        .m_axi_awvalid_o  (tgt_awvalid),
        .m_axi_awready_i  (tgt_awready),

        .m_axi_wdata_o    (tgt_wdata),
        .m_axi_wstrb_o    (tgt_wstrb),
        .m_axi_wvalid_o   (tgt_wvalid),
        .m_axi_wready_i   (tgt_wready),

        .m_axi_bresp_i    (tgt_bresp),
        .m_axi_bvalid_i   (tgt_bvalid),
        .m_axi_bready_o   (tgt_bready),

        .m_axi_araddr_o   (tgt_araddr),
        .m_axi_arprot_o   (tgt_arprot),
        .m_axi_arvalid_o  (tgt_arvalid),
        .m_axi_arready_i  (tgt_arready),

        .m_axi_rdata_i    (tgt_rdata),
        .m_axi_rresp_i    (tgt_rresp),
        .m_axi_rvalid_i   (tgt_rvalid),
        .m_axi_rready_o   (tgt_rready),

        .link_busy_o      (tgt_busy),
        .link_crc_error_o (tgt_crc_error),
        .link_dropped_o   (tgt_dropped)
    );

    assign link_tx_o        = role_host_i ? init_tx : tgt_tx;
    assign link_busy_o      = role_host_i ? init_busy : tgt_busy;
    assign link_timeout_o   = role_host_i ? init_timeout : 1'b0;
    assign link_crc_error_o = role_host_i ? init_crc_error
                                          : tgt_crc_error;
    assign link_dropped_o   = role_host_i ? 1'b0 : tgt_dropped;

    // -------------------------------------------------------------------------
    // Local compute core + integrated host interface. Its AXI slave is
    // driven by the adapter on the host side and by the link target on
    // the target side. Response data is broadcast to both masters; the
    // handshake signals go only to the selected master.
    // -------------------------------------------------------------------------

    logic [31:0] core_awaddr;
    logic [2:0]  core_awprot;
    logic        core_awvalid;
    logic        core_awready;
    logic [31:0] core_wdata;
    logic [3:0]  core_wstrb;
    logic        core_wvalid;
    logic        core_wready;
    logic [1:0]  core_bresp;
    logic        core_bvalid;
    logic        core_bready;
    logic [31:0] core_araddr;
    logic [2:0]  core_arprot;
    logic        core_arvalid;
    logic        core_arready;
    logic [31:0] core_rdata;
    logic [1:0]  core_rresp;
    logic        core_rvalid;
    logic        core_rready;

    assign core_awaddr  = role_host_i ? adp_awaddr  : tgt_awaddr;
    assign core_awprot  = role_host_i ? adp_awprot  : tgt_awprot;
    assign core_awvalid = role_host_i ? adp_awvalid : tgt_awvalid;
    assign adp_awready  = core_awready &  role_host_i;
    assign tgt_awready  = core_awready & !role_host_i;

    assign core_wdata   = role_host_i ? adp_wdata   : tgt_wdata;
    assign core_wstrb   = role_host_i ? adp_wstrb   : tgt_wstrb;
    assign core_wvalid  = role_host_i ? adp_wvalid  : tgt_wvalid;
    assign adp_wready   = core_wready &  role_host_i;
    assign tgt_wready   = core_wready & !role_host_i;

    assign adp_bresp    = core_bresp;
    assign tgt_bresp    = core_bresp;
    assign adp_bvalid   = core_bvalid &  role_host_i;
    assign tgt_bvalid   = core_bvalid & !role_host_i;
    assign core_bready  = role_host_i ? adp_bready  : tgt_bready;

    assign core_araddr  = role_host_i ? adp_araddr  : tgt_araddr;
    assign core_arprot  = role_host_i ? adp_arprot  : tgt_arprot;
    assign core_arvalid = role_host_i ? adp_arvalid : tgt_arvalid;
    assign adp_arready  = core_arready &  role_host_i;
    assign tgt_arready  = core_arready & !role_host_i;

    assign adp_rdata    = core_rdata;
    assign tgt_rdata    = core_rdata;
    assign adp_rresp    = core_rresp;
    assign tgt_rresp    = core_rresp;
    assign adp_rvalid   = core_rvalid &  role_host_i;
    assign tgt_rvalid   = core_rvalid & !role_host_i;
    assign core_rready  = role_host_i ? adp_rready  : tgt_rready;

    nce_axi_host_if_top u_core (
        .clk_i           (clk_i),
        .rst_ni          (rst_ni),

        .s_axi_awaddr_i  (core_awaddr),
        .s_axi_awprot_i  (core_awprot),
        .s_axi_awvalid_i (core_awvalid),
        .s_axi_awready_o (core_awready),

        .s_axi_wdata_i   (core_wdata),
        .s_axi_wstrb_i   (core_wstrb),
        .s_axi_wvalid_i  (core_wvalid),
        .s_axi_wready_o  (core_wready),

        .s_axi_bresp_o   (core_bresp),
        .s_axi_bvalid_o  (core_bvalid),
        .s_axi_bready_i  (core_bready),

        .s_axi_araddr_i  (core_araddr),
        .s_axi_arprot_i  (core_arprot),
        .s_axi_arvalid_i (core_arvalid),
        .s_axi_arready_o (core_arready),

        .s_axi_rdata_o   (core_rdata),
        .s_axi_rresp_o   (core_rresp),
        .s_axi_rvalid_o  (core_rvalid),
        .s_axi_rready_i  (core_rready),

        .irq_o           (irq_o),
        .cpu_stall_o     (cpu_stall_o),

        .mem_req_valid_o (mem_req_valid_o),
        .mem_req_write_o (mem_req_write_o),
        .mem_req_addr_o  (mem_req_addr_o),
        .mem_req_wdata_o (mem_req_wdata_o),
        .mem_req_ready_i (mem_req_ready_i),
        .mem_rsp_valid_i (mem_rsp_valid_bnd_q),
        .mem_rsp_rdata_i (mem_rsp_rdata_bnd_q),
        .mem_rsp_error_i (mem_rsp_error_bnd_q)
    );

    // Frontend protection bits are carried for protocol completeness;
    // the backend interface has no protection consumer yet.
    logic unused_prot;
    assign unused_prot = &{1'b0, host_write_prot, host_read_prot};

endmodule

`default_nettype wire
