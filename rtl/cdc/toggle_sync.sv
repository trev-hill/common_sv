`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/cdc/toggle_sync.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Transfers source-domain events by synchronizing a toggled state bit.
// Key Behavior:
//   - Transfers source-domain events into the destination domain by toggling a
//   - u_bit_sync (bit_sync) : Synchronizes a single asynchronous bit into the local clock domain
// Submodules  :
//   - u_bit_sync (bit_sync) : Synchronizes a single asynchronous bit into the local clock domain
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module toggle_sync #(
  parameter int STAGES = 2
) (
  input  logic src_clk,
  input  logic src_rst,
  input  logic src_event,
  input  logic dst_clk,
  input  logic dst_rst,
  output logic dst_toggle_sync
);

  logic src_toggle_reg;

  initial begin
    if (STAGES < 2)
      $fatal(1, "toggle_sync STAGES must be >= 2");
  end

  always_ff @(posedge src_clk) begin
    if (src_rst) begin
      src_toggle_reg <= 1'b0;
    end else if (src_event) begin
      src_toggle_reg <= ~src_toggle_reg;
    end
  end

  bit_sync #(
    .STAGES     (STAGES),
    .RESET_VALUE(1'b0)
  ) u_bit_sync (
    .clk    (dst_clk),
    .rst   (dst_rst),
    .d_async(src_toggle_reg),
    .q_sync (dst_toggle_sync)
  );

endmodule
