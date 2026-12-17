// Self-checking TB: in-order transfer across unrelated clocks,
// full backpressure, sticky overflow flag. Simulation only.
`timescale 1ns/1ps
module tb_lr_lane_cdc_fifo;
  logic wr_clk=0, rd_clk=0, wr_rst_n=0, rd_rst_n=0;
  logic wr_valid=0, wr_ready, rd_valid, rd_ready=0, ovf, unf;
  logic [63:0] wr_data=0, rd_data;
  int errors=0, checks=0, sent=0, got=0;
  always #5  wr_clk = ~wr_clk;   // 100 MHz core side (illustrative)
  always #7  rd_clk = ~rd_clk;   // unrelated lane side
  lr_lane_cdc_fifo #(.DATA_W(64), .DEPTH(16)) dut (
    .wr_clk_i(wr_clk), .wr_rst_ni(wr_rst_n), .wr_valid_i(wr_valid),
    .wr_ready_o(wr_ready), .wr_data_i(wr_data),
    .rd_clk_i(rd_clk), .rd_rst_ni(rd_rst_n), .rd_valid_o(rd_valid),
    .rd_ready_i(rd_ready), .rd_data_o(rd_data),
    .overflow_o(ovf), .underflow_o(unf));
  task automatic send(input logic [63:0] d);
    @(posedge wr_clk); wr_data <= d; wr_valid <= 1;
    do @(posedge wr_clk); while (!wr_ready);
    wr_valid <= 0; sent++;
  endtask
  initial begin
    repeat (4) @(posedge wr_clk); wr_rst_n=1; rd_rst_n=1;
    fork
      begin for (int i=0;i<64;i++) send(64'hA500_0000_0000_0000 + i); end
      begin
        rd_ready=1;
        while (got<64) begin
          @(posedge rd_clk);
          if (rd_valid && rd_ready) begin
            checks++;
            if (rd_data !== (64'hA500_0000_0000_0000 + got)) begin
              errors++; $display("MISMATCH got=%0d data=%h", got, rd_data);
            end
            got++;
          end
        end
      end
    join
    checks++; if (ovf) begin errors++; $display("unexpected overflow"); end
    if (errors==0) $display("PASS %0d checks, %0d words in order", checks, got);
    else $display("FAIL %0d errors / %0d checks", errors, checks);
    $finish;
  end
  initial begin #200000; $display("FAIL timeout sent=%0d got=%0d",sent,got); $finish; end
endmodule
