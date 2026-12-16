// lr_pad_bridge.v -- serialising host bridge, digital core only.
// NOT a pad ring, NOT ESD/seal, NOT an electrical link. The byte
// stream ports abstract the future serial PHY; electrical standard,
// encoding, clocking and rate are unproven (see PAD_BRIDGE_BUILD.md).
// Frame req : A5 type seq addr[31:0] data[31:0] crc8(type..data)
// Frame rsp : 5A status seq data[31:0] crc8(status..data)
// type 01=write 02=read 03=loopback(echo, no bus access)
// status 00=ok 01=bus error 02=crc error 03=bad type 04=timeout
`timescale 1ns/1ps
`default_nettype none
module lr_pad_bridge #(
    parameter TIMEOUT_CYCLES = 1000
) (
    input  wire        clk_i,
    input  wire        rst_ni,
    // byte stream from/to serial PHY abstraction
    input  wire [7:0]  rx_data_i,
    input  wire        rx_valid_i,
    output wire        rx_ready_o,
    output reg  [7:0]  tx_data_o,
    output reg         tx_valid_o,
    input  wire        tx_ready_i,
    // AXI4-Lite master to on-die fabric, single outstanding
    output reg  [31:0] m_axi_awaddr_o,
    output reg         m_axi_awvalid_o,
    input  wire        m_axi_awready_i,
    output reg  [31:0] m_axi_wdata_o,
    output wire [3:0]  m_axi_wstrb_o,
    output reg         m_axi_wvalid_o,
    input  wire        m_axi_wready_i,
    input  wire [1:0]  m_axi_bresp_i,
    input  wire        m_axi_bvalid_i,
    output reg         m_axi_bready_o,
    output reg  [31:0] m_axi_araddr_o,
    output reg         m_axi_arvalid_o,
    input  wire        m_axi_arready_i,
    input  wire [31:0] m_axi_rdata_i,
    input  wire [1:0]  m_axi_rresp_i,
    input  wire        m_axi_rvalid_i,
    output reg         m_axi_rready_o,
    // evidence counters / status
    output reg  [15:0] cnt_frames_ok_o,
    output reg  [15:0] cnt_crc_err_o,
    output reg  [15:0] cnt_axi_err_o,
    output reg  [15:0] cnt_timeout_o,
    output wire        busy_o
);
    assign m_axi_wstrb_o = 4'hF;
    function [7:0] crc8_next;
        input [7:0] crc; input [7:0] data; integer i; reg [7:0] c;
        begin
            c = crc ^ data;
            for (i = 0; i < 8; i = i + 1)
                c = c[7] ? ((c << 1) ^ 8'h07) : (c << 1);
            crc8_next = c;
        end
    endfunction

    localparam S_RX=0, S_AXI_AW=1, S_AXI_B=2, S_AXI_AR=3,
               S_AXI_R=4, S_TX=5;
    reg [2:0] state_q;
    reg [3:0] rx_idx_q;          // 0..11
    reg [7:0] type_q, seq_q;
    reg [31:0] addr_q, data_q;
    reg [7:0] crc_q;
    reg [7:0] rsp_status_q;
    reg [31:0] rsp_data_q;
    reg [3:0] tx_idx_q;          // 0..7
    reg [31:0] wait_q;
    reg aw_done_q, w_done_q;

    assign rx_ready_o = (state_q == S_RX);
    assign busy_o = (state_q != S_RX) || (rx_idx_q != 0);

    // response byte mux + crc over status,seq,data
    reg [7:0] rsp_crc;
    always @* begin
        rsp_crc = crc8_next(8'h00, rsp_status_q);
        rsp_crc = crc8_next(rsp_crc, seq_q);
        rsp_crc = crc8_next(rsp_crc, rsp_data_q[31:24]);
        rsp_crc = crc8_next(rsp_crc, rsp_data_q[23:16]);
        rsp_crc = crc8_next(rsp_crc, rsp_data_q[15:8]);
        rsp_crc = crc8_next(rsp_crc, rsp_data_q[7:0]);
        case (tx_idx_q)
            0: tx_data_o = 8'h5A;
            1: tx_data_o = rsp_status_q;
            2: tx_data_o = seq_q;
            3: tx_data_o = rsp_data_q[31:24];
            4: tx_data_o = rsp_data_q[23:16];
            5: tx_data_o = rsp_data_q[15:8];
            6: tx_data_o = rsp_data_q[7:0];
            default: tx_data_o = rsp_crc;
        endcase
    end

    always @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            state_q <= S_RX; rx_idx_q <= 0; tx_idx_q <= 0;
            type_q <= 0; seq_q <= 0; addr_q <= 0; data_q <= 0; crc_q <= 0;
            rsp_status_q <= 0; rsp_data_q <= 0; wait_q <= 0;
            aw_done_q <= 0; w_done_q <= 0;
            m_axi_awaddr_o <= 0; m_axi_awvalid_o <= 0;
            m_axi_wdata_o <= 0; m_axi_wvalid_o <= 0; m_axi_bready_o <= 0;
            m_axi_araddr_o <= 0; m_axi_arvalid_o <= 0; m_axi_rready_o <= 0;
            tx_valid_o <= 0;
            cnt_frames_ok_o <= 0; cnt_crc_err_o <= 0;
            cnt_axi_err_o <= 0; cnt_timeout_o <= 0;
        end else begin
            case (state_q)
            S_RX: begin
                tx_valid_o <= 0;
                if (rx_valid_i) begin
                    case (rx_idx_q)
                    0: if (rx_data_i == 8'hA5) begin
                           rx_idx_q <= 1; crc_q <= 0;
                       end // else hunt for SOF, drop byte
                    1: begin type_q <= rx_data_i;
                             crc_q <= crc8_next(0, rx_data_i);
                             rx_idx_q <= 2; end
                    2: begin seq_q <= rx_data_i;
                             crc_q <= crc8_next(crc_q, rx_data_i);
                             rx_idx_q <= 3; end
                    3,4,5,6: begin
                             addr_q <= {addr_q[23:0], rx_data_i};
                             crc_q <= crc8_next(crc_q, rx_data_i);
                             rx_idx_q <= rx_idx_q + 1; end
                    7,8,9,10: begin
                             data_q <= {data_q[23:0], rx_data_i};
                             crc_q <= crc8_next(crc_q, rx_data_i);
                             rx_idx_q <= rx_idx_q + 1; end
                    default: begin // 11 = crc byte
                        rx_idx_q <= 0; tx_idx_q <= 0; wait_q <= 0;
                        if (rx_data_i != crc_q) begin
                            rsp_status_q <= 8'h02; rsp_data_q <= 0;
                            cnt_crc_err_o <= cnt_crc_err_o + 1;
                            state_q <= S_TX;
                        end else if (type_q == 8'h03) begin
                            rsp_status_q <= 0; rsp_data_q <= data_q;
                            cnt_frames_ok_o <= cnt_frames_ok_o + 1;
                            state_q <= S_TX;
                        end else if (type_q == 8'h01) begin
                            m_axi_awaddr_o <= addr_q;
                            m_axi_wdata_o <= data_q;
                            m_axi_awvalid_o <= 1; m_axi_wvalid_o <= 1;
                            aw_done_q <= 0; w_done_q <= 0;
                            state_q <= S_AXI_AW;
                        end else if (type_q == 8'h02) begin
                            m_axi_araddr_o <= addr_q;
                            m_axi_arvalid_o <= 1;
                            state_q <= S_AXI_AR;
                        end else begin
                            rsp_status_q <= 8'h03; rsp_data_q <= 0;
                            state_q <= S_TX;
                        end
                    end
                    endcase
                end
            end
            S_AXI_AW: begin // AW and W in parallel
                if (m_axi_awvalid_o && m_axi_awready_i) begin
                    m_axi_awvalid_o <= 0; aw_done_q <= 1;
                end
                if (m_axi_wvalid_o && m_axi_wready_i) begin
                    m_axi_wvalid_o <= 0; w_done_q <= 1;
                end
                if ((aw_done_q || (m_axi_awvalid_o && m_axi_awready_i)) &&
                    (w_done_q  || (m_axi_wvalid_o  && m_axi_wready_i))) begin
                    m_axi_bready_o <= 1; wait_q <= 0; state_q <= S_AXI_B;
                end else if (wait_q >= TIMEOUT_CYCLES) begin
                    m_axi_awvalid_o <= 0; m_axi_wvalid_o <= 0;
                    rsp_status_q <= 8'h04; rsp_data_q <= 0;
                    cnt_timeout_o <= cnt_timeout_o + 1; state_q <= S_TX;
                end else wait_q <= wait_q + 1;
            end
            S_AXI_B: begin
                if (m_axi_bvalid_i) begin
                    m_axi_bready_o <= 0; tx_idx_q <= 0;
                    rsp_data_q <= 0;
                    if (m_axi_bresp_i == 2'b00) begin
                        rsp_status_q <= 0;
                        cnt_frames_ok_o <= cnt_frames_ok_o + 1;
                    end else begin
                        rsp_status_q <= 8'h01;
                        cnt_axi_err_o <= cnt_axi_err_o + 1;
                    end
                    state_q <= S_TX;
                end else if (wait_q >= TIMEOUT_CYCLES) begin
                    m_axi_bready_o <= 0;
                    rsp_status_q <= 8'h04; rsp_data_q <= 0;
                    cnt_timeout_o <= cnt_timeout_o + 1; state_q <= S_TX;
                end else wait_q <= wait_q + 1;
            end
            S_AXI_AR: begin
                if (m_axi_arvalid_o && m_axi_arready_i) begin
                    m_axi_arvalid_o <= 0; m_axi_rready_o <= 1;
                    wait_q <= 0; state_q <= S_AXI_R;
                end else if (wait_q >= TIMEOUT_CYCLES) begin
                    m_axi_arvalid_o <= 0;
                    rsp_status_q <= 8'h04; rsp_data_q <= 0;
                    cnt_timeout_o <= cnt_timeout_o + 1; state_q <= S_TX;
                end else wait_q <= wait_q + 1;
            end
            S_AXI_R: begin
                if (m_axi_rvalid_i) begin
                    m_axi_rready_o <= 0; tx_idx_q <= 0;
                    rsp_data_q <= m_axi_rdata_i;
                    if (m_axi_rresp_i == 2'b00) begin
                        rsp_status_q <= 0;
                        cnt_frames_ok_o <= cnt_frames_ok_o + 1;
                    end else begin
                        rsp_status_q <= 8'h01;
                        cnt_axi_err_o <= cnt_axi_err_o + 1;
                    end
                    state_q <= S_TX;
                end else if (wait_q >= TIMEOUT_CYCLES) begin
                    m_axi_rready_o <= 0;
                    rsp_status_q <= 8'h04; rsp_data_q <= 0;
                    cnt_timeout_o <= cnt_timeout_o + 1; state_q <= S_TX;
                end else wait_q <= wait_q + 1;
            end
            S_TX: begin
                tx_valid_o <= 1;
                if (tx_valid_o && tx_ready_i) begin
                    if (tx_idx_q == 7) begin
                        tx_idx_q <= 0; tx_valid_o <= 0; state_q <= S_RX;
                    end else tx_idx_q <= tx_idx_q + 1;
                end
            end
            default: state_q <= S_RX;
            endcase
        end
    end
endmodule
`default_nettype wire
