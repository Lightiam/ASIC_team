// Self-checking integration TB: lr_axi_backend_router + lr_host_if_integrated
// behind a mock of the nce_axi4lite_frontend backend interface and a mock
// accelerator CSR backend implementing the documented backend contract
// (ready/error, COMMAND backpressure, ID read, unmapped-offset error).
// This verifies the authored router/host_if bit-exactly; it does NOT
// verify the real frontend/CSR/command-core RTL (see integration spec G1).
// Run: scripts/run_host_if_integration.sh
`timescale 1ns/1ps
`default_nettype none
module tb_lr_host_if_integration;
    reg clk = 1'b0, rst_n = 1'b0;
    always #5 clk = ~clk;

    // Frontend-side backend interface (driven by TB tasks)
    reg         fe_wr_valid = 0, fe_rd_valid = 0;
    reg  [31:0] fe_wr_addr = 0, fe_wr_data = 0, fe_rd_addr = 0;
    reg  [3:0]  fe_wr_strb = 4'b1111;
    wire        fe_wr_ready, fe_wr_error, fe_rd_ready, fe_rd_error;
    wire [31:0] fe_rd_data;

    // Router <-> mock accel backend
    wire        acc_wr_valid, acc_rd_valid;
    wire [31:0] acc_wr_addr, acc_wr_data, acc_rd_addr;
    wire [3:0]  acc_wr_strb;
    reg         acc_wr_ready_r, acc_rd_ready_r;
    wire        acc_wr_error, acc_rd_error;
    wire [31:0] acc_rd_data;

    // Router <-> host_if
    wire        host_valid, host_write, host_error;
    wire [31:0] host_addr, host_wdata, host_rdata;
    wire [3:0]  host_wstrb;

    reg         accel_busy = 0, accel_done = 0, accel_err = 0;
    wire        mem_req_valid, mem_req_write;
    wire [31:0] mem_req_addr, mem_req_wdata;
    reg         mem_rsp_valid = 0, mem_rsp_error = 0;
    reg  [31:0] mem_rsp_rdata = 0;
    reg         mem_err_inject = 0;
    wire        cpu_stall, irq;

    lr_axi_backend_router u_router (
        .clk_i(clk), .rst_ni(rst_n),
        .fe_write_valid_i(fe_wr_valid), .fe_write_ready_o(fe_wr_ready),
        .fe_write_addr_i(fe_wr_addr), .fe_write_data_i(fe_wr_data),
        .fe_write_strb_i(fe_wr_strb), .fe_write_error_o(fe_wr_error),
        .fe_read_valid_i(fe_rd_valid), .fe_read_ready_o(fe_rd_ready),
        .fe_read_addr_i(fe_rd_addr), .fe_read_data_o(fe_rd_data),
        .fe_read_error_o(fe_rd_error),
        .acc_write_valid_o(acc_wr_valid), .acc_write_ready_i(acc_wr_ready_r),
        .acc_write_addr_o(acc_wr_addr), .acc_write_data_o(acc_wr_data),
        .acc_write_strb_o(acc_wr_strb), .acc_write_error_i(acc_wr_error),
        .acc_read_valid_o(acc_rd_valid), .acc_read_ready_i(acc_rd_ready_r),
        .acc_read_addr_o(acc_rd_addr), .acc_read_data_i(acc_rd_data),
        .acc_read_error_i(acc_rd_error),
        .host_mmio_valid_o(host_valid), .host_mmio_write_o(host_write),
        .host_mmio_addr_o(host_addr), .host_mmio_wdata_o(host_wdata),
        .host_mmio_wstrb_o(host_wstrb), .host_mmio_rdata_i(host_rdata),
        .host_mmio_error_i(host_error));

    lr_host_if_integrated u_host (
        .clk_i(clk), .rst_ni(rst_n),
        .mmio_valid_i(host_valid), .mmio_write_i(host_write),
        .mmio_addr_i(host_addr), .mmio_wdata_i(host_wdata),
        .mmio_wstrb_i(host_wstrb), .mmio_rdata_o(host_rdata),
        .mmio_ready_o(), .mmio_error_o(host_error),
        .accel_busy_i(accel_busy), .accel_done_i(accel_done),
        .accel_error_i(accel_err),
        .mem_req_valid_o(mem_req_valid), .mem_req_write_o(mem_req_write),
        .mem_req_addr_o(mem_req_addr), .mem_req_wdata_o(mem_req_wdata),
        .mem_req_ready_i(1'b1), .mem_rsp_valid_i(mem_rsp_valid),
        .mem_rsp_rdata_i(mem_rsp_rdata), .mem_rsp_error_i(mem_rsp_error),
        .cpu_stall_o(cpu_stall), .irq_o(irq));

    // ---- Mock accelerator CSR backend (documented contract only) --------
    // Storage for offsets 0x000..0x13C; ID at 0x000; write to ID errors;
    // COMMAND (0x010) ready gated by cmd_ready_mock; unmapped (>0x138)
    // or misaligned errors. Counts completed writes.
    reg [31:0] acc_mem [0:79];
    reg        cmd_ready_mock = 1;
    integer    acc_wr_count = 0;
    reg [31:0] acc_last_wr_addr = 0, acc_last_wr_data = 0;
    wire acc_wr_mapped = (acc_wr_addr <= 32'h138) && (acc_wr_addr[1:0] == 0)
                         && (acc_wr_addr != 32'h0);
    wire acc_rd_mapped = (acc_rd_addr <= 32'h138) && (acc_rd_addr[1:0] == 0);
    assign acc_wr_error = !acc_wr_mapped;
    assign acc_rd_error = !acc_rd_mapped;
    assign acc_rd_data  = (acc_rd_addr == 32'h0) ? 32'h4E43_4530
                                                 : acc_mem[acc_rd_addr[8:2]];
    always @* begin
        acc_wr_ready_r = rst_n && ((acc_wr_addr == 32'h010) ? cmd_ready_mock : 1'b1);
        acc_rd_ready_r = rst_n;
    end
    always @(posedge clk) begin
        if (acc_wr_valid && acc_wr_ready_r && !acc_wr_error) begin
            acc_mem[acc_wr_addr[8:2]] <= acc_wr_data;
            acc_wr_count <= acc_wr_count + 1;
            acc_last_wr_addr <= acc_wr_addr;
            acc_last_wr_data <= acc_wr_data;
        end
    end

    // ---- Mock DMA memory: 256 words, 1-cycle response -------------------
    reg [31:0] mem [0:255];
    integer mi;
    always @(posedge clk) begin
        mem_rsp_valid <= 1'b0;
        mem_rsp_error <= 1'b0;
        if (mem_req_valid) begin
            mem_rsp_valid <= 1'b1;
            mem_rsp_error <= mem_err_inject;
            mem_rsp_rdata <= mem[mem_req_addr[9:2]];
            if (mem_req_write && !mem_err_inject)
                mem[mem_req_addr[9:2]] <= mem_req_wdata;
        end
    end

    integer checks = 0, errors = 0;
    task check(input [31:0] got, input [31:0] exp, input [255:0] name);
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("FAIL %0s: got %h exp %h", name, got, exp);
            end else $display("ok   %0s = %h", name, got);
        end
    endtask

    reg [31:0] rd; reg err;
    // Backend write: hold valid until ready (frontend behaviour)
    task be_wr(input [31:0] a, input [31:0] d);
        integer t;
        begin
            @(negedge clk); fe_wr_valid=1; fe_wr_addr=a; fe_wr_data=d; fe_wr_strb=4'b1111;
            t = 0; err = 0;
            while (t < 100) begin
                #1;
                if (fe_wr_ready) begin err = fe_wr_error; t = 100; end
                else begin @(posedge clk); @(negedge clk); t = t + 1; end
            end
            @(posedge clk); @(negedge clk); fe_wr_valid=0;
        end
    endtask
    task be_rd(input [31:0] a);
        integer t;
        begin
            @(negedge clk); fe_rd_valid=1; fe_rd_addr=a;
            t = 0; err = 0; rd = 0;
            while (t < 100) begin
                #1;
                if (fe_rd_ready) begin rd = fe_rd_data; err = fe_rd_error; t = 100; end
                else begin @(posedge clk); @(negedge clk); t = t + 1; end
            end
            @(posedge clk); @(negedge clk); fe_rd_valid=0;
        end
    endtask

    integer k, timeout, wr_before;
    initial begin
        for (mi = 0; mi < 256; mi = mi + 1) mem[mi] = 32'hA500_0000 + mi;
        for (mi = 0; mi < 80; mi = mi + 1) acc_mem[mi] = 0;
        repeat (3) @(posedge clk); rst_n = 1; @(negedge clk);

        // Legacy HAL window -> accel backend, unchanged
        be_rd(32'h0000_0000); check(rd, 32'h4E43_4530, "legacy ID");
        check({31'h0,err}, 0, "legacy ID no error");
        be_wr(32'h0000_0060, 32'h1122_3344); check({31'h0,err}, 0, "legacy VECTOR_DATA0 wr");
        be_rd(32'h0000_0060); check(rd, 32'h1122_3344, "legacy VECTOR_DATA0 rd");
        be_wr(32'h0000_0000, 32'h1); check({31'h0,err}, 1, "legacy ID wr error");

        // Accelerator region alias 0x1 -> accel backend at offset
        be_rd(32'h1000_0000); check(rd, 32'h4E43_4530, "region1 ID alias");
        be_wr(32'h1000_0064, 32'h5566_7788);
        check(acc_last_wr_addr, 32'h64, "region1 wr routed to offset");
        be_rd(32'h0000_0064); check(rd, 32'h5566_7788, "region1/legacy same reg");

        // COMMAND routed to accel (not host), with backpressure held once
        cmd_ready_mock = 0; wr_before = acc_wr_count;
        fork
            be_wr(32'h1000_0010, 32'h0000_0400);
            begin repeat (4) @(posedge clk); cmd_ready_mock = 1; end
        join
        check({31'h0,err}, 0, "COMMAND wr after backpressure");
        check(acc_wr_count - wr_before, 1, "COMMAND completed exactly once");
        check(acc_last_wr_addr, 32'h10, "COMMAND addr offset");
        check(acc_last_wr_data, 32'h400, "COMMAND data bit-exact");

        // Host registers in free offsets
        be_wr(32'h1000_0030, 32'hDEAD_BEEF); check({31'h0,err}, 0, "SCRATCH wr");
        be_rd(32'h1000_0030); check(rd, 32'hDEAD_BEEF, "SCRATCH rd");
        be_wr(32'h1000_002C, 32'hF);         // IRQ_ENABLE all
        be_wr(32'h1000_0034, 32'h1);         // HOST_CTRL irq master on
        be_rd(32'h1000_0034); check(rd, 32'h1, "HOST_CTRL rd");

        // Accel busy/done -> HOST_STATUS + IRQ + W1C
        @(negedge clk); accel_busy = 1;
        be_rd(32'h1000_0038); check(rd[0], 1, "HOST_STATUS busy");
        @(negedge clk); accel_busy = 0; accel_done = 1;
        @(posedge clk); @(negedge clk); accel_done = 0;
        check({31'h0,irq}, 1, "IRQ on accel done");
        be_rd(32'h1000_0038); check(rd[1], 1, "HOST_STATUS done sticky");
        be_rd(32'h1000_0028); check(rd, 32'h1, "IRQ_STATUS accel bit");
        be_wr(32'h1000_0028, 32'h1);         // W1C
        @(posedge clk); check({31'h0,irq}, 0, "IRQ cleared W1C");

        // Accel error pulse -> error sticky + IRQ bit3
        @(negedge clk); accel_err = 1;
        @(posedge clk); @(negedge clk); accel_err = 0;
        be_rd(32'h1000_0028); check(rd, 32'h8, "IRQ_STATUS error bit");
        be_wr(32'h1000_0028, 32'h8);
        be_wr(32'h1000_0038, 32'h6);         // W1C done+error
        be_rd(32'h1000_0038); check(rd, 32'h0, "HOST_STATUS cleared");

        // Errors: unmapped region, SRAM region, misaligned, partial strobe
        be_rd(32'h9000_0000); check({31'h0,err}, 1, "unmapped region error");
        be_rd(32'h0000_1000); check({31'h0,err}, 1, "above legacy window error");
        be_rd(32'h1000_0032); check({31'h0,err}, 1, "misaligned host error");
        @(negedge clk); fe_wr_valid=1; fe_wr_addr=32'h1000_0030;
        fe_wr_data=32'h1234; fe_wr_strb=4'b0011; #1 err = fe_wr_error;
        @(posedge clk); @(negedge clk); fe_wr_valid=0; fe_wr_strb=4'b1111;
        check({31'h0,err}, 1, "partial strobe host error");
        be_rd(32'h1000_0030); check(rd, 32'hDEAD_BEEF, "SCRATCH unchanged on error");

        // Peripheral divider storage
        be_wr(32'h3000_0000, 32'd434); be_rd(32'h3000_0000);
        check(rd, 32'd434, "UART div storage");
        be_wr(32'h3000_0080, 32'd99); be_rd(32'h3000_0080);
        check(rd, 32'd99, "I2C div storage");

        // DMA ch0: 8 words idx0 -> idx64, stall + IRQ + data bit-exact
        be_wr(32'h2000_0000, 32'h0000_0000);
        be_wr(32'h2000_0004, 32'h0000_0100);
        be_wr(32'h2000_0008, 32'd8);
        be_wr(32'h2000_000C, 32'h1);
        @(posedge clk); check({31'h0,cpu_stall}, 1, "stall during DMA ch0");
        timeout = 0;
        while (cpu_stall && timeout < 200) begin @(posedge clk); timeout = timeout + 1; end
        check({31'h0,cpu_stall}, 0, "stall released DMA ch0");
        for (k = 0; k < 8; k = k + 1)
            check(mem[64+k], 32'hA500_0000 + k, "DMA ch0 word");
        be_rd(32'h2000_0010); check(rd[1], 1, "DMA ch0 done sticky");
        be_rd(32'h1000_0028); check(rd[1], 1, "IRQ_STATUS dma0 bit");
        be_wr(32'h1000_0028, 32'h2);

        // DMA ch1: 4 words idx16 -> idx128
        be_wr(32'h2000_0040, 32'h0000_0040);
        be_wr(32'h2000_0044, 32'h0000_0200);
        be_wr(32'h2000_0048, 32'd4);
        be_wr(32'h2000_004C, 32'h1);
        timeout = 0;
        while (cpu_stall && timeout < 200) begin @(posedge clk); timeout = timeout + 1; end
        for (k = 0; k < 4; k = k + 1)
            check(mem[128+k], 32'hA500_0010 + k, "DMA ch1 word");
        be_rd(32'h1000_0028); check(rd[2], 1, "IRQ_STATUS dma1 bit");
        be_wr(32'h1000_0028, 32'h4);

        // Zero-length DMA error; memory-error abort
        be_wr(32'h2000_0008, 32'd0);
        be_wr(32'h2000_000C, 32'h1);
        be_rd(32'h2000_0010); check(rd[2], 1, "DMA zero-length error");
        be_wr(32'h1000_0028, 32'h8);
        mem_err_inject = 1;
        be_wr(32'h2000_0000, 32'h0000_0000);
        be_wr(32'h2000_0004, 32'h0000_0300);
        be_wr(32'h2000_0008, 32'd4);
        be_wr(32'h2000_000C, 32'h1);
        timeout = 0;
        while (cpu_stall && timeout < 200) begin @(posedge clk); timeout = timeout + 1; end
        mem_err_inject = 0;
        check({31'h0,cpu_stall}, 0, "stall released on mem error");
        be_rd(32'h2000_0010); check(rd[2], 1, "DMA mem-error sticky");
        check(mem[192], 32'hA500_00C0, "DMA mem-error no write");

        // Simultaneous read+write: write granted, read held then completes
        @(negedge clk);
        fe_wr_valid=1; fe_wr_addr=32'h1000_0030; fe_wr_data=32'hCAFE_F00D; fe_wr_strb=4'b1111;
        fe_rd_valid=1; fe_rd_addr=32'h1000_0030;
        #1 check({31'h0,fe_rd_ready}, 0, "read held during write");
        @(posedge clk); @(negedge clk); fe_wr_valid=0;
        #1 begin rd = fe_rd_data; err = fe_rd_error; end
        check({31'h0,fe_rd_ready}, 1, "read granted after write");
        check(rd, 32'hCAFE_F00D, "read sees just-written SCRATCH");
        @(posedge clk); @(negedge clk); fe_rd_valid=0;

        // Soft reset clears IRQ/DMA state (control only)
        be_wr(32'h1000_0034, 32'h3);         // master on + soft reset
        be_rd(32'h1000_0028); check(rd, 32'h0, "IRQ_STATUS after soft reset");
        be_rd(32'h2000_0010); check(rd, 32'h0, "DMA status after soft reset");
        check({31'h0,irq}, 0, "IRQ low after soft reset");

        if (errors == 0) $display("PASS tb_lr_host_if_integration: %0d checks, 0 errors", checks);
        else             $display("FAIL tb_lr_host_if_integration: %0d checks, %0d errors", checks, errors);
        $finish;
    end
endmodule
`default_nettype wire
