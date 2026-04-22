`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/transform/rv_broadcast.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Replicates one ready/valid stream coherently to all output branches.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_broadcast #(
  parameter int DATA_WIDTH  = 32,
  parameter int NUM_OUTPUTS = 2
) (
  input logic clk,
  input logic rst,
  stream_if.sink   sink,
  stream_if.source sources [NUM_OUTPUTS]
);

  logic all_ready;
  logic [NUM_OUTPUTS-1:0] ready_vec;

  genvar idx;
  generate
    for (idx = 0; idx < NUM_OUTPUTS; idx++) begin : gen_bc_if
      assign ready_vec[idx] = sources[idx].ready;
      assign sources[idx].valid = sink.valid;
      assign sources[idx].data  = sink.data;
      assign sources[idx].last  = sink.last;
      assign sources[idx].id    = sink.id;
      assign sources[idx].user  = sink.user;
    end
  endgenerate

  always_comb begin
    all_ready = &ready_vec;
  end

  assign sink.ready = all_ready;

endmodule
