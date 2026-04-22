`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/transform/rv_gearbox.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Packs or unpacks ready/valid stream widths while preserving order.
// Key Behavior:
//   - For upsizing, the first accepted narrow beat is packed into the least-
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_gearbox #(
  parameter int IN_WIDTH   = 32,
  parameter int OUT_WIDTH  = 32,
  parameter int ID_WIDTH   = 0,
  parameter int USER_WIDTH = 0
) (
  input  logic clk,
  input  logic rst,
  stream_if.sink   sink,
  stream_if.source source
);

  localparam bit UPSIZE_MODE   = (IN_WIDTH < OUT_WIDTH);
  localparam bit DOWNSIZE_MODE = (IN_WIDTH > OUT_WIDTH);
  localparam int UPSIZE_RATIO  = UPSIZE_MODE ? (OUT_WIDTH / IN_WIDTH) : 1;
  localparam int DOWNSIZE_RATIO = DOWNSIZE_MODE ? (IN_WIDTH / OUT_WIDTH) : 1;
  localparam int STORAGE_WIDTH = (IN_WIDTH > OUT_WIDTH) ? IN_WIDTH : OUT_WIDTH;
  localparam int COUNT_WIDTH   = (UPSIZE_MODE && (UPSIZE_RATIO > 1)) ? $clog2(UPSIZE_RATIO) :
                                 (DOWNSIZE_MODE && (DOWNSIZE_RATIO > 1)) ? $clog2(DOWNSIZE_RATIO) : 1;

  typedef struct packed {
    logic [STORAGE_WIDTH-1:0] data;
    logic                 last;
    logic [ID_WIDTH-1:0]  id;
    logic [USER_WIDTH-1:0] user;
  } wide_payload_t;

  typedef struct packed {
    logic [IN_WIDTH-1:0]   data;
    logic                  last;
    logic [ID_WIDTH-1:0]   id;
    logic [USER_WIDTH-1:0] user;
  } sink_payload_t;

  sink_payload_t sink_payload;
  wide_payload_t wide_reg;
  logic          valid_reg;
  logic [COUNT_WIDTH-1:0] count_reg;

  integer slice_idx;

  initial begin
    if (!(((IN_WIDTH % OUT_WIDTH) == 0) || ((OUT_WIDTH % IN_WIDTH) == 0)))
      $fatal(1, "rv_gearbox width ratio must be an integer multiple");
    if (IN_WIDTH != $bits(sink.data))
      $fatal(1, "rv_gearbox IN_WIDTH must match sink data width");
    if (OUT_WIDTH != $bits(source.data))
      $fatal(1, "rv_gearbox OUT_WIDTH must match source data width");
  end

  always_comb begin
    sink_payload = '{
      data: sink.data,
      last: sink.last,
      id:   sink.id,
      user: sink.user
    };
  end

  always_comb begin
    if (IN_WIDTH == OUT_WIDTH) begin
      sink.ready   = source.ready;
      source.valid = sink.valid;
      source.data  = sink.data;
      source.id    = sink.id;
      source.user  = sink.user;
    end else if (UPSIZE_MODE) begin
      sink.ready   = !valid_reg;
      source.valid = valid_reg;
      source.data  = wide_reg.data;
      source.id    = wide_reg.id;
      source.user  = wide_reg.user;
    end else begin
      sink.ready   = !valid_reg;
      source.valid = valid_reg;
      source.data  = wide_reg.data[count_reg*OUT_WIDTH +: OUT_WIDTH];
      source.id    = wide_reg.id;
      source.user  = wide_reg.user;
    end

    source.last = 1'b0;
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      valid_reg <= 1'b0;
      count_reg <= '0;
      wide_reg  <= '0;
    end else if (IN_WIDTH != OUT_WIDTH) begin
      if (UPSIZE_MODE) begin
        if (sink.valid && sink.ready) begin
          wide_reg.data[count_reg*IN_WIDTH +: IN_WIDTH] <= sink_payload.data;

          if (count_reg == '0) begin
            wide_reg.id   <= sink_payload.id;
            wide_reg.user <= sink_payload.user;
          end

          if (count_reg == COUNT_WIDTH'(UPSIZE_RATIO - 1)) begin
            valid_reg <= 1'b1;
            count_reg <= '0;
          end else begin
            count_reg <= count_reg + 1'b1;
          end
        end

        if (source.valid && source.ready) begin
          valid_reg <= 1'b0;
          for (slice_idx = 0; slice_idx < UPSIZE_RATIO; slice_idx++) begin
            wide_reg.data[slice_idx*IN_WIDTH +: IN_WIDTH] <= '0;
          end
        end
      end else begin
        if (sink.valid && sink.ready) begin
          wide_reg.data[IN_WIDTH-1:0] <= sink_payload.data;
          wide_reg.id                 <= sink_payload.id;
          wide_reg.user               <= sink_payload.user;
          valid_reg                   <= 1'b1;
          count_reg                   <= '0;
        end else if (source.valid && source.ready) begin
          if (count_reg == COUNT_WIDTH'(DOWNSIZE_RATIO - 1)) begin
            valid_reg <= 1'b0;
            count_reg <= '0;
          end else begin
            count_reg <= count_reg + 1'b1;
          end
        end
      end
    end
  end

endmodule
