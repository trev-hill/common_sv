`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/bitops/bit_reverse.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Reverses the bit ordering of a vector.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module bit_reverse #(
  parameter int WIDTH = 8
) (
  input  logic [WIDTH-1:0] in,
  output logic [WIDTH-1:0] out
);

  integer idx;

  always_comb begin
    for (idx = 0; idx < WIDTH; idx++) begin
      out[idx] = in[WIDTH-1-idx];
    end
  end

endmodule
