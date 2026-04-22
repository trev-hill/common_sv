`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/prbs/rv_prbs_unrolled.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Generates a serial-equivalent unrolled PRBS ready/valid traffic source.
// Key Behavior:
//   - Ready/valid PRBS source using a combinational unroll across DATA_WIDTH bits.
//   - u_prbs_lfsr (prbs_lfsr) : Generates a PRBS word and next state from the current state
// Submodules  :
//   - u_prbs_lfsr (prbs_lfsr) : Generates a PRBS word and next state from the current state
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_prbs_unrolled #(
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

  logic [30:0] state_reg;
  logic [30:0] next_state;
  logic [30:0] sanitized_seed;
  logic [DATA_WIDTH-1:0] prbs_word;
  logic                  transfer;
  logic                  valid_reg;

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
      $fatal(1, "rv_prbs_unrolled DATA_WIDTH must be >= 1");
    if ($bits(source.data) != DATA_WIDTH)
      $fatal(1, "rv_prbs_unrolled DATA_WIDTH must match stream_if data width");
  end

  assign sanitized_seed = prbs_sanitize_seed(PRBS_SEL, seed);
  assign transfer = source.valid && source.ready;

  assign source.valid = valid_reg;
  assign source.data  = INVERT ? ~prbs_word : prbs_word;
  assign source.last  = 1'b0;
  assign source.id    = '0;
  assign source.user  = '0;

  always_ff @(posedge clk) begin
    if (rst) begin
      state_reg <= sanitized_seed;
      valid_reg <= 1'b0;
    end else if (seed_load) begin
      state_reg <= sanitized_seed;
      valid_reg <= 1'b1;
    end else if (transfer) begin
      state_reg <= next_state;
      if (clk_en) begin
        valid_reg <= 1'b1;
      end else begin
        valid_reg <= 1'b0;
      end
    end else if (!valid_reg && clk_en) begin
      valid_reg <= 1'b1;
    end
  end

endmodule
