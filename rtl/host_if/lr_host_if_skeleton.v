// ============================================================================
// lr_host_if_skeleton.v -- SKELETON, NOT FAB-READY, NOT INTEGRATED
//
// LightRail host-interface skeleton (Dec 14, 2026). Implements ONLY:
//   * single-cycle MMIO slave, region decode on addr[31:28]
//   * accelerator start / busy / done handshake registers
//   * 2-channel register-descriptor DMA with CPU-stall handoff
//   * level interrupt (sticky status, W1C, per-source enable, master enable)
//   * UART/SPI/I2C divider registers ONLY (no peripheral datapath, no pins)
//
// It does NOT contain or modify any accelerator datapath, SRAM, SerDes/PHY,
// PCIe, AXI, pad ring, or clock/reset conditioning. It is written to sit
// behind either (a) the existing rtl/bus/nce_axi4lite_frontend.sv backend
// valid/ready interface, or (b) a future on-chip RV32I core's MMIO bus.
// See ../HOST_INTERFACE_SPEC.md. Nothing here claims fab readiness.
//
// Bus protocol (skeleton): mmio_ready_o is always 1; a transaction presented
// with mmio_valid_i completes on the next rising clock edge. Reads are
// combinational. Writes require addr[1:0]==0 and mmio_wstrb_i==4'b1111
// (matching sw/hal: 32-bit aligned, full strobe). Errors are reported
// combinationally on mmio_error_o in the same cycle as mmio_valid_i.
// ============================================================================
`timescale 1ns/1ps
`default_nettype none

module lr_host_if_skeleton (
    input  wire        clk_i,
    input  wire        rst_ni,          // async assert, sync deassert upstream

    // MMIO slave (single-cycle)
    input  wire        mmio_valid_i,
    input  wire        mmio_write_i,
    input  wire [31:0] mmio_addr_i,
    input  wire [31:0] mmio_wdata_i,
    input  wire [3:0]  mmio_wstrb_i,
    output wire [31:0] mmio_rdata_o,
    output wire        mmio_ready_o,
    output wire        mmio_error_o,

    // Accelerator handshake (datapath is external / unchanged)
    output reg         accel_start_o,   // 1-cycle pulse
    output wire [31:0] accel_cmd_o,     // CMD register, for command core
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

    output wire        cpu_stall_o,     // hold host core while DMA owns bus
    output wire        irq_o            // level, active high
);
    // ---- Region decode: top nibble -------------------------------------
    localparam [3:0] REGION_ACCEL  = 4'h1;
    localparam [3:0] REGION_DMA    = 4'h2;
    localparam [3:0] REGION_PERIPH = 4'h3;
    // 4'h0 reserved for SRAM window (external), others unmapped -> error.

    wire [3:0]  region = mmio_addr_i[31:28];
    wire [11:0] offset = mmio_addr_i[11:0];
    wire        aligned = (mmio_addr_i[1:0] == 2'b00);

    // ---- Accelerator-region registers (offsets keep 0x000..0x01C compat
    //      with the head of the existing nce_regs.h map) -----------------
    localparam [11:0] A_ID     = 12'h000; // RO  'NCE0'
    localparam [11:0] A_VER    = 12'h004; // RO
    localparam [11:0] A_CTRL   = 12'h008; // RW  [0]=start(W1 pulse) [1]=irq_en [2]=soft_rst(W1)
    localparam [11:0] A_STATUS = 12'h00C; // RO/W1C [0]=busy [1]=done [2]=error
    localparam [11:0] A_CMD    = 12'h010; // RW  command word passthrough
    localparam [11:0] A_IRQ_ST = 12'h014; // W1C [0]=accel_done [1]=dma0 [2]=dma1 [3]=error
    localparam [11:0] A_IRQ_EN = 12'h018; // RW  per-source enable
    localparam [11:0] A_SCRATCH= 12'h01C; // RW  bring-up scratch

    // ---- DMA region: channel stride 0x40 -------------------------------
    // ch base = REGION_DMA<<28 | ch<<6 ; +0x00 SRC +0x04 DST +0x08 LEN_WORDS
    // +0x0C CTRL ([0]=start W1)  +0x10 STATUS ([0]=busy [1]=done W1C [2]=err W1C)
    wire        dma_ch_sel   = mmio_addr_i[6];
    wire [5:0]  dma_offset   = mmio_addr_i[5:0];

    // ---- Peripheral region (divider storage only) ----------------------
    localparam [11:0] P_UART_DIV = 12'h000;
    localparam [11:0] P_SPI_DIV  = 12'h040;
    localparam [11:0] P_I2C_DIV  = 12'h080;

    // ---- State ----------------------------------------------------------
    reg        ctrl_irq_en_q;
    reg [31:0] cmd_q, scratch_q;
    reg        done_sticky_q, err_sticky_q;
    reg [3:0]  irq_status_q, irq_enable_q;
    reg [31:0] uart_div_q, spi_div_q, i2c_div_q;

    reg [31:0] dma_src_q [0:1];
    reg [31:0] dma_dst_q [0:1];
    reg [31:0] dma_len_q [0:1];
    reg [1:0]  dma_pending_q;        // started, waiting for engine
    reg [1:0]  dma_done_q, dma_err_q;

    // DMA engine (one transfer at a time; CPU is stalled, so no arbiter)
    localparam [2:0] S_IDLE=3'd0, S_RD_REQ=3'd1, S_RD_WAIT=3'd2,
                     S_WR_REQ=3'd3, S_WR_WAIT=3'd4;
    reg [2:0]  state_q;
    reg        active_ch_q;
    reg [31:0] cur_src_q, cur_dst_q, remaining_q, data_q;

    wire dma_active = (state_q != S_IDLE);
    assign cpu_stall_o = dma_active | (|dma_pending_q);
    assign irq_o = ctrl_irq_en_q & (|(irq_status_q & irq_enable_q));
    assign accel_cmd_o = cmd_q;
    assign mmio_ready_o = 1'b1;

    assign mem_req_valid_o = (state_q == S_RD_REQ) || (state_q == S_WR_REQ);
    assign mem_req_write_o = (state_q == S_WR_REQ);
    assign mem_req_addr_o  = (state_q == S_WR_REQ) ? cur_dst_q : cur_src_q;
    assign mem_req_wdata_o = data_q;

    // ---- Decode / read mux / error -------------------------------------
    reg [31:0] rdata_r;
    reg        decode_error_r;
    always @* begin
        rdata_r = 32'h0;
        decode_error_r = 1'b0;
        if (!aligned) decode_error_r = 1'b1;
        else case (region)
            REGION_ACCEL: case (offset)
                A_ID:      rdata_r = 32'h4E43_4530; // 'NCE0', as in nce_regs.h
                A_VER:     rdata_r = 32'h0001_0000;
                A_CTRL:    rdata_r = {30'h0, ctrl_irq_en_q, 1'b0};
                A_STATUS:  rdata_r = {29'h0, err_sticky_q, done_sticky_q, accel_busy_i};
                A_CMD:     rdata_r = cmd_q;
                A_IRQ_ST:  rdata_r = {28'h0, irq_status_q};
                A_IRQ_EN:  rdata_r = {28'h0, irq_enable_q};
                A_SCRATCH: rdata_r = scratch_q;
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
        // Writes to read-only registers are errors (ID/VERSION).
        if (mmio_write_i && region == REGION_ACCEL &&
            (offset == A_ID || offset == A_VER))
            decode_error_r = 1'b1;
        if (mmio_write_i && mmio_wstrb_i != 4'b1111)
            decode_error_r = 1'b1;
    end
    assign mmio_rdata_o = rdata_r;
    assign mmio_error_o = mmio_valid_i & decode_error_r;

    wire wr = mmio_valid_i & mmio_write_i & ~decode_error_r;

    // ---- Sequential -----------------------------------------------------
    integer i;
    always @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            ctrl_irq_en_q <= 1'b0; cmd_q <= 32'h0; scratch_q <= 32'h0;
            done_sticky_q <= 1'b0; err_sticky_q <= 1'b0;
            irq_status_q <= 4'h0; irq_enable_q <= 4'h0;
            uart_div_q <= 32'h0; spi_div_q <= 32'h0; i2c_div_q <= 32'h0;
            dma_pending_q <= 2'b00; dma_done_q <= 2'b00; dma_err_q <= 2'b00;
            state_q <= S_IDLE; active_ch_q <= 1'b0;
            cur_src_q <= 32'h0; cur_dst_q <= 32'h0;
            remaining_q <= 32'h0; data_q <= 32'h0;
            accel_start_o <= 1'b0;
            for (i = 0; i < 2; i = i + 1) begin
                dma_src_q[i] <= 32'h0; dma_dst_q[i] <= 32'h0; dma_len_q[i] <= 32'h0;
            end
        end else begin
            accel_start_o <= 1'b0; // pulse default

            // MMIO writes (completion events below are set-dominant over W1C)
            if (wr) begin
                case (region)
                REGION_ACCEL: case (offset)
                    A_CTRL: begin
                        ctrl_irq_en_q <= mmio_wdata_i[1];
                        if (mmio_wdata_i[0]) begin           // start
                            if (!accel_busy_i) begin
                                accel_start_o <= 1'b1;
                                done_sticky_q <= 1'b0;
                            end else begin                   // start while busy
                                err_sticky_q <= 1'b1; irq_status_q[3] <= 1'b1;
                            end
                        end
                        if (mmio_wdata_i[2]) begin           // soft reset (control only)
                            done_sticky_q <= 1'b0; err_sticky_q <= 1'b0;
                            irq_status_q <= 4'h0; dma_pending_q <= 2'b00;
                            dma_done_q <= 2'b00; dma_err_q <= 2'b00;
                            state_q <= S_IDLE;
                        end
                    end
                    A_STATUS: begin                          // W1C done/error
                        if (mmio_wdata_i[1]) done_sticky_q <= 1'b0;
                        if (mmio_wdata_i[2]) err_sticky_q  <= 1'b0;
                    end
                    A_CMD:     cmd_q <= mmio_wdata_i;
                    A_IRQ_ST:  irq_status_q <= irq_status_q & ~mmio_wdata_i[3:0];
                    A_IRQ_EN:  irq_enable_q <= mmio_wdata_i[3:0];
                    A_SCRATCH: scratch_q <= mmio_wdata_i;
                    default: ;
                endcase
                REGION_DMA: case (dma_offset)
                    6'h00: dma_src_q[dma_ch_sel] <= mmio_wdata_i;
                    6'h04: dma_dst_q[dma_ch_sel] <= mmio_wdata_i;
                    6'h08: dma_len_q[dma_ch_sel] <= mmio_wdata_i;
                    6'h0C: if (mmio_wdata_i[0]) begin       // start channel
                        if (dma_len_q[dma_ch_sel] == 32'h0) begin
                            dma_err_q[dma_ch_sel] <= 1'b1; irq_status_q[3] <= 1'b1;
                        end else if (!dma_pending_q[dma_ch_sel] &&
                                     !(dma_active && active_ch_q == dma_ch_sel)) begin
                            dma_pending_q[dma_ch_sel] <= 1'b1;
                            dma_done_q[dma_ch_sel] <= 1'b0;
                            dma_err_q[dma_ch_sel]  <= 1'b0;
                        end
                    end
                    6'h10: begin                             // W1C done/error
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

            // Accelerator completion events (set-dominant over W1C above)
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
        end
    end
endmodule
`default_nettype wire
