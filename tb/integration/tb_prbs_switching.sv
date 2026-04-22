`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/integration/tb_prbs_switching.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Integration testbench for muxed and demuxed PRBS stream switching.
// Flow Diagram:
//   {u_src0,u_src1,u_src2,u_src3} -> u_mux(sel from u_rr_arbiter) -> u_demux(sel=src+1)
//   u_demux -> 4x u_slice -> {u_chk_out0,u_chk_out1,u_chk_out2,u_chk_out3}
// Key Behavior:
//   - src0 rv_prbs_parallel (seed 31'h0000_0123) --+
//   - u_chk_out1 (prbs_parallel_chk) : Checks lane-based PRBS stream data against expected state
//   - u_chk_out2 (prbs_parallel_chk) : Checks lane-based PRBS stream data against expected state
// Submodules  :
//   - u_chk_out1 (prbs_parallel_chk) : Checks lane-based PRBS stream data against expected state
//   - u_chk_out2 (prbs_parallel_chk) : Checks lane-based PRBS stream data against expected state
//   - u_chk_out0 (prbs_unrolled_chk) : Checks unrolled PRBS stream data against expected state
//   - u_chk_out3 (prbs_unrolled_chk) : Checks unrolled PRBS stream data against expected state
//   - u_src0 (rv_prbs_parallel) : Generates a lane-based PRBS ready/valid traffic stream
//   - u_src1 (rv_prbs_parallel) : Generates a lane-based PRBS ready/valid traffic stream
//   - u_src2 (rv_prbs_unrolled) : Generates a serial-equivalent unrolled PRBS ready/valid stream
//   - u_src3 (rv_prbs_unrolled) : Generates a serial-equivalent unrolled PRBS ready/valid stream
//   - u_rr_arbiter (rr_arbiter) : Selects the next requester using round-robin policy
//   - u_pacer (pulse_gen) : Generates a periodic one-cycle enable pulse
//   - u_slice (rv_slice) : Adds a one-deep elastic stage on a ready/valid stream
//   - u_demux (rv_demux) : Routes one ready/valid input stream to the selected output branch
//   - u_mux (rv_mux) : Routes one selected ready/valid input stream to the shared output
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_prbs_switching;

  import prbs_pkg::*;

  localparam int DATA_WIDTH = 16;
  localparam int NUM_STREAMS = 4;
  localparam prbs_poly_e PRBS_SEL = PRBS15;
  localparam logic [30:0] SEED0 = 31'h0000_0123;
  localparam logic [30:0] SEED1 = 31'h0000_0456;
  localparam logic [30:0] SEED2 = 31'h0000_0789;
  localparam logic [30:0] SEED3 = 31'h0000_0abc;
  localparam int PACE_PERIOD = 8;
  localparam realtime CLK_PERIOD_NS = 4.000;
  localparam int BASE_MEASURE_CYCLES = 512;
  localparam int FAIR_RUN_CYCLES = 512;

  logic clk;
  logic rst;
  logic clk_en;
  logic seed_load;
  logic [30:0] seed_vec[NUM_STREAMS];
  logic [NUM_STREAMS-1:0] branch_ready;

  logic [NUM_STREAMS-1:0] req_vec;
  logic [NUM_STREAMS-1:0] grant_vec;
  logic grant_valid;
  logic [1:0] mux_select;
  logic [1:0] demux_select;
  logic mux_transfer;

  stream_if #(.DATA_WIDTH(DATA_WIDTH)) src_bus[NUM_STREAMS]();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) mux_to_demux();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) demux_to_slice[NUM_STREAMS]();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) slice_to_chk[NUM_STREAMS]();

  logic [NUM_STREAMS-1:0] source_valid_vec;
  logic [NUM_STREAMS-1:0] source_transfer_vec;
  logic [NUM_STREAMS-1:0] output_transfer_vec;
  logic [NUM_STREAMS-1:0] output_valid_vec;

  logic chk_match_parallel0;
  logic chk_error_parallel0;
  logic chk_sticky_error_parallel0;
  logic [31:0] chk_error_count_parallel0;
  logic chk_locked_parallel0;

  logic chk_match_parallel1;
  logic chk_error_parallel1;
  logic chk_sticky_error_parallel1;
  logic [31:0] chk_error_count_parallel1;
  logic chk_locked_parallel1;

  logic chk_match_unrolled2;
  logic chk_error_unrolled2;
  logic chk_sticky_error_unrolled2;
  logic [31:0] chk_error_count_unrolled2;
  logic chk_locked_unrolled2;

  logic chk_match_unrolled3;
  logic chk_error_unrolled3;
  logic chk_sticky_error_unrolled3;
  logic [31:0] chk_error_count_unrolled3;
  logic chk_locked_unrolled3;

  int cycle_count;
  int source_transfer_count[NUM_STREAMS];
  int output_transfer_count[NUM_STREAMS];
  int arb_grant_count[NUM_STREAMS];
  int mux_transfer_count;
  int backpressure_events;

  `TB_REPORTING("tb_prbs_switching", "u_pacer, u_src0, u_src1, u_src2, u_src3, u_rr_arbiter, u_mux, u_demux, u_slice[0:3], u_chk_out0, u_chk_out1, u_chk_out2, u_chk_out3")

  pulse_gen #(
    .PERIOD(PACE_PERIOD)
  ) u_pacer (
    .clk   (clk),
    .rst   (rst),
    .enable(1'b1),
    .pulse (clk_en)
  );

  rv_prbs_parallel #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_src0 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (clk_en),
    .seed     (seed_vec[0]),
    .seed_load(seed_load),
    .source   (src_bus[0])
  );

  rv_prbs_parallel #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_src1 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (clk_en),
    .seed     (seed_vec[1]),
    .seed_load(seed_load),
    .source   (src_bus[1])
  );

  rv_prbs_unrolled #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_src2 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (clk_en),
    .seed     (seed_vec[2]),
    .seed_load(seed_load),
    .source   (src_bus[2])
  );

  rv_prbs_unrolled #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_src3 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (clk_en),
    .seed     (seed_vec[3]),
    .seed_load(seed_load),
    .source   (src_bus[3])
  );

  rr_arbiter #(
    .NUM_REQS(NUM_STREAMS)
  ) u_rr_arbiter (
    .clk       (clk),
    .rst       (rst),
    .req       (req_vec),
    .advance   (mux_transfer),
    .grant     (grant_vec),
    .grant_valid(grant_valid),
    .grant_idx (mux_select)
  );

  rv_mux #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_INPUTS(NUM_STREAMS)
  ) u_mux (
    .clk   (clk),
    .rst   (rst),
    .select(mux_select),
    .sinks (src_bus),
    .source(mux_to_demux)
  );

  rv_demux #(
    .DATA_WIDTH (DATA_WIDTH),
    .NUM_OUTPUTS(NUM_STREAMS)
  ) u_demux (
    .clk    (clk),
    .rst    (rst),
    .select (demux_select),
    .sink   (mux_to_demux),
    .sources(demux_to_slice)
  );

  genvar idx;
  generate
    for (idx = 0; idx < NUM_STREAMS; idx++) begin : g_outputs
      rv_slice u_slice (
        .clk   (clk),
        .rst   (rst),
        .sink  (demux_to_slice[idx]),
        .source(slice_to_chk[idx])
      );

      assign slice_to_chk[idx].ready = branch_ready[idx];

      assign source_valid_vec[idx] = src_bus[idx].valid;
      assign source_transfer_vec[idx] = src_bus[idx].valid && src_bus[idx].ready;
      assign output_transfer_vec[idx] = slice_to_chk[idx].valid && slice_to_chk[idx].ready;
      assign output_valid_vec[idx] = slice_to_chk[idx].valid;
    end
  endgenerate

  prbs_unrolled_chk #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_chk_out0 (
    .clk         (clk),
    .rst         (rst),
    .seed        (seed_vec[3]),
    .stream      (slice_to_chk[0]),
    .match       (chk_match_unrolled3),
    .error       (chk_error_unrolled3),
    .sticky_error(chk_sticky_error_unrolled3),
    .error_count (chk_error_count_unrolled3),
    .locked      (chk_locked_unrolled3)
  );

  prbs_parallel_chk #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_chk_out1 (
    .clk         (clk),
    .rst         (rst),
    .seed        (seed_vec[0]),
    .stream      (slice_to_chk[1]),
    .match       (chk_match_parallel0),
    .error       (chk_error_parallel0),
    .sticky_error(chk_sticky_error_parallel0),
    .error_count (chk_error_count_parallel0),
    .locked      (chk_locked_parallel0)
  );

  prbs_parallel_chk #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_chk_out2 (
    .clk         (clk),
    .rst         (rst),
    .seed        (seed_vec[1]),
    .stream      (slice_to_chk[2]),
    .match       (chk_match_parallel1),
    .error       (chk_error_parallel1),
    .sticky_error(chk_sticky_error_parallel1),
    .error_count (chk_error_count_parallel1),
    .locked      (chk_locked_parallel1)
  );

  prbs_unrolled_chk #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_chk_out3 (
    .clk         (clk),
    .rst         (rst),
    .seed        (seed_vec[2]),
    .stream      (slice_to_chk[3]),
    .match       (chk_match_unrolled2),
    .error       (chk_error_unrolled2),
    .sticky_error(chk_sticky_error_unrolled2),
    .error_count (chk_error_count_unrolled2),
    .locked      (chk_locked_unrolled2)
  );

  assign req_vec = source_valid_vec;
  assign demux_select = mux_select + 2'd1;
  assign mux_transfer = mux_to_demux.valid && mux_to_demux.ready;

  always #(CLK_PERIOD_NS / 2.0) clk = ~clk;

  clocking cb @(posedge clk);
    default input #1step output #1step;
  endclocking

  always_ff @(posedge clk) begin : p_counters
    int source_idx;
    if (rst) begin
      cycle_count <= 0;
      mux_transfer_count <= 0;
      backpressure_events <= 0;
      for (source_idx = 0; source_idx < NUM_STREAMS; source_idx++) begin
        source_transfer_count[source_idx] <= 0;
        output_transfer_count[source_idx] <= 0;
        arb_grant_count[source_idx] <= 0;
      end
    end else begin
      cycle_count <= cycle_count + 1;

      if (mux_transfer) begin
        mux_transfer_count <= mux_transfer_count + 1;
        arb_grant_count[mux_select] <= arb_grant_count[mux_select] + 1;
      end

      for (source_idx = 0; source_idx < NUM_STREAMS; source_idx++) begin
        if (source_transfer_vec[source_idx]) begin
          source_transfer_count[source_idx] <= source_transfer_count[source_idx] + 1;
        end
        if (output_transfer_vec[source_idx]) begin
          output_transfer_count[source_idx] <= output_transfer_count[source_idx] + 1;
        end
      end

      if ((output_valid_vec[0] && !branch_ready[0]) ||
          (output_valid_vec[1] && !branch_ready[1]) ||
          (output_valid_vec[2] && !branch_ready[2]) ||
          (output_valid_vec[3] && !branch_ready[3])) begin
        backpressure_events <= backpressure_events + 1;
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
      seed_load = 1'b0;
      set_all_branch_ready(1'b0);
      seed_vec[0] = SEED0;
      seed_vec[1] = SEED1;
      seed_vec[2] = SEED2;
      seed_vec[3] = SEED3;
      repeat (8) @(posedge clk);
      rst = 1'b0;
      @(cb);
    end
  endtask

  task automatic seed_all_sources;
    begin
      seed_load = 1'b1;
      @(cb);
      seed_load = 1'b0;
    end
  endtask

  task automatic wait_for_first_mux_transfer;
    begin
      while (!mux_transfer) begin
        @(cb);
      end
    end
  endtask

  task automatic wait_for_outputs_idle;
    int timeout_cycles;
    begin
      timeout_cycles = 0;
      while ((mux_to_demux.valid ||
              output_valid_vec[0] ||
              output_valid_vec[1] ||
              output_valid_vec[2] ||
              output_valid_vec[3]) &&
             (timeout_cycles < 256)) begin
        @(cb);
        timeout_cycles++;
      end

              `TB_CHECK(!mux_to_demux.valid, $sformatf("tb_prbs_switching: mux output did not go idle"));
    end
  endtask

  task automatic check_all_errors_clear(input string test_name);
    begin
              `TB_CHECK(!chk_sticky_error_unrolled3, $sformatf("%s: out0 checker reported sticky_error", test_name));
              `TB_CHECK(!chk_sticky_error_parallel0, $sformatf("%s: out1 checker reported sticky_error", test_name));
              `TB_CHECK(!chk_sticky_error_parallel1, $sformatf("%s: out2 checker reported sticky_error", test_name));
              `TB_CHECK(!chk_sticky_error_unrolled2, $sformatf("%s: out3 checker reported sticky_error", test_name));

              `TB_CHECK(chk_error_count_unrolled3 == 0, $sformatf("%s: out0 checker error_count=%0d", test_name, chk_error_count_unrolled3));
              `TB_CHECK(chk_error_count_parallel0 == 0, $sformatf("%s: out1 checker error_count=%0d", test_name, chk_error_count_parallel0));
              `TB_CHECK(chk_error_count_parallel1 == 0, $sformatf("%s: out2 checker error_count=%0d", test_name, chk_error_count_parallel1));
              `TB_CHECK(chk_error_count_unrolled2 == 0, $sformatf("%s: out3 checker error_count=%0d", test_name, chk_error_count_unrolled2));

              `TB_CHECK(chk_locked_unrolled3, $sformatf("%s: out0 checker never locked", test_name));
              `TB_CHECK(chk_locked_parallel0, $sformatf("%s: out1 checker never locked", test_name));
              `TB_CHECK(chk_locked_parallel1, $sformatf("%s: out2 checker never locked", test_name));
              `TB_CHECK(chk_locked_unrolled2, $sformatf("%s: out3 checker never locked", test_name));
    end
  endtask

  task automatic print_transfer_stats(input string tag);
    begin
      $display("%s source transfers: src0=%0d src1=%0d src2=%0d src3=%0d",
               tag,
               source_transfer_count[0], source_transfer_count[1],
               source_transfer_count[2], source_transfer_count[3]);
      $display("%s output transfers: out0=%0d out1=%0d out2=%0d out3=%0d mux=%0d",
               tag,
               output_transfer_count[0], output_transfer_count[1],
               output_transfer_count[2], output_transfer_count[3],
               mux_transfer_count);
      $display("%s arbiter grants: src0=%0d src1=%0d src2=%0d src3=%0d",
               tag,
               arb_grant_count[0], arb_grant_count[1],
               arb_grant_count[2], arb_grant_count[3]);
    end
  endtask

  task automatic test_base_routing_and_fairness;
    int start_source_count[NUM_STREAMS];
    int start_output_count[NUM_STREAMS];
    int start_grant_count[NUM_STREAMS];
    int idx_local;
    int delta_grant;
    begin
      $display("%0t tb_prbs_switching base routing/fairness", $time);
      $display("tb_prbs_switching swizzle: src0->out1 src1->out2 src2->out3 src3->out0");

      set_all_branch_ready(1'b1);
      seed_all_sources();
      wait_for_first_mux_transfer();

      for (idx_local = 0; idx_local < NUM_STREAMS; idx_local++) begin
        start_source_count[idx_local] = source_transfer_count[idx_local];
        start_output_count[idx_local] = output_transfer_count[idx_local];
        start_grant_count[idx_local] = arb_grant_count[idx_local];
      end

      repeat (FAIR_RUN_CYCLES) begin
        @(cb);
      end

      check_all_errors_clear("tb_prbs_switching base");

      for (idx_local = 0; idx_local < NUM_STREAMS; idx_local++) begin
                  `TB_CHECK((source_transfer_count[idx_local] - start_source_count[idx_local]) > 0, $sformatf("tb_prbs_switching: source %0d received no service", idx_local));
      end

              `TB_CHECK((output_transfer_count[0] - start_output_count[0]) > 0, $sformatf("tb_prbs_switching: out0 saw no transfers from src3"));
              `TB_CHECK((output_transfer_count[1] - start_output_count[1]) > 0, $sformatf("tb_prbs_switching: out1 saw no transfers from src0"));
              `TB_CHECK((output_transfer_count[2] - start_output_count[2]) > 0, $sformatf("tb_prbs_switching: out2 saw no transfers from src1"));
              `TB_CHECK((output_transfer_count[3] - start_output_count[3]) > 0, $sformatf("tb_prbs_switching: out3 saw no transfers from src2"));

      for (idx_local = 0; idx_local < NUM_STREAMS; idx_local++) begin
        delta_grant = arb_grant_count[idx_local] - start_grant_count[idx_local];
                  `TB_CHECK(delta_grant > 0, $sformatf("tb_prbs_switching: arbiter never granted source %0d", idx_local));
      end

              `TB_CHECK(((arb_grant_count[0] - start_grant_count[0]) - (arb_grant_count[1] - start_grant_count[1])) <= 1 &&
              ((arb_grant_count[1] - start_grant_count[1]) - (arb_grant_count[0] - start_grant_count[0])) <= 1, $sformatf("tb_prbs_switching: src0/src1 grant imbalance too large"));
              `TB_CHECK(((arb_grant_count[2] - start_grant_count[2]) - (arb_grant_count[3] - start_grant_count[3])) <= 1 &&
              ((arb_grant_count[3] - start_grant_count[3]) - (arb_grant_count[2] - start_grant_count[2])) <= 1, $sformatf("tb_prbs_switching: src2/src3 grant imbalance too large"));

      print_transfer_stats("tb_prbs_switching base");
    end
  endtask

  task automatic test_backpressure_and_rate_sanity;
    int start_source_count[NUM_STREAMS];
    int start_output_count[NUM_STREAMS];
    int idx_local;
    begin
      $display("%0t tb_prbs_switching backpressure/rate", $time);

      set_all_branch_ready(1'b1);
      seed_all_sources();
      wait_for_first_mux_transfer();

      for (idx_local = 0; idx_local < NUM_STREAMS; idx_local++) begin
        start_source_count[idx_local] = source_transfer_count[idx_local];
        start_output_count[idx_local] = output_transfer_count[idx_local];
      end

      repeat (24) begin
        @(cb);
      end

      branch_ready = 4'b1110;
      repeat (18) begin
        @(cb);
      end

      branch_ready = 4'b1011;
      repeat (16) begin
        @(cb);
      end

      branch_ready = 4'b0111;
      repeat (14) begin
        @(cb);
      end

      branch_ready = 4'b1101;
      repeat (20) begin
        @(cb);
      end

      set_all_branch_ready(1'b1);
      repeat (64) begin
        @(cb);
      end

      wait_for_outputs_idle();
      check_all_errors_clear("tb_prbs_switching backpressure");

      for (idx_local = 0; idx_local < NUM_STREAMS; idx_local++) begin
                  `TB_CHECK((source_transfer_count[idx_local] - start_source_count[idx_local]) > 0, $sformatf("tb_prbs_switching: source %0d saw no backpressure-era service", idx_local));
      end

              `TB_CHECK((output_transfer_count[0] - start_output_count[0]) > 0, $sformatf("tb_prbs_switching: out0 saw no backpressure-era transfers"));
              `TB_CHECK((output_transfer_count[1] - start_output_count[1]) > 0, $sformatf("tb_prbs_switching: out1 saw no backpressure-era transfers"));
              `TB_CHECK((output_transfer_count[2] - start_output_count[2]) > 0, $sformatf("tb_prbs_switching: out2 saw no backpressure-era transfers"));
              `TB_CHECK((output_transfer_count[3] - start_output_count[3]) > 0, $sformatf("tb_prbs_switching: out3 saw no backpressure-era transfers"));
              `TB_CHECK(backpressure_events > 0, $sformatf("tb_prbs_switching: no real branch backpressure observed"));

      print_transfer_stats("tb_prbs_switching backpressure");
    end
  endtask

  initial begin : test_main
    clk = 1'b0;

    apply_reset();
    test_base_routing_and_fairness();

    apply_reset();
    test_backpressure_and_rate_sanity();

    $display("%0t tb_prbs_switching completed successfully", $time);
    tb_finish();
  end

endmodule
