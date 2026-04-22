`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/transform/rv_demux.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Routes one ready/valid input stream to the selected output branch.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_demux #(
  parameter int DATA_WIDTH  = 32,
  parameter int NUM_OUTPUTS = 2
) (
  input logic clk,
  input logic rst,
  input logic [((NUM_OUTPUTS > 1) ? $clog2(NUM_OUTPUTS) : 1)-1:0] select,
  stream_if.sink   sink,
  stream_if.source sources [NUM_OUTPUTS]
);

  localparam int ID_WIDTH   = $bits(sink.id);
  localparam int USER_WIDTH = $bits(sink.user);

  logic [NUM_OUTPUTS-1:0]          source_ready_vec;

  genvar idx;
  generate
    for (idx = 0; idx < NUM_OUTPUTS; idx++) begin : gen_demux_if
      assign source_ready_vec[idx] = sources[idx].ready;
      assign sources[idx].valid = sink.valid && (select == idx);
      assign sources[idx].data  = sink.data;
      assign sources[idx].last  = sink.last;
      assign sources[idx].id    = sink.id;
      assign sources[idx].user  = sink.user;
    end
  endgenerate

  assign sink.ready = source_ready_vec[select];

endmodule
