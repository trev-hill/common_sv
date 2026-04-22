`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/prbs/rv_prbs_parallel.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Generates a lane-based PRBS ready/valid traffic source.
// Key Behavior:
//   - Ready/valid PRBS source using one PRBS lane per output bit. Each lane runs
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_prbs_parallel #(
  parameter int DATA_WIDTH = 32,
  parameter prbs_pkg::prbs_poly_e PRBS_SEL = prbs_pkg::PRBS31,
  parameter bit INVERT = 1'b0
) (
  input  logic clk,
  input  logic rst,
  input  logic clk_en,
  input  logic [30:0] seed,
  input  logic        seed_load,
  stream_if.source source
);

  import prbs_pkg::*;

  logic [30:0] state_reg [DATA_WIDTH-1:0];
  logic [30:0] next_state [DATA_WIDTH-1:0];
  logic [30:0] lane_seed [DATA_WIDTH-1:0];
  logic [DATA_WIDTH-1:0] prbs_word;
  logic                  transfer;
  logic                  valid_reg;
  genvar                 bit_idx;
  integer                lane_idx;

  initial begin
    if (DATA_WIDTH < 1)
      $fatal(1, "rv_prbs_parallel DATA_WIDTH must be >= 1");
    if ($bits(source.data) != DATA_WIDTH)
      $fatal(1, "rv_prbs_parallel DATA_WIDTH must match stream_if data width");
  end

  generate
    for (bit_idx = 0; bit_idx < DATA_WIDTH; bit_idx++) begin : g_lane
      assign lane_seed[bit_idx] = prbs_lane_seed(PRBS_SEL, seed, bit_idx);
      assign prbs_word[bit_idx] = prbs_output_bit(PRBS_SEL, state_reg[bit_idx]);
      assign next_state[bit_idx] = prbs_step_state(PRBS_SEL, state_reg[bit_idx]);
    end
  endgenerate

  assign transfer = source.valid && source.ready;

  assign source.valid = valid_reg;
  assign source.data  = INVERT ? ~prbs_word : prbs_word;
  assign source.last  = 1'b0;
  assign source.id    = '0;
  assign source.user  = '0;

  always_ff @(posedge clk) begin
    if (rst) begin
      valid_reg <= 1'b0;
      for (lane_idx = 0; lane_idx < DATA_WIDTH; lane_idx++) begin
        state_reg[lane_idx] <= lane_seed[lane_idx];
      end
    end else if (seed_load) begin
      valid_reg <= 1'b1;
      for (lane_idx = 0; lane_idx < DATA_WIDTH; lane_idx++) begin
        state_reg[lane_idx] <= lane_seed[lane_idx];
      end
    end else if (transfer) begin
      if (clk_en) begin
        valid_reg <= 1'b1;
      end else begin
        valid_reg <= 1'b0;
      end
      for (lane_idx = 0; lane_idx < DATA_WIDTH; lane_idx++) begin
        state_reg[lane_idx] <= next_state[lane_idx];
      end
    end else if (!valid_reg && clk_en) begin
      valid_reg <= 1'b1;
    end
  end

endmodule
