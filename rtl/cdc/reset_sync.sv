`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/cdc/reset_sync.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Converts an asynchronous reset assertion into a synchronized local reset release.
// Key Behavior:
//   - Asynchronously asserts reset and synchronously deasserts it into one clock
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module reset_sync #(
  parameter int STAGES = 2
) (
  input  logic clk,
  input  logic arst,
  output logic rst
);

  (* ASYNC_REG = "TRUE", SHREG_EXTRACT = "NO" *) logic [STAGES-1:0] sync_reg;

  initial begin
    if (STAGES < 2)
      $fatal(1, "reset_sync STAGES must be >= 2");
  end

  always_ff @(posedge clk or posedge arst) begin
    if (arst) begin
      sync_reg <= '1;
    end else begin
      sync_reg <= {sync_reg[STAGES-2:0], 1'b0};
    end
  end

  assign rst = sync_reg[STAGES-1];

endmodule
