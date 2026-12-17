`timescale 1ns/1ps
`default_nettype none
// Dual-NCE node integration test: host AXI -> die A local, host AXI -> die B
// across ideal PIC loopback. Distinct operands per die prove isolation.
module tb_nce_x2_tfln_node;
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
    logic pic_a_tx, pic_b_tx, link_busy, link_timeout, link_crc, link_dropped;
    integer test_count, error_count, lane, guard;
    logic seen_timeout, seen_crc, seen_dropped;

    nce_x2_tfln_node dut (
        .clk_i(clk_i), .rst_ni(rst_ni),
        .s_axi_awaddr_i(awaddr), .s_axi_awprot_i(awprot),
        .s_axi_awvalid_i(awvalid), .s_axi_awready_o(awready),
        .s_axi_wdata_i(wdata), .s_axi_wstrb_i(wstrb),
        .s_axi_wvalid_i(wvalid), .s_axi_wready_o(wready),
        .s_axi_bresp_o(bresp), .s_axi_bvalid_o(bvalid), .s_axi_bready_i(bready),
        .s_axi_araddr_i(araddr), .s_axi_arprot_i(arprot),
        .s_axi_arvalid_i(arvalid), .s_axi_arready_o(arready),
        .s_axi_rdata_o(rdata), .s_axi_rresp_o(rresp),
        .s_axi_rvalid_o(rvalid), .s_axi_rready_i(rready),
        .pic_a_tx_o(pic_a_tx), .pic_a_rx_i(1'b0),
        .pic_b_tx_o(pic_b_tx), .pic_b_rx_i(1'b0),
        .link_busy_o(link_busy), .link_timeout_o(link_timeout),
        .link_crc_error_o(link_crc), .link_dropped_o(link_dropped)
    );

    initial begin clk_i = 0; forever #5 clk_i = ~clk_i; end
    always @(posedge clk_i) begin
        if (link_timeout) seen_timeout <= 1'b1;
        if (link_crc) seen_crc <= 1'b1;
        if (link_dropped) seen_dropped <= 1'b1;
    end

    task automatic fail(input string msg, input logic [31:0] addr,
                        input logic [31:0] got, input logic [31:0] exp);
        begin
            error_count = error_count + 1;
            $display("ERROR test=%0d %s addr=%08h got=%08h exp=%08h",
                     test_count, msg, addr, got, exp);
        end
    endtask

    task automatic axi_write(input logic [31:0] addr, input logic [31:0] data);
        begin
            test_count = test_count + 1;
            @(negedge clk_i);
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

    task automatic axi_read(input logic [31:0] addr, input logic [31:0] exp);
        begin
            test_count = test_count + 1;
            @(negedge clk_i);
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
            axi_write(base + ADDR_COMMAND, 32'h0000_2104);
            repeat (10) @(posedge clk_i);
        end
    endtask

    initial begin
        #2000000;
        $display("FAIL tb_nce_x2_tfln_node watchdog timeout");
        $finish;
    end

    initial begin
        rst_ni = 0; awaddr=0; awprot=0; awvalid=0; wdata=0; wstrb=0;
        wvalid=0; bready=0; araddr=0; arprot=0; arvalid=0; rready=0;
        test_count=0; error_count=0;
        seen_timeout=0; seen_crc=0; seen_dropped=0;
        repeat (5) @(posedge clk_i);
        @(negedge clk_i); rst_ni = 1;
        repeat (5) @(posedge clk_i);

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

        // Isolation: die A accumulator unchanged by die B run.
        for (lane = 0; lane < 8; lane = lane + 1)
            axi_read(ADDR_ACCUMULATOR0 + lane*4, 32'h4080_0000);

        test_count = test_count + 1;
        if (seen_timeout) fail("link timeout seen", 0, 1, 0);
        test_count = test_count + 1;
        if (seen_crc) fail("link crc seen", 0, 1, 0);
        test_count = test_count + 1;
        if (seen_dropped) fail("link dropped seen", 0, 1, 0);

        if (error_count == 0)
            $display("PASS tb_nce_x2_tfln_node %0d checks, 0 errors", test_count);
        else
            $display("FAIL tb_nce_x2_tfln_node %0d checks, %0d errors",
                     test_count, error_count);
        $finish;
    end
endmodule
`default_nettype wire
