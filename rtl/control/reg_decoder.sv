`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/control/reg_decoder.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Routes one reg_if request stream to a decoded downstream target.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module reg_decoder #(
  parameter int ADDR_WIDTH     = 8,
  parameter int DATA_WIDTH     = 32,
  parameter int NUM_OUTPUTS    = 2,
  parameter int SEL_ADDR_WIDTH = (NUM_OUTPUTS > 1) ? $clog2(NUM_OUTPUTS) : 1
) (
  input logic clk,
  input logic rst,
  reg_if.slave  upstream,
  reg_if.master downstream [NUM_OUTPUTS]
);

  localparam int SEL_WIDTH        = (NUM_OUTPUTS > 1) ? $clog2(NUM_OUTPUTS) : 1;
  localparam int LOCAL_ADDR_WIDTH = (ADDR_WIDTH > SEL_ADDR_WIDTH) ? (ADDR_WIDTH - SEL_ADDR_WIDTH) : 1;

  logic [SEL_WIDTH-1:0] req_select;
  logic [SEL_WIDTH-1:0] active_select_reg;
  logic                 pending_reg;

  logic [NUM_OUTPUTS-1:0]          ds_req_ready_vec;
  logic [NUM_OUTPUTS-1:0]          ds_rsp_valid_vec;
  logic [NUM_OUTPUTS-1:0]          ds_rsp_error_vec;
  logic [NUM_OUTPUTS-1:0]          ds_rsp_ready_vec;
  logic [NUM_OUTPUTS-1:0]          ds_req_valid_vec;
  logic [NUM_OUTPUTS-1:0]          ds_req_write_vec;
  logic [ADDR_WIDTH-1:0]           ds_req_addr_vec [0:NUM_OUTPUTS-1];
  logic [DATA_WIDTH-1:0]           ds_req_wdata_vec [0:NUM_OUTPUTS-1];
  logic [(DATA_WIDTH/8)-1:0]       ds_req_wstrb_vec [0:NUM_OUTPUTS-1];
  logic [DATA_WIDTH-1:0]           ds_rsp_rdata_vec [0:NUM_OUTPUTS-1];

  genvar idx;
  generate
    for (idx = 0; idx < NUM_OUTPUTS; idx++) begin : gen_decoder_if
      assign ds_req_ready_vec[idx]      = downstream[idx].req_ready;
      assign ds_rsp_valid_vec[idx]      = downstream[idx].rsp_valid;
      assign ds_rsp_rdata_vec[idx]      = downstream[idx].rsp_rdata;
      assign ds_rsp_error_vec[idx]      = downstream[idx].rsp_error;
      assign downstream[idx].req_valid  = ds_req_valid_vec[idx];
      assign downstream[idx].req_write  = ds_req_write_vec[idx];
      assign downstream[idx].req_addr   = ds_req_addr_vec[idx];
      assign downstream[idx].req_wdata  = ds_req_wdata_vec[idx];
      assign downstream[idx].req_wstrb  = ds_req_wstrb_vec[idx];
      assign downstream[idx].rsp_ready  = ds_rsp_ready_vec[idx];
    end
  endgenerate

  always_comb begin
    if (SEL_ADDR_WIDTH > 0) begin
      req_select = upstream.req_addr[ADDR_WIDTH-1 -: SEL_ADDR_WIDTH];
    end else begin
      req_select = '0;
    end
  end

  always_comb begin
    upstream.req_ready = !pending_reg && ds_req_ready_vec[req_select];
    upstream.rsp_valid = ds_rsp_valid_vec[active_select_reg];
    upstream.rsp_rdata = ds_rsp_rdata_vec[active_select_reg];
    upstream.rsp_error = ds_rsp_error_vec[active_select_reg];

    ds_req_valid_vec = '0;
    ds_req_write_vec = '0;
    ds_rsp_ready_vec = '0;

    for (int j = 0; j < NUM_OUTPUTS; j++) begin
      ds_req_addr_vec[j]  = '0;
      ds_req_wdata_vec[j] = upstream.req_wdata;
      ds_req_wstrb_vec[j] = upstream.req_wstrb;
      ds_req_addr_vec[j][LOCAL_ADDR_WIDTH-1:0] = upstream.req_addr[LOCAL_ADDR_WIDTH-1:0];
    end

    if (!pending_reg) begin
      ds_req_valid_vec[req_select] = upstream.req_valid;
      ds_req_write_vec[req_select] = upstream.req_write;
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
        active_select_reg <= req_select;
      end else if (pending_reg && upstream.rsp_valid && upstream.rsp_ready) begin
        pending_reg <= 1'b0;
      end
    end
  end

endmodule
