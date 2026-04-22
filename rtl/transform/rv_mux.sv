`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/transform/rv_mux.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Routes one selected ready/valid input stream to a shared output.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_mux #(
  parameter int DATA_WIDTH = 32,
  parameter int NUM_INPUTS = 2
) (
  input logic clk,
  input logic rst,
  input logic [((NUM_INPUTS > 1) ? $clog2(NUM_INPUTS) : 1)-1:0] select,
  stream_if.sink   sinks [NUM_INPUTS],
  stream_if.source source
);

  localparam int ID_WIDTH   = $bits(sinks[0].id);
  localparam int USER_WIDTH = $bits(sinks[0].user);

  logic [NUM_INPUTS-1:0]             sink_valid_vec;
  logic [NUM_INPUTS-1:0]             sink_last_vec;
  logic [NUM_INPUTS-1:0]             sink_ready_vec;
  logic [DATA_WIDTH-1:0]             sink_data_vec [0:NUM_INPUTS-1];
  logic [ID_WIDTH-1:0]               sink_id_vec   [0:NUM_INPUTS-1];
  logic [USER_WIDTH-1:0]             sink_user_vec [0:NUM_INPUTS-1];

  genvar idx;
  generate
    for (idx = 0; idx < NUM_INPUTS; idx++) begin : gen_mux_if
      assign sink_valid_vec[idx] = sinks[idx].valid;
      assign sink_last_vec[idx]  = sinks[idx].last;
      assign sink_data_vec[idx]  = sinks[idx].data;
      assign sink_id_vec[idx]    = sinks[idx].id;
      assign sink_user_vec[idx]  = sinks[idx].user;
      assign sinks[idx].ready    = sink_ready_vec[idx];
    end
  endgenerate

  always_comb begin
    source.valid = sink_valid_vec[select];
    source.data  = sink_data_vec[select];
    source.last  = sink_last_vec[select];
    source.id    = sink_id_vec[select];
    source.user  = sink_user_vec[select];

    sink_ready_vec = '0;
    sink_ready_vec[select] = source.ready;
  end

endmodule
