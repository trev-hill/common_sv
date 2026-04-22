`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/memory/bram_sp.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Implements a simple single-port synchronous block RAM.
// Key Behavior:
//   - Simple single-port synchronous block RAM.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module bram_sp #(
  parameter int DATA_WIDTH = 32,
  parameter int DEPTH      = 1024,
  localparam int ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1
) (
  input  logic                  clk,
  input  logic                  en,
  input  logic                  we,
  input  logic [ADDR_WIDTH-1:0] addr,
  input  logic [DATA_WIDTH-1:0] wdata,
  output logic [DATA_WIDTH-1:0] rdata
);

  logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];

  initial begin
    if (DATA_WIDTH < 1)
      $fatal(1, "bram_sp DATA_WIDTH must be >= 1");
    if (DEPTH < 1)
      $fatal(1, "bram_sp DEPTH must be >= 1");
  end

  always_ff @(posedge clk) begin
    if (en) begin
      if (we) begin
        mem[addr] <= wdata;
        rdata <= wdata;
      end else begin
        rdata <= mem[addr];
      end
    end
  end

endmodule
