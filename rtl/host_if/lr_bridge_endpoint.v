// lr_bridge_endpoint.v -- UART-style serial endpoint for lr_pad_bridge.
//
// Wire format: 8N1, idle high, LSB first, one start bit (low), eight
// data bits, one stop bit (high). CLKS_PER_BIT defaults to 16, so a
// 25 MHz clk_i gives 1.5625 Mbaud. CLKS_PER_BIT must be >= 6; even
// values are recommended. The stop bit is CLKS_PER_BIT cycles, plus
// one extra idle cycle when response bytes are back to back.
//
// Receive path: bridge_rx_i passes a two-flop synchroniser, the start
// bit is confirmed near its middle (the count compensates for the
// synchroniser plus FSM sampling latency), and data/stop bits are
// sampled one bit period apart from there. A low stop bit increments
// cnt_framing_err_o, drops the byte, and the receiver then waits for
// the line to return high before accepting another start bit, so a
// break condition counts once. A received byte lands in a one-byte
// holding register. The bridge asserts its rx_ready only while it is
// receiving a frame, so a byte arriving while the bridge is doing an
// AXI access or transmitting the response is held; a further byte
// arriving before the held byte is consumed is dropped and
// cnt_overrun_o increments. The protocol is half-duplex
// request/response: the host must wait for the response before
// sending the next frame.
//
// Transmit path: byte ready/valid handshake from the bridge into an
// 8N1 serialiser. bridge_tx_o is registered and idles high.
//
// enable_i low: bridge_tx_o idles high, the serialiser is held idle
// (the bridge byte handshake stalls, it is not dropped), received
// bytes are ignored and any held byte is discarded. After reset,
// after enable_i rises, and after a framing error, the receiver
// requires one full bit period of idle-high line before it accepts
// a start bit, so enabling mid-byte cannot manufacture a frame out
// of data bits. Dropping enable_i mid-transmit-byte truncates that
// byte on the wire; toggle it between frames.
//
// AXI4-Lite master ports match lr_pad_bridge naming. Payload and
// VALID outputs are registers clocked on the rising edge of clk_i,
// so payload is stable by the falling edge of the cycle in which
// VALID is asserted (the die-top boundary-register contract). There
// are no awprot/arprot outputs; tie those inputs to zero at the
// wrapper.
//
// This is a digital endpoint only: no pads, ESD, seal, electrical
// standard or level shifting is claimed here.
`timescale 1ns/1ps
`default_nettype none
module lr_bridge_endpoint #(
    parameter CLKS_PER_BIT = 16,
    parameter TIMEOUT_CYCLES = 1000
) (
    input  wire        clk_i,
    input  wire        rst_ni,
    input  wire        enable_i,
    // serial line to/from the bridge pads
    input  wire        bridge_rx_i,
    output wire        bridge_tx_o,
    // AXI4-Lite master to on-die fabric, single outstanding
    output wire [31:0] m_axi_awaddr_o,
    output wire        m_axi_awvalid_o,
    input  wire        m_axi_awready_i,
    output wire [31:0] m_axi_wdata_o,
    output wire [3:0]  m_axi_wstrb_o,
    output wire        m_axi_wvalid_o,
    input  wire        m_axi_wready_i,
    input  wire [1:0]  m_axi_bresp_i,
    input  wire        m_axi_bvalid_i,
    output wire        m_axi_bready_o,
    output wire [31:0] m_axi_araddr_o,
    output wire        m_axi_arvalid_o,
    input  wire        m_axi_arready_i,
    input  wire [31:0] m_axi_rdata_i,
    input  wire [1:0]  m_axi_rresp_i,
    input  wire        m_axi_rvalid_i,
    output wire        m_axi_rready_o,
    // evidence counters / status (16-bit, wrapping)
    output wire [15:0] cnt_frames_ok_o,
    output wire [15:0] cnt_crc_err_o,
    output wire [15:0] cnt_axi_err_o,
    output wire [15:0] cnt_timeout_o,
    output reg  [15:0] cnt_framing_err_o,
    output reg  [15:0] cnt_overrun_o,
    output wire        busy_o
);
    localparam [31:0] CPB = CLKS_PER_BIT;
    localparam [31:0] BIT_LAST = CPB + 32'd7; // CI RED PROOF (throwaway branch only): deliberate timing break
    // Start-bit confirm count: sampling here puts the effective sample
    // point near the middle of the start bit after the two-flop
    // synchroniser and the FSM edge-detection cycle.
    localparam [31:0] RX_START_LAST =
        (CPB >= 32'd6) ? ((CPB >> 1) - 32'd3) : 32'd0;

    localparam [2:0] RX_WAIT_IDLE = 3'd0, RX_IDLE = 3'd1,
                     RX_START = 3'd2, RX_DATA = 3'd3, RX_STOP = 3'd4;
    localparam [1:0] TX_IDLE = 2'd0, TX_START = 2'd1,
                     TX_DATA = 2'd2, TX_STOP = 2'd3;

    // ---- bridge byte-stream wires ----
    wire [7:0] br_tx_data;
    wire       br_tx_valid;
    wire       br_tx_ready;
    wire       br_rx_valid;
    wire       br_rx_ready;
    wire       br_busy;

    // ---- receive state ----
    reg        rx_meta_q;
    reg        rx_sync_q;
    reg [2:0]  rx_state_q;
    reg [31:0] rx_cnt_q;
    reg [2:0]  rx_bit_q;
    reg [7:0]  rx_shift_q;
    reg [7:0]  rx_hold_data_q;
    reg        rx_hold_valid_q;

    // ---- transmit state ----
    reg [1:0]  tx_state_q;
    reg [31:0] tx_cnt_q;
    reg [2:0]  tx_bit_q;
    reg [7:0]  tx_shift_q;
    reg        tx_q;

    assign bridge_tx_o = tx_q;
    assign br_rx_valid = rx_hold_valid_q & enable_i;
    assign br_tx_ready = enable_i & (tx_state_q == TX_IDLE);
    assign busy_o = br_busy | rx_hold_valid_q |
                    (rx_state_q == RX_START) |
                    (rx_state_q == RX_DATA) |
                    (rx_state_q == RX_STOP) |
                    (tx_state_q != TX_IDLE);

    lr_pad_bridge #(
        .TIMEOUT_CYCLES (TIMEOUT_CYCLES)
    ) u_bridge (
        .clk_i            (clk_i),
        .rst_ni           (rst_ni),
        .rx_data_i        (rx_hold_data_q),
        .rx_valid_i       (br_rx_valid),
        .rx_ready_o       (br_rx_ready),
        .tx_data_o        (br_tx_data),
        .tx_valid_o       (br_tx_valid),
        .tx_ready_i       (br_tx_ready),
        .m_axi_awaddr_o   (m_axi_awaddr_o),
        .m_axi_awvalid_o  (m_axi_awvalid_o),
        .m_axi_awready_i  (m_axi_awready_i),
        .m_axi_wdata_o    (m_axi_wdata_o),
        .m_axi_wstrb_o    (m_axi_wstrb_o),
        .m_axi_wvalid_o   (m_axi_wvalid_o),
        .m_axi_wready_i   (m_axi_wready_i),
        .m_axi_bresp_i    (m_axi_bresp_i),
        .m_axi_bvalid_i   (m_axi_bvalid_i),
        .m_axi_bready_o   (m_axi_bready_o),
        .m_axi_araddr_o   (m_axi_araddr_o),
        .m_axi_arvalid_o  (m_axi_arvalid_o),
        .m_axi_arready_i  (m_axi_arready_i),
        .m_axi_rdata_i    (m_axi_rdata_i),
        .m_axi_rresp_i    (m_axi_rresp_i),
        .m_axi_rvalid_i   (m_axi_rvalid_i),
        .m_axi_rready_o   (m_axi_rready_o),
        .cnt_frames_ok_o  (cnt_frames_ok_o),
        .cnt_crc_err_o    (cnt_crc_err_o),
        .cnt_axi_err_o    (cnt_axi_err_o),
        .cnt_timeout_o    (cnt_timeout_o),
        .busy_o           (br_busy)
    );

    // ---- receiver + holding register ----
    always @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            rx_meta_q <= 1'b1;
            rx_sync_q <= 1'b1;
            rx_state_q <= RX_WAIT_IDLE;
            rx_cnt_q <= 32'd0;
            rx_bit_q <= 3'd0;
            rx_shift_q <= 8'd0;
            rx_hold_data_q <= 8'd0;
            rx_hold_valid_q <= 1'b0;
            cnt_framing_err_o <= 16'd0;
            cnt_overrun_o <= 16'd0;
        end else begin
            rx_meta_q <= bridge_rx_i;
            rx_sync_q <= rx_meta_q;
            if (!enable_i) begin
                rx_state_q <= RX_WAIT_IDLE;
                rx_cnt_q <= 32'd0;
                rx_bit_q <= 3'd0;
                rx_hold_valid_q <= 1'b0;
            end else begin
                // Bridge consumption of the held byte. A load in
                // RX_STOP below overrides this clear, so a byte
                // completing on the consumption cycle replaces the
                // held byte instead of overrunning.
                if (rx_hold_valid_q && br_rx_ready)
                    rx_hold_valid_q <= 1'b0;
                case (rx_state_q)
                RX_WAIT_IDLE: begin
                    // Require a full bit period of idle-high line
                    // (after reset, enable, or a framing error)
                    // before accepting a start bit.
                    rx_bit_q <= 3'd0;
                    if (!rx_sync_q) begin
                        rx_cnt_q <= 32'd0;
                    end else if (rx_cnt_q == BIT_LAST) begin
                        rx_cnt_q <= 32'd0;
                        rx_state_q <= RX_IDLE;
                    end else begin
                        rx_cnt_q <= rx_cnt_q + 32'd1;
                    end
                end
                RX_IDLE: begin
                    rx_cnt_q <= 32'd0;
                    rx_bit_q <= 3'd0;
                    if (!rx_sync_q)
                        rx_state_q <= RX_START;
                end
                RX_START: begin
                    if (rx_cnt_q == RX_START_LAST) begin
                        rx_cnt_q <= 32'd0;
                        rx_bit_q <= 3'd0;
                        // Still low near mid-start-bit: real start.
                        // High again: glitch, ignore it.
                        rx_state_q <= rx_sync_q ? RX_IDLE : RX_DATA;
                    end else begin
                        rx_cnt_q <= rx_cnt_q + 32'd1;
                    end
                end
                RX_DATA: begin
                    if (rx_cnt_q == BIT_LAST) begin
                        rx_cnt_q <= 32'd0;
                        rx_shift_q[rx_bit_q] <= rx_sync_q;
                        if (rx_bit_q == 3'd7)
                            rx_state_q <= RX_STOP;
                        else
                            rx_bit_q <= rx_bit_q + 3'd1;
                    end else begin
                        rx_cnt_q <= rx_cnt_q + 32'd1;
                    end
                end
                RX_STOP: begin
                    if (rx_cnt_q == BIT_LAST) begin
                        rx_cnt_q <= 32'd0;
                        if (!rx_sync_q) begin
                            cnt_framing_err_o <=
                                cnt_framing_err_o + 16'd1;
                            rx_state_q <= RX_WAIT_IDLE;
                        end else begin
                            rx_state_q <= RX_IDLE;
                            if (!rx_hold_valid_q || br_rx_ready) begin
                                rx_hold_data_q <= rx_shift_q;
                                rx_hold_valid_q <= 1'b1;
                            end else begin
                                cnt_overrun_o <=
                                    cnt_overrun_o + 16'd1;
                            end
                        end
                    end else begin
                        rx_cnt_q <= rx_cnt_q + 32'd1;
                    end
                end
                default: rx_state_q <= RX_WAIT_IDLE;
                endcase
            end
        end
    end

    // ---- transmitter ----
    always @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            tx_state_q <= TX_IDLE;
            tx_cnt_q <= 32'd0;
            tx_bit_q <= 3'd0;
            tx_shift_q <= 8'd0;
            tx_q <= 1'b1;
        end else if (!enable_i) begin
            tx_state_q <= TX_IDLE;
            tx_cnt_q <= 32'd0;
            tx_bit_q <= 3'd0;
            tx_q <= 1'b1;
        end else begin
            case (tx_state_q)
            TX_IDLE: begin
                tx_q <= 1'b1;
                tx_cnt_q <= 32'd0;
                tx_bit_q <= 3'd0;
                if (br_tx_valid) begin
                    // br_tx_ready is high in this state, so this edge
                    // is the byte handshake; start bit begins now.
                    tx_shift_q <= br_tx_data;
                    tx_q <= 1'b0;
                    tx_state_q <= TX_START;
                end
            end
            TX_START: begin
                if (tx_cnt_q == BIT_LAST) begin
                    tx_cnt_q <= 32'd0;
                    tx_bit_q <= 3'd0;
                    tx_q <= tx_shift_q[0];
                    tx_state_q <= TX_DATA;
                end else begin
                    tx_cnt_q <= tx_cnt_q + 32'd1;
                end
            end
            TX_DATA: begin
                if (tx_cnt_q == BIT_LAST) begin
                    tx_cnt_q <= 32'd0;
                    if (tx_bit_q == 3'd7) begin
                        tx_q <= 1'b1;
                        tx_state_q <= TX_STOP;
                    end else begin
                        tx_bit_q <= tx_bit_q + 3'd1;
                        tx_q <= tx_shift_q[tx_bit_q + 3'd1];
                    end
                end else begin
                    tx_cnt_q <= tx_cnt_q + 32'd1;
                end
            end
            TX_STOP: begin
                tx_q <= 1'b1;
                if (tx_cnt_q == BIT_LAST) begin
                    tx_cnt_q <= 32'd0;
                    tx_state_q <= TX_IDLE;
                end else begin
                    tx_cnt_q <= tx_cnt_q + 32'd1;
                end
            end
            default: begin
                tx_state_q <= TX_IDLE;
                tx_q <= 1'b1;
            end
            endcase
        end
    end
endmodule
`default_nettype wire
