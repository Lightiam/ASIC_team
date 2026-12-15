// Self-checking testbench for lr_host_if_skeleton.v (skeleton, not fab-ready).
// Run: iverilog -g2012 -Wall -s tb_lr_host_if_skeleton -o /tmp/tb_host_if.vvp \
//        lr_host_if_skeleton.v tb_lr_host_if_skeleton.v && vvp /tmp/tb_host_if.vvp
`timescale 1ns/1ps
`default_nettype none
module tb_lr_host_if_skeleton;
    reg clk = 1'b0, rst_n = 1'b0;
    always #5 clk = ~clk;

    reg         valid = 0, write = 0;
    reg  [31:0] addr = 0, wdata = 0;
    reg  [3:0]  wstrb = 4'b1111;
    wire [31:0] rdata;
    wire        ready, error;
    wire        accel_start;
    wire [31:0] accel_cmd;
    reg         accel_busy = 0, accel_done = 0, accel_err = 0;
    wire        mem_req_valid, mem_req_write;
    wire [31:0] mem_req_addr, mem_req_wdata;
    reg         mem_rsp_valid = 0;
    reg  [31:0] mem_rsp_rdata = 0;
    wire        cpu_stall, irq;

    lr_host_if_skeleton dut (
        .clk_i(clk), .rst_ni(rst_n),
        .mmio_valid_i(valid), .mmio_write_i(write), .mmio_addr_i(addr),
        .mmio_wdata_i(wdata), .mmio_wstrb_i(wstrb), .mmio_rdata_o(rdata),
        .mmio_ready_o(ready), .mmio_error_o(error),
        .accel_start_o(accel_start), .accel_cmd_o(accel_cmd),
        .accel_busy_i(accel_busy), .accel_done_i(accel_done),
        .accel_error_i(accel_err),
        .mem_req_valid_o(mem_req_valid), .mem_req_write_o(mem_req_write),
        .mem_req_addr_o(mem_req_addr), .mem_req_wdata_o(mem_req_wdata),
        .mem_req_ready_i(1'b1), .mem_rsp_valid_i(mem_rsp_valid),
        .mem_rsp_rdata_i(mem_rsp_rdata), .mem_rsp_error_i(1'b0),
        .cpu_stall_o(cpu_stall), .irq_o(irq));

    // Mock memory: 256 words, 1-cycle response
    reg [31:0] mem [0:255];
    integer mi;
    always @(posedge clk) begin
        mem_rsp_valid <= 1'b0;
        if (mem_req_valid) begin
            mem_rsp_valid <= 1'b1;
            mem_rsp_rdata <= mem[mem_req_addr[9:2]];
            if (mem_req_write) mem[mem_req_addr[9:2]] <= mem_req_wdata;
        end
    end

    // Mock accelerator: busy 5 cycles after start pulse, then done pulse
    integer busy_cnt = 0;
    always @(posedge clk) begin
        accel_done <= 1'b0;
        if (accel_start) begin accel_busy <= 1'b1; busy_cnt <= 5; end
        else if (accel_busy) begin
            if (busy_cnt == 0) begin accel_busy <= 1'b0; accel_done <= 1'b1; end
            else busy_cnt <= busy_cnt - 1;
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
    task mmio_wr(input [31:0] a, input [31:0] d);
        begin
            @(negedge clk); valid=1; write=1; addr=a; wdata=d; wstrb=4'b1111;
            #1 err = error;
            @(posedge clk); @(negedge clk); valid=0; write=0;
        end
    endtask
    task mmio_rd(input [31:0] a);
        begin
            @(negedge clk); valid=1; write=0; addr=a;
            #1 begin rd = rdata; err = error; end
            @(posedge clk); @(negedge clk); valid=0;
        end
    endtask

    integer k, timeout;
    initial begin
        for (mi = 0; mi < 256; mi = mi + 1) mem[mi] = 32'hA500_0000 + mi;
        repeat (3) @(posedge clk); rst_n = 1; @(negedge clk);

        // Identity / scratch / errors
        mmio_rd(32'h1000_0000); check(rd, 32'h4E43_4530, "ID NCE0");
        check({31'h0,err}, 0, "ID no error");
        mmio_wr(32'h1000_001C, 32'hDEAD_BEEF); check({31'h0,err}, 0, "scratch wr");
        mmio_rd(32'h1000_001C); check(rd, 32'hDEAD_BEEF, "scratch rd");
        mmio_wr(32'h1000_0000, 32'h1); check({31'h0,err}, 1, "RO ID wr error");
        mmio_rd(32'h9000_0000); check({31'h0,err}, 1, "unmapped region error");
        mmio_rd(32'h1000_0002); check({31'h0,err}, 1, "misaligned error");

        // Peripheral divider storage (stub)
        mmio_wr(32'h3000_0000, 32'd434); mmio_rd(32'h3000_0000);
        check(rd, 32'd434, "UART div storage");

        // Accelerator start/busy/done + IRQ + W1C
        mmio_wr(32'h1000_0010, 32'h0000_0400);        // CMD
        mmio_wr(32'h1000_0018, 32'hF);               // IRQ_EN all
        mmio_wr(32'h1000_0008, 32'h3);               // CTRL start + irq_en
        repeat (2) @(posedge clk);
        mmio_rd(32'h1000_000C); check(rd[0], 1, "STATUS busy during run");
        timeout = 0;
        while (!irq && timeout < 50) begin @(posedge clk); timeout = timeout + 1; end
        check({31'h0,irq}, 1, "IRQ asserted on accel done");
        mmio_rd(32'h1000_000C); check(rd[1], 1, "STATUS done sticky");
        mmio_wr(32'h1000_0014, 32'h1);               // W1C irq bit0
        @(posedge clk); check({31'h0,irq}, 0, "IRQ cleared by W1C");

        // DMA ch0: copy 8 words 0x0000_0000 -> 0x0000_0100 (word idx 0 -> 64)
        mmio_wr(32'h2000_0000, 32'h0000_0000);
        mmio_wr(32'h2000_0004, 32'h0000_0100);
        mmio_wr(32'h2000_0008, 32'd8);
        mmio_wr(32'h2000_000C, 32'h1);               // start
        @(posedge clk); check({31'h0,cpu_stall}, 1, "CPU stall during DMA ch0");
        timeout = 0;
        while (cpu_stall && timeout < 200) begin @(posedge clk); timeout = timeout + 1; end
        check({31'h0,cpu_stall}, 0, "CPU stall released after DMA ch0");
        for (k = 0; k < 8; k = k + 1)
            check(mem[64+k], 32'hA500_0000 + k, "DMA ch0 copied word");
        mmio_rd(32'h2000_0010); check(rd[1], 1, "DMA ch0 done sticky");

        // DMA ch1: copy 4 words idx 16 -> idx 128; zero-length error on ch0
        mmio_wr(32'h2000_0040, 32'h0000_0040);
        mmio_wr(32'h2000_0044, 32'h0000_0200);
        mmio_wr(32'h2000_0048, 32'd4);
        mmio_wr(32'h2000_004C, 32'h1);
        timeout = 0;
        while (cpu_stall && timeout < 200) begin @(posedge clk); timeout = timeout + 1; end
        for (k = 0; k < 4; k = k + 1)
            check(mem[128+k], 32'hA500_0010 + k, "DMA ch1 copied word");
        mmio_wr(32'h2000_0008, 32'd0);
        mmio_wr(32'h2000_000C, 32'h1);
        mmio_rd(32'h2000_0010); check(rd[2], 1, "DMA zero-length error");

        if (errors == 0) begin
            $display("PASS tb_lr_host_if_skeleton: %0d checks, 0 errors", checks);
            $finish;
        end else begin
            $display("FAIL tb_lr_host_if_skeleton: %0d checks, %0d errors", checks, errors);
            $fatal(1, "tb_lr_host_if_skeleton failed");
        end
    end
endmodule
`default_nettype wire
