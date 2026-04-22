`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : tb/checkers/bind_fifo.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Bind wrapper that attaches the FIFO checker to a target instance.
// Key Behavior:
//   - Reusable verification helper for common_sv testbenches.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

bind rv_fifo fifo_checker fifo_checker_i (
  .clk   (clk),
  .rst  (rst),
  .sink  (sink),
  .source(source)
);
