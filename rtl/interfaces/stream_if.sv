`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/interfaces/stream_if.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Defines a generic ready/valid streaming interface.
// Key Behavior:
//   - Ready/valid handshake
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

interface stream_if #(
  parameter int DATA_WIDTH = 32,
  parameter int ID_WIDTH   = 0,   // 0 = unused
  parameter int USER_WIDTH = 0    // 0 = unused
);

  logic                  valid;
  logic                  ready;
  logic [DATA_WIDTH-1:0] data;

  logic                  last;
  logic [ID_WIDTH-1:0]   id;
  logic [USER_WIDTH-1:0] user;

  modport source (
    output valid,
    output data,
    output last,
    output id,
    output user,
    input  ready
  );

  modport sink (
    input  valid,
    input  data,
    input  last,
    input  id,
    input  user,
    output ready
  );

  modport monitor (
    input valid,
    input ready,
    input data,
    input last,
    input id,
    input user
  );

endinterface
