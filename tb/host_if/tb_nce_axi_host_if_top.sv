`timescale 1ns/1ps
`default_nettype none
// -----------------------------------------------------------------------------
// tb_nce_axi_host_if_top.sv -- REAL-RTL integration TB (gate G1), NOT FAB-READY
//
// Drives AXI4-Lite transactions through the real nce_axi_host_if_top:
//   nce_axi4lite_frontend -> lr_axi_backend_router
//     -> { nce_axi_csr_backend -> nce_int8_command_core (real datapath),
//          lr_host_if_integrated (IRQ / DMA / dividers) }
// Nothing in the DUT path is mocked. The only mock is the DMA memory
// adapter behind the abstract req/rsp port (1-cycle response, optional
// error injection and response hold), which is external by design.
//
// This replaces the evidence gap in tb_lr_host_if_integration.v, which
// mocks the frontend backend interface and the CSR backend contract and
// therefore cannot see: frontend buffering/backpressure, real COMMAND
// backpressure and error retirement, execute/accumulator_update timing
// vs busy/done glue, clear-while-busy flushing, or SLVERR generation
// through the real frontend.
//
// Operand/command encodings and expected accumulator values are taken
// from tb/integration/tb_nce_axi_int8_top.sv (vector reg 1, matrix reg 2,
// all-ones INT8X4 DOT4_MAC 0x2104 -> 4.0/lane = 32'h4080_0000).
//
// Run: scripts/run_host_real_rtl.sh
// Expect: PASS tb_nce_axi_host_if_top: <N> checks, 0 errors
// -----------------------------------------------------------------------------
module tb_nce_axi_host_if_top;
    localparam logic [1:0] OKAY   = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;

    // Legacy HAL window
    localparam logic [31:0] A_ID       = 32'h0000_0000;
    localparam logic [31:0] A_VERSION  = 32'h0000_0004;
    localparam logic [31:0] A_CONTROL  = 32'h0000_0008;
    localparam logic [31:0] A_COMMAND  = 32'h0000_0010;
    localparam logic [31:0] A_EXEC_CNT = 32'h0000_001C;
    localparam logic [31:0] A_VEC_CFG  = 32'h0000_0040;
    localparam logic [31:0] A_VEC_DATA = 32'h0000_0060;
    localparam logic [31:0] A_VEC_CMT  = 32'h0000_0080;
    localparam logic [31:0] A_MAT_CFG  = 32'h0000_00A0;
    localparam logic [31:0] A_MAT_DATA = 32'h0000_00C0;
    localparam logic [31:0] A_MAT_CMT  = 32'h0000_00E0;
    localparam logic [31:0] A_ACC0     = 32'h0000_0100;
    localparam logic [31:0] A_VMASK    = 32'h0000_0120;
    localparam logic [31:0] A_MMASK    = 32'h0000_0124;
    // Host registers (region alias window only; legacy 0x028 is SLVERR
    // today -- open decision, see HOST_REAL_RTL_PLAN.md D-legacy)
    localparam logic [31:0] A_IRQ_ST   = 32'h1000_0028;
    localparam logic [31:0] A_IRQ_EN   = 32'h1000_002C;
    localparam logic [31:0] A_SCRATCH  = 32'h1000_0030;
    localparam logic [31:0] A_HCTRL    = 32'h1000_0034;
    localparam logic [31:0] A_HSTATUS  = 32'h1000_0038;
    localparam logic [31:0] A_CMD_ALIAS= 32'h1000_0010;
    localparam logic [31:0] A_DMA0     = 32'h2000_0000; // +0 src +4 dst +8 len +C ctrl +10 status
    localparam logic [31:0] A_UART_DIV = 32'h3000_0000;
    localparam logic [31:0] A_I2C_DIV  = 32'h3000_0080;

    logic clk = 1'b0, rst_n = 1'b0;
    always #5 clk = ~clk;

    logic [31:0] awaddr = 0, wdata = 0, araddr = 0;
    logic [2:0]  awprot = 0, arprot = 0;
    logic        awvalid = 0, wvalid = 0, arvalid = 0;
    logic [3:0]  wstrb = 4'b1111;
    logic        awready, wready, arready, bvalid, rvalid;
    logic [1:0]  bresp, rresp;
    logic [31:0] rdata;
    logic        bready = 1'b1, rready = 1'b1;
    logic        irq, cpu_stall;
    logic        mem_req_valid, mem_req_write;
    logic [31:0] mem_req_addr, mem_req_wdata;
    logic        mem_rsp_valid = 0, mem_rsp_error = 0;
    logic [31:0] mem_rsp_rdata = 0;
    logic        mem_err_inject = 0, mem_hold = 0;

    nce_axi_host_if_top dut (
        .clk_i(clk), .rst_ni(rst_n),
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
        .irq_o(irq), .cpu_stall_o(cpu_stall),
        .mem_req_valid_o(mem_req_valid), .mem_req_write_o(mem_req_write),
        .mem_req_addr_o(mem_req_addr), .mem_req_wdata_o(mem_req_wdata),
        .mem_req_ready_i(1'b1), .mem_rsp_valid_i(mem_rsp_valid),
        .mem_rsp_rdata_i(mem_rsp_rdata), .mem_rsp_error_i(mem_rsp_error));

    // Mock DMA memory adapter: 256 words, response 1 cycle after request
    // (adapter contract: rsp_valid no earlier than the cycle after the
    // req handshake; a response outstanding across soft reset is dropped).
    logic [31:0] mem [0:255];
    always @(posedge clk) begin
        mem_rsp_valid <= 1'b0;
        mem_rsp_error <= 1'b0;
        if (mem_req_valid && !mem_hold) begin
            mem_rsp_valid <= 1'b1;
            mem_rsp_error <= mem_err_inject;
            mem_rsp_rdata <= mem[mem_req_addr[9:2]];
            if (mem_req_write && !mem_err_inject)
                mem[mem_req_addr[9:2]] <= mem_req_wdata;
        end
    end

    // Done-pulse monitor (hierarchical; glue signal exists in both the
    // merged 1-bit-busy top and the counter top).
    integer done_pulses = 0;
    logic   count_done = 1'b0;
    always @(posedge clk)
        if (count_done && dut.accel_done_pulse) done_pulses = done_pulses + 1;

    integer checks = 0, errors = 0;
    task check32(input logic [31:0] got, input logic [31:0] exp,
                 input string name);
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("FAIL %0s: got %h exp %h", name, got, exp);
            end else $display("ok   %0s = %h", name, got);
        end
    endtask

    logic [1:0]  wr_resp, rd_resp;
    logic [31:0] rd_data;
    // Bounded AXI write (bready held 1 by caller except backpressure
    // test). Handshakes are sampled at negedge, when the frontend's
    // combinational ready signals have settled for the coming posedge;
    // sampling ready just after posedge would miss it (buffer-valid
    // flops update on that edge and ready drops).
    task axi_write(input logic [31:0] a, input logic [31:0] d,
                   input logic [3:0] s);
        integer t; logic aw_done, w_done, aw_fire, w_fire;
        begin
            @(negedge clk);
            awaddr = a; awvalid = 1; wdata = d; wstrb = s; wvalid = 1;
            aw_done = 0; w_done = 0; t = 0;
            while ((!aw_done || !w_done) && t < 200) begin
                aw_fire = awvalid && awready;
                w_fire  = wvalid && wready;
                @(posedge clk); @(negedge clk);
                if (aw_fire) begin awvalid = 0; aw_done = 1; end
                if (w_fire)  begin wvalid = 0;  w_done = 1; end
                t = t + 1;
            end
            if (t >= 200) begin
                errors = errors + 1;
                $display("FAIL axi_write %h: AW/W timeout", a);
                awvalid = 0; wvalid = 0;
            end
            t = 0;
            while (!bvalid && t < 200) begin @(negedge clk); t = t + 1; end
            if (t >= 200) begin
                errors = errors + 1;
                $display("FAIL axi_write %h: B timeout", a);
                wr_resp = 2'b11;
            end else wr_resp = bresp;
            @(posedge clk); #1; // B handshake (bready=1 in normal use)
        end
    endtask
    task axi_read(input logic [31:0] a);
        integer t; logic ar_fire;
        begin
            @(negedge clk); araddr = a; arvalid = 1;
            ar_fire = 0; t = 0;
            while (!ar_fire && t < 200) begin
                ar_fire = arvalid && arready;
                @(posedge clk); @(negedge clk);
                if (ar_fire) arvalid = 0;
                t = t + 1;
            end
            if (t >= 200) begin
                errors = errors + 1;
                $display("FAIL axi_read %h: AR timeout", a);
                arvalid = 0;
            end
            t = 0;
            while (!rvalid && t < 200) begin @(negedge clk); t = t + 1; end
            if (t >= 200) begin
                errors = errors + 1;
                $display("FAIL axi_read %h: R timeout", a);
                rd_resp = 2'b11; rd_data = 32'hxxxx_xxxx;
            end else begin rd_resp = rresp; rd_data = rdata; end
            @(posedge clk); #1; // R handshake (rready=1)
        end
    endtask
    task wr_ok(input logic [31:0] a, input logic [31:0] d, input string n);
        begin axi_write(a, d, 4'b1111); check32({30'h0, wr_resp}, {30'h0, OKAY}, n); end
    endtask
    task wr_err(input logic [31:0] a, input logic [31:0] d, input string n);
        begin axi_write(a, d, 4'b1111); check32({30'h0, wr_resp}, {30'h0, SLVERR}, n); end
    endtask
    task rd_ok(input logic [31:0] a, input logic [31:0] exp, input string n);
        begin
            axi_read(a);
            check32({30'h0, rd_resp}, {30'h0, OKAY}, {n, " resp"});
            check32(rd_data, exp, n);
        end
    endtask
    task rd_err(input logic [31:0] a, input string n);
        begin axi_read(a); check32({30'h0, rd_resp}, {30'h0, SLVERR}, n); end
    endtask
    // Poll HOST_STATUS done sticky (bounded).
    task poll_done(input string n);
        integer t; logic seen;
        begin
            seen = 0; t = 0;
            while (!seen && t < 100) begin
                axi_read(A_HSTATUS);
                if (rd_data[1]) seen = 1;
                t = t + 1;
            end
            check32({31'h0, seen}, 32'd1, n);
        end
    endtask
    task wait_stall_low(input string n);
        integer t;
        begin
            t = 0;
            while (cpu_stall && t < 400) begin @(posedge clk); t = t + 1; end
            check32({31'h0, cpu_stall}, 32'd0, n);
        end
    endtask

    integer k;
    initial begin
        for (k = 0; k < 256; k = k + 1) mem[k] = 32'hA500_0000 + k;
        repeat (5) @(posedge clk);
        @(negedge clk); rst_n = 1;
        repeat (4) @(posedge clk); // rst_sync_n release

        // Identity: legacy window and region alias agree.
        rd_ok(A_ID, 32'h4E43_4530, "legacy DEVICE_ID");
        rd_ok(A_VERSION, 32'h0001_0000, "legacy VERSION");
        rd_ok(32'h1000_0000, 32'h4E43_4530, "alias DEVICE_ID");

        // Decode boundaries through the real frontend.
        rd_err(32'h0000_0028, "legacy IRQ_STATUS offset SLVERR (D-legacy)");
        rd_err(32'h1000_1028, "alias probe 0x10001028 SLVERR (no 4K alias)");
        rd_err(32'h2000_1000, "alias probe 0x20001000 SLVERR (no 4K alias)");
        rd_err(32'h3000_1000, "alias probe 0x30001000 SLVERR (no 4K alias)");
        rd_err(32'h9000_0000, "unmapped region SLVERR");
        rd_err(32'h0000_1000, "SRAM window SLVERR (not implemented)");
        rd_err(32'h0000_F000, "legacy unmapped SLVERR");
        wr_err(A_ID, 32'h1, "DEVICE_ID write SLVERR");

        // Host registers.
        wr_ok(A_SCRATCH, 32'hDEAD_BEEF, "SCRATCH wr");
        rd_ok(A_SCRATCH, 32'hDEAD_BEEF, "SCRATCH rd");
        axi_write(A_SCRATCH, 32'h1234_5678, 4'b0011);
        check32({30'h0, wr_resp}, {30'h0, SLVERR}, "SCRATCH partial strobe SLVERR");
        rd_ok(A_SCRATCH, 32'hDEAD_BEEF, "SCRATCH unchanged on error");
        rd_err(32'h1000_0032, "misaligned host rd SLVERR");
        wr_ok(A_IRQ_EN, 32'hF, "IRQ_ENABLE all");
        wr_ok(A_HCTRL, 32'h1, "HOST_CTRL irq master on");
        rd_ok(A_HSTATUS, 32'h0, "HOST_STATUS idle");

        // Load operands (real CSR staging/commit contract).
        wr_ok(A_VEC_CFG, 32'h0000_FF01, "VECTOR_CONFIG");
        for (k = 0; k < 8; k = k + 1)
            wr_ok(A_VEC_DATA + k*4, 32'h0101_0101, "VECTOR_DATA");
        wr_ok(A_VEC_CMT, 32'h1, "VECTOR_COMMIT");
        wr_ok(A_MAT_CFG, 32'h0000_FF02, "MATRIX_CONFIG");
        for (k = 0; k < 8; k = k + 1)
            wr_ok(A_MAT_DATA + k*4, 32'h0101_0101, "MATRIX_DATA");
        wr_ok(A_MAT_CMT, 32'h1, "MATRIX_COMMIT");
        rd_ok(A_VMASK, 32'h2, "VECTOR_VALID_MASK");
        rd_ok(A_MMASK, 32'h4, "MATRIX_VALID_MASK");

        // Single real DOT4: COMMAND is the start; done/IRQ from glue.
        wr_ok(A_COMMAND, 32'h0000_2104, "COMMAND DOT4 legacy");
        poll_done("HOST_STATUS done after DOT4");
        check32({31'h0, irq}, 32'd1, "irq asserted on accel done");
        axi_read(A_IRQ_ST); check32(rd_data[0], 32'd1, "IRQ_STATUS accel bit");
        for (k = 0; k < 8; k = k + 1)
            rd_ok(A_ACC0 + k*4, 32'h4080_0000, "ACCUMULATOR 4.0");
        rd_ok(A_EXEC_CNT, 32'd1, "EXECUTE_COUNT 1");
        wr_ok(A_IRQ_ST, 32'h1, "IRQ_STATUS W1C");
        wr_ok(A_HSTATUS, 32'h2, "HOST_STATUS done W1C");
        check32({31'h0, irq}, 32'd0, "irq cleared");
        rd_ok(A_HSTATUS, 32'h0, "HOST_STATUS cleared");

        // Back-to-back burst: 3 executes overlap in the 3-stage pipeline.
        // Busy must stay up until the last update; exactly one done pulse.
        done_pulses = 0; count_done = 1;
        wr_ok(A_CMD_ALIAS, 32'h0000_2104, "burst COMMAND 1 alias");
        wr_ok(A_CMD_ALIAS, 32'h0000_2104, "burst COMMAND 2 alias");
        wr_ok(A_CMD_ALIAS, 32'h0000_2104, "burst COMMAND 3 alias");
        axi_read(A_HSTATUS);
        // Timing-sensitive by construction (pipeline latency > AXI write
        // spacing); if this ever reads busy=0 with done set, the burst
        // drained early and the check must be re-timed, not deleted.
        check32({31'h0, rd_data[0]}, 32'd1, "HOST_STATUS busy during burst drain");
        poll_done("HOST_STATUS done after burst");
        repeat (6) @(posedge clk);
        count_done = 0;
        check32(done_pulses, 32'd1, "exactly one done pulse for burst");
        rd_ok(A_ACC0, 32'h4180_0000, "ACCUMULATOR0 16.0 after burst");
        rd_ok(A_EXEC_CNT, 32'd4, "EXECUTE_COUNT 4");
        wr_ok(A_IRQ_ST, 32'h1, "burst IRQ W1C");
        wr_ok(A_HSTATUS, 32'h2, "burst done W1C");

        // Rejected command: SLVERR through frontend + error IRQ, no execute.
        wr_err(A_COMMAND, 32'h0000_2101, "bad opcode COMMAND SLVERR");
        axi_read(A_IRQ_ST); check32(rd_data[3], 32'd1, "IRQ_STATUS error bit");
        axi_read(A_HSTATUS); check32(rd_data[2], 32'd1, "HOST_STATUS error sticky");
        rd_ok(A_EXEC_CNT, 32'd4, "EXECUTE_COUNT unchanged on error");
        wr_ok(A_IRQ_ST, 32'h8, "error IRQ W1C");
        wr_ok(A_HSTATUS, 32'h4, "error sticky W1C");

        // Clear while busy: pipeline flush must not stick busy at 1.
        wr_ok(A_COMMAND, 32'h0000_2104, "COMMAND before clear");
        axi_write(A_CONTROL, 32'h2, 4'b0001); // accumulator clear, byte strobe
        check32({30'h0, wr_resp}, {30'h0, OKAY}, "CONTROL accum clear partial strobe OKAY");
        repeat (30) @(posedge clk);
        axi_read(A_HSTATUS);
        check32({31'h0, rd_data[0]}, 32'd0, "busy not stuck after clear-while-busy");
        rd_ok(A_ACC0, 32'h0, "ACCUMULATOR0 cleared");
        wr_ok(A_IRQ_ST, 32'hF, "post-clear IRQ W1C all");
        wr_ok(A_HSTATUS, 32'h6, "post-clear status W1C");
        // Operands survive accumulator clear; engine still works.
        wr_ok(A_COMMAND, 32'h0000_2104, "COMMAND after clear");
        poll_done("done after clear");
        rd_ok(A_ACC0, 32'h4080_0000, "ACCUMULATOR0 4.0 after clear");
        wr_ok(A_IRQ_ST, 32'h1, "post-clear IRQ W1C");
        wr_ok(A_HSTATUS, 32'h2, "post-clear done W1C");

        // DMA ch0 through AXI: 8 words mem[0..7] -> mem[64..71].
        wr_ok(A_DMA0 + 0, 32'h0000_0000, "DMA SRC");
        wr_ok(A_DMA0 + 4, 32'h0000_0100, "DMA DST");
        wr_ok(A_DMA0 + 8, 32'd8, "DMA LEN");
        wr_ok(A_DMA0 + 12, 32'h1, "DMA START");
        check32({31'h0, cpu_stall}, 32'd1, "cpu_stall during DMA");
        wait_stall_low("cpu_stall released after DMA");
        for (k = 0; k < 8; k = k + 1)
            check32(mem[64+k], 32'hA500_0000 + k, "DMA word copied");
        axi_read(A_DMA0 + 16); check32(rd_data[1], 32'd1, "DMA done sticky");
        axi_read(A_IRQ_ST); check32(rd_data[1], 32'd1, "IRQ_STATUS dma0 bit");
        wr_ok(A_IRQ_ST, 32'h2, "dma0 IRQ W1C");

        // DMA validation: zero length and unaligned SRC error, no stall.
        wr_ok(A_DMA0 + 8, 32'd0, "DMA LEN 0");
        wr_ok(A_DMA0 + 12, 32'h1, "DMA START zero-len");
        axi_read(A_DMA0 + 16); check32(rd_data[2], 32'd1, "DMA zero-len error sticky");
        wr_ok(A_IRQ_ST, 32'h8, "zero-len IRQ W1C");
        wr_ok(A_DMA0 + 0, 32'h0000_0002, "DMA SRC unaligned");
        wr_ok(A_DMA0 + 8, 32'd4, "DMA LEN 4");
        wr_ok(A_DMA0 + 12, 32'h1, "DMA START unaligned");
        axi_read(A_DMA0 + 16); check32(rd_data[2], 32'd1, "DMA unaligned error sticky");
        check32({31'h0, cpu_stall}, 32'd0, "no stall on rejected DMA");
        wr_ok(A_IRQ_ST, 32'h8, "unaligned IRQ W1C");
        wr_ok(A_DMA0 + 0, 32'h0000_0000, "DMA SRC restored");

        // DMA memory-error abort: no spurious write, stall releases.
        mem_err_inject = 1;
        wr_ok(A_DMA0 + 4, 32'h0000_0300, "DMA DST err test");
        wr_ok(A_DMA0 + 12, 32'h1, "DMA START mem-err");
        wait_stall_low("stall released on mem error");
        mem_err_inject = 0;
        axi_read(A_DMA0 + 16); check32(rd_data[2], 32'd1, "DMA mem-error sticky");
        check32(mem[192], 32'hA500_00C0, "DMA mem-error no write");
        wr_ok(A_IRQ_ST, 32'h8, "mem-err IRQ W1C");

        // Soft reset mid-DMA with response held: channel must not resurrect.
        mem_hold = 1;
        wr_ok(A_DMA0 + 4, 32'h0000_0200, "DMA DST soft-reset test");
        wr_ok(A_DMA0 + 12, 32'h1, "DMA START held rsp");
        check32({31'h0, cpu_stall}, 32'd1, "stall before soft reset");
        wr_ok(A_HCTRL, 32'h3, "HOST_CTRL soft reset mid-DMA");
        check32({31'h0, cpu_stall}, 32'd0, "stall dropped by soft reset");
        rd_ok(A_IRQ_ST, 32'h0, "IRQ_STATUS after soft reset");
        rd_ok(A_DMA0 + 16, 32'h0, "DMA status after soft reset");
        mem_hold = 0;
        repeat (10) @(posedge clk);
        check32({31'h0, cpu_stall}, 32'd0, "DMA does not resurrect after soft reset");
        check32(mem[128], 32'hA500_0080, "held DMA wrote nothing");
        check32({31'h0, irq}, 32'd0, "irq low after soft reset");

        // Simultaneous AXI read + write through real frontend/router.
        fork
            axi_write(A_SCRATCH, 32'hCAFE_F00D, 4'b1111);
            axi_read(A_ID);
        join
        check32({30'h0, wr_resp}, {30'h0, OKAY}, "simultaneous wr resp");
        check32(rd_data, 32'h4E43_4530, "simultaneous rd data");
        rd_ok(A_SCRATCH, 32'hCAFE_F00D, "SCRATCH after simultaneous");

        // B-channel backpressure: BVALID/BRESP stable while BREADY low.
        @(negedge clk); bready = 0;
        fork
            axi_write(A_SCRATCH, 32'h0BAD_F00D, 4'b1111);
            begin
                wait (bvalid === 1'b1);
                repeat (3) @(posedge clk);
                check32({31'h0, bvalid}, 32'd1, "BVALID held under backpressure");
                check32({30'h0, bresp}, {30'h0, OKAY}, "BRESP stable under backpressure");
                @(negedge clk); bready = 1;
            end
        join
        repeat (2) @(posedge clk); // let the held B handshake complete
        rd_ok(A_SCRATCH, 32'h0BAD_F00D, "SCRATCH after B backpressure");

        // Peripheral divider storage through AXI.
        wr_ok(A_UART_DIV, 32'd434, "UART div wr");
        rd_ok(A_UART_DIV, 32'd434, "UART div rd");
        wr_ok(A_I2C_DIV, 32'd99, "I2C div wr");
        rd_ok(A_I2C_DIV, 32'd99, "I2C div rd");

        if (errors == 0)
            $display("PASS tb_nce_axi_host_if_top: %0d checks, 0 errors", checks);
        else
            $display("FAIL tb_nce_axi_host_if_top: %0d checks, %0d errors", checks, errors);
        $finish;
    end
endmodule
`default_nettype wire
