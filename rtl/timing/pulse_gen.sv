`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/timing/pulse_gen.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Generates a periodic one-cycle pulse when enabled.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module pulse_gen #(
  parameter int PERIOD = 4,
  localparam int COUNT_WIDTH = (PERIOD > 1) ? $clog2(PERIOD) : 1
) (
  input  logic clk,
  input  logic rst,
  input  logic enable,
  output logic pulse
);

  logic [COUNT_WIDTH-1:0] count;

  initial begin
    if (PERIOD < 1)
      $fatal(1, "pulse_gen PERIOD must be >= 1");
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      count <= '0;
      pulse <= 1'b0;
    end else begin
      pulse <= 1'b0;

      if (enable) begin
        if (count == COUNT_WIDTH'(PERIOD - 1)) begin
          count <= '0;
          pulse <= 1'b1;
        end else begin
          count <= count + 1'b1;
        end
      end
    end
  end

endmodule
