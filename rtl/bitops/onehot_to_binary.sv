`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/bitops/onehot_to_binary.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Converts a one-hot vector into a binary index.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module onehot_to_binary #(
  parameter int WIDTH = 8,
  localparam int INDEX_WIDTH = (WIDTH > 1) ? $clog2(WIDTH) : 1
) (
  input  logic [WIDTH-1:0] in,
  output logic [INDEX_WIDTH-1:0] out
);

  integer idx;

  always_comb begin
    out = '0;

    for (idx = 0; idx < WIDTH; idx++) begin
      if (in[idx]) begin
        out = INDEX_WIDTH'(idx);
      end
    end
  end

endmodule
