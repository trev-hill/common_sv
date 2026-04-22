`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/bitops/priority_encoder.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Finds the lowest asserted bit and its index.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module priority_encoder #(
  parameter int WIDTH = 8,
  localparam int INDEX_WIDTH = (WIDTH > 1) ? $clog2(WIDTH) : 1
) (
  input  logic [WIDTH-1:0] in,
  output logic                   valid,
  output logic [INDEX_WIDTH-1:0] index
);

  integer idx;

  always_comb begin
    valid = 1'b0;
    index = '0;

    for (idx = 0; idx < WIDTH; idx++) begin
      if (in[idx]) begin
        valid = 1'b1;
        index = INDEX_WIDTH'(idx);
      end
    end
  end

endmodule
