`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/control/reg_slice.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Adds a one-deep request/response pipeline stage on reg_if.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module reg_slice #(
  parameter int ADDR_WIDTH = 8,
  parameter int DATA_WIDTH = 32
) (
  input logic clk,
  input logic rst,
  reg_if.slave  upstream,
  reg_if.master downstream
);

  typedef struct packed {
    logic                  write;
    logic [ADDR_WIDTH-1:0] addr;
    logic [DATA_WIDTH-1:0] wdata;
    logic [DATA_WIDTH/8-1:0] wstrb;
  } req_t;

  typedef struct packed {
    logic [DATA_WIDTH-1:0] rdata;
    logic                  error;
  } rsp_t;

  req_t  req_reg;
  rsp_t  rsp_reg;
  logic  req_valid_reg;
  logic  rsp_valid_reg;
  logic  req_inflight_reg;

  assign upstream.req_ready   = !req_valid_reg && !req_inflight_reg && !rsp_valid_reg;
  assign upstream.rsp_valid   = rsp_valid_reg;
  assign upstream.rsp_rdata   = rsp_reg.rdata;
  assign upstream.rsp_error   = rsp_reg.error;

  assign downstream.req_valid = req_valid_reg;
  assign downstream.req_write = req_reg.write;
  assign downstream.req_addr  = req_reg.addr;
  assign downstream.req_wdata = req_reg.wdata;
  assign downstream.req_wstrb = req_reg.wstrb;
  assign downstream.rsp_ready = !rsp_valid_reg;

  always_ff @(posedge clk) begin
    if (rst) begin
      req_reg          <= '0;
      rsp_reg          <= '0;
      req_valid_reg    <= 1'b0;
      rsp_valid_reg    <= 1'b0;
      req_inflight_reg <= 1'b0;
    end else begin
      if (upstream.req_valid && upstream.req_ready) begin
        req_reg.write   <= upstream.req_write;
        req_reg.addr    <= upstream.req_addr;
        req_reg.wdata   <= upstream.req_wdata;
        req_reg.wstrb   <= upstream.req_wstrb;
        req_valid_reg   <= 1'b1;
      end

      if (downstream.req_valid && downstream.req_ready) begin
        req_valid_reg    <= 1'b0;
        req_inflight_reg <= 1'b1;
      end

      if (downstream.rsp_valid && downstream.rsp_ready) begin
        rsp_reg.rdata    <= downstream.rsp_rdata;
        rsp_reg.error    <= downstream.rsp_error;
        rsp_valid_reg    <= 1'b1;
        req_inflight_reg <= 1'b0;
      end

      if (upstream.rsp_valid && upstream.rsp_ready) begin
        rsp_valid_reg <= 1'b0;
      end
    end
  end

endmodule
