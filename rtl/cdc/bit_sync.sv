`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/cdc/bit_sync.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Synchronizes a single asynchronous bit into the local clock domain.
// Key Behavior:
//   - Synchronizes a single-bit level signal into the local clock domain.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module bit_sync #(
  parameter int STAGES = 2,
  parameter bit RESET_VALUE = 1'b0
) (
  input  logic clk,
  input  logic rst,
  input  logic d_async,
  output logic q_sync
);

  (* ASYNC_REG = "TRUE", SHREG_EXTRACT = "NO" *) logic [STAGES-1:0] sync_reg;

  initial begin
    if (STAGES < 2)
      $fatal(1, "bit_sync STAGES must be >= 2");
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      sync_reg <= {STAGES{RESET_VALUE}};
    end else begin
      sync_reg <= {sync_reg[STAGES-2:0], d_async};
    end
  end

  assign q_sync = sync_reg[STAGES-1];

endmodule
