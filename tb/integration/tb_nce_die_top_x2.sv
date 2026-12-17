`timescale 1ns/1ps
`default_nettype none
// Two-instance product die test: the identical nce_die_top is instantiated
// twice, once per role strap. The host drives die A (role_host_i = 1);
// die B (role_host_i = 0) is reached only across the ideal link loopback
// (die A link_tx -> die B link_rx and back). Distinct operands per die
// prove isolation; sticky link status must stay zero on both dies.
// This proves digital framing/addressing only: no PHY, no photonics.
module tb_nce_die_top_x2;
    localparam logic [31:0] DIE_B = 32'h0040_0000; // bit 22
    localparam logic [31:0] ADDR_DEVICE_ID = 32'h0000_0000;
    localparam logic [31:0] ADDR_VERSION   = 32'h0000_0004;
    localparam logic [31:0] ADDR_COMMAND   = 32'h0000_0010;
    localparam logic [31:0] ADDR_VECTOR_CONFIG = 32'h0000_0040;
    localparam logic [31:0] ADDR_VECTOR_DATA0  = 32'h0000_0060;
    localparam logic [31:0] ADDR_VECTOR_COMMIT = 32'h0000_0080;
    localparam logic [31:0] ADDR_MATRIX_CONFIG = 32'h0000_00A0;
    localparam logic [31:0] ADDR_MATRIX_DATA0  = 32'h0000_00C0;
    localparam logic [31:0] ADDR_MATRIX_COMMIT = 32'h0000_00E0;
    localparam logic [31:0] ADDR_ACCUMULATOR0  = 32'h0000_0100;
    localparam logic [31:0] ADDR_VECTOR_VALID_MASK = 32'h0000_0120;
    localparam logic [31:0] ADDR_MATRIX_VALID_MASK = 32'h0000_0124;

    logic clk_i, rst_ni;
    logic [31:0] awaddr, wdata, araddr, rdata;
    logic [2:0] awprot, arprot;
    logic awvalid, awready, wvalid, wready, bvalid, bready;
    logic arvalid, arready, rvalid, rready;
    logic [3:0] wstrb;
    logic [1:0] bresp, rresp;

    logic a_link_tx, b_link_tx;
    logic a_busy, a_timeout, a_crc, a_dropped;
    logic b_busy, b_timeout, b_crc, b_dropped;
    logic a_irq, a_stall, b_irq, b_stall;
    logic a_mem_valid, a_mem_write, b_mem_valid, b_mem_write;
    logic [31:0] a_mem_addr, a_mem_wdata, b_mem_addr, b_mem_wdata;

    // Die B host slave must stay inert in target role.
    logic b_awready, b_wready, b_bvalid, b_arready, b_rvalid;
    logic [1:0] b_bresp, b_rresp;
    logic [31:0] b_rdata;

    integer test_count, error_count, lane;
    logic seen_a_timeout, seen_a_crc, seen_a_dropped;
    logic seen_b_timeout, seen_b_crc, seen_b_dropped;

    // Die A: host side.
    nce_die_top u_die_a (
        .clk_i(clk_i), .rst_ni(rst_ni), .role_host_i(1'b1),
        .s_axi_awaddr_i(awaddr), .s_axi_awprot_i(awprot),
        .s_axi_awvalid_i(awvalid), .s_axi_awready_o(awready),
        .s_axi_wdata_i(wdata), .s_axi_wstrb_i(wstrb),
        .s_axi_wvalid_i(wvalid), .s_axi_wready_o(wready),
        .s_axi_bresp_o(bresp), .s_axi_bvalid_o(bvalid),
        .s_axi_bready_i(bready),
        .s_axi_araddr_i(araddr), .s_axi_arprot_i(arprot),
        .s_axi_arvalid_i(arvalid), .s_axi_arready_o(arready),
        .s_axi_rdata_o(rdata), .s_axi_rresp_o(rresp),
        .s_axi_rvalid_o(rvalid), .s_axi_rready_i(rready),
        .irq_o(a_irq), .cpu_stall_o(a_stall),
        .mem_req_valid_o(a_mem_valid), .mem_req_write_o(a_mem_write),
        .mem_req_addr_o(a_mem_addr), .mem_req_wdata_o(a_mem_wdata),
        .mem_req_ready_i(1'b0), .mem_rsp_valid_i(1'b0),
        .mem_rsp_rdata_i(32'd0), .mem_rsp_error_i(1'b0),
        .link_tx_o(a_link_tx), .link_rx_i(b_link_tx),
        .link_busy_o(a_busy), .link_timeout_o(a_timeout),
        .link_crc_error_o(a_crc), .link_dropped_o(a_dropped)
    );

    // Die B: identical part, target side. Host slave tied off.
    nce_die_top u_die_b (
        .clk_i(clk_i), .rst_ni(rst_ni), .role_host_i(1'b0),
        .s_axi_awaddr_i(32'd0), .s_axi_awprot_i(3'd0),
        .s_axi_awvalid_i(1'b0), .s_axi_awready_o(b_awready),
        .s_axi_wdata_i(32'd0), .s_axi_wstrb_i(4'd0),
        .s_axi_wvalid_i(1'b0), .s_axi_wready_o(b_wready),
        .s_axi_bresp_o(b_bresp), .s_axi_bvalid_o(b_bvalid),
        .s_axi_bready_i(1'b0),
        .s_axi_araddr_i(32'd0), .s_axi_arprot_i(3'd0),
        .s_axi_arvalid_i(1'b0), .s_axi_arready_o(b_arready),
        .s_axi_rdata_o(b_rdata), .s_axi_rresp_o(b_rresp),
        .s_axi_rvalid_o(b_rvalid), .s_axi_rready_i(1'b0),
        .irq_o(b_irq), .cpu_stall_o(b_stall),
        .mem_req_valid_o(b_mem_valid), .mem_req_write_o(b_mem_write),
        .mem_req_addr_o(b_mem_addr), .mem_req_wdata_o(b_mem_wdata),
        .mem_req_ready_i(1'b0), .mem_rsp_valid_i(1'b0),
        .mem_rsp_rdata_i(32'd0), .mem_rsp_error_i(1'b0),
        .link_tx_o(b_link_tx), .link_rx_i(a_link_tx),
        .link_busy_o(b_busy), .link_timeout_o(b_timeout),
        .link_crc_error_o(b_crc), .link_dropped_o(b_dropped)
    );

    initial begin clk_i = 0; forever #5 clk_i = ~clk_i; end

    always @(posedge clk_i) begin
        if (a_timeout) seen_a_timeout <= 1'b1;
        if (a_crc)     seen_a_crc     <= 1'b1;
        if (a_dropped) seen_a_dropped <= 1'b1;
        if (b_timeout) seen_b_timeout <= 1'b1;
        if (b_crc)     seen_b_crc     <= 1'b1;
        if (b_dropped) seen_b_dropped <= 1'b1;
    end

    task automatic fail(input string msg, input logic [31:0] addr,
                        input logic [31:0] got, input logic [31:0] exp);
        begin
            error_count = error_count + 1;
            $display("ERROR test=%0d %s addr=%08h got=%08h exp=%08h",
                     test_count, msg, addr, got, exp);
        end
    endtask

    // Payload is boundary-registered on the falling edge in the die top,
    // so drive like a same-die registered AXI source: just after the
    // rising edge, stable well before the falling edge.
    task automatic axi_write(input logic [31:0] addr,
                             input logic [31:0] data);
        begin
            test_count = test_count + 1;
            @(posedge clk_i); #1;
            awaddr = addr; awprot = 0; awvalid = 1;
            wdata = data; wstrb = 4'b1111; wvalid = 1;
            fork
                begin
                    wait (awready === 1'b1);
                    @(posedge clk_i); #1; awvalid = 0;
                end
                begin
                    wait (wready === 1'b1);
                    @(posedge clk_i); #1; wvalid = 0;
                end
            join
            wait (bvalid === 1'b1); #1;
            if (bresp !== 2'b00) fail("write resp", addr, {30'd0,bresp}, 0);
            @(negedge clk_i); bready = 1;
            @(posedge clk_i); #1;
            @(negedge clk_i); bready = 0;
        end
    endtask

    task automatic axi_read(input logic [31:0] addr,
                            input logic [31:0] exp);
        begin
            test_count = test_count + 1;
            @(posedge clk_i); #1;
            araddr = addr; arprot = 0; arvalid = 1;
            wait (arready === 1'b1);
            @(posedge clk_i); #1; arvalid = 0;
            wait (rvalid === 1'b1); #1;
            if (rresp !== 2'b00) fail("read resp", addr, {30'd0,rresp}, 0);
            if (rdata !== exp) fail("read data", addr, rdata, exp);
            @(negedge clk_i); rready = 1;
            @(posedge clk_i); #1;
            @(negedge clk_i); rready = 0;
        end
    endtask

    task automatic load_and_run(input logic [31:0] base,
                                input logic [31:0] vec_word);
        begin
            axi_write(base + ADDR_VECTOR_CONFIG, 32'h0000_FF01);
            for (lane = 0; lane < 8; lane = lane + 1)
                axi_write(base + ADDR_VECTOR_DATA0 + lane*4, vec_word);
            axi_write(base + ADDR_VECTOR_COMMIT, 32'h1);
            axi_write(base + ADDR_MATRIX_CONFIG, 32'h0000_FF02);
            for (lane = 0; lane < 8; lane = lane + 1)
                axi_write(base + ADDR_MATRIX_DATA0 + lane*4, 32'h0101_0101);
            axi_write(base + ADDR_MATRIX_COMMIT, 32'h1);
            axi_read(base + ADDR_VECTOR_VALID_MASK, 32'h2);
            axi_read(base + ADDR_MATRIX_VALID_MASK, 32'h4);
            // DOT4_MAC INT8X4: vector register 1, matrix register 2.
            axi_write(base + ADDR_COMMAND, 32'h0000_2104);
            repeat (10) @(posedge clk_i);
        end
    endtask

    initial begin
        #2000000;
        $display("FAIL tb_nce_die_top_x2 watchdog timeout");
        $finish;
    end

    initial begin
        rst_ni = 0; awaddr=0; awprot=0; awvalid=0; wdata=0; wstrb=0;
        wvalid=0; bready=0; araddr=0; arprot=0; arvalid=0; rready=0;
        test_count=0; error_count=0;
        seen_a_timeout=0; seen_a_crc=0; seen_a_dropped=0;
        seen_b_timeout=0; seen_b_crc=0; seen_b_dropped=0;
        repeat (5) @(posedge clk_i);
        @(negedge clk_i); rst_ni = 1;
        repeat (5) @(posedge clk_i);

        // Target-role host slave must be inert.
        test_count = test_count + 1;
        if ({b_awready, b_wready, b_bvalid, b_arready, b_rvalid} !== 5'b0)
            fail("die B host slave not inert", 0,
                 {27'd0, b_awready, b_wready, b_bvalid, b_arready,
                  b_rvalid}, 0);

        axi_read(ADDR_DEVICE_ID, 32'h4E43_4530);
        axi_read(DIE_B + ADDR_DEVICE_ID, 32'h4E43_4530);
        axi_read(ADDR_VERSION, 32'h0001_0000);
        axi_read(DIE_B + ADDR_VERSION, 32'h0001_0000);

        load_and_run(32'h0, 32'h0101_0101);       // die A: 1*1 x4 = 4.0
        for (lane = 0; lane < 8; lane = lane + 1)
            axi_read(ADDR_ACCUMULATOR0 + lane*4, 32'h4080_0000);

        load_and_run(DIE_B, 32'h0202_0202);       // die B: 2*1 x4 = 8.0
        for (lane = 0; lane < 8; lane = lane + 1)
            axi_read(DIE_B + ADDR_ACCUMULATOR0 + lane*4, 32'h4100_0000);

        // Isolation: die A accumulator unchanged by the die B run.
        for (lane = 0; lane < 8; lane = lane + 1)
            axi_read(ADDR_ACCUMULATOR0 + lane*4, 32'h4080_0000);

        // Link status sticky-zero on both dies, both roles.
        test_count = test_count + 1;
        if (seen_a_timeout) fail("die A link timeout seen", 0, 1, 0);
        test_count = test_count + 1;
        if (seen_a_crc) fail("die A link crc seen", 0, 1, 0);
        test_count = test_count + 1;
        if (seen_a_dropped) fail("die A link dropped seen", 0, 1, 0);
        test_count = test_count + 1;
        if (seen_b_timeout) fail("die B link timeout seen", 0, 1, 0);
        test_count = test_count + 1;
        if (seen_b_crc) fail("die B link crc seen", 0, 1, 0);
        test_count = test_count + 1;
        if (seen_b_dropped) fail("die B link dropped seen", 0, 1, 0);

        if (error_count == 0)
            $display("PASS tb_nce_die_top_x2 %0d checks, 0 errors",
                     test_count);
        else
            $display("FAIL tb_nce_die_top_x2 %0d checks, %0d errors",
                     test_count, error_count);
        $finish;
    end
endmodule
`default_nettype wire
