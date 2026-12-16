// tb_lr_pad_bridge.v -- bridge vs mock AXI4-Lite slave (not real fabric).
`timescale 1ns/1ps
`default_nettype none
module tb_lr_pad_bridge;
    reg clk=0, rst_n=0;
    always #5 clk = ~clk;
    reg [7:0] rx_data; reg rx_valid; wire rx_ready;
    wire [7:0] tx_data; wire tx_valid; reg tx_ready=1;
    wire [31:0] awaddr,wdata,araddr; wire [3:0] wstrb;
    wire awvalid,wvalid,bready,arvalid,rready;
    reg awready,wready,bvalid,arready,rvalid;
    reg [1:0] bresp,rresp; reg [31:0] rdata;
    wire [15:0] c_ok,c_crc,c_axi,c_to; wire busy;
    integer checks=0, errors=0;
    reg stall_slave=0;

    lr_pad_bridge #(.TIMEOUT_CYCLES(50)) dut (
        .clk_i(clk),.rst_ni(rst_n),
        .rx_data_i(rx_data),.rx_valid_i(rx_valid),.rx_ready_o(rx_ready),
        .tx_data_o(tx_data),.tx_valid_o(tx_valid),.tx_ready_i(tx_ready),
        .m_axi_awaddr_o(awaddr),.m_axi_awvalid_o(awvalid),.m_axi_awready_i(awready),
        .m_axi_wdata_o(wdata),.m_axi_wstrb_o(wstrb),.m_axi_wvalid_o(wvalid),
        .m_axi_wready_i(wready),.m_axi_bresp_i(bresp),.m_axi_bvalid_i(bvalid),
        .m_axi_bready_o(bready),.m_axi_araddr_o(araddr),.m_axi_arvalid_o(arvalid),
        .m_axi_arready_i(arready),.m_axi_rdata_i(rdata),.m_axi_rresp_i(rresp),
        .m_axi_rvalid_i(rvalid),.m_axi_rready_o(rready),
        .cnt_frames_ok_o(c_ok),.cnt_crc_err_o(c_crc),.cnt_axi_err_o(c_axi),
        .cnt_timeout_o(c_to),.busy_o(busy));

    // mock slave: 4KB window 0x1000_0000, else SLVERR; misaligned SLVERR
    reg [31:0] mem [0:1023];
    reg [31:0] aw_q, w_q; reg aw_got, w_got;
    integer i;
    initial begin for(i=0;i<1024;i=i+1) mem[i]=0; end
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            awready<=0;wready<=0;bvalid<=0;arready<=0;rvalid<=0;
            bresp<=0;rresp<=0;rdata<=0;aw_got<=0;w_got<=0;aw_q<=0;w_q<=0;
        end else if(!stall_slave) begin
            awready<=awvalid&&!aw_got; wready<=wvalid&&!w_got;
            if(awvalid&&awready) begin aw_q<=awaddr; aw_got<=1; end
            if(wvalid&&wready) begin w_q<=wdata; w_got<=1; end
            if(aw_got&&w_got&&!bvalid) begin
                if(aw_q[31:12]==20'h10000 && aw_q[1:0]==0) begin
                    mem[aw_q[11:2]]<=w_q; bresp<=0;
                end else bresp<=2'b10;
                bvalid<=1;
            end
            if(bvalid&&bready) begin bvalid<=0; aw_got<=0; w_got<=0; end
            arready<=arvalid&&!rvalid;
            if(arvalid&&arready) begin
                if(araddr[31:12]==20'h10000 && araddr[1:0]==0) begin
                    rdata<=mem[araddr[11:2]]; rresp<=0;
                end else begin rdata<=32'hDEAD_BEEF; rresp<=2'b10; end
                rvalid<=1;
            end
            if(rvalid&&rready) rvalid<=0;
        end
    end

    function [7:0] crc8_next; input [7:0] crc; input [7:0] d;
        integer k; reg [7:0] c;
        begin c=crc^d; for(k=0;k<8;k=k+1)
            c=c[7]?((c<<1)^8'h07):(c<<1); crc8_next=c; end
    endfunction

    task send_byte; input [7:0] b; begin
        @(negedge clk); rx_data=b; rx_valid=1;
        @(posedge clk); #1;
        while(!rx_ready) begin @(posedge clk); #1; end
        @(negedge clk); rx_valid=0;
    end endtask

    reg [7:0] rsp [0:7];
    task recv_rsp; integer n; begin
        n=0;
        while(n<8) begin
            @(posedge clk); #1;
            if(tx_valid&&tx_ready) begin rsp[n]=tx_data; n=n+1; end
        end
    end endtask

    task do_frame; input [7:0] typ; input [7:0] seq;
        input [31:0] addr; input [31:0] data; input corrupt;
        reg [7:0] crc; integer n; reg [7:0] bytes [0:9];
        begin
            bytes[0]=typ; bytes[1]=seq;
            bytes[2]=addr[31:24];bytes[3]=addr[23:16];
            bytes[4]=addr[15:8];bytes[5]=addr[7:0];
            bytes[6]=data[31:24];bytes[7]=data[23:16];
            bytes[8]=data[15:8];bytes[9]=data[7:0];
            crc=0; for(n=0;n<10;n=n+1) crc=crc8_next(crc,bytes[n]);
            if(corrupt) crc=crc^8'hFF;
            fork
                begin
                    send_byte(8'hA5);
                    for(n=0;n<10;n=n+1) send_byte(bytes[n]);
                    send_byte(crc);
                end
                recv_rsp;
            join
        end
    endtask

    task check; input cond; input [255:0] name; begin
        checks=checks+1;
        if(!cond) begin errors=errors+1; $display("FAIL %0s",name); end
    end endtask

    initial begin
        rx_data=0; rx_valid=0;
        repeat(4) @(posedge clk); rst_n=1; repeat(4) @(posedge clk);
        // garbage before SOF dropped, then write
        send_byte(8'h00); send_byte(8'h55);
        do_frame(8'h01,8'h11,32'h1000_0028,32'hCAFE_1234,0);
        check(rsp[0]==8'h5A&&rsp[1]==0&&rsp[2]==8'h11,"write ok rsp");
        check(mem[10]==32'hCAFE_1234,"write landed");
        // read back
        do_frame(8'h02,8'h12,32'h1000_0028,0,0);
        check(rsp[1]==0&&rsp[2]==8'h12,"read ok rsp");
        check({rsp[3],rsp[4],rsp[5],rsp[6]}==32'hCAFE_1234,"read data");
        // loopback echo, no bus
        do_frame(8'h03,8'h13,0,32'h0123_4567,0);
        check(rsp[1]==0&&{rsp[3],rsp[4],rsp[5],rsp[6]}==32'h0123_4567,"loopback");
        // crc corrupt: error, no write
        do_frame(8'h01,8'h14,32'h1000_0028,32'hFFFF_FFFF,1);
        check(rsp[1]==8'h02,"crc err status");
        check(mem[10]==32'hCAFE_1234,"crc no write");
        // unmapped -> bus error
        do_frame(8'h02,8'h15,32'h4000_0000,0,0);
        check(rsp[1]==8'h01,"unmapped bus err");
        // misaligned -> bus error
        do_frame(8'h01,8'h16,32'h1000_0029,32'h1,0);
        check(rsp[1]==8'h01,"misaligned bus err");
        // bad type
        do_frame(8'h09,8'h17,0,0,0);
        check(rsp[1]==8'h03,"bad type");
        // timeout: stall slave
        stall_slave=1;
        do_frame(8'h02,8'h18,32'h1000_0028,0,0);
        check(rsp[1]==8'h04,"timeout status");
        stall_slave=0; repeat(10) @(posedge clk);
        // recovery after timeout: loopback works (AXI may have stale
        // arvalid cleared by bridge; slave state reset by rst below)
        rst_n=0; repeat(4) @(posedge clk); rst_n=1; repeat(4) @(posedge clk);
        do_frame(8'h03,8'h19,0,32'hA5A5_A5A5,0);
        check(rsp[1]==0,"post-reset loopback");
        check(c_ok>=1,"counter ok"); // counters reset with rst, loopback=1
        if(errors==0) $display("PASS tb_lr_pad_bridge: %0d checks, 0 errors",checks);
        else $display("FAIL tb_lr_pad_bridge: %0d checks, %0d errors",checks,errors);
        $finish;
    end
    initial begin #200000; $display("FAIL tb_lr_pad_bridge watchdog"); $finish; end
endmodule
`default_nettype wire
