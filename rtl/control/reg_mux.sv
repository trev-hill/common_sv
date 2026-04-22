`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/control/reg_mux.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Selects one reg_if upstream master path to the shared downstream target.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module reg_mux #(
  parameter int ADDR_WIDTH = 8,
  parameter int DATA_WIDTH = 32,
  parameter int NUM_INPUTS = 2
) (
  input logic clk,
  input logic rst,
  input logic [((NUM_INPUTS > 1) ? $clog2(NUM_INPUTS) : 1)-1:0] select,
  reg_if.slave  upstreams [NUM_INPUTS],
  reg_if.master downstream
);

  localparam int SEL_WIDTH = (NUM_INPUTS > 1) ? $clog2(NUM_INPUTS) : 1;

  logic [SEL_WIDTH-1:0] active_select_reg;
  logic                 pending_reg;

  logic [NUM_INPUTS-1:0]          us_req_valid_vec;
  logic [NUM_INPUTS-1:0]          us_req_write_vec;
  logic [NUM_INPUTS-1:0]          us_req_ready_vec;
  logic [NUM_INPUTS-1:0]          us_rsp_valid_vec;
  logic [NUM_INPUTS-1:0]          us_rsp_ready_vec;
  logic [NUM_INPUTS-1:0]          us_rsp_error_vec;
  logic [ADDR_WIDTH-1:0]          us_req_addr_vec [0:NUM_INPUTS-1];
  logic [DATA_WIDTH-1:0]          us_req_wdata_vec [0:NUM_INPUTS-1];
  logic [(DATA_WIDTH/8)-1:0]      us_req_wstrb_vec [0:NUM_INPUTS-1];
  logic [DATA_WIDTH-1:0]          us_rsp_rdata_vec [0:NUM_INPUTS-1];

  genvar idx;
  generate
    for (idx = 0; idx < NUM_INPUTS; idx++) begin : gen_mux_if
      assign us_req_valid_vec[idx]    = upstreams[idx].req_valid;
      assign us_req_write_vec[idx]    = upstreams[idx].req_write;
      assign us_req_addr_vec[idx]     = upstreams[idx].req_addr;
      assign us_req_wdata_vec[idx]    = upstreams[idx].req_wdata;
      assign us_req_wstrb_vec[idx]    = upstreams[idx].req_wstrb;
      assign us_rsp_ready_vec[idx]    = upstreams[idx].rsp_ready;
      assign upstreams[idx].req_ready = us_req_ready_vec[idx];
      assign upstreams[idx].rsp_valid = us_rsp_valid_vec[idx];
      assign upstreams[idx].rsp_rdata = us_rsp_rdata_vec[idx];
      assign upstreams[idx].rsp_error = us_rsp_error_vec[idx];
    end
  endgenerate

  always_comb begin
    downstream.req_valid = !pending_reg && us_req_valid_vec[select];
    downstream.req_write = us_req_write_vec[select];
    downstream.req_addr  = us_req_addr_vec[select];
    downstream.req_wdata = us_req_wdata_vec[select];
    downstream.req_wstrb = us_req_wstrb_vec[select];
    downstream.rsp_ready = pending_reg ? us_rsp_ready_vec[active_select_reg] : 1'b0;

    us_req_ready_vec = '0;
    us_rsp_valid_vec = '0;
    us_rsp_error_vec = '0;

    for (int j = 0; j < NUM_INPUTS; j++) begin
      us_rsp_rdata_vec[j] = '0;
    end

    if (!pending_reg) begin
      us_req_ready_vec[select] = downstream.req_ready;
    end else begin
      us_rsp_valid_vec[active_select_reg] = downstream.rsp_valid;
      us_rsp_rdata_vec[active_select_reg] = downstream.rsp_rdata;
      us_rsp_error_vec[active_select_reg] = downstream.rsp_error;
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      pending_reg       <= 1'b0;
      active_select_reg <= '0;
    end else begin
      if (!pending_reg && downstream.req_valid && downstream.req_ready) begin
        pending_reg       <= 1'b1;
        active_select_reg <= select;
      end else if (pending_reg && downstream.rsp_valid && downstream.rsp_ready) begin
        pending_reg <= 1'b0;
      end
    end
  end

endmodule
