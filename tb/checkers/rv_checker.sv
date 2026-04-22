`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : tb/checkers/rv_checker.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Reusable protocol checker for stream_if ready/valid behavior.
// Key Behavior:
//   - Reusable verification helper for common_sv testbenches.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_checker #(
  parameter int DATA_WIDTH = 32
) (
  input logic clk,
  input logic rst,
  stream_if.monitor bus
);

  logic transfer;

  assign transfer = bus.valid && bus.ready;

  property p_valid_hold;
    @(posedge clk)
    disable iff (rst)
    bus.valid && !bus.ready |=> bus.valid;
  endproperty

  property p_data_stable;
    @(posedge clk)
    disable iff (rst)
    bus.valid && !bus.ready |=> $stable(bus.data);
  endproperty

  property p_no_x;
    @(posedge clk)
    disable iff (rst)
    bus.valid |-> !$isunknown(bus.data);
  endproperty

  assert property (p_valid_hold)
    else $error("rv_checker: valid deasserted before transfer");

  assert property (p_data_stable)
    else $error("rv_checker: data changed while stalled");

  assert property (p_no_x)
    else $error("rv_checker: data contains X/Z while valid is asserted");

endmodule
