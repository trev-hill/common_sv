`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/timing/clk_divider.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Divides the input clock to generate a slower free-running toggle.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module clk_divider #(
  parameter int DIVISOR = 4,
  localparam int HALF_PERIOD = (DIVISOR + 1) / 2,
  localparam int COUNT_WIDTH = (HALF_PERIOD > 1) ? $clog2(HALF_PERIOD) : 1
) (
  input  logic clk,
  input  logic rst,
  output logic clk_out
);

  logic [COUNT_WIDTH-1:0] count;

  initial begin
    if (DIVISOR < 2)
      $fatal(1, "clk_divider DIVISOR must be >= 2");
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      count   <= '0;
      clk_out <= 1'b0;
    end else begin
      if (count == COUNT_WIDTH'(HALF_PERIOD - 1)) begin
        count   <= '0;
        clk_out <= ~clk_out;
      end else begin
        count <= count + 1'b1;
      end
    end
  end

endmodule
