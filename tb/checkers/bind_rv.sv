`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : tb/checkers/bind_rv.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Bind wrapper that attaches the ready/valid checker to a target instance.
// Key Behavior:
//   - Reusable verification helper for common_sv testbenches.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

bind rv_slice rv_checker #(
  .DATA_WIDTH($bits(sink.data))
) checker_sink (
  .clk (clk),
  .rst(rst),
  .bus (sink)
);

bind rv_slice rv_checker #(
  .DATA_WIDTH($bits(source.data))
) checker_source (
  .clk (clk),
  .rst(rst),
  .bus (source)
);

bind rv_skid rv_checker #(
  .DATA_WIDTH($bits(sink.data))
) checker_sink (
  .clk (clk),
  .rst(rst),
  .bus (sink)
);

bind rv_skid rv_checker #(
  .DATA_WIDTH($bits(source.data))
) checker_source (
  .clk (clk),
  .rst(rst),
  .bus (source)
);

bind rv_fifo rv_checker #(
  .DATA_WIDTH($bits(sink.data))
) checker_sink (
  .clk (clk),
  .rst(rst),
  .bus (sink)
);

bind rv_fifo rv_checker #(
  .DATA_WIDTH($bits(source.data))
) checker_source (
  .clk (clk),
  .rst(rst),
  .bus (source)
);
