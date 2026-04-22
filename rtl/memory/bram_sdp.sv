`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/memory/bram_sdp.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Implements a simple dual-port synchronous block RAM with one write and one read port.
// Key Behavior:
//   - Simple dual-port synchronous block RAM with one write port and one read port.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module bram_sdp #(
  parameter int DATA_WIDTH = 32,
  parameter int DEPTH      = 1024,
  localparam int ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1
) (
  input  logic                  clk,
  input  logic                  wr_en,
  input  logic [ADDR_WIDTH-1:0] wr_addr,
  input  logic [DATA_WIDTH-1:0] wr_data,
  input  logic                  rd_en,
  input  logic [ADDR_WIDTH-1:0] rd_addr,
  output logic [DATA_WIDTH-1:0] rd_data
);

  logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];

  initial begin
    if (DATA_WIDTH < 1)
      $fatal(1, "bram_sdp DATA_WIDTH must be >= 1");
    if (DEPTH < 1)
      $fatal(1, "bram_sdp DEPTH must be >= 1");
  end

  always_ff @(posedge clk) begin
    if (wr_en) begin
      mem[wr_addr] <= wr_data;
    end

    if (rd_en) begin
      if (wr_en && (wr_addr == rd_addr)) begin
        rd_data <= wr_data;
      end else begin
        rd_data <= mem[rd_addr];
      end
    end
  end

endmodule
