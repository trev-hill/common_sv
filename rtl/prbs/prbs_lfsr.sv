`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/prbs/prbs_lfsr.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Generates a PRBS output word and next state from the current LFSR state.
// Key Behavior:
//   - Reusable combinational PRBS engine. Given the current LFSR state, it produces
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module prbs_lfsr #(
  parameter int DATA_WIDTH = 32,
  parameter prbs_pkg::prbs_poly_e PRBS_SEL = prbs_pkg::PRBS31
) (
  input  logic [30:0]          state_in,
  output logic [DATA_WIDTH-1:0] data_out,
  output logic [30:0]          state_out
);

  import prbs_pkg::*;

  int bit_idx;
  logic [30:0] state_work;

  initial begin
    if (DATA_WIDTH < 1)
      $fatal(1, "prbs_lfsr DATA_WIDTH must be >= 1");
  end

  always_comb begin
    state_work = prbs_sanitize_seed(PRBS_SEL, state_in);

    for (bit_idx = 0; bit_idx < DATA_WIDTH; bit_idx++) begin
      data_out[bit_idx] = prbs_output_bit(PRBS_SEL, state_work);
      state_work = prbs_step_state(PRBS_SEL, state_work);
    end

    state_out = state_work;
  end

endmodule
