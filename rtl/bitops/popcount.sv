`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/bitops/popcount.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Counts asserted bits in an input vector.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module popcount #(
  parameter int WIDTH = 8
) (
  input  logic [WIDTH-1:0] in,
  output logic [$clog2(WIDTH + 1)-1:0] count
);

  integer idx;

  always_comb begin
    count = '0;
    for (idx = 0; idx < WIDTH; idx++) begin
      count += in[idx];
    end
  end

endmodule
