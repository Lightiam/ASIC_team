// -----------------------------------------------------------------------------
// nce_axi_host_if_top.sv -- Phase 2 integration skeleton, NOT FAB-READY
//
// AXI4-Lite top = existing nce_axi_int8_top datapath (frontend -> CSR
// backend -> command core, all unchanged) with lr_axi_backend_router
// inserted between the frontend backend interface and the CSR backend,
// plus lr_host_if_integrated (IRQ / 2ch DMA / peripheral dividers).
//
// Legacy HAL offsets 0x000..0x138 work unchanged; host registers are at
// 0x028..0x038 (free offsets) and DMA/peripherals at 0x2/0x3 regions.
// See docs/fab_ready/HOST_INTERFACE_INTEGRATION.md.
//
// NOT included / NOT claimed: SRAM macro or window, SerDes/PHY, PCIe,
// pad ring/ESD, PLL/clock conditioning, packaging/fibre attach. The DMA
// memory port, irq_o and cpu_stall_o are top-level pins for the future
// chip/pad top or carrier bridge to consume. Full photonic accelerator
// fab readiness is NOT claimed by this top.
// -----------------------------------------------------------------------------

`timescale 1ns/1ps
`default_nettype none

module nce_axi_host_if_top (
    input  logic         clk_i,
    input  logic         rst_ni,

    // AXI4-Lite write-address channel
    input  logic [31:0]  s_axi_awaddr_i,
    input  logic [2:0]   s_axi_awprot_i,
    input  logic         s_axi_awvalid_i,
    output logic         s_axi_awready_o,

    // AXI4-Lite write-data channel
    input  logic [31:0]  s_axi_wdata_i,
    input  logic [3:0]   s_axi_wstrb_i,
    input  logic         s_axi_wvalid_i,
    output logic         s_axi_wready_o,

    // AXI4-Lite write-response channel
    output logic [1:0]   s_axi_bresp_o,
    output logic         s_axi_bvalid_o,
    input  logic         s_axi_bready_i,

    // AXI4-Lite read-address channel
    input  logic [31:0]  s_axi_araddr_i,
    input  logic [2:0]   s_axi_arprot_i,
    input  logic         s_axi_arvalid_i,
    output logic         s_axi_arready_o,

    // AXI4-Lite read-data channel
    output logic [31:0]  s_axi_rdata_o,
    output logic [1:0]   s_axi_rresp_o,
    output logic         s_axi_rvalid_o,
    input  logic         s_axi_rready_i,

    // Host-interface pins (carrier bridge / future pad top)
    output logic         irq_o,          // level, active high
    output logic         cpu_stall_o,    // DMA-busy interlock

    // DMA memory port (abstract req/rsp; adapter is external)
    output logic         mem_req_valid_o,
    output logic         mem_req_write_o,
    output logic [31:0]  mem_req_addr_o,
    output logic [31:0]  mem_req_wdata_o,
    input  logic         mem_req_ready_i,
    input  logic         mem_rsp_valid_i,
    input  logic [31:0]  mem_rsp_rdata_i,
    input  logic         mem_rsp_error_i
);

    // Reset contract identical to nce_axi_int8_top (Dec 14 reset-tree fix):
    // async assert, two-flop sync deassert; clk_i must run >=2 cycles
    // after rst_ni deasserts before AXI ready is expected.
    logic rst_sync_meta_n;
    logic rst_sync_n;

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            rst_sync_meta_n <= 1'b0;
            rst_sync_n      <= 1'b0;
        end
        else begin
            rst_sync_meta_n <= 1'b1;
            rst_sync_n      <= rst_sync_meta_n;
        end
    end

    // Frontend <-> router
    logic        fe_write_valid, fe_write_ready, fe_write_error;
    logic [31:0] fe_write_addr, fe_write_data;
    logic [3:0]  fe_write_strb;
    logic        fe_read_valid, fe_read_ready, fe_read_error;
    logic [31:0] fe_read_addr, fe_read_data;

    // Router <-> CSR backend
    logic        backend_write_valid, backend_write_ready, backend_write_error;
    logic [31:0] backend_write_addr, backend_write_data;
    logic [3:0]  backend_write_strb;
    logic        backend_read_valid, backend_read_ready, backend_read_error;
    logic [31:0] backend_read_addr, backend_read_data;

    // Router <-> host_if
    logic        host_mmio_valid, host_mmio_write, host_mmio_error;
    logic [31:0] host_mmio_addr, host_mmio_wdata, host_mmio_rdata;
    logic [3:0]  host_mmio_wstrb;

    // CSR backend <-> command core (unchanged from nce_axi_int8_top)
    logic register_clear, accumulator_clear;
    logic         vector_write_enable, matrix_write_enable;
    logic [3:0]   vector_write_addr, matrix_write_addr;
    logic [7:0]   vector_write_lane_enable, matrix_write_lane_enable;
    logic [255:0] vector_write_data, matrix_write_data;
    logic       cmd_valid, cmd_ready;
    logic [3:0] cmd_opcode;
    logic [1:0] cmd_precision;
    logic [3:0] cmd_vector_source_addr, cmd_matrix_source_addr;
    logic       cmd_accept, cmd_error;
    logic [1:0] cmd_error_code;
    logic       execute_issue, operand_valid;
    logic [255:0] accumulator;
    logic         accumulator_valid, accumulator_update;
    logic [7:0] lane_invalid, lane_overflow, lane_underflow, lane_inexact;
    logic global_invalid, global_overflow, global_underflow, global_inexact;
    logic [15:0] vector_valid_mask, matrix_valid_mask;

    // Busy/done/error glue: COMMAND write is the start (existing contract).
    // Dec 15 real-RTL review (gate G4, resolved against the actual RTL):
    // executes DO overlap. The pipeline is operand stage
    // (nce_int8_register_mac_core, refill on drain) -> MAC lane stage ->
    // FP32 accumulator pipe, so up to 3 executes are in flight and a
    // COMMAND AXI write completes at issue, long before its
    // accumulator_update. A 1-bit busy therefore dropped on the first
    // update while later executes were still in flight, and a
    // register/accumulator clear while busy flushed the pipeline so no
    // update ever arrived and busy stuck at 1 until reset. Busy is now
    // an in-flight counter: +1 on execute_issue, -1 on
    // accumulator_update, forced to 0 by either clear (the decoder's
    // flush_i blocks issue during a clear cycle, and the clear flushes
    // every stage, so no update for a flushed execute can follow).
    // Done pulses only when the last in-flight execute updates and no
    // new execute issues in the same cycle.
    logic [7:0] busy_count_q;
    wire clear_flush = register_clear | accumulator_clear;
    always_ff @(posedge clk_i or negedge rst_sync_n) begin
        if (!rst_sync_n)
            busy_count_q <= 8'd0;
        else if (clear_flush)
            busy_count_q <= 8'd0;
        else begin
            case ({execute_issue, accumulator_update})
                2'b10:   busy_count_q <= (busy_count_q == 8'hFF)
                                         ? 8'hFF : busy_count_q + 8'd1;
                2'b01:   busy_count_q <= (busy_count_q == 8'd0)
                                         ? 8'd0 : busy_count_q - 8'd1;
                default: busy_count_q <= busy_count_q;
            endcase
        end
    end
    logic accel_busy, accel_done_pulse, accel_error_pulse;
    assign accel_busy        = (busy_count_q != 8'd0) | execute_issue;
    assign accel_done_pulse  = accumulator_update &
                               (busy_count_q == 8'd1) & !execute_issue &
                               !clear_flush;
    assign accel_error_pulse = cmd_valid & cmd_ready & cmd_error;

    nce_axi4lite_frontend u_axi_frontend (
        .clk_i               (clk_i),
        .rst_ni              (rst_sync_n),
        .s_axi_awaddr_i      (s_axi_awaddr_i),
        .s_axi_awprot_i      (s_axi_awprot_i),
        .s_axi_awvalid_i     (s_axi_awvalid_i),
        .s_axi_awready_o     (s_axi_awready_o),
        .s_axi_wdata_i       (s_axi_wdata_i),
        .s_axi_wstrb_i       (s_axi_wstrb_i),
        .s_axi_wvalid_i      (s_axi_wvalid_i),
        .s_axi_wready_o      (s_axi_wready_o),
        .s_axi_bresp_o       (s_axi_bresp_o),
        .s_axi_bvalid_o      (s_axi_bvalid_o),
        .s_axi_bready_i      (s_axi_bready_i),
        .s_axi_araddr_i      (s_axi_araddr_i),
        .s_axi_arprot_i      (s_axi_arprot_i),
        .s_axi_arvalid_i     (s_axi_arvalid_i),
        .s_axi_arready_o     (s_axi_arready_o),
        .s_axi_rdata_o       (s_axi_rdata_o),
        .s_axi_rresp_o       (s_axi_rresp_o),
        .s_axi_rvalid_o      (s_axi_rvalid_o),
        .s_axi_rready_i      (s_axi_rready_i),
        .write_valid_o       (fe_write_valid),
        .write_ready_i       (fe_write_ready),
        .write_addr_o        (fe_write_addr),
        .write_prot_o        (),
        .write_data_o        (fe_write_data),
        .write_strb_o        (fe_write_strb),
        .write_error_i       (fe_write_error),
        .read_valid_o        (fe_read_valid),
        .read_ready_i        (fe_read_ready),
        .read_addr_o         (fe_read_addr),
        .read_prot_o         (),
        .read_data_i         (fe_read_data),
        .read_error_i        (fe_read_error)
    );

    lr_axi_backend_router u_router (
        .clk_i               (clk_i),
        .rst_ni              (rst_sync_n),
        .fe_write_valid_i    (fe_write_valid),
        .fe_write_ready_o    (fe_write_ready),
        .fe_write_addr_i     (fe_write_addr),
        .fe_write_data_i     (fe_write_data),
        .fe_write_strb_i     (fe_write_strb),
        .fe_write_error_o    (fe_write_error),
        .fe_read_valid_i     (fe_read_valid),
        .fe_read_ready_o     (fe_read_ready),
        .fe_read_addr_i      (fe_read_addr),
        .fe_read_data_o      (fe_read_data),
        .fe_read_error_o     (fe_read_error),
        .acc_write_valid_o   (backend_write_valid),
        .acc_write_ready_i   (backend_write_ready),
        .acc_write_addr_o    (backend_write_addr),
        .acc_write_data_o    (backend_write_data),
        .acc_write_strb_o    (backend_write_strb),
        .acc_write_error_i   (backend_write_error),
        .acc_read_valid_o    (backend_read_valid),
        .acc_read_ready_i    (backend_read_ready),
        .acc_read_addr_o     (backend_read_addr),
        .acc_read_data_i     (backend_read_data),
        .acc_read_error_i    (backend_read_error),
        .host_mmio_valid_o   (host_mmio_valid),
        .host_mmio_write_o   (host_mmio_write),
        .host_mmio_addr_o    (host_mmio_addr),
        .host_mmio_wdata_o   (host_mmio_wdata),
        .host_mmio_wstrb_o   (host_mmio_wstrb),
        .host_mmio_rdata_i   (host_mmio_rdata),
        .host_mmio_error_i   (host_mmio_error)
    );

    lr_host_if_integrated u_host_if (
        .clk_i            (clk_i),
        .rst_ni           (rst_sync_n),
        .mmio_valid_i     (host_mmio_valid),
        .mmio_write_i     (host_mmio_write),
        .mmio_addr_i      (host_mmio_addr),
        .mmio_wdata_i     (host_mmio_wdata),
        .mmio_wstrb_i     (host_mmio_wstrb),
        .mmio_rdata_o     (host_mmio_rdata),
        .mmio_ready_o     (),
        .mmio_error_o     (host_mmio_error),
        .accel_busy_i     (accel_busy),
        .accel_done_i     (accel_done_pulse),
        .accel_error_i    (accel_error_pulse),
        .mem_req_valid_o  (mem_req_valid_o),
        .mem_req_write_o  (mem_req_write_o),
        .mem_req_addr_o   (mem_req_addr_o),
        .mem_req_wdata_o  (mem_req_wdata_o),
        .mem_req_ready_i  (mem_req_ready_i),
        .mem_rsp_valid_i  (mem_rsp_valid_i),
        .mem_rsp_rdata_i  (mem_rsp_rdata_i),
        .mem_rsp_error_i  (mem_rsp_error_i),
        .cpu_stall_o      (cpu_stall_o),
        .irq_o            (irq_o)
    );

    nce_axi_csr_backend u_csr_backend (
        .clk_i                       (clk_i),
        .rst_ni                      (rst_sync_n),
        .write_valid_i               (backend_write_valid),
        .write_ready_o               (backend_write_ready),
        .write_addr_i                (backend_write_addr),
        .write_data_i                (backend_write_data),
        .write_strb_i                (backend_write_strb),
        .write_error_o               (backend_write_error),
        .read_valid_i                (backend_read_valid),
        .read_ready_o                (backend_read_ready),
        .read_addr_i                 (backend_read_addr),
        .read_data_o                 (backend_read_data),
        .read_error_o                (backend_read_error),
        .register_clear_o            (register_clear),
        .accumulator_clear_o         (accumulator_clear),
        .vector_write_enable_o       (vector_write_enable),
        .vector_write_addr_o         (vector_write_addr),
        .vector_write_lane_enable_o  (vector_write_lane_enable),
        .vector_write_data_o         (vector_write_data),
        .matrix_write_enable_o       (matrix_write_enable),
        .matrix_write_addr_o         (matrix_write_addr),
        .matrix_write_lane_enable_o  (matrix_write_lane_enable),
        .matrix_write_data_o         (matrix_write_data),
        .cmd_valid_o                 (cmd_valid),
        .cmd_ready_i                 (cmd_ready),
        .cmd_opcode_o                (cmd_opcode),
        .cmd_precision_o             (cmd_precision),
        .cmd_vector_source_addr_o    (cmd_vector_source_addr),
        .cmd_matrix_source_addr_o    (cmd_matrix_source_addr),
        .cmd_accept_i                (cmd_accept),
        .cmd_error_i                 (cmd_error),
        .cmd_error_code_i            (cmd_error_code),
        .execute_issue_i             (execute_issue),
        .operand_valid_i             (operand_valid),
        .accumulator_i               (accumulator),
        .accumulator_valid_i         (accumulator_valid),
        .accumulator_update_i        (accumulator_update),
        .lane_invalid_i              (lane_invalid),
        .lane_overflow_i             (lane_overflow),
        .lane_underflow_i            (lane_underflow),
        .lane_inexact_i              (lane_inexact),
        .invalid_i                   (global_invalid),
        .overflow_i                  (global_overflow),
        .underflow_i                 (global_underflow),
        .inexact_i                   (global_inexact),
        .vector_valid_mask_i         (vector_valid_mask),
        .matrix_valid_mask_i         (matrix_valid_mask)
    );

    nce_int8_command_core u_command_core (
        .clk_i                       (clk_i),
        .rst_ni                      (rst_sync_n),
        .register_clear_i            (register_clear),
        .accumulator_clear_i         (accumulator_clear),
        .vector_write_enable_i       (vector_write_enable),
        .vector_write_addr_i         (vector_write_addr),
        .vector_write_lane_enable_i  (vector_write_lane_enable),
        .vector_write_data_i         (vector_write_data),
        .matrix_write_enable_i       (matrix_write_enable),
        .matrix_write_addr_i         (matrix_write_addr),
        .matrix_write_lane_enable_i  (matrix_write_lane_enable),
        .matrix_write_data_i         (matrix_write_data),
        .cmd_valid_i                 (cmd_valid),
        .cmd_ready_o                 (cmd_ready),
        .cmd_opcode_i                (cmd_opcode),
        .cmd_precision_i             (cmd_precision),
        .vector_source_addr_i        (cmd_vector_source_addr),
        .matrix_source_addr_i        (cmd_matrix_source_addr),
        .cmd_accept_o                (cmd_accept),
        .cmd_error_o                 (cmd_error),
        .cmd_error_code_o            (cmd_error_code),
        .execute_issue_o             (execute_issue),
        .operand_valid_o             (operand_valid),
        .accumulator_o               (accumulator),
        .accumulator_valid_o         (accumulator_valid),
        .accumulator_update_o        (accumulator_update),
        .lane_invalid_o              (lane_invalid),
        .lane_overflow_o             (lane_overflow),
        .lane_underflow_o            (lane_underflow),
        .lane_inexact_o              (lane_inexact),
        .invalid_o                   (global_invalid),
        .overflow_o                  (global_overflow),
        .underflow_o                 (global_underflow),
        .inexact_o                   (global_inexact),
        .vector_valid_mask_o         (vector_valid_mask),
        .matrix_valid_mask_o         (matrix_valid_mask)
    );

endmodule

`default_nettype wire
