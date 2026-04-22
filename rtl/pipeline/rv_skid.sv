`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/pipeline/rv_skid.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Implements a one-beat skid buffer for ready/valid streams.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_skid (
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
  payload_t main_reg;
  payload_t skid_reg;

  logic main_valid_reg;
  logic skid_valid_reg;

  logic input_transfer;
  logic output_transfer;

  always_comb begin
    sink_payload = '{
      data: sink.data,
      last: sink.last,
      id:   sink.id,
      user: sink.user
    };
  end

  assign sink.ready = !skid_valid_reg;

  assign source.valid = main_valid_reg;
  assign source.data  = main_reg.data;
  assign source.last  = main_reg.last;
  assign source.id    = main_reg.id;
  assign source.user  = main_reg.user;

  assign input_transfer  = sink.valid && sink.ready;
  assign output_transfer = source.valid && source.ready;

  always_ff @(posedge clk) begin
    if (rst) begin
      main_valid_reg <= 1'b0;
      main_reg       <= '0;
      skid_valid_reg <= 1'b0;
      skid_reg       <= '0;
    end else begin
      if (output_transfer) begin
        if (skid_valid_reg) begin
          main_valid_reg <= 1'b1;
          main_reg       <= skid_reg;
          skid_valid_reg <= 1'b0;
        end else if (input_transfer) begin
          main_valid_reg <= 1'b1;
          main_reg       <= sink_payload;
        end else begin
          main_valid_reg <= 1'b0;
        end
      end else if (input_transfer) begin
        if (!main_valid_reg) begin
          main_valid_reg <= 1'b1;
          main_reg       <= sink_payload;
        end else begin
          if (!skid_valid_reg) begin
            skid_valid_reg <= 1'b1;
            skid_reg       <= sink_payload;
          end
        end
      end
    end
  end

endmodule
