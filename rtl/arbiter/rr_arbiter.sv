`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/arbiter/rr_arbiter.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Stateful round-robin arbiter for fair requester selection.
// Key Behavior:
//   - Stateful round-robin arbiter. The search starts from the requester after the
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rr_arbiter #(
  parameter int NUM_REQS = 4,
  localparam int IDX_WIDTH = (NUM_REQS > 1) ? $clog2(NUM_REQS) : 1
) (
  input  logic clk,
  input  logic rst,
  input  logic [NUM_REQS-1:0] req,
  input  logic advance,
  output logic [NUM_REQS-1:0] grant,
  output logic                grant_valid,
  output logic [IDX_WIDTH-1:0] grant_idx
);

  logic [IDX_WIDTH-1:0] pointer_reg;
  int search_idx;
  int req_idx;

  initial begin
    if (NUM_REQS < 1)
      $fatal(1, "rr_arbiter NUM_REQS must be >= 1");
  end

  always_comb begin
    grant = '0;
    grant_valid = 1'b0;
    grant_idx = '0;

    for (search_idx = 0; search_idx < NUM_REQS; search_idx++) begin
      req_idx = (pointer_reg + search_idx + 1) % NUM_REQS;
      if (!grant_valid && req[req_idx]) begin
        grant[req_idx] = 1'b1;
        grant_valid = 1'b1;
        grant_idx = IDX_WIDTH'(req_idx);
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      pointer_reg <= '0;
    end else if (advance && grant_valid) begin
      pointer_reg <= grant_idx;
    end
  end

endmodule
