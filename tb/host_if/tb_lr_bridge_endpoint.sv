`timescale 1ns/1ps
`default_nettype none
// Bridge endpoint integration test: lr_bridge_endpoint (UART-style
// 8N1 serial) driving the real nce_die_top in host role over its
// AXI4-Lite slave. DMA tied off, link rx tied low, so only local CSR
// addresses (die-select bit clear) are exercised. A second endpoint
// instance with the default CLKS_PER_BIT=16 and its AXI side tied
// off covers the default parameter, the AXI timeout response and the
// receive overrun counter. Serial stimulus is synchronous to clk;
// this proves digital framing/addressing only, no pads or PHY.
module tb_lr_bridge_endpoint;
    localparam integer CPB_MAIN = 8;   // main DUT, for sim speed
    localparam integer CPB_DEF  = 16;  // default-parameter instance

    localparam [31:0] ADDR_DEVICE_ID       = 32'h0000_0000;
    localparam [31:0] ADDR_VERSION         = 32'h0000_0004;
    localparam [31:0] ADDR_VECTOR_CONFIG   = 32'h0000_0040;
    localparam [31:0] ADDR_VECTOR_DATA0    = 32'h0000_0060;
    localparam [31:0] ADDR_VECTOR_COMMIT   = 32'h0000_0080;
    localparam [31:0] ADDR_VECTOR_VALID_MASK = 32'h0000_0120;

    reg clk = 0;
    reg rst_n = 0;
    always #5 clk = ~clk;

    integer checks = 0;
    integer errors = 0;
    integer exp_ok_main = 0;
    integer seq_next [0:1];
    integer lane;

    // ---------------- main endpoint + real die top ----------------
    reg  enable_main = 0;
    reg  rx_main = 1;
    wire tx_main;
    wire [31:0] m_awaddr, m_wdata, m_araddr, m_rdata;
    wire [3:0]  m_wstrb;
    wire m_awvalid, m_awready, m_wvalid, m_wready;
    wire m_bvalid, m_bready, m_arvalid, m_arready, m_rvalid, m_rready;
    wire [1:0] m_bresp, m_rresp;
    wire [15:0] c_ok, c_crc, c_axi, c_to, c_frame, c_over;
    wire busy_main;

    lr_bridge_endpoint #(.CLKS_PER_BIT(CPB_MAIN)) u_endpoint (
        .clk_i(clk), .rst_ni(rst_n), .enable_i(enable_main),
        .bridge_rx_i(rx_main), .bridge_tx_o(tx_main),
        .m_axi_awaddr_o(m_awaddr), .m_axi_awvalid_o(m_awvalid),
        .m_axi_awready_i(m_awready),
        .m_axi_wdata_o(m_wdata), .m_axi_wstrb_o(m_wstrb),
        .m_axi_wvalid_o(m_wvalid), .m_axi_wready_i(m_wready),
        .m_axi_bresp_i(m_bresp), .m_axi_bvalid_i(m_bvalid),
        .m_axi_bready_o(m_bready),
        .m_axi_araddr_o(m_araddr), .m_axi_arvalid_o(m_arvalid),
        .m_axi_arready_i(m_arready),
        .m_axi_rdata_i(m_rdata), .m_axi_rresp_i(m_rresp),
        .m_axi_rvalid_i(m_rvalid), .m_axi_rready_o(m_rready),
        .cnt_frames_ok_o(c_ok), .cnt_crc_err_o(c_crc),
        .cnt_axi_err_o(c_axi), .cnt_timeout_o(c_to),
        .cnt_framing_err_o(c_frame), .cnt_overrun_o(c_over),
        .busy_o(busy_main));

    wire die_irq, die_stall, die_link_tx;
    wire die_link_busy, die_link_timeout, die_link_crc, die_link_dropped;
    wire die_mem_valid, die_mem_write;
    wire [31:0] die_mem_addr, die_mem_wdata;

    nce_die_top u_die (
        .clk_i(clk), .rst_ni(rst_n), .role_host_i(1'b1),
        .s_axi_awaddr_i(m_awaddr), .s_axi_awprot_i(3'd0),
        .s_axi_awvalid_i(m_awvalid), .s_axi_awready_o(m_awready),
        .s_axi_wdata_i(m_wdata), .s_axi_wstrb_i(m_wstrb),
        .s_axi_wvalid_i(m_wvalid), .s_axi_wready_o(m_wready),
        .s_axi_bresp_o(m_bresp), .s_axi_bvalid_o(m_bvalid),
        .s_axi_bready_i(m_bready),
        .s_axi_araddr_i(m_araddr), .s_axi_arprot_i(3'd0),
        .s_axi_arvalid_i(m_arvalid), .s_axi_arready_o(m_arready),
        .s_axi_rdata_o(m_rdata), .s_axi_rresp_o(m_rresp),
        .s_axi_rvalid_o(m_rvalid), .s_axi_rready_i(m_rready),
        .irq_o(die_irq), .cpu_stall_o(die_stall),
        .mem_req_valid_o(die_mem_valid), .mem_req_write_o(die_mem_write),
        .mem_req_addr_o(die_mem_addr), .mem_req_wdata_o(die_mem_wdata),
        .mem_req_ready_i(1'b0), .mem_rsp_valid_i(1'b0),
        .mem_rsp_rdata_i(32'd0), .mem_rsp_error_i(1'b0),
        .link_tx_o(die_link_tx), .link_rx_i(1'b0),
        .link_busy_o(die_link_busy), .link_timeout_o(die_link_timeout),
        .link_crc_error_o(die_link_crc),
        .link_dropped_o(die_link_dropped));

    // -------- default-parameter endpoint, AXI side tied off --------
    reg  rx_def = 1;
    wire tx_def;
    wire [31:0] d_awaddr, d_wdata, d_araddr;
    wire [3:0]  d_wstrb;
    wire d_awvalid, d_wvalid, d_bready, d_arvalid, d_rready;
    wire [15:0] dc_ok, dc_crc, dc_axi, dc_to, dc_frame, dc_over;
    wire busy_def;

    lr_bridge_endpoint u_endpoint_default (
        .clk_i(clk), .rst_ni(rst_n), .enable_i(1'b1),
        .bridge_rx_i(rx_def), .bridge_tx_o(tx_def),
        .m_axi_awaddr_o(d_awaddr), .m_axi_awvalid_o(d_awvalid),
        .m_axi_awready_i(1'b0),
        .m_axi_wdata_o(d_wdata), .m_axi_wstrb_o(d_wstrb),
        .m_axi_wvalid_o(d_wvalid), .m_axi_wready_i(1'b0),
        .m_axi_bresp_i(2'b00), .m_axi_bvalid_i(1'b0),
        .m_axi_bready_o(d_bready),
        .m_axi_araddr_o(d_araddr), .m_axi_arvalid_o(d_arvalid),
        .m_axi_arready_i(1'b0),
        .m_axi_rdata_i(32'd0), .m_axi_rresp_i(2'b00),
        .m_axi_rvalid_i(1'b0), .m_axi_rready_o(d_rready),
        .cnt_frames_ok_o(dc_ok), .cnt_crc_err_o(dc_crc),
        .cnt_axi_err_o(dc_axi), .cnt_timeout_o(dc_to),
        .cnt_framing_err_o(dc_frame), .cnt_overrun_o(dc_over),
        .busy_o(busy_def));

    // ---------------- helpers ----------------
    function [7:0] crc8_next;
        input [7:0] crc; input [7:0] d;
        integer k; reg [7:0] c;
        begin
            c = crc ^ d;
            for (k = 0; k < 8; k = k + 1)
                c = c[7] ? ((c << 1) ^ 8'h07) : (c << 1);
            crc8_next = c;
        end
    endfunction

    function get_tx;
        input integer which;
        begin get_tx = (which == 0) ? tx_main : tx_def; end
    endfunction

    task check;
        input cond;
        input [511:0] name;
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("FAIL %0s", name);
            end
        end
    endtask

    // One serial bit, changed on the falling edge, held cpb cycles.
    task send_bit;
        input integer which;
        input b;
        integer cpb;
        begin
            cpb = (which == 0) ? CPB_MAIN : CPB_DEF;
            @(negedge clk);
            if (which == 0) rx_main = b; else rx_def = b;
            repeat (cpb - 1) @(negedge clk);
        end
    endtask

    task send_byte;
        input integer which;
        input [7:0] data;
        input stop_bit;
        integer i;
        begin
            send_bit(which, 1'b0);
            for (i = 0; i < 8; i = i + 1)
                send_bit(which, data[i]);
            send_bit(which, stop_bit);
            if (!stop_bit) begin
                // Return the line to idle after the bad stop bit.
                send_bit(which, 1'b1);
            end
        end
    endtask

    // Frame bytes only, no response handling.
    task send_frame;
        input integer which;
        input [7:0] typ;
        input [7:0] seq;
        input [31:0] addr;
        input [31:0] data;
        input corrupt;
        reg [7:0] crc;
        reg [7:0] bytes [0:9];
        integer n;
        begin
            bytes[0] = typ;        bytes[1] = seq;
            bytes[2] = addr[31:24]; bytes[3] = addr[23:16];
            bytes[4] = addr[15:8];  bytes[5] = addr[7:0];
            bytes[6] = data[31:24]; bytes[7] = data[23:16];
            bytes[8] = data[15:8];  bytes[9] = data[7:0];
            crc = 0;
            for (n = 0; n < 10; n = n + 1)
                crc = crc8_next(crc, bytes[n]);
            if (corrupt) crc = crc ^ 8'hFF;
            send_byte(which, 8'hA5, 1'b1);
            for (n = 0; n < 10; n = n + 1)
                send_byte(which, bytes[n], 1'b1);
            send_byte(which, crc, 1'b1);
        end
    endtask

    reg [7:0] rsp [0:7];

    task recv_byte;
        input integer which;
        output [7:0] data;
        integer cpb;
        integer i;
        reg start_bit;
        reg stop_bit;
        begin
            cpb = (which == 0) ? CPB_MAIN : CPB_DEF;
            if (which == 0) @(negedge tx_main);
            else            @(negedge tx_def);
            repeat (cpb / 2) @(posedge clk);
            #1 start_bit = get_tx(which);
            for (i = 0; i < 8; i = i + 1) begin
                repeat (cpb) @(posedge clk);
                #1 data[i] = get_tx(which);
            end
            repeat (cpb) @(posedge clk);
            #1 stop_bit = get_tx(which);
            check(start_bit == 1'b0, "rsp start bit low");
            check(stop_bit == 1'b1, "rsp stop bit high");
        end
    endtask

    task recv_rsp;
        input integer which;
        integer n;
        reg [7:0] b;
        begin
            for (n = 0; n < 8; n = n + 1) begin
                recv_byte(which, b);
                rsp[n] = b;
            end
        end
    endtask

    // Full request/response frame with status/data expectations.
    task do_frame;
        input integer which;
        input [7:0] typ;
        input [31:0] addr;
        input [31:0] data;
        input corrupt;
        input [7:0] exp_status;
        input [31:0] exp_data;
        input check_data;
        reg [7:0] seq;
        reg [7:0] crc;
        integer n;
        begin
            seq = seq_next[which];
            seq_next[which] = seq_next[which] + 1;
            fork
                send_frame(which, typ, seq, addr, data, corrupt);
                recv_rsp(which);
            join
            crc = 0;
            for (n = 1; n < 7; n = n + 1)
                crc = crc8_next(crc, rsp[n]);
            check(rsp[0] == 8'h5A, "rsp SOF 5A");
            check(rsp[1] == exp_status, "rsp status");
            check(rsp[2] == seq, "rsp seq echo");
            check(rsp[7] == crc, "rsp crc8");
            if (check_data)
                check({rsp[3], rsp[4], rsp[5], rsp[6]} == exp_data,
                      "rsp data");
            if (which == 0 && exp_status == 8'h00)
                exp_ok_main = exp_ok_main + 1;
            // Let the line settle idle between frames.
            repeat (20) @(posedge clk);
        end
    endtask

    initial begin
        #2000000;
        $display("FAIL tb_lr_bridge_endpoint watchdog");
        $finish;
    end

    initial begin
        seq_next[0] = 8'h21;
        seq_next[1] = 8'h41;
        repeat (5) @(posedge clk);
        @(negedge clk); rst_n = 1;
        repeat (5) @(posedge clk);
        check(tx_main == 1'b1, "tx idle high after reset");
        check(busy_main == 1'b0, "not busy after reset");

        // Disabled endpoint ignores a whole frame: tx stays idle
        // high, nothing is counted, not busy.
        send_frame(0, 8'h03, 8'h20, 32'd0, 32'hDEAD_BEEF, 0);
        repeat (200) @(posedge clk);
        check(tx_main == 1'b1, "disabled tx idle high");
        check(busy_main == 1'b0, "disabled not busy");
        check(c_ok == 0 && c_crc == 0 && c_frame == 0 && c_over == 0,
              "disabled counters zero");

        enable_main = 1;
        // Receiver needs one bit period of idle-high after enable.
        repeat (40) @(posedge clk);

        // Loopback echo, no bus access.
        do_frame(0, 8'h03, 32'd0, 32'h0123_4567, 0,
                 8'h00, 32'h0123_4567, 1);
        // Identity CSRs of the real die top.
        do_frame(0, 8'h02, ADDR_DEVICE_ID, 32'd0, 0,
                 8'h00, 32'h4E43_4530, 1);
        do_frame(0, 8'h02, ADDR_VERSION, 32'd0, 0,
                 8'h00, 32'h0001_0000, 1);
        // Writable CSR: VECTOR_CONFIG dest=1, lane mask=FF, readback
        // is exact through the dest/lane-mask field masks.
        do_frame(0, 8'h01, ADDR_VECTOR_CONFIG, 32'h0000_FF01, 0,
                 8'h00, 32'd0, 0);
        do_frame(0, 8'h02, ADDR_VECTOR_CONFIG, 32'd0, 0,
                 8'h00, 32'h0000_FF01, 1);
        // Stage all eight vector words, read one back, commit, and
        // confirm destination register 1 became valid.
        for (lane = 0; lane < 8; lane = lane + 1)
            do_frame(0, 8'h01, ADDR_VECTOR_DATA0 + lane * 4,
                     32'h0101_0101, 0, 8'h00, 32'd0, 0);
        do_frame(0, 8'h02, ADDR_VECTOR_DATA0, 32'd0, 0,
                 8'h00, 32'h0101_0101, 1);
        do_frame(0, 8'h01, ADDR_VECTOR_COMMIT, 32'h0000_0001, 0,
                 8'h00, 32'd0, 0);
        do_frame(0, 8'h02, ADDR_VECTOR_VALID_MASK, 32'd0, 0,
                 8'h00, 32'h0000_0002, 1);
        // CRC-corrupt write: status 02 and the CSR is unchanged.
        do_frame(0, 8'h01, ADDR_VECTOR_CONFIG, 32'h0000_0000, 1,
                 8'h02, 32'd0, 0);
        do_frame(0, 8'h02, ADDR_VECTOR_CONFIG, 32'd0, 0,
                 8'h00, 32'h0000_FF01, 1);
        // Framing error: byte with a low stop bit is dropped and
        // counted, no response, then the endpoint recovers.
        send_byte(0, 8'hA5, 1'b0);
        repeat (200) @(posedge clk);
        check(tx_main == 1'b1, "framing err no response");
        check(c_frame == 1, "framing err counter");
        do_frame(0, 8'h03, 32'd0, 32'hA5A5_A5A5, 0,
                 8'h00, 32'hA5A5_A5A5, 1);
        check(busy_main == 1'b0, "main idle at end");
        check(c_ok == exp_ok_main, "main frames ok counter");
        check(c_crc == 1, "main crc counter");
        check(c_axi == 0 && c_to == 0 && c_over == 0,
              "main axi/timeout/overrun counters zero");

        // Default CLKS_PER_BIT instance: loopback at 16 clks/bit.
        do_frame(1, 8'h03, 32'd0, 32'h89AB_CDEF, 0,
                 8'h00, 32'h89AB_CDEF, 1);
        // AXI tied off: a read times out (status 04). Two extra
        // bytes sent while the bridge waits on AXI: the first is
        // held (and later dropped as non-SOF garbage), the second
        // overruns.
        fork
            begin
                send_frame(1, 8'h02, 8'h7E, ADDR_DEVICE_ID, 32'd0, 0);
                send_byte(1, 8'h00, 1'b1);
                send_byte(1, 8'h00, 1'b1);
            end
            recv_rsp(1);
        join
        check(rsp[0] == 8'h5A && rsp[1] == 8'h04 && rsp[2] == 8'h7E,
              "default timeout rsp");
        repeat (20) @(posedge clk);
        check(dc_to == 1, "default timeout counter");
        check(dc_over == 1, "default overrun counter");
        // Recovery after timeout/overrun.
        do_frame(1, 8'h03, 32'd0, 32'h0F0F_0F0F, 0,
                 8'h00, 32'h0F0F_0F0F, 1);
        check(dc_ok == 2, "default frames ok counter");
        check(dc_crc == 0 && dc_axi == 0 && dc_frame == 0,
              "default crc/axi/framing counters zero");
        check(busy_def == 1'b0, "default idle at end");

        if (errors == 0)
            $display("PASS tb_lr_bridge_endpoint: %0d checks, 0 errors",
                     checks);
        else
            $display("FAIL tb_lr_bridge_endpoint: %0d checks, %0d errors",
                     checks, errors);
        $finish;
    end
endmodule
`default_nettype wire
