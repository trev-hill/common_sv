`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/prbs/prbs_unrolled_chk.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Passively monitors a serial-equivalent unrolled PRBS stream and checks it against the expected sequence.
// Key Behavior:
//   - Observes ready/valid transfers without driving backpressure.
//   - Samples the runtime seed on reset to initialize expected PRBS state.
//   - sticky_error latches high after the first detected mismatch until reset.
//   - u_prbs_lfsr (prbs_lfsr) : Generates a PRBS word and next state from the current state
// Submodules  :
//   - u_prbs_lfsr (prbs_lfsr) : Generates a PRBS word and next state from the current state
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module prbs_unrolled_chk #(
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

  logic [30:0] state_reg;
  logic [30:0] next_state;
  logic [30:0] sanitized_seed;
  logic [DATA_WIDTH-1:0] prbs_word;
  logic [DATA_WIDTH-1:0] expected_word;
  logic                  transfer;
  logic                  match_comb;
  logic                  error_comb;

  prbs_lfsr #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_prbs_lfsr (
    .state_in (state_reg),
    .data_out (prbs_word),
    .state_out(next_state)
  );

  initial begin
    if (DATA_WIDTH < 1)
      $fatal(1, "prbs_unrolled_chk DATA_WIDTH must be >= 1");
    if ($bits(stream.data) != DATA_WIDTH)
      $fatal(1, "prbs_unrolled_chk DATA_WIDTH must match stream_if data width");
    if (COUNT_WIDTH < 1)
      $fatal(1, "prbs_unrolled_chk COUNT_WIDTH must be >= 1");
  end

  assign sanitized_seed = prbs_sanitize_seed(PRBS_SEL, seed);
  assign transfer = stream.valid && stream.ready;
  assign expected_word = INVERT ? ~prbs_word : prbs_word;
  assign match_comb = transfer && (stream.data == expected_word);
  assign error_comb = transfer && (stream.data != expected_word);

  assign match = match_comb;
  assign error = error_comb;

  always_ff @(posedge clk) begin
    if (rst) begin
      state_reg     <= sanitized_seed;
      sticky_error  <= 1'b0;
      error_count   <= '0;
      locked        <= 1'b0;
      first_error_valid <= 1'b0;
      first_error_expected <= '0;
      first_error_actual <= '0;
    end else if (transfer) begin
      state_reg <= next_state;
      locked <= match_comb;

      if (error_comb) begin
        sticky_error <= 1'b1;
        error_count <= error_count + COUNT_WIDTH'(1);
        if (!first_error_valid) begin
          first_error_valid <= 1'b1;
          first_error_expected <= expected_word;
          first_error_actual <= stream.data;
        end
      end
    end
  end

endmodule
