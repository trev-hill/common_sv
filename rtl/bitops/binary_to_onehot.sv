`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/bitops/binary_to_onehot.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Converts a binary index into a one-hot vector.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module binary_to_onehot #(
  parameter int WIDTH = 8,
  localparam int INDEX_WIDTH = (WIDTH > 1) ? $clog2(WIDTH) : 1
) (
  input  logic [INDEX_WIDTH-1:0] in,
  output logic [WIDTH-1:0] out
);

  always_comb begin
    out = '0;
    if (in < WIDTH) begin
      out[in] = 1'b1;
    end
  end

endmodule
