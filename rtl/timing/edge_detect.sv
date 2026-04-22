`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/timing/edge_detect.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Detects rising and falling edges on a sampled signal.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module edge_detect (
  input  logic clk,
  input  logic rst,
  input  logic signal_in,
  output logic rise_pulse,
  output logic fall_pulse
);

  logic signal_d;

  always_ff @(posedge clk) begin
    if (rst) begin
      signal_d   <= 1'b0;
      rise_pulse <= 1'b0;
      fall_pulse <= 1'b0;
    end else begin
      rise_pulse <= signal_in && !signal_d;
      fall_pulse <= !signal_in && signal_d;
      signal_d   <= signal_in;
    end
  end

endmodule
