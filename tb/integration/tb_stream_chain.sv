`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/integration/tb_stream_chain.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Integration testbench for a patterned stream through FIFO, skid, and slice stages.
// Flow Diagram:
//   tid -> u_gen -> s0 -> u_fifo -> s1 -> u_skid -> s2 -> u_slice -> s3
// Key Behavior:
//   - tid -> rv_pattern_gen -> s0 -> rv_fifo -> s1 -> rv_skid -> s2 -> rv_slice -> s3
//   - u_gen (rv_pattern_gen) : Generates a selected deterministic stream pattern
// Submodules  :
//   - u_gen (rv_pattern_gen) : Generates a selected deterministic stream pattern
//   - u_slice (rv_slice) : Adds a one-deep elastic stage on a ready/valid stream
//   - u_skid (rv_skid) : Captures one stalled beat to break ready timing paths
//   - u_fifo (rv_fifo) : Buffers ready/valid traffic with ordered storage
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_stream_chain;

  import pattern_pkg::*;

  localparam int DATA_WIDTH = 32;
  localparam int FIFO_DEPTH = 8;
  localparam logic [7:0] TID_CONST         = 8'd0;
  localparam logic [7:0] TID_PRBS_UNROLLED = 8'd2;
  localparam logic [7:0] TID_PRBS_PARALLEL = 8'd3;
  localparam logic [7:0] TID_TOGGLE        = 8'd6;

  typedef struct packed {
    logic [DATA_WIDTH-1:0] data;
    logic                  last;
    logic [7:0]            id;
    logic [7:0]            user;
  } beat_t;

  logic clk;
  logic rst;
  logic [7:0] tid;

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (8),
    .USER_WIDTH(8)
  ) s0();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (8),
    .USER_WIDTH(8)
  ) s1();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (8),
    .USER_WIDTH(8)
  ) s2();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (8),
    .USER_WIDTH(8)
  ) s3();

  rv_pattern_gen #(
    .DATA_WIDTH(DATA_WIDTH)
  ) u_gen (
    .clk   (clk),
    .rst  (rst),
    .tid   (tid),
    .source(s0)
  );

  `TB_REPORTING("tb_stream_chain", "u_gen, u_fifo, u_skid, u_slice")

  rv_fifo #(
    .DATA_WIDTH(DATA_WIDTH),
    .DEPTH     (FIFO_DEPTH)
  ) u_fifo (
    .clk   (clk),
    .rst  (rst),
    .sink  (s0),
    .source(s1)
  );

  rv_skid u_skid (
    .clk   (clk),
    .rst  (rst),
    .sink  (s1),
    .source(s2)
  );

  rv_slice u_slice (
    .clk   (clk),
    .rst  (rst),
    .sink  (s2),
    .source(s3)
  );

  beat_t expected_q[$];
  beat_t s0_beat;
  int    transfers_seen;

  always #5 clk = ~clk;

  clocking cb @(posedge clk);
    default input #1step output #1step;
  endclocking

  assign s3.ready = !rst;

  task automatic start_test(input logic [7:0] tid_value);
    begin
      tid = tid_value;
      rst = 1'b1;
      repeat (5) @(posedge clk);
      rst = 1'b0;
      do begin
        @(cb);
      end while (!s0.valid);
              `TB_CHECK(s0.valid, $sformatf("tb_stream_chain: generator valid not asserted after reset"));
              `TB_CHECK(s0.id == tid_value, $sformatf("tb_stream_chain: generator id mismatch got=%0d exp=%0d", s0.id, tid_value));
              `TB_CHECK(s0.last == 1'b0, $sformatf("tb_stream_chain: generator last must remain low"));
              `TB_CHECK(s0.user == 8'h00, $sformatf("tb_stream_chain: generator user must remain zero"));
    end
  endtask

  task automatic run_for_transfers(input int transfer_target);
    begin
      while (transfers_seen < transfer_target) begin
        @(cb);
      end
    end
  endtask

  always_comb begin
    s0_beat.data = s0.data;
    s0_beat.last = s0.last;
    s0_beat.id   = s0.id;
    s0_beat.user = s0.user;
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      expected_q.delete();
      transfers_seen <= 0;
    end else begin
      if (s0.valid && s0.ready) begin
        expected_q.push_back(s0_beat);
                  `TB_CHECK(s0.id == tid, $sformatf("tb_stream_chain: generator id mismatch got=%0d exp=%0d", s0.id, tid));
                  `TB_CHECK(s0.last == 1'b0, $sformatf("tb_stream_chain: generator last must remain low"));
                  `TB_CHECK(s0.user == 8'h00, $sformatf("tb_stream_chain: generator user must remain zero"));
      end

      if (s3.valid && s3.ready) begin
                  `TB_CHECK(expected_q.size() > 0, $sformatf("tb_stream_chain: unexpected output data"));
        if (expected_q.size() > 0) begin
                  `TB_CHECK(s3.data == expected_q[0].data, $sformatf("tb_stream_chain: data mismatch expected=%h got=%h", expected_q[0].data, s3.data));
                  `TB_CHECK(s3.last == expected_q[0].last, $sformatf("tb_stream_chain: last mismatch expected=%0b got=%0b", expected_q[0].last, s3.last));
                  `TB_CHECK(s3.id == expected_q[0].id, $sformatf("tb_stream_chain: id mismatch expected=%0d got=%0d", expected_q[0].id, s3.id));
                  `TB_CHECK(s3.user == expected_q[0].user, $sformatf("tb_stream_chain: user mismatch expected=%0d got=%0d", expected_q[0].user, s3.user));
          expected_q.pop_front();
        end
        transfers_seen <= transfers_seen + 1;
      end
    end
  end

  initial begin : test_main
    clk = 1'b0;
    rst = 1'b1;
    tid = 8'd0;

    start_test(TID_CONST);
    run_for_transfers(50);

    start_test(TID_PRBS_UNROLLED);
    run_for_transfers(100);

    start_test(TID_PRBS_PARALLEL);
    run_for_transfers(150);

    start_test(TID_TOGGLE);
    run_for_transfers(100);

    #100;
    $display("%0t tb_stream_chain completed successfully", $time);
    tb_finish();
  end

endmodule
