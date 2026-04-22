`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/memory/rv_afifo.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Wraps rv_fifo with a CDC bridge on the output stream.
// Key Behavior:
//   - Uses rv_fifo in the input clock domain for storage/ordering.
//   - Transfers one payload at a time into the output clock domain using
//     pulse-based handshake and synchronized payload bus.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_afifo #(
  parameter int DATA_WIDTH      = 32,
  parameter int DEPTH           = 4,
  parameter int CDC_SYNC_STAGES = 2
) (
  input logic src_clk,
  input logic src_rst,
  input logic dst_clk,
  input logic dst_rst,
  stream_if.sink   sink,
  stream_if.source source
);

  localparam int ID_WIDTH      = $bits(sink.id);
  localparam int USER_WIDTH    = $bits(sink.user);
  localparam int PAYLOAD_WIDTH = DATA_WIDTH + 1 + ID_WIDTH + USER_WIDTH;

  logic fifo_to_cdc_ready;
  logic fifo_to_cdc_valid;
  logic [DATA_WIDTH-1:0] fifo_to_cdc_data;
  logic                  fifo_to_cdc_last;
  logic [ID_WIDTH-1:0]   fifo_to_cdc_id;
  logic [USER_WIDTH-1:0] fifo_to_cdc_user;

  logic [PAYLOAD_WIDTH-1:0] payload_hold_reg;
  logic [PAYLOAD_WIDTH-1:0] payload_sync_out;

  logic req_toggle_reg;
  logic req_toggle_out_sync;
  logic req_toggle_hist_reg;
  logic ack_pulse_out_reg;
  logic ack_pulse_in;
  logic req_inflight_reg;
  logic wait_settle_reg;
  logic source_valid_reg;

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (ID_WIDTH),
    .USER_WIDTH(USER_WIDTH)
  ) fifo_to_cdc_if();

  initial begin
    if (DEPTH < 2)
      $fatal(1, "rv_afifo DEPTH must be >= 2");
    if (CDC_SYNC_STAGES < 2)
      $fatal(1, "rv_afifo CDC_SYNC_STAGES must be >= 2");
    if (DATA_WIDTH != $bits(sink.data))
      $fatal(1, "rv_afifo DATA_WIDTH must match stream_if data width");
    if ($bits(source.data) != DATA_WIDTH)
      $fatal(1, "rv_afifo source data width must match DATA_WIDTH");
    if ($bits(source.id) != ID_WIDTH)
      $fatal(1, "rv_afifo source id width must match sink id width");
    if ($bits(source.user) != USER_WIDTH)
      $fatal(1, "rv_afifo source user width must match sink user width");
  end

  rv_fifo #(
    .DATA_WIDTH(DATA_WIDTH),
    .DEPTH     (DEPTH)
  ) u_rv_fifo (
    .clk   (src_clk),
    .rst   (src_rst),
    .sink  (sink),
    .source(fifo_to_cdc_if)
  );

  assign fifo_to_cdc_data = fifo_to_cdc_if.data;
  assign fifo_to_cdc_last = fifo_to_cdc_if.last;
  assign fifo_to_cdc_id   = fifo_to_cdc_if.id;
  assign fifo_to_cdc_user = fifo_to_cdc_if.user;
  assign fifo_to_cdc_valid = fifo_to_cdc_if.valid;
  assign fifo_to_cdc_if.ready = fifo_to_cdc_ready;

  assign fifo_to_cdc_ready = !req_inflight_reg;

  bit_sync #(
    .STAGES(CDC_SYNC_STAGES)
  ) u_req_sync (
    .clk    (dst_clk),
    .rst    (dst_rst),
    .d_async(req_toggle_reg),
    .q_sync (req_toggle_out_sync)
  );

  pulse_sync #(
    .STAGES(CDC_SYNC_STAGES)
  ) u_ack_sync (
    .src_clk  (dst_clk),
    .src_rst  (dst_rst),
    .src_pulse(ack_pulse_out_reg),
    .dst_clk  (src_clk),
    .dst_rst  (src_rst),
    .dst_pulse(ack_pulse_in)
  );

  bus_sync #(
    .WIDTH      (PAYLOAD_WIDTH),
    .STAGES     (CDC_SYNC_STAGES),
    .RESET_VALUE('0)
  ) u_payload_sync (
    .clk    (dst_clk),
    .rst    (dst_rst),
    .d_async(payload_hold_reg),
    .q_sync (payload_sync_out)
  );

  always_ff @(posedge src_clk) begin
    if (src_rst) begin
      payload_hold_reg <= '0;
      req_toggle_reg <= 1'b0;
      req_inflight_reg <= 1'b0;
    end else begin
      if (ack_pulse_in) begin
        req_inflight_reg <= 1'b0;
      end

      if (fifo_to_cdc_valid && fifo_to_cdc_ready) begin
        payload_hold_reg <= {
          fifo_to_cdc_data,
          fifo_to_cdc_last,
          fifo_to_cdc_id,
          fifo_to_cdc_user
        };
        req_toggle_reg <= ~req_toggle_reg;
        req_inflight_reg <= 1'b1;
      end
    end
  end

  always_ff @(posedge dst_clk) begin
    if (dst_rst) begin
      req_toggle_hist_reg <= 1'b0;
      wait_settle_reg  <= 1'b0;
      source_valid_reg <= 1'b0;
      ack_pulse_out_reg <= 1'b0;
      source.data      <= '0;
      source.last      <= '0;
      source.id        <= '0;
      source.user      <= '0;
    end else begin
      ack_pulse_out_reg <= 1'b0;

      if ((req_toggle_out_sync != req_toggle_hist_reg) && !wait_settle_reg && !source_valid_reg) begin
        req_toggle_hist_reg <= req_toggle_out_sync;
        wait_settle_reg <= 1'b1;
      end else if (wait_settle_reg) begin
        wait_settle_reg  <= 1'b0;
        source_valid_reg <= 1'b1;
        source.data      <= payload_sync_out[PAYLOAD_WIDTH-1 -: DATA_WIDTH];
        source.last      <= payload_sync_out[USER_WIDTH+ID_WIDTH];
        source.id        <= payload_sync_out[USER_WIDTH +: ID_WIDTH];
        source.user      <= payload_sync_out[0 +: USER_WIDTH];
      end

      if (source_valid_reg && source.ready) begin
        source_valid_reg  <= 1'b0;
        ack_pulse_out_reg <= 1'b1;
      end
    end
  end

  assign source.valid = source_valid_reg;

endmodule
