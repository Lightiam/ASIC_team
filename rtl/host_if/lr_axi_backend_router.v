// ============================================================================
// lr_axi_backend_router.v -- Phase 2 integration skeleton, NOT FAB-READY
//
// Sits between nce_axi4lite_frontend's backend valid/ready interface and
// two slaves: the existing nce_axi_csr_backend (accelerator CSR, unchanged)
// and lr_host_if_integrated (IRQ/DMA/peripheral-divider host registers).
//
// Address decode (backend address = AXI address, 32-bit):
//   addr[31:12]==0            legacy HAL window 0x000..0xFFF -> accel CSR
//                             (existing offsets 0x000..0x138 preserved;
//                              backend itself errors on unmapped offsets)
//   0x1000_0xxx, offset in    host registers {028,02C,030,034,038} -> host_if
//   0x1000_0xxx, offset<=0x138 accel CSR at addr=offset (region alias)
//   0x2000_0xxx / 0x3000_0xxx DMA / peripherals -> host_if
//   anything else             error (ready=1, error=1 -> AXI SLVERR)
//
// Dec 15 real-RTL review fix: regions are exact 4 KB windows
// (addr[27:12]==0 required). The previous top-nibble-only decode aliased
// every register every 4 KB across the whole 256 MB region, e.g.
// 0x1000_1028 reached IRQ_STATUS and 0x2000_1000 reached DMA ch0.
//
// Concurrency: the frontend has independent read/write paths; host_if is
// single-port. If read and write are both presented, the write is granted
// and read_ready_o is held low for that cycle (frontend holds its AR
// buffer, so no transaction is lost). Host/error transactions complete in
// one cycle (ready=1), so host_if sees mmio_valid_i for exactly one cycle.
// Accelerator transactions pass ready/error through unchanged, including
// COMMAND backpressure while cmd_ready_i is low in the backend.
// ============================================================================
`timescale 1ns/1ps
`default_nettype none

module lr_axi_backend_router (
    input  wire        clk_i,       // unused; kept for interface symmetry
    input  wire        rst_ni,

    // Frontend backend write request
    input  wire        fe_write_valid_i,
    output wire        fe_write_ready_o,
    input  wire [31:0] fe_write_addr_i,
    input  wire [31:0] fe_write_data_i,
    input  wire [3:0]  fe_write_strb_i,
    output wire        fe_write_error_o,

    // Frontend backend read request
    input  wire        fe_read_valid_i,
    output wire        fe_read_ready_o,
    input  wire [31:0] fe_read_addr_i,
    output wire [31:0] fe_read_data_o,
    output wire        fe_read_error_o,

    // Accelerator CSR backend slave
    output wire        acc_write_valid_o,
    input  wire        acc_write_ready_i,
    output wire [31:0] acc_write_addr_o,
    output wire [31:0] acc_write_data_o,
    output wire [3:0]  acc_write_strb_o,
    input  wire        acc_write_error_i,

    output wire        acc_read_valid_o,
    input  wire        acc_read_ready_i,
    output wire [31:0] acc_read_addr_o,
    input  wire [31:0] acc_read_data_i,
    input  wire        acc_read_error_i,

    // Host-if MMIO slave (single port)
    output wire        host_mmio_valid_o,
    output wire        host_mmio_write_o,
    output wire [31:0] host_mmio_addr_o,
    output wire [31:0] host_mmio_wdata_o,
    output wire [3:0]  host_mmio_wstrb_o,
    input  wire [31:0] host_mmio_rdata_i,
    input  wire        host_mmio_error_i
);
    // Decode: 2'b00 accel, 2'b01 host, 2'b10 error
    function [1:0] decode(input [31:0] addr);
        begin
            if (addr[31:12] == 20'h0)
                decode = 2'b00;                       // legacy HAL window
            else if (addr[31:28] == 4'h1 && addr[27:12] == 16'h0) begin
                if (addr[11:0] == 12'h028 || addr[11:0] == 12'h02C ||
                    addr[11:0] == 12'h030 || addr[11:0] == 12'h034 ||
                    addr[11:0] == 12'h038)
                    decode = 2'b01;                   // host registers
                else if (addr[11:0] <= 12'h138)
                    decode = 2'b00;                   // accel region alias
                else
                    decode = 2'b10;
            end
            else if ((addr[31:28] == 4'h2 || addr[31:28] == 4'h3) &&
                     addr[27:12] == 16'h0)
                decode = 2'b01;                       // DMA / peripherals
            else
                decode = 2'b10;                       // unmapped / SRAM TBD
        end
    endfunction

    wire [1:0] wr_sel = decode(fe_write_addr_i);
    wire [1:0] rd_sel = decode(fe_read_addr_i);

    // Write granted first when both paths present (host_if single port,
    // deterministic ordering). Read is held, not dropped.
    wire rd_grant = fe_read_valid_i && !fe_write_valid_i;

    // ---- Write path -----------------------------------------------------
    assign acc_write_valid_o = rst_ni & fe_write_valid_i & (wr_sel == 2'b00);
    assign acc_write_addr_o  = (fe_write_addr_i[31:28] == 4'h1)
                               ? {20'h0, fe_write_addr_i[11:0]}
                               : fe_write_addr_i;
    assign acc_write_data_o  = fe_write_data_i;
    assign acc_write_strb_o  = fe_write_strb_i;

    assign fe_write_ready_o  = !rst_ni ? 1'b0 :
                               (wr_sel == 2'b00) ? acc_write_ready_i : 1'b1;
    assign fe_write_error_o  = (wr_sel == 2'b00) ? acc_write_error_i :
                               (wr_sel == 2'b01) ? host_mmio_error_i : 1'b1;

    // ---- Read path ------------------------------------------------------
    assign acc_read_valid_o = rst_ni & rd_grant & (rd_sel == 2'b00);
    assign acc_read_addr_o  = (fe_read_addr_i[31:28] == 4'h1)
                              ? {20'h0, fe_read_addr_i[11:0]}
                              : fe_read_addr_i;

    assign fe_read_ready_o  = !rst_ni ? 1'b0 :
                              !rd_grant ? 1'b0 :
                              (rd_sel == 2'b00) ? acc_read_ready_i : 1'b1;
    assign fe_read_data_o   = (rd_sel == 2'b00) ? acc_read_data_i :
                              (rd_sel == 2'b01) ? host_mmio_rdata_i : 32'h0;
    assign fe_read_error_o  = (rd_sel == 2'b00) ? acc_read_error_i :
                              (rd_sel == 2'b01) ? host_mmio_error_i : 1'b1;

    // ---- Host MMIO port ---------------------------------------------------
    wire host_wr = rst_ni & fe_write_valid_i & (wr_sel == 2'b01);
    wire host_rd = rst_ni & rd_grant & (rd_sel == 2'b01);
    assign host_mmio_valid_o = host_wr | host_rd;
    assign host_mmio_write_o = host_wr;
    assign host_mmio_addr_o  = host_wr ? fe_write_addr_i : fe_read_addr_i;
    assign host_mmio_wdata_o = fe_write_data_i;
    assign host_mmio_wstrb_o = fe_write_strb_i;

    wire unused = &{1'b0, clk_i};
endmodule
`default_nettype wire
