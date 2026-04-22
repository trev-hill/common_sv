`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/pipeline/rv_slice.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Implements a one-deep elastic pipeline stage for ready/valid streams.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_slice (
  input  logic clk,
  input  logic rst,
  stream_if.sink   sink,
  stream_if.source source
);

  localparam int DATA_WIDTH = $bits(sink.data);
  localparam int ID_WIDTH   = $bits(sink.id);
  localparam int USER_WIDTH = $bits(sink.user);

  typedef struct packed {
    logic [DATA_WIDTH-1:0] data;
    logic                  last;
    logic [ID_WIDTH-1:0]   id;
    logic [USER_WIDTH-1:0] user;
  } payload_t;

  payload_t sink_payload;
  payload_t data_reg;

  logic full_reg;
  logic                   input_transfer;
  logic                   output_transfer;

  always_comb begin
    sink_payload = '{
      data: sink.data,
      last: sink.last,
      id:   sink.id,
      user: sink.user
    };
  end

  assign sink.ready = !full_reg || source.ready;

  assign source.valid = full_reg ? 1'b1 : sink.valid;
  assign source.data  = full_reg ? data_reg.data : sink_payload.data;
  assign source.last  = full_reg ? data_reg.last : sink_payload.last;
  assign source.id    = full_reg ? data_reg.id   : sink_payload.id;
  assign source.user  = full_reg ? data_reg.user : sink_payload.user;

  assign input_transfer  = sink.valid && sink.ready;
  assign output_transfer = source.valid && source.ready;

  always_ff @(posedge clk) begin
    if (rst) begin
      full_reg <= 1'b0;
      data_reg <= '0;
    end else begin
      if (input_transfer && !output_transfer) begin
        full_reg <= 1'b1;
        data_reg <= sink_payload;
      end else if (input_transfer && output_transfer && full_reg) begin
        full_reg <= 1'b1;
        data_reg <= sink_payload;
      end else if (!input_transfer && output_transfer) begin
        full_reg <= 1'b0;
      end
    end
  end

endmodule
