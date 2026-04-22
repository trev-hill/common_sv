`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/bitops/trailing_zero_count.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Counts trailing zero bits in an input vector.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module trailing_zero_count #(
  parameter int WIDTH = 8,
  localparam int COUNT_WIDTH = $clog2(WIDTH + 1)
) (
  input  logic [WIDTH-1:0] in,
  output logic [COUNT_WIDTH-1:0] count
);

  integer idx;

  always_comb begin
    count = COUNT_WIDTH'(WIDTH);

    for (idx = 0; idx < WIDTH; idx++) begin
      if (in[idx]) begin
        count = COUNT_WIDTH'(idx);
        break;
      end
    end
  end

endmodule
