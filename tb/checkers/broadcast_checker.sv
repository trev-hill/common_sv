`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : tb/checkers/broadcast_checker.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Reusable checker for strict ready/valid broadcast coherence.
// Key Behavior:
//   - Reusable checker for strict ready/valid broadcast paths.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module broadcast_checker #(
  parameter int NUM_OUTPUTS = 2
) (
  input logic clk,
  input logic rst,
  stream_if.monitor sink,
  stream_if.monitor sources [NUM_OUTPUTS]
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
  payload_t source_payload [NUM_OUTPUTS];
  logic [NUM_OUTPUTS-1:0] branch_transfer;
  logic [NUM_OUTPUTS-1:0] branch_ready;
  logic [NUM_OUTPUTS-1:0] branch_valid;

  genvar idx;
  generate
    for (idx = 0; idx < NUM_OUTPUTS; idx++) begin : g_bc_chk
      assign branch_transfer[idx] = branch_valid[idx] && branch_ready[idx];
      assign branch_ready[idx]    = sources[idx].ready;
      assign branch_valid[idx]    = sources[idx].valid;

      always_comb begin
        source_payload[idx] = '{
          data: sources[idx].data,
          last: sources[idx].last,
          id:   sources[idx].id,
          user: sources[idx].user
        };
      end
    end
  endgenerate

  always_comb begin
    sink_payload = '{
      data: sink.data,
      last: sink.last,
      id:   sink.id,
      user: sink.user
    };
  end

  always_ff @(posedge clk) begin
    if (!rst) begin
      assert (sink.ready == (&branch_ready))
        else $fatal(1, "broadcast_checker: sink.ready must equal AND of branch ready");

      for (int branch_idx = 0; branch_idx < NUM_OUTPUTS; branch_idx++) begin
        assert (branch_valid[branch_idx] == sink.valid)
          else $fatal(1, "broadcast_checker: branch %0d valid mismatch", branch_idx);

        if (branch_valid[branch_idx]) begin
          assert (source_payload[branch_idx] == sink_payload)
            else $fatal(1, "broadcast_checker: branch %0d payload mismatch", branch_idx);
        end

        if (branch_transfer[branch_idx]) begin
          assert (sink.valid && sink.ready)
            else $fatal(1, "broadcast_checker: branch %0d transferred without sink transfer", branch_idx);
        end
      end

      if (sink.valid && sink.ready) begin
        for (int branch_idx = 0; branch_idx < NUM_OUTPUTS; branch_idx++) begin
          assert (branch_transfer[branch_idx])
            else $fatal(1, "broadcast_checker: sink transfer missing on branch %0d", branch_idx);
        end
      end
    end
  end

endmodule
