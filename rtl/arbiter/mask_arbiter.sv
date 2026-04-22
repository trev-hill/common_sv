`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/arbiter/mask_arbiter.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Fixed-priority combinational arbiter with an eligibility mask.
// Key Behavior:
//   - Fixed-priority combinational arbiter with an eligibility mask. Lowest
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module mask_arbiter #(
  parameter int NUM_REQS = 4,
  localparam int IDX_WIDTH = (NUM_REQS > 1) ? $clog2(NUM_REQS) : 1
) (
  input  logic [NUM_REQS-1:0] req,
  input  logic [NUM_REQS-1:0] mask,
  output logic [NUM_REQS-1:0] grant,
  output logic                grant_valid,
  output logic [IDX_WIDTH-1:0] grant_idx
);

  logic [NUM_REQS-1:0] eligible;
  int req_idx;

  initial begin
    if (NUM_REQS < 1)
      $fatal(1, "mask_arbiter NUM_REQS must be >= 1");
  end

  always_comb begin
    eligible = req & mask;
    grant = '0;
    grant_valid = 1'b0;
    grant_idx = '0;

    for (req_idx = 0; req_idx < NUM_REQS; req_idx++) begin
      if (!grant_valid && eligible[req_idx]) begin
        grant[req_idx] = 1'b1;
        grant_valid = 1'b1;
        grant_idx = IDX_WIDTH'(req_idx);
      end
    end
  end

endmodule
