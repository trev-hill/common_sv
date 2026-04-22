`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/cdc/pulse_sync.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Transfers a source-domain pulse into a destination clock domain.
// Key Behavior:
//   - Transfers a single-cycle source pulse into the destination domain by toggling
//   - u_toggle_sync (toggle_sync) : Transfers source-domain events by synchronizing a toggle level
// Submodules  :
//   - u_toggle_sync (toggle_sync) : Transfers source-domain events by synchronizing a toggle level
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module pulse_sync #(
  parameter int STAGES = 2
) (
  input  logic src_clk,
  input  logic src_rst,
  input  logic src_pulse,
  input  logic dst_clk,
  input  logic dst_rst,
  output logic dst_pulse
);

  logic dst_toggle_sync;
  logic sync_history_reg;

  initial begin
    if (STAGES < 2)
      $fatal(1, "pulse_sync STAGES must be >= 2");
  end

  toggle_sync #(
    .STAGES(STAGES)
  ) u_toggle_sync (
    .src_clk        (src_clk),
    .src_rst       (src_rst),
    .src_event      (src_pulse),
    .dst_clk        (dst_clk),
    .dst_rst       (dst_rst),
    .dst_toggle_sync(dst_toggle_sync)
  );

  always_ff @(posedge dst_clk) begin
    if (dst_rst) begin
      sync_history_reg <= 1'b0;
    end else begin
      sync_history_reg <= dst_toggle_sync;
    end
  end

  assign dst_pulse = dst_toggle_sync ^ sync_history_reg;

endmodule
