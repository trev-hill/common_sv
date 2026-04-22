`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/interfaces/reg_if.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Defines a generic ready/valid register request and response interface.
// Key Behavior:
//   - Shared interface or package definition used across common_sv.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

interface reg_if #(
  parameter int ADDR_WIDTH = 8,
  parameter int DATA_WIDTH = 32
);

  logic                    req_valid;
  logic                    req_ready;
  logic                    req_write;
  logic [ADDR_WIDTH-1:0]   req_addr;
  logic [DATA_WIDTH-1:0]   req_wdata;
  logic [DATA_WIDTH/8-1:0] req_wstrb;

  logic                  rsp_valid;
  logic                  rsp_ready;
  logic [DATA_WIDTH-1:0] rsp_rdata;
  logic                  rsp_error;

  modport master (
    output req_valid,
    output req_write,
    output req_addr,
    output req_wdata,
    output req_wstrb,
    output rsp_ready,
    input  req_ready,
    input  rsp_valid,
    input  rsp_rdata,
    input  rsp_error
  );

  modport slave (
    input  req_valid,
    input  req_write,
    input  req_addr,
    input  req_wdata,
    input  req_wstrb,
    input  rsp_ready,
    output req_ready,
    output rsp_valid,
    output rsp_rdata,
    output rsp_error
  );

  modport monitor (
    input req_valid,
    input req_ready,
    input req_write,
    input req_addr,
    input req_wdata,
    input req_wstrb,
    input rsp_valid,
    input rsp_ready,
    input rsp_rdata,
    input rsp_error
  );

endinterface
