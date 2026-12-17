// Lane clock-domain crossing FIFO: core clock -> lane/PHY clock.
// Gray-coded pointers, two-flop synchronisers. Partner-neutral:
// no PHY, driver, or photonics vendor assumption is encoded here.
// NOT signoff evidence: CDC/RDC tool report still required.
`timescale 1ns/1ps
module lr_lane_cdc_fifo #(
  parameter int DATA_W = 64,
  parameter int DEPTH  = 16,          // must be power of two
  parameter int ADDR_W = $clog2(DEPTH)
) (
  input  logic              wr_clk_i,
  input  logic              wr_rst_ni,
  input  logic              wr_valid_i,
  output logic              wr_ready_o,
  input  logic [DATA_W-1:0] wr_data_i,
  input  logic              rd_clk_i,
  input  logic              rd_rst_ni,
  output logic              rd_valid_o,
  input  logic              rd_ready_i,
  output logic [DATA_W-1:0] rd_data_o,
  output logic              overflow_o,   // sticky, wr domain
  output logic              underflow_o   // sticky, rd domain
);
  localparam int PTR_W = ADDR_W + 1;
  logic [DATA_W-1:0] mem_q [DEPTH];
  logic [PTR_W-1:0]  wr_ptr_q, rd_ptr_q;
  logic [PTR_W-1:0]  wr_gray_q, rd_gray_q;
  logic [PTR_W-1:0]  rd_gray_sync1_q, rd_gray_sync2_q;
  logic [PTR_W-1:0]  wr_gray_sync1_q, wr_gray_sync2_q;
  logic full, empty, wr_fire, rd_fire;

  function automatic logic [PTR_W-1:0] bin2gray(input logic [PTR_W-1:0] b);
    return b ^ (b >> 1);
  endfunction

  assign full  = (bin2gray(wr_ptr_q + PTR_W'(1)) ==
                  {~rd_gray_sync2_q[PTR_W-1:PTR_W-2], rd_gray_sync2_q[PTR_W-3:0]});
  assign empty = (rd_gray_q == wr_gray_sync2_q);
  assign wr_ready_o = !full;
  assign rd_valid_o = !empty;
  assign wr_fire = wr_valid_i && wr_ready_o;
  assign rd_fire = rd_valid_o && rd_ready_i;
  assign rd_data_o = mem_q[rd_ptr_q[ADDR_W-1:0]];

  always_ff @(posedge wr_clk_i or negedge wr_rst_ni) begin
    if (!wr_rst_ni) begin
      wr_ptr_q <= '0; wr_gray_q <= '0;
      rd_gray_sync1_q <= '0; rd_gray_sync2_q <= '0; overflow_o <= 1'b0;
    end else begin
      rd_gray_sync1_q <= rd_gray_q;
      rd_gray_sync2_q <= rd_gray_sync1_q;
      if (wr_fire) begin
        mem_q[wr_ptr_q[ADDR_W-1:0]] <= wr_data_i;
        wr_ptr_q  <= wr_ptr_q + PTR_W'(1);
        wr_gray_q <= bin2gray(wr_ptr_q + PTR_W'(1));
      end
      if (wr_valid_i && full) overflow_o <= 1'b1;
    end
  end

  always_ff @(posedge rd_clk_i or negedge rd_rst_ni) begin
    if (!rd_rst_ni) begin
      rd_ptr_q <= '0; rd_gray_q <= '0;
      wr_gray_sync1_q <= '0; wr_gray_sync2_q <= '0; underflow_o <= 1'b0;
    end else begin
      wr_gray_sync1_q <= wr_gray_q;
      wr_gray_sync2_q <= wr_gray_sync1_q;
      if (rd_fire) begin
        rd_ptr_q  <= rd_ptr_q + PTR_W'(1);
        rd_gray_q <= bin2gray(rd_ptr_q + PTR_W'(1));
      end
      if (rd_ready_i && empty) underflow_o <= 1'b1;
    end
  end
endmodule
