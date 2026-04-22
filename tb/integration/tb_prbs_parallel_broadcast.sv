`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/integration/tb_prbs_parallel_broadcast.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Integration testbench for a paced PRBS parallel source through FIFO, broadcast, and slices.
// Flow Diagram:
//   u_rate_gen -> clk_en -> u_src -> u_fifo -> u_broadcast
//   u_broadcast -> 4x u_slice -> 4x paced sink/checkers
// Key Behavior:
//   - rate_gen_frac(ACCUM_WIDTH=16, RATE=17185) -> clk_en -> rv_prbs_parallel
//   - u_chk (prbs_parallel_chk) : Checks lane-based PRBS stream data against expected state
//   - u_src (rv_prbs_parallel) : Generates a lane-based PRBS ready/valid traffic stream
// Submodules  :
//   - u_chk (prbs_parallel_chk) : Checks lane-based PRBS stream data against expected state
//   - u_src (rv_prbs_parallel) : Generates a lane-based PRBS ready/valid traffic stream
//   - u_rate_gen (rate_gen_frac) : Generates fractional-rate enable pulses using an accumulator
//   - u_broadcast (rv_broadcast) : Replicates one ready/valid stream to all output branches
//   - u_slice (rv_slice) : Adds a one-deep elastic stage on a ready/valid stream
//   - u_fifo (rv_fifo) : Buffers ready/valid traffic with ordered storage
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_prbs_parallel_broadcast;

  import prbs_pkg::*;

  localparam int DATA_WIDTH = 32;
  localparam int NUM_BRANCHES = 4;
  localparam prbs_poly_e PRBS_SEL = PRBS23;
  localparam logic [30:0] SEED = 31'h0005_4321;
  localparam int FIFO_DEPTH = 16;
  localparam int ACCUM_WIDTH = 16;
  localparam int RATE = 17185;
  localparam int ACCUM_MODULUS = (1 << ACCUM_WIDTH);
  localparam realtime CLK_PERIOD_NS = 3.103030303;
  localparam real CLK_FREQ_MHZ = 322.265625;
  localparam real RATE_RATIO = (1.0 * RATE) / ACCUM_MODULUS;
  localparam real PEAK_GBPS = (CLK_FREQ_MHZ * DATA_WIDTH) / 1000.0;
  localparam real EXPECTED_BEAT_RATE_MHZ = CLK_FREQ_MHZ * RATE_RATIO;
  localparam real EXPECTED_GBPS = (EXPECTED_BEAT_RATE_MHZ * DATA_WIDTH) / 1000.0;
  localparam int BASE_MEASURE_CYCLES = 8192;
  localparam real BASE_EXPECTED_TRANSFERS = BASE_MEASURE_CYCLES * RATE_RATIO;
  localparam real BASE_TRANSFER_TOLERANCE = 2.0;
  localparam real BASE_GBPS_TOLERANCE = 0.005;

  logic clk;
  logic rst;
  logic rate_enable;
  logic clk_en;
  logic [30:0] seed;
  logic seed_load;
  logic [NUM_BRANCHES-1:0] branch_ready;

  stream_if #(.DATA_WIDTH(DATA_WIDTH)) src_to_fifo();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) fifo_to_bc();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) bc_to_slice[NUM_BRANCHES]();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) slice_to_chk[NUM_BRANCHES]();

  logic [NUM_BRANCHES-1:0] chk_match;
  logic [NUM_BRANCHES-1:0] chk_error;
  logic [NUM_BRANCHES-1:0] chk_sticky_error;
  logic [NUM_BRANCHES-1:0] chk_locked;
  logic [NUM_BRANCHES-1:0] branch_transfer;
  logic [NUM_BRANCHES-1:0] branch_valid;
  logic [31:0] chk_error_count[NUM_BRANCHES];
  `TB_REPORTING("tb_prbs_parallel_broadcast", "u_rate_gen, u_src, u_fifo, u_broadcast, u_slice[0:3], u_chk[0:3]")

  int cycle_count;
  int src_transfer_count;
  int fifo_transfer_count;
  int fifo_backlog_count;
  int max_fifo_backlog_count;
  int branch_transfer_count[NUM_BRANCHES];
  bit observed_branch_skew;

  genvar branch_idx;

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
    .source(fifo_to_bc)
  );

  rv_broadcast #(
    .DATA_WIDTH (DATA_WIDTH),
    .NUM_OUTPUTS(NUM_BRANCHES)
  ) u_broadcast (
    .clk    (clk),
    .rst    (rst),
    .sink   (fifo_to_bc),
    .sources(bc_to_slice)
  );

  generate
    for (branch_idx = 0; branch_idx < NUM_BRANCHES; branch_idx++) begin : g_branch
      rv_slice u_slice (
        .clk   (clk),
        .rst   (rst),
        .sink  (bc_to_slice[branch_idx]),
        .source(slice_to_chk[branch_idx])
      );

      prbs_parallel_chk #(
        .DATA_WIDTH(DATA_WIDTH),
        .PRBS_SEL  (PRBS_SEL)
      ) u_chk (
        .clk         (clk),
        .rst         (rst),
        .seed        (seed),
        .stream      (slice_to_chk[branch_idx]),
        .match       (chk_match[branch_idx]),
        .error       (chk_error[branch_idx]),
        .sticky_error(chk_sticky_error[branch_idx]),
        .error_count (chk_error_count[branch_idx]),
        .locked      (chk_locked[branch_idx])
      );

      assign slice_to_chk[branch_idx].ready = branch_ready[branch_idx];
      assign branch_transfer[branch_idx] = slice_to_chk[branch_idx].valid && slice_to_chk[branch_idx].ready;
      assign branch_valid[branch_idx] = slice_to_chk[branch_idx].valid;
    end
  endgenerate

  rate_gen_frac #(
    .ACCUM_WIDTH(ACCUM_WIDTH),
    .RATE       (RATE)
  ) u_rate_gen (
    .clk   (clk),
    .rst   (rst),
    .enable(rate_enable),
    .pulse (clk_en)
  );

  always #(CLK_PERIOD_NS / 2.0) clk = ~clk;

  clocking cb @(posedge clk);
    default input #1step output #1step;
  endclocking

  always_ff @(posedge clk) begin : p_counters
    int idx;
    if (rst) begin
      cycle_count <= 0;
      src_transfer_count <= 0;
      fifo_transfer_count <= 0;
      fifo_backlog_count <= 0;
      max_fifo_backlog_count <= 0;
      observed_branch_skew <= 1'b0;
      for (idx = 0; idx < NUM_BRANCHES; idx++) begin
        branch_transfer_count[idx] <= 0;
      end
    end else begin
      cycle_count <= cycle_count + 1;

      if (src_to_fifo.valid && src_to_fifo.ready) begin
        src_transfer_count <= src_transfer_count + 1;
      end

      if (fifo_to_bc.valid && fifo_to_bc.ready) begin
        fifo_transfer_count <= fifo_transfer_count + 1;
      end

      for (idx = 0; idx < NUM_BRANCHES; idx++) begin
        if (branch_transfer[idx]) begin
          branch_transfer_count[idx] <= branch_transfer_count[idx] + 1;
        end
      end

      case ({src_to_fifo.valid && src_to_fifo.ready, fifo_to_bc.valid && fifo_to_bc.ready})
        2'b10: fifo_backlog_count <= fifo_backlog_count + 1;
        2'b01: fifo_backlog_count <= fifo_backlog_count - 1;
        default: fifo_backlog_count <= fifo_backlog_count;
      endcase

      if ((src_to_fifo.valid && src_to_fifo.ready) && !(fifo_to_bc.valid && fifo_to_bc.ready)) begin
        if ((fifo_backlog_count + 1) > max_fifo_backlog_count) begin
          max_fifo_backlog_count <= fifo_backlog_count + 1;
        end
      end else if (fifo_backlog_count > max_fifo_backlog_count) begin
        max_fifo_backlog_count <= fifo_backlog_count;
      end

      if ((branch_transfer_count[0] != branch_transfer_count[1]) ||
          (branch_transfer_count[0] != branch_transfer_count[2]) ||
          (branch_transfer_count[0] != branch_transfer_count[3])) begin
        observed_branch_skew <= 1'b1;
      end
    end
  end

  task automatic set_all_branch_ready(input logic ready_value);
    begin
      if (ready_value) begin
        branch_ready = '1;
      end else begin
        branch_ready = '0;
      end
    end
  endtask

  task automatic apply_reset;
    begin
      rst = 1'b1;
      rate_enable = 1'b0;
      seed = SEED;
      seed_load = 1'b0;
      set_all_branch_ready(1'b0);
      repeat (8) @(posedge clk);
      rst = 1'b0;
      @(cb);
    end
  endtask

  task automatic wait_for_first_branch_transfer;
    begin
      while (!(slice_to_chk[0].valid && slice_to_chk[0].ready)) begin
        @(cb);
      end
    end
  endtask

  task automatic wait_for_pipeline_drain;
    int timeout_cycles;
    begin
      timeout_cycles = 0;

      while (((fifo_backlog_count != 0) ||
              src_to_fifo.valid ||
              fifo_to_bc.valid ||
              branch_valid[0] ||
              branch_valid[1] ||
              branch_valid[2] ||
              branch_valid[3]) &&
             (timeout_cycles < 2048)) begin
        @(cb);
        timeout_cycles++;
      end

              `TB_CHECK(fifo_backlog_count == 0, $sformatf("tb_prbs_parallel_broadcast: FIFO backlog did not drain"));
              `TB_CHECK(!src_to_fifo.valid && !fifo_to_bc.valid, $sformatf("tb_prbs_parallel_broadcast: upstream path did not go idle"));
              `TB_CHECK(!branch_valid[0] && !branch_valid[1] &&
              !branch_valid[2] && !branch_valid[3], $sformatf("tb_prbs_parallel_broadcast: branch slices did not drain"));
    end
  endtask

  task automatic check_all_branch_errors_clear(input string test_name);
    int idx;
    begin
      for (idx = 0; idx < NUM_BRANCHES; idx++) begin
                  `TB_CHECK(!chk_sticky_error[idx], $sformatf("%s: checker %0d reported sticky_error", test_name, idx));
                  `TB_CHECK(chk_error_count[idx] == 0, $sformatf("%s: checker %0d error_count=%0d",
                      test_name, idx, chk_error_count[idx]));
                  `TB_CHECK(chk_locked[idx], $sformatf("%s: checker %0d never locked", test_name, idx));
      end
    end
  endtask

  task automatic test_base_fractional_streaming;
    int idx;
    int start_branch_transfers[NUM_BRANCHES];
    int measured_transfers[NUM_BRANCHES];
    real measured_beat_rate_mhz;
    real measured_gbps;
    real transfer_error;
    real bitrate_error;
    begin
      $display("%0t tb_prbs_parallel_broadcast base fractional streaming", $time);
      $display("tb_prbs_parallel_broadcast: rate_gen_frac ACCUM_WIDTH=%0d RATE=%0d ratio=%0.12f",
               ACCUM_WIDTH, RATE, RATE_RATIO);
      $display("tb_prbs_parallel_broadcast: expected beat rate=%0.6f MHz payload rate=%0.6f Gbps",
               EXPECTED_BEAT_RATE_MHZ, EXPECTED_GBPS);

      set_all_branch_ready(1'b1);
      rate_enable = 1'b1;

      wait_for_first_branch_transfer();

      for (idx = 0; idx < NUM_BRANCHES; idx++) begin
        start_branch_transfers[idx] = branch_transfer_count[idx];
      end

      repeat (BASE_MEASURE_CYCLES) begin
        @(cb);
      end

      for (idx = 0; idx < NUM_BRANCHES; idx++) begin
        measured_transfers[idx] = branch_transfer_count[idx] - start_branch_transfers[idx];
      end

      measured_beat_rate_mhz = (measured_transfers[0] * CLK_FREQ_MHZ) / BASE_MEASURE_CYCLES;
      measured_gbps = (measured_beat_rate_mhz * DATA_WIDTH) / 1000.0;
      transfer_error = measured_transfers[0] - BASE_EXPECTED_TRANSFERS;
      if (transfer_error < 0.0) begin
        transfer_error = -transfer_error;
      end
      bitrate_error = measured_gbps - EXPECTED_GBPS;
      if (bitrate_error < 0.0) begin
        bitrate_error = -bitrate_error;
      end

      $display("tb_prbs_parallel_broadcast: expected transfers=%0.3f measured=%0d over %0d cycles",
               BASE_EXPECTED_TRANSFERS, measured_transfers[0], BASE_MEASURE_CYCLES);
      $display("tb_prbs_parallel_broadcast: measured beat rate=%0.6f MHz payload rate=%0.6f Gbps",
               measured_beat_rate_mhz, measured_gbps);

      check_all_branch_errors_clear("tb_prbs_parallel_broadcast base");

      for (idx = 0; idx < NUM_BRANCHES; idx++) begin
                  `TB_CHECK(measured_transfers[idx] > 0, $sformatf("tb_prbs_parallel_broadcast: branch %0d saw no base transfers", idx));
                  `TB_CHECK(measured_transfers[idx] == measured_transfers[0], $sformatf("tb_prbs_parallel_broadcast: base branch count mismatch b%0d=%0d b0=%0d",
                      idx, measured_transfers[idx], measured_transfers[0]));
      end

              `TB_CHECK(transfer_error <= BASE_TRANSFER_TOLERANCE, $sformatf("tb_prbs_parallel_broadcast: base transfer error too large got=%0d exp=%0.3f",
                    measured_transfers[0], BASE_EXPECTED_TRANSFERS));
              `TB_CHECK(bitrate_error <= BASE_GBPS_TOLERANCE, $sformatf("tb_prbs_parallel_broadcast: payload rate error too large got=%0.6f exp=%0.6f",
                    measured_gbps, EXPECTED_GBPS));
    end
  endtask

  task automatic test_backpressure_and_broadcast;
    int idx;
    int start_branch_transfers[NUM_BRANCHES];
    int stalled_cycles;
    begin
      $display("%0t tb_prbs_parallel_broadcast backpressure and broadcast", $time);

      set_all_branch_ready(1'b1);
      rate_enable = 1'b1;

      wait_for_first_branch_transfer();
      repeat (32) begin
        @(cb);
      end

      for (idx = 0; idx < NUM_BRANCHES; idx++) begin
        start_branch_transfers[idx] = branch_transfer_count[idx];
      end

      for (idx = 0; idx < NUM_BRANCHES; idx++) begin
        branch_ready = '1;
        branch_ready[idx] = 1'b0;

        for (stalled_cycles = 0; stalled_cycles < (12 + (idx * 4)); stalled_cycles++) begin
          @(cb);
        end

        branch_ready = '1;
        repeat (10) begin
          @(cb);
        end
      end

      branch_ready = 4'b1011;
      repeat (18) begin
        @(cb);
      end

      branch_ready = 4'b1101;
      repeat (14) begin
        @(cb);
      end

      set_all_branch_ready(1'b1);
      rate_enable = 1'b0;
      wait_for_pipeline_drain();

      check_all_branch_errors_clear("tb_prbs_parallel_broadcast backpressure");

      for (idx = 0; idx < NUM_BRANCHES; idx++) begin
                  `TB_CHECK((branch_transfer_count[idx] - start_branch_transfers[idx]) > 0, $sformatf("tb_prbs_parallel_broadcast: branch %0d saw no backpressure transfers", idx));
      end

              `TB_CHECK(max_fifo_backlog_count > 0, $sformatf("tb_prbs_parallel_broadcast: FIFO never buffered data"));
              `TB_CHECK(observed_branch_skew, $sformatf("tb_prbs_parallel_broadcast: branch-specific ready skew was never observed"));

      for (idx = 1; idx < NUM_BRANCHES; idx++) begin
                  `TB_CHECK(branch_transfer_count[idx] == branch_transfer_count[0], $sformatf("tb_prbs_parallel_broadcast: final branch count mismatch b%0d=%0d b0=%0d",
                      idx, branch_transfer_count[idx], branch_transfer_count[0]));
      end

              `TB_CHECK(branch_transfer_count[0] == fifo_transfer_count, $sformatf("tb_prbs_parallel_broadcast: final branch count %0d does not match broadcast count %0d",
                    branch_transfer_count[0], fifo_transfer_count));
    end
  endtask

  initial begin : test_main
    clk = 1'b0;

    apply_reset();
    test_base_fractional_streaming();

    apply_reset();
    test_backpressure_and_broadcast();

    $display("%0t tb_prbs_parallel_broadcast completed successfully", $time);
    tb_finish();
  end

endmodule
