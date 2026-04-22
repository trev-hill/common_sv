`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/timing/rate_gen_frac.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Generates fractional-rate pulses using an accumulator overflow.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rate_gen_frac #(
  parameter int ACCUM_WIDTH = 32,
  parameter int RATE        = 32'h01000000
) (
  input  logic clk,
  input  logic rst,
  input  logic enable,
  output logic pulse
);

  logic [ACCUM_WIDTH-1:0] accum;
  logic [ACCUM_WIDTH:0] accum_next;
  localparam logic [ACCUM_WIDTH:0] RATE_VALUE = RATE;

  initial begin
    if (ACCUM_WIDTH < 1)
      $fatal(1, "rate_gen_frac ACCUM_WIDTH must be >= 1");
    if (RATE < 0)
      $fatal(1, "rate_gen_frac RATE must be >= 0");
  end

  always_comb begin
    accum_next = {1'b0, accum} + RATE_VALUE;
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      accum <= '0;
      pulse <= 1'b0;
    end else begin
      pulse <= 1'b0;

      if (enable) begin
        accum <= accum_next[ACCUM_WIDTH-1:0];
        pulse <= accum_next[ACCUM_WIDTH];
      end
    end
  end

endmodule
