// ============================================================================
// lr_host_if_integrated.v -- Phase 2 integration skeleton, NOT FAB-READY
//
// Evolves lr_host_if_skeleton.v for integration behind the existing
// nce_axi4lite_frontend backend interface via lr_axi_backend_router.v.
// Differences from the standalone skeleton (deliberate, see
// docs/fab_ready/HOST_INTERFACE_INTEGRATION.md):
//   * No duplicate DEVICE_ID/VERSION/CONTROL/STATUS/COMMAND registers: those
//     stay owned by nce_axi_csr_backend at offsets 0x000..0x138 (HAL compat).
//   * Host registers live in currently-free accelerator offsets:
//       0x028 IRQ_STATUS  W1C  [0]accel_done [1]dma0 [2]dma1 [3]error
//       0x02C IRQ_ENABLE  RW   per-source enable, same bit order
//       0x030 SCRATCH     RW   bring-up / link test
//       0x034 HOST_CTRL   RW   [0]irq_master_en [1]soft_reset (W1 pulse)
//       0x038 HOST_STATUS W1C  [0]busy(RO) [1]done sticky [2]error sticky
//   * No separate START register: writing COMMAND (0x010, existing backend
//     contract) is the start. accel_busy_i / accel_done_i / accel_error_i
//     are derived in the top from execute_issue / accumulator_update /
//     command-error (see nce_axi_host_if_top.sv). This avoids a second,
//     divergent start path.
//   * DMA region 0x2xxxxxxx (2ch, stride 0x40) and peripheral divider
//     storage 0x3xxxxxxx are unchanged from the skeleton.
//
// It does NOT contain SRAM, SerDes/PHY, PCIe, pad ring/ESD, PLL, or any
// accelerator datapath. Word-at-a-time DMA is a correctness vehicle only;
// no bandwidth claim. Nothing here claims fab readiness.
//
// Dec 15 real-RTL review fixes: DMA START rejects unaligned SRC/DST and
// start-while-pending/active with error sticky (previously unaligned
// transfers ran and re-start was silently ignored); soft reset now wins
// over same-cycle DMA FSM/accel events (previously the FSM case statement
// after the write block could override the reset and resurrect a channel).
//
// MMIO protocol: mmio_ready_o is always 1; a transaction presented with
// mmio_valid_i completes on the next rising edge; the router guarantees
// mmio_valid_i is asserted for exactly one cycle per transaction.
// Reads are combinational. Writes require addr[1:0]==0, wstrb==4'b1111.
// Errors are combinational on mmio_error_o in the valid cycle.
// ============================================================================
`timescale 1ns/1ps
`default_nettype none

module lr_host_if_integrated (
    input  wire        clk_i,
    input  wire        rst_ni,          // async assert, sync deassert upstream

    input  wire        mmio_valid_i,
    input  wire        mmio_write_i,
    input  wire [31:0] mmio_addr_i,
    input  wire [31:0] mmio_wdata_i,
    input  wire [3:0]  mmio_wstrb_i,
    output wire [31:0] mmio_rdata_o,
    output wire        mmio_ready_o,
    output wire        mmio_error_o,

    // Accelerator status derived by top glue (datapath external/unchanged)
    input  wire        accel_busy_i,
    input  wire        accel_done_i,    // 1-cycle pulse
    input  wire        accel_error_i,   // 1-cycle pulse

    // DMA memory port (abstract; SRAM/AXI/PCIe adapter is external)
    output wire        mem_req_valid_o,
    output wire        mem_req_write_o,
    output wire [31:0] mem_req_addr_o,
    output wire [31:0] mem_req_wdata_o,
    input  wire        mem_req_ready_i,
    input  wire        mem_rsp_valid_i,
    input  wire [31:0] mem_rsp_rdata_i,
    input  wire        mem_rsp_error_i,

    output wire        cpu_stall_o,     // DMA-busy interlock / host-core hold
    output wire        irq_o             // level, active high
);
    localparam [3:0] REGION_ACCEL  = 4'h1;
    localparam [3:0] REGION_DMA    = 4'h2;
    localparam [3:0] REGION_PERIPH = 4'h3;
    // 4'h0 = SRAM window (external, not implemented -> error via router
    // legacy decode only for addr<0x1000; see integration spec D3).

    wire [3:0]  region = mmio_addr_i[31:28];
    wire [11:0] offset = mmio_addr_i[11:0];
    wire        aligned = (mmio_addr_i[1:0] == 2'b00);

    localparam [11:0] A_IRQ_ST  = 12'h028;
    localparam [11:0] A_IRQ_EN  = 12'h02C;
    localparam [11:0] A_SCRATCH = 12'h030;
    localparam [11:0] A_HCTRL   = 12'h034;
    localparam [11:0] A_HSTATUS = 12'h038;

    wire        dma_ch_sel = mmio_addr_i[6];
    wire [5:0]  dma_offset = mmio_addr_i[5:0];

    localparam [11:0] P_UART_DIV = 12'h000;
    localparam [11:0] P_SPI_DIV  = 12'h040;
    localparam [11:0] P_I2C_DIV  = 12'h080;

    reg        irq_master_q;
    reg [31:0] scratch_q;
    reg        done_sticky_q, err_sticky_q;
    reg [3:0]  irq_status_q, irq_enable_q;
    reg [31:0] uart_div_q, spi_div_q, i2c_div_q;

    reg [31:0] dma_src_q [0:1];
    reg [31:0] dma_dst_q [0:1];
    reg [31:0] dma_len_q [0:1];
    reg [1:0]  dma_pending_q;
    reg [1:0]  dma_done_q, dma_err_q;

    localparam [2:0] S_IDLE=3'd0, S_RD_REQ=3'd1, S_RD_WAIT=3'd2,
                     S_WR_REQ=3'd3, S_WR_WAIT=3'd4;
    reg [2:0]  state_q;
    reg        active_ch_q;
    reg [31:0] cur_src_q, cur_dst_q, remaining_q, data_q;

    wire dma_active = (state_q != S_IDLE);
    assign cpu_stall_o = dma_active | (|dma_pending_q);
    assign irq_o = irq_master_q & (|(irq_status_q & irq_enable_q));
    assign mmio_ready_o = 1'b1;

    assign mem_req_valid_o = (state_q == S_RD_REQ) || (state_q == S_WR_REQ);
    assign mem_req_write_o = (state_q == S_WR_REQ);
    assign mem_req_addr_o  = (state_q == S_WR_REQ) ? cur_dst_q : cur_src_q;
    assign mem_req_wdata_o = data_q;

    reg [31:0] rdata_r;
    reg        decode_error_r;
    always @* begin
        rdata_r = 32'h0;
        decode_error_r = 1'b0;
        if (!aligned) decode_error_r = 1'b1;
        else case (region)
            REGION_ACCEL: case (offset)
                A_IRQ_ST:  rdata_r = {28'h0, irq_status_q};
                A_IRQ_EN:  rdata_r = {28'h0, irq_enable_q};
                A_SCRATCH: rdata_r = scratch_q;
                A_HCTRL:   rdata_r = {31'h0, irq_master_q};
                A_HSTATUS: rdata_r = {29'h0, err_sticky_q, done_sticky_q,
                                      accel_busy_i};
                default:   decode_error_r = 1'b1;
            endcase
            REGION_DMA: begin
                if (mmio_addr_i[11:7] != 5'h0) decode_error_r = 1'b1;
                else case (dma_offset)
                    6'h00: rdata_r = dma_src_q[dma_ch_sel];
                    6'h04: rdata_r = dma_dst_q[dma_ch_sel];
                    6'h08: rdata_r = dma_len_q[dma_ch_sel];
                    6'h0C: rdata_r = 32'h0;
                    6'h10: rdata_r = {29'h0, dma_err_q[dma_ch_sel],
                                      dma_done_q[dma_ch_sel],
                                      dma_pending_q[dma_ch_sel] |
                                        (dma_active && (active_ch_q == dma_ch_sel))};
                    default: decode_error_r = 1'b1;
                endcase
            end
            REGION_PERIPH: case (offset)
                P_UART_DIV: rdata_r = uart_div_q;
                P_SPI_DIV:  rdata_r = spi_div_q;
                P_I2C_DIV:  rdata_r = i2c_div_q;
                default:    decode_error_r = 1'b1;
            endcase
            default: decode_error_r = 1'b1;
        endcase
        if (mmio_write_i && mmio_wstrb_i != 4'b1111)
            decode_error_r = 1'b1;
    end
    assign mmio_rdata_o = rdata_r;
    assign mmio_error_o = mmio_valid_i & decode_error_r;

    wire wr = mmio_valid_i & mmio_write_i & ~decode_error_r;
    wire soft_reset_req = wr && (region == REGION_ACCEL) &&
                          (offset == A_HCTRL) && mmio_wdata_i[1];

    integer i;
    always @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            irq_master_q <= 1'b0; scratch_q <= 32'h0;
            done_sticky_q <= 1'b0; err_sticky_q <= 1'b0;
            irq_status_q <= 4'h0; irq_enable_q <= 4'h0;
            uart_div_q <= 32'h0; spi_div_q <= 32'h0; i2c_div_q <= 32'h0;
            dma_pending_q <= 2'b00; dma_done_q <= 2'b00; dma_err_q <= 2'b00;
            state_q <= S_IDLE; active_ch_q <= 1'b0;
            cur_src_q <= 32'h0; cur_dst_q <= 32'h0;
            remaining_q <= 32'h0; data_q <= 32'h0;
            for (i = 0; i < 2; i = i + 1) begin
                dma_src_q[i] <= 32'h0; dma_dst_q[i] <= 32'h0; dma_len_q[i] <= 32'h0;
            end
        end else begin
            // MMIO writes (completion events below are set-dominant over W1C)
            if (wr) begin
                case (region)
                REGION_ACCEL: case (offset)
                    A_IRQ_ST:  irq_status_q <= irq_status_q & ~mmio_wdata_i[3:0];
                    A_IRQ_EN:  irq_enable_q <= mmio_wdata_i[3:0];
                    A_SCRATCH: scratch_q <= mmio_wdata_i;
                    A_HCTRL: begin
                        irq_master_q <= mmio_wdata_i[0];
                        if (mmio_wdata_i[1]) begin  // soft reset, control only
                            done_sticky_q <= 1'b0; err_sticky_q <= 1'b0;
                            irq_status_q <= 4'h0; dma_pending_q <= 2'b00;
                            dma_done_q <= 2'b00; dma_err_q <= 2'b00;
                            state_q <= S_IDLE;
                        end
                    end
                    A_HSTATUS: begin                // W1C done/error
                        if (mmio_wdata_i[1]) done_sticky_q <= 1'b0;
                        if (mmio_wdata_i[2]) err_sticky_q  <= 1'b0;
                    end
                    default: ;
                endcase
                REGION_DMA: case (dma_offset)
                    6'h00: dma_src_q[dma_ch_sel] <= mmio_wdata_i;
                    6'h04: dma_dst_q[dma_ch_sel] <= mmio_wdata_i;
                    6'h08: dma_len_q[dma_ch_sel] <= mmio_wdata_i;
                    6'h0C: if (mmio_wdata_i[0]) begin
                        if (dma_len_q[dma_ch_sel] == 32'h0 ||
                            dma_src_q[dma_ch_sel][1:0] != 2'b00 ||
                            dma_dst_q[dma_ch_sel][1:0] != 2'b00 ||
                            dma_pending_q[dma_ch_sel] ||
                            (dma_active && active_ch_q == dma_ch_sel)) begin
                            // Zero length, unaligned SRC/DST, or re-start of
                            // a pending/active channel: error, no state
                            // change to the in-flight transfer.
                            dma_err_q[dma_ch_sel] <= 1'b1; irq_status_q[3] <= 1'b1;
                        end else begin
                            dma_pending_q[dma_ch_sel] <= 1'b1;
                            dma_done_q[dma_ch_sel] <= 1'b0;
                            dma_err_q[dma_ch_sel]  <= 1'b0;
                        end
                    end
                    6'h10: begin
                        if (mmio_wdata_i[1]) dma_done_q[dma_ch_sel] <= 1'b0;
                        if (mmio_wdata_i[2]) dma_err_q[dma_ch_sel]  <= 1'b0;
                    end
                    default: ;
                endcase
                REGION_PERIPH: case (offset)
                    P_UART_DIV: uart_div_q <= mmio_wdata_i;
                    P_SPI_DIV:  spi_div_q  <= mmio_wdata_i;
                    P_I2C_DIV:  i2c_div_q  <= mmio_wdata_i;
                    default: ;
                endcase
                default: ;
                endcase
            end

            // Soft reset wins over same-cycle completion events and the
            // DMA FSM below; without this guard the FSM case (later NBA
            // assignments) could override state_q/dma_*_q clears and
            // resurrect a channel the host just reset.
            if (!soft_reset_req) begin
            // Accelerator completion events (set-dominant over W1C above).
            // A new command clears done via accel_busy_i rising edge being
            // observable in HOST_STATUS[0]; done sticky is W1C by software.
            if (accel_done_i)  begin done_sticky_q <= 1'b1; irq_status_q[0] <= 1'b1; end
            if (accel_error_i) begin err_sticky_q  <= 1'b1; irq_status_q[3] <= 1'b1; end

            // DMA engine FSM (ch0 priority; one at a time under CPU stall)
            case (state_q)
            S_IDLE: begin
                if (dma_pending_q[0] || dma_pending_q[1]) begin
                    active_ch_q <= dma_pending_q[0] ? 1'b0 : 1'b1;
                    cur_src_q   <= dma_pending_q[0] ? dma_src_q[0] : dma_src_q[1];
                    cur_dst_q   <= dma_pending_q[0] ? dma_dst_q[0] : dma_dst_q[1];
                    remaining_q <= dma_pending_q[0] ? dma_len_q[0] : dma_len_q[1];
                    dma_pending_q[dma_pending_q[0] ? 0 : 1] <= 1'b0;
                    state_q <= S_RD_REQ;
                end
            end
            S_RD_REQ:  if (mem_req_ready_i) state_q <= S_RD_WAIT;
            S_RD_WAIT: if (mem_rsp_valid_i) begin
                if (mem_rsp_error_i) begin
                    dma_err_q[active_ch_q] <= 1'b1; irq_status_q[3] <= 1'b1;
                    state_q <= S_IDLE;
                end else begin
                    data_q <= mem_rsp_rdata_i; state_q <= S_WR_REQ;
                end
            end
            S_WR_REQ:  if (mem_req_ready_i) state_q <= S_WR_WAIT;
            S_WR_WAIT: if (mem_rsp_valid_i) begin
                if (mem_rsp_error_i) begin
                    dma_err_q[active_ch_q] <= 1'b1; irq_status_q[3] <= 1'b1;
                    state_q <= S_IDLE;
                end else if (remaining_q == 32'd1) begin
                    dma_done_q[active_ch_q] <= 1'b1;
                    irq_status_q[active_ch_q ? 2 : 1] <= 1'b1;
                    state_q <= S_IDLE;
                end else begin
                    cur_src_q <= cur_src_q + 32'd4;
                    cur_dst_q <= cur_dst_q + 32'd4;
                    remaining_q <= remaining_q - 32'd1;
                    state_q <= S_RD_REQ;
                end
            end
            default: state_q <= S_IDLE;
            endcase
            end // !soft_reset_req
        end
    end
endmodule
`default_nettype wire
