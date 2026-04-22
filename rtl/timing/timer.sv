`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/timing/timer.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Counts enabled cycles up to a programmed terminal value.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module timer #(
  parameter int WIDTH = 8
) (
  input  logic             clk,
  input  logic             rst,
  input  logic             enable,
  input  logic [WIDTH-1:0] max_value,
  output logic             done
);

  logic [WIDTH-1:0] count;

  always_ff @(posedge clk) begin
    if (rst) begin
      count <= '0;
      done  <= 1'b0;
    end else begin
      done <= 1'b0;

      if (enable) begin
        if (count == max_value) begin
          count <= '0;
          done  <= 1'b1;
        end else begin
          count <= count + 1'b1;
        end
      end
    end
  end

endmodule
