`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/control/reg_demux.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Routes one reg_if request stream to the selected downstream branch.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module reg_demux #(
  parameter int ADDR_WIDTH  = 8,
  parameter int DATA_WIDTH  = 32,
  parameter int NUM_OUTPUTS = 2
) (
  input logic clk,
  input logic rst,
  input logic [((NUM_OUTPUTS > 1) ? $clog2(NUM_OUTPUTS) : 1)-1:0] select,
  reg_if.slave  upstream,
  reg_if.master downstreams [NUM_OUTPUTS]
);

  localparam int SEL_WIDTH = (NUM_OUTPUTS > 1) ? $clog2(NUM_OUTPUTS) : 1;

  logic [SEL_WIDTH-1:0] active_select_reg;
  logic                 pending_reg;

  logic [NUM_OUTPUTS-1:0]          ds_req_ready_vec;
  logic [NUM_OUTPUTS-1:0]          ds_rsp_valid_vec;
  logic [NUM_OUTPUTS-1:0]          ds_rsp_error_vec;
  logic [NUM_OUTPUTS-1:0]          ds_rsp_ready_vec;
  logic [NUM_OUTPUTS-1:0]          ds_req_valid_vec;
  logic [ADDR_WIDTH-1:0]           ds_req_addr_vec [0:NUM_OUTPUTS-1];
  logic [DATA_WIDTH-1:0]           ds_req_wdata_vec [0:NUM_OUTPUTS-1];
  logic [(DATA_WIDTH/8)-1:0]       ds_req_wstrb_vec [0:NUM_OUTPUTS-1];
  logic [DATA_WIDTH-1:0]           ds_rsp_rdata_vec [0:NUM_OUTPUTS-1];

  genvar idx;
  generate
    for (idx = 0; idx < NUM_OUTPUTS; idx++) begin : gen_demux_if
      assign ds_req_ready_vec[idx]      = downstreams[idx].req_ready;
      assign ds_rsp_valid_vec[idx]      = downstreams[idx].rsp_valid;
      assign ds_rsp_rdata_vec[idx]      = downstreams[idx].rsp_rdata;
      assign ds_rsp_error_vec[idx]      = downstreams[idx].rsp_error;
      assign downstreams[idx].req_valid = ds_req_valid_vec[idx];
      assign downstreams[idx].req_write = upstream.req_write;
      assign downstreams[idx].req_addr  = ds_req_addr_vec[idx];
      assign downstreams[idx].req_wdata = ds_req_wdata_vec[idx];
      assign downstreams[idx].req_wstrb = ds_req_wstrb_vec[idx];
      assign downstreams[idx].rsp_ready = ds_rsp_ready_vec[idx];
    end
  endgenerate

  always_comb begin
    upstream.req_ready = !pending_reg && ds_req_ready_vec[select];
    upstream.rsp_valid = ds_rsp_valid_vec[active_select_reg];
    upstream.rsp_rdata = ds_rsp_rdata_vec[active_select_reg];
    upstream.rsp_error = ds_rsp_error_vec[active_select_reg];

    ds_req_valid_vec = '0;
    ds_rsp_ready_vec = '0;

    for (int j = 0; j < NUM_OUTPUTS; j++) begin
      ds_req_addr_vec[j]  = upstream.req_addr;
      ds_req_wdata_vec[j] = upstream.req_wdata;
      ds_req_wstrb_vec[j] = upstream.req_wstrb;
    end

    if (!pending_reg) begin
      ds_req_valid_vec[select] = upstream.req_valid;
    end else begin
      ds_rsp_ready_vec[active_select_reg] = upstream.rsp_ready;
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      pending_reg       <= 1'b0;
      active_select_reg <= '0;
    end else begin
      if (!pending_reg && upstream.req_valid && upstream.req_ready) begin
        pending_reg       <= 1'b1;
        active_select_reg <= select;
      end else if (pending_reg && upstream.rsp_valid && upstream.rsp_ready) begin
        pending_reg <= 1'b0;
      end
    end
  end

endmodule
