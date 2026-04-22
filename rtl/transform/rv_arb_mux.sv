`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/transform/rv_arb_mux.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Combines round-robin arbitration and ready/valid muxing into one switching primitive.
// Key Behavior:
//   - Holds the selected input stable while an output beat is pending.
//   - Advances round-robin state only for the input that actually transfers.
// Submodules  :
//   - u_rr_arbiter (rr_arbiter) : Selects the next requester using round-robin policy
//   - u_rv_mux (rv_mux) : Routes one selected ready/valid input stream to the shared output
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_arb_mux #(
  parameter int DATA_WIDTH = 32,
  parameter int NUM_INPUTS = 2,
  localparam int SEL_WIDTH = (NUM_INPUTS > 1) ? $clog2(NUM_INPUTS) : 1
) (
  input  logic clk,
  input  logic rst,
  stream_if.sink   sinks [NUM_INPUTS],
  stream_if.source source
);

  logic [NUM_INPUTS-1:0] request_vec;
  logic                  grant_valid;
  logic [SEL_WIDTH-1:0]  grant_idx;
  logic [SEL_WIDTH-1:0]  select_reg;
  logic [SEL_WIDTH-1:0]  mux_select;
  logic                  hold_reg;
  logic                  select_active;
  logic                  transfer;

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  ($bits(source.id)),
    .USER_WIDTH($bits(source.user))
  ) mux_source_if();

  initial begin
    if (NUM_INPUTS < 1)
      $fatal(1, "rv_arb_mux NUM_INPUTS must be >= 1");
    if (DATA_WIDTH != $bits(source.data))
      $fatal(1, "rv_arb_mux DATA_WIDTH must match stream_if data width");
  end

  genvar idx;
  generate
    for (idx = 0; idx < NUM_INPUTS; idx++) begin : gen_req
      if (NUM_INPUTS == 1) begin : gen_req_single
        assign request_vec[idx] = sinks[idx].valid;
      end else begin : gen_req_multi
        assign request_vec[idx] = hold_reg ? ((idx == select_reg) ? sinks[idx].valid : 1'b0)
                                           : sinks[idx].valid;
      end
    end
  endgenerate

  rr_arbiter #(
    .NUM_REQS(NUM_INPUTS)
  ) u_rr_arbiter (
    .clk        (clk),
    .rst        (rst),
    .req        (request_vec),
    .advance    (transfer),
    .grant      (),
    .grant_valid(grant_valid),
    .grant_idx  (grant_idx)
  );

  assign mux_select    = hold_reg ? select_reg : grant_idx;
  assign select_active = hold_reg || grant_valid;

  rv_mux #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_INPUTS(NUM_INPUTS)
  ) u_rv_mux (
    .clk   (clk),
    .rst   (rst),
    .select(mux_select),
    .sinks (sinks),
    .source(mux_source_if)
  );

  assign mux_source_if.ready = select_active ? source.ready : 1'b0;

  assign source.valid = select_active ? mux_source_if.valid : 1'b0;
  assign source.data  = select_active ? mux_source_if.data  : '0;
  assign source.last  = select_active ? mux_source_if.last  : '0;
  assign source.id    = select_active ? mux_source_if.id    : '0;
  assign source.user  = select_active ? mux_source_if.user  : '0;

  assign transfer = source.valid && source.ready;

  always_ff @(posedge clk) begin
    if (rst) begin
      hold_reg   <= 1'b0;
      select_reg <= '0;
    end else begin
      if (hold_reg) begin
        if (transfer) begin
          hold_reg <= 1'b0;
        end
      end else if (source.valid && !source.ready) begin
        hold_reg   <= 1'b1;
        select_reg <= mux_select;
      end
    end
  end

endmodule