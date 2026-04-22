`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : tb/checkers/fifo_checker.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Reusable checker for FIFO ordering between sink and source streams.
// Key Behavior:
//   - Reusable verification helper for common_sv testbenches.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module fifo_checker (
  input logic clk,
  input logic rst,
  stream_if.monitor sink,
  stream_if.monitor source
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

  payload_t expected_q[$];
  payload_t sink_payload;
  payload_t source_payload;
  payload_t expected_payload;

  always_comb begin
    sink_payload = '{
      data: sink.data,
      last: sink.last,
      id:   sink.id,
      user: sink.user
    };

    source_payload = '{
      data: source.data,
      last: source.last,
      id:   source.id,
      user: source.user
    };
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      expected_q.delete();
      expected_payload <= '0;
    end else begin
      if (sink.valid && sink.ready) begin
        expected_q.push_back(sink_payload);
      end

      if (source.valid && source.ready) begin
        assert (expected_q.size() > 0)
          else $fatal(1, "fifo_checker: observed output transfer on empty expected queue");

        expected_payload = expected_q.pop_front();
        assert (source_payload == expected_payload)
          else $fatal(1, "fifo_checker: output payload mismatch");
      end
    end
  end

endmodule
