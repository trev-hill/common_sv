`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/integration/tb_prbs_stream_path.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Integration testbench for a paced PRBS stream through a FIFO into a PRBS checker.
// Flow Diagram:
//   u_clk_en_gen -> clk_en -> u_src -> u_fifo -> sink side -> u_chk
// Key Behavior:
//   - pulse_gen(PERIOD=4) -> clk_en -> rv_prbs_parallel -> rv_fifo(DEPTH=128)
//   - u_chk (prbs_parallel_chk) : Checks lane-based PRBS stream data against expected state
//   - u_src (rv_prbs_parallel) : Generates a lane-based PRBS ready/valid traffic stream
// Submodules  :
//   - u_chk (prbs_parallel_chk) : Checks lane-based PRBS stream data against expected state
//   - u_src (rv_prbs_parallel) : Generates a lane-based PRBS ready/valid traffic stream
//   - u_clk_en_gen (pulse_gen) : Generates a periodic one-cycle enable pulse
//   - u_fifo (rv_fifo) : Buffers ready/valid traffic with ordered storage
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_prbs_stream_path;

  import prbs_pkg::*;

  localparam int DATA_WIDTH = 8;
  localparam prbs_poly_e PRBS_SEL = PRBS15;
  localparam logic [30:0] SEED = 31'h0000_1234;
  localparam int FIFO_DEPTH = 128;
  localparam int PULSE_PERIOD = 4;
  localparam realtime CLK_PERIOD_NS = 3.333;
  localparam int BASE_MEASURE_CYCLES = 400;
  localparam int BASE_EXPECTED_TRANSFERS = BASE_MEASURE_CYCLES / PULSE_PERIOD;
  localparam real PEAK_GBPS = 2.4;
  localparam real EXPECTED_GBPS = PEAK_GBPS / PULSE_PERIOD;

  logic clk;
  logic rst;
  logic clk_en;
  logic [30:0] seed;
  logic seed_load;
  logic sink_ready;

  stream_if #(.DATA_WIDTH(DATA_WIDTH)) src_to_fifo();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) fifo_to_sink();

  logic chk_match;
  logic chk_error;
  logic chk_sticky_error;
  logic [31:0] chk_error_count;
  logic chk_locked;

  int cycle_count;
  int src_transfer_count;
  int sink_transfer_count;
  int backlog_count;
  int max_backlog_count;

  `TB_REPORTING("tb_prbs_stream_path", "u_src, u_clk_en_gen, u_fifo, u_chk")

  rv_prbs_parallel #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_src (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (clk_en),
    .seed     (seed),
    .seed_load(seed_load),
    .source   (src_to_fifo)
  );

  rv_fifo #(
    .DATA_WIDTH(DATA_WIDTH),
    .DEPTH     (FIFO_DEPTH)
  ) u_fifo (
    .clk   (clk),
    .rst   (rst),
    .sink  (src_to_fifo),
    .source(fifo_to_sink)
  );

  prbs_parallel_chk #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_chk (
    .clk         (clk),
    .rst         (rst),
    .seed        (seed),
    .stream      (fifo_to_sink),
    .match       (chk_match),
    .error       (chk_error),
    .sticky_error(chk_sticky_error),
    .error_count (chk_error_count),
    .locked      (chk_locked)
  );

  pulse_gen #(
    .PERIOD(PULSE_PERIOD)
  ) u_clk_en_gen (
    .clk   (clk),
    .rst   (rst),
    .enable(1'b1),
    .pulse (clk_en)
  );

  assign fifo_to_sink.ready = sink_ready;

  always #(CLK_PERIOD_NS / 2.0) clk = ~clk;

  clocking cb @(posedge clk);
    default input #1step output #1step;
  endclocking

  always_ff @(posedge clk) begin
    if (rst) begin
      cycle_count <= 0;
      src_transfer_count <= 0;
      sink_transfer_count <= 0;
      backlog_count <= 0;
      max_backlog_count <= 0;
    end else begin
      cycle_count <= cycle_count + 1;

      if (src_to_fifo.valid && src_to_fifo.ready) begin
        src_transfer_count <= src_transfer_count + 1;
      end

      if (fifo_to_sink.valid && fifo_to_sink.ready) begin
        sink_transfer_count <= sink_transfer_count + 1;
      end

      case ({src_to_fifo.valid && src_to_fifo.ready, fifo_to_sink.valid && fifo_to_sink.ready})
        2'b10: backlog_count <= backlog_count + 1;
        2'b01: backlog_count <= backlog_count - 1;
        default: backlog_count <= backlog_count;
      endcase

      if ((src_to_fifo.valid && src_to_fifo.ready) && !(fifo_to_sink.valid && fifo_to_sink.ready)) begin
        if ((backlog_count + 1) > max_backlog_count) begin
          max_backlog_count <= backlog_count + 1;
        end
      end else if ((backlog_count > max_backlog_count)) begin
        max_backlog_count <= backlog_count;
      end
    end
  end

  task automatic apply_reset;
    begin
      clk = 1'b0;
      rst = 1'b1;
      seed = SEED;
      seed_load = 1'b0;
      sink_ready = 1'b0;
      repeat (8) @(posedge clk);
      rst = 1'b0;
      @(cb);
    end
  endtask

  task automatic wait_for_first_sink_transfer;
    begin
      while (!(fifo_to_sink.valid && fifo_to_sink.ready)) begin
        @(cb);
      end
    end
  endtask

  task automatic wait_for_backlog_zero;
    int timeout_cycles;
    begin
      timeout_cycles = 0;
      while ((backlog_count != 0) && (timeout_cycles < 1024)) begin
        @(cb);
        timeout_cycles++;
      end
              `TB_CHECK(backlog_count == 0, $sformatf("tb_prbs_stream_path: FIFO backlog did not drain"));
    end
  endtask

  task automatic test_base_paced_streaming;
    int start_cycles;
    int start_sink_transfers;
    int measured_transfers;
    real measured_gbps;
    begin
      $display("%0t tb_prbs_stream_path base paced streaming", $time);
      sink_ready = 1'b1;

      wait_for_first_sink_transfer();
      start_cycles = cycle_count;
      start_sink_transfers = sink_transfer_count;

      repeat (BASE_MEASURE_CYCLES) begin
        @(cb);
      end

      measured_transfers = sink_transfer_count - start_sink_transfers;
      measured_gbps = (measured_transfers * DATA_WIDTH * 0.3) / BASE_MEASURE_CYCLES;

      $display("tb_prbs_stream_path: expected transfers=%0d measured=%0d over %0d cycles",
               BASE_EXPECTED_TRANSFERS, measured_transfers, BASE_MEASURE_CYCLES);
      $display("tb_prbs_stream_path: expected payload rate=%0.3f Gbps measured=%0.3f Gbps",
               EXPECTED_GBPS, measured_gbps);

              `TB_CHECK(!chk_sticky_error, $sformatf("tb_prbs_stream_path: checker reported data errors in base test"));
              `TB_CHECK(chk_error_count == 0, $sformatf("tb_prbs_stream_path: checker error_count nonzero in base test"));
              `TB_CHECK(measured_transfers == BASE_EXPECTED_TRANSFERS, $sformatf("tb_prbs_stream_path: transfer count mismatch got=%0d exp=%0d",
                    measured_transfers, BASE_EXPECTED_TRANSFERS));
              `TB_CHECK(measured_transfers > 0, $sformatf("tb_prbs_stream_path: no sink transfers observed in base test"));
              `TB_CHECK(chk_locked, $sformatf("tb_prbs_stream_path: checker did not report lock in base test"));
    end
  endtask

  task automatic test_backpressure_and_fifo;
    int start_sink_transfers;
    int idx;
    begin
      $display("%0t tb_prbs_stream_path backpressure and fifo", $time);
      start_sink_transfers = sink_transfer_count;
      sink_ready = 1'b1;

      for (idx = 0; idx < 8; idx++) begin
        repeat (12) begin
          @(cb);
        end
        sink_ready = 1'b0;
        repeat (20) begin
          @(cb);
        end
        sink_ready = 1'b1;
      end

      repeat (64) begin
        @(cb);
      end

      wait_for_backlog_zero();

              `TB_CHECK(!chk_sticky_error, $sformatf("tb_prbs_stream_path: checker reported data errors in backpressure test"));
              `TB_CHECK(chk_error_count == 0, $sformatf("tb_prbs_stream_path: checker error_count nonzero in backpressure test"));
              `TB_CHECK((sink_transfer_count - start_sink_transfers) > 0, $sformatf("tb_prbs_stream_path: no sink transfers observed in backpressure test"));
              `TB_CHECK(max_backlog_count > 0, $sformatf("tb_prbs_stream_path: FIFO did not accumulate backlog under backpressure"));
              `TB_CHECK(src_transfer_count > sink_transfer_count, $sformatf("tb_prbs_stream_path: FIFO path never observed buffered source lead"));
    end
  endtask

  initial begin : test_main
    apply_reset();
    seed_load = 1'b1;
    @(cb);
    seed_load = 1'b0;

    test_base_paced_streaming();
    test_backpressure_and_fifo();

    $display("%0t tb_prbs_stream_path completed successfully", $time);
    tb_finish();
  end

endmodule
