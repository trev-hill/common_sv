`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/cdc/bus_sync.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Synchronizes each bit of a multi-bit level signal independently.
// Key Behavior:
//   - Synchronizes a multi-bit level signal into the local clock domain by
//   - u_bit_sync (bit_sync) : Synchronizes a single asynchronous bit into the local clock domain
// Submodules  :
//   - u_bit_sync (bit_sync) : Synchronizes a single asynchronous bit into the local clock domain
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module bus_sync #(
  parameter int WIDTH = 1,
  parameter int STAGES = 2,
  parameter logic [WIDTH-1:0] RESET_VALUE = '0
) (
  input  logic             clk,
  input  logic             rst,
  input  logic [WIDTH-1:0] d_async,
  output logic [WIDTH-1:0] q_sync
);

  genvar bit_idx;

  initial begin
    if (WIDTH < 1)
      $fatal(1, "bus_sync WIDTH must be >= 1");
    if (STAGES < 2)
      $fatal(1, "bus_sync STAGES must be >= 2");
  end

  generate
    for (bit_idx = 0; bit_idx < WIDTH; bit_idx++) begin : g_bit_sync
      bit_sync #(
        .STAGES     (STAGES),
        .RESET_VALUE(RESET_VALUE[bit_idx])
      ) u_bit_sync (
        .clk    (clk),
        .rst   (rst),
        .d_async(d_async[bit_idx]),
        .q_sync (q_sync[bit_idx])
      );
    end
  endgenerate

endmodule
