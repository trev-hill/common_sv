`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/memory/rv_fifo.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Implements a pointer-based ready/valid FIFO using stream_if.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_fifo #(
  parameter int DATA_WIDTH = 32,
  parameter int DEPTH      = 4
) (
  input  logic clk,
  input  logic rst,
  stream_if.sink   sink,
  stream_if.source source
);

  localparam int ID_WIDTH      = $bits(sink.id);
  localparam int USER_WIDTH    = $bits(sink.user);
  localparam int ADDR_WIDTH    = (DEPTH > 1) ? $clog2(DEPTH) : 1;
  localparam int COUNT_WIDTH   = $clog2(DEPTH + 1);

  typedef struct packed {
    logic [DATA_WIDTH-1:0] data;
    logic                  last;
    logic [ID_WIDTH-1:0]   id;
    logic [USER_WIDTH-1:0] user;
  } payload_t;

  payload_t sink_payload;
  payload_t mem_payload [0:DEPTH-1];

  logic [ADDR_WIDTH-1:0] wr_ptr_reg;
  logic [ADDR_WIDTH-1:0] rd_ptr_reg;
  logic [COUNT_WIDTH-1:0] count_reg;
  logic                   write_en;
  logic                   read_en;
  logic                   full;
  logic                   empty;

  always_comb begin
    sink_payload = '{
      data: sink.data,
      last: sink.last,
      id:   sink.id,
      user: sink.user
    };
  end

  initial begin
    if (DEPTH < 2)
      $fatal(1, "rv_fifo DEPTH must be >= 2");
    if (DATA_WIDTH != $bits(sink.data))
      $fatal(1, "rv_fifo DATA_WIDTH must match stream_if data width");
  end

  assign full = (count_reg == DEPTH);
  assign empty = (count_reg == '0);

  assign sink.ready   = !full;
  assign source.valid = !empty;

  assign source.data = empty ? '0 : mem_payload[rd_ptr_reg].data;
  assign source.last = empty ? '0 : mem_payload[rd_ptr_reg].last;
  assign source.id   = empty ? '0 : mem_payload[rd_ptr_reg].id;
  assign source.user = empty ? '0 : mem_payload[rd_ptr_reg].user;

  assign write_en = sink.valid && sink.ready;
  assign read_en  = source.valid && source.ready;

  always_ff @(posedge clk) begin
    if (rst) begin
      wr_ptr_reg <= '0;
      rd_ptr_reg <= '0;
      count_reg  <= '0;
    end else begin
      if (write_en) begin
        mem_payload[wr_ptr_reg] <= sink_payload;

        if (wr_ptr_reg == ADDR_WIDTH'(DEPTH - 1)) begin
          wr_ptr_reg <= '0;
        end else begin
          wr_ptr_reg <= wr_ptr_reg + 1'b1;
        end
      end

      if (read_en) begin
        if (rd_ptr_reg == ADDR_WIDTH'(DEPTH - 1)) begin
          rd_ptr_reg <= '0;
        end else begin
          rd_ptr_reg <= rd_ptr_reg + 1'b1;
        end
      end

      case ({write_en, read_en})
        2'b10: count_reg <= count_reg + 1'b1;
        2'b01: count_reg <= count_reg - 1'b1;
        default: count_reg <= count_reg;
      endcase
    end
  end

endmodule
