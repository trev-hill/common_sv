`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/prbs/prbs_parallel_chk.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Passively monitors a lane-based PRBS stream and checks it against the expected parallel sequence.
// Key Behavior:
//   - Observes ready/valid transfers without driving backpressure.
//   - Samples the runtime seed on reset to initialize expected lane state.
//   - sticky_error latches high after the first detected mismatch until reset.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module prbs_parallel_chk #(
  parameter int DATA_WIDTH = 32,
  parameter prbs_pkg::prbs_poly_e PRBS_SEL = prbs_pkg::PRBS31,
  parameter bit INVERT = 1'b0,
  parameter int COUNT_WIDTH = 32
) (
  input  logic clk,
  input  logic rst,
  input  logic [30:0] seed,
  stream_if.monitor stream,
  output logic match,
  output logic error,
  output logic sticky_error,
  output logic [COUNT_WIDTH-1:0] error_count,
  output logic locked,
  output logic first_error_valid,
  output logic [DATA_WIDTH-1:0] first_error_expected,
  output logic [DATA_WIDTH-1:0] first_error_actual
);

  import prbs_pkg::*;

  logic [30:0] state_reg [DATA_WIDTH-1:0];
  logic [30:0] next_state [DATA_WIDTH-1:0];
  logic [30:0] lane_seed [DATA_WIDTH-1:0];
  logic [DATA_WIDTH-1:0] prbs_word;
  logic                  transfer;
  logic                  match_comb;
  logic                  error_comb;
  genvar                 bit_idx;
  integer                lane_idx;

  initial begin
    if (DATA_WIDTH < 1)
      $fatal(1, "prbs_parallel_chk DATA_WIDTH must be >= 1");
    if ($bits(stream.data) != DATA_WIDTH)
      $fatal(1, "prbs_parallel_chk DATA_WIDTH must match stream_if data width");
    if (COUNT_WIDTH < 1)
      $fatal(1, "prbs_parallel_chk COUNT_WIDTH must be >= 1");
  end

  generate
    for (bit_idx = 0; bit_idx < DATA_WIDTH; bit_idx++) begin : g_lane
      assign lane_seed[bit_idx] = prbs_lane_seed(PRBS_SEL, seed, bit_idx);
      assign prbs_word[bit_idx] = prbs_output_bit(PRBS_SEL, state_reg[bit_idx]);
      assign next_state[bit_idx] = prbs_step_state(PRBS_SEL, state_reg[bit_idx]);
    end
  endgenerate

  assign transfer = stream.valid && stream.ready;
  assign match_comb = transfer && (stream.data == (INVERT ? ~prbs_word : prbs_word));
  assign error_comb = transfer && (stream.data != (INVERT ? ~prbs_word : prbs_word));

  assign match = match_comb;
  assign error = error_comb;

  always_ff @(posedge clk) begin
    if (rst) begin
      sticky_error <= 1'b0;
      error_count <= '0;
      locked <= 1'b0;
      first_error_valid <= 1'b0;
      first_error_expected <= '0;
      first_error_actual <= '0;
      for (lane_idx = 0; lane_idx < DATA_WIDTH; lane_idx++) begin
        state_reg[lane_idx] <= lane_seed[lane_idx];
      end
    end else if (transfer) begin
      locked <= match_comb;
      for (lane_idx = 0; lane_idx < DATA_WIDTH; lane_idx++) begin
        state_reg[lane_idx] <= next_state[lane_idx];
      end

      if (error_comb) begin
        sticky_error <= 1'b1;
        error_count <= error_count + COUNT_WIDTH'(1);
        if (!first_error_valid) begin
          first_error_valid <= 1'b1;
          first_error_expected <= INVERT ? ~prbs_word : prbs_word;
          first_error_actual <= stream.data;
        end
      end
    end
  end

endmodule
