`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/integration/tb_transform_fabric.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Integration testbench for arbitration, FIFO, broadcast, demux, and slice composition.
// Flow Diagram:
//   3x counter source -> u_arb_mux -> u_fifo -> u_broadcast
//   branch0: u_broadcast -> u_slice_all -> sink/checkers
//   branch1: u_broadcast -> u_demux -> {u_slice_demux0,u_slice_demux1} -> sinks/checkers
// Key Behavior:
//   - 3x counter source -> rv_arb_mux -> rv_fifo -> rv_broadcast
//   - u_bc_chk (broadcast_checker) : Checks strict fanout coherence across broadcast branches
//   - u_demux_chk (route_checker) : Checks selected-path routing and inactive-path quiescence
// Submodules  :
//   - u_bc_chk (broadcast_checker) : Checks strict fanout coherence across broadcast branches
//   - u_demux_chk (route_checker) : Checks selected-path routing and inactive-path quiescence
//   - u_fifo_chk (fifo_checker) : Checks FIFO ordering between input and output streams
//   - u_broadcast (rv_broadcast) : Replicates one ready/valid stream to all output branches
//   - u_all_rv_chk (rv_checker) : Asserts ready/valid protocol stability properties
//   - u_demux0_rv_chk (rv_checker) : Asserts ready/valid protocol stability properties
//   - u_demux1_rv_chk (rv_checker) : Asserts ready/valid protocol stability properties
//   - u_arb_mux (rv_arb_mux) : Combines round-robin arbitration with held stream selection
//   - u_slice_all (rv_slice) : Adds a one-deep elastic stage on a ready/valid stream
//   - u_slice_demux0 (rv_slice) : Adds a one-deep elastic stage on a ready/valid stream
//   - u_slice_demux1 (rv_slice) : Adds a one-deep elastic stage on a ready/valid stream
//   - u_demux (rv_demux) : Routes one ready/valid input stream to the selected output branch
//   - u_fifo (rv_fifo) : Buffers ready/valid traffic with ordered storage
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_transform_fabric;

  localparam int DATA_WIDTH = 16;
  localparam int NUM_SRCS = 3;
  localparam int TOTAL_BEATS_PER_SRC = 24;
  localparam int TOTAL_BEATS = NUM_SRCS * TOTAL_BEATS_PER_SRC;

  typedef logic [DATA_WIDTH-1:0] data_t;

  logic clk;
  logic rst;
  logic demux_select;
  int cycle_count;
  int src_accept_count[NUM_SRCS];
  int all_transfer_count;
  int demux_transfer_count[2];

  `TB_REPORTING("tb_transform_fabric", "u_arb_mux, u_fifo, u_broadcast, u_slice_all, u_demux, u_slice_demux0, u_slice_demux1, u_bc_chk, u_demux_chk, u_fifo_chk, u_all_rv_chk, u_demux0_rv_chk, u_demux1_rv_chk")

  stream_if #(.DATA_WIDTH(DATA_WIDTH)) src_bus[NUM_SRCS]();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) arb_to_fifo();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) fifo_to_bc();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) bc_out[2]();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) all_to_sink();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) demux_out[2]();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) demux_to_sink[2]();

  logic [NUM_SRCS-1:0] src_valid_drv;
  logic [DATA_WIDTH-1:0] src_data_drv[NUM_SRCS];
  logic [NUM_SRCS-1:0] src_ready_mon;

  data_t all_expected_q[$];
  data_t demux_expected_q0[$];
  data_t demux_expected_q1[$];

  rv_arb_mux #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_INPUTS(NUM_SRCS)
  ) u_arb_mux (
    .clk   (clk),
    .rst   (rst),
    .sinks (src_bus),
    .source(arb_to_fifo)
  );

  rv_fifo #(
    .DATA_WIDTH(DATA_WIDTH),
    .DEPTH     (8)
  ) u_fifo (
    .clk   (clk),
    .rst   (rst),
    .sink  (arb_to_fifo),
    .source(fifo_to_bc)
  );

  rv_broadcast #(
    .DATA_WIDTH (DATA_WIDTH),
    .NUM_OUTPUTS(2)
  ) u_broadcast (
    .clk    (clk),
    .rst    (rst),
    .sink   (fifo_to_bc),
    .sources(bc_out)
  );

  rv_slice u_slice_all (
    .clk   (clk),
    .rst   (rst),
    .sink  (bc_out[0]),
    .source(all_to_sink)
  );

  rv_demux #(
    .DATA_WIDTH (DATA_WIDTH),
    .NUM_OUTPUTS(2)
  ) u_demux (
    .clk    (clk),
    .rst    (rst),
    .select (demux_select),
    .sink   (bc_out[1]),
    .sources(demux_out)
  );

  rv_slice u_slice_demux0 (
    .clk   (clk),
    .rst   (rst),
    .sink  (demux_out[0]),
    .source(demux_to_sink[0])
  );

  rv_slice u_slice_demux1 (
    .clk   (clk),
    .rst   (rst),
    .sink  (demux_out[1]),
    .source(demux_to_sink[1])
  );

  fifo_checker u_fifo_chk (
    .clk   (clk),
    .rst   (rst),
    .sink  (arb_to_fifo),
    .source(fifo_to_bc)
  );

  broadcast_checker #(
    .NUM_OUTPUTS(2)
  ) u_bc_chk (
    .clk    (clk),
    .rst    (rst),
    .sink   (fifo_to_bc),
    .sources(bc_out)
  );

  route_checker #(
    .NUM_ROUTES(2),
    .DEMUX_MODE(1'b1)
  ) u_demux_chk (
    .clk   (clk),
    .rst   (rst),
    .select(demux_select),
    .routes(demux_out),
    .single(bc_out[1])
  );

  rv_checker #(
    .DATA_WIDTH(DATA_WIDTH)
  ) u_all_rv_chk (
    .clk(clk),
    .rst(rst),
    .bus(all_to_sink)
  );

  rv_checker #(
    .DATA_WIDTH(DATA_WIDTH)
  ) u_demux0_rv_chk (
    .clk(clk),
    .rst(rst),
    .bus(demux_to_sink[0])
  );

  rv_checker #(
    .DATA_WIDTH(DATA_WIDTH)
  ) u_demux1_rv_chk (
    .clk(clk),
    .rst(rst),
    .bus(demux_to_sink[1])
  );

  genvar src_idx;
  generate
    for (src_idx = 0; src_idx < NUM_SRCS; src_idx++) begin : g_src_if
      assign src_bus[src_idx].valid = src_valid_drv[src_idx];
      assign src_bus[src_idx].data  = src_data_drv[src_idx];
      assign src_bus[src_idx].last  = 1'b0;
      assign src_bus[src_idx].id    = '0;
      assign src_bus[src_idx].user  = '0;
      assign src_ready_mon[src_idx] = src_bus[src_idx].ready;
    end
  endgenerate

  always #5 clk = ~clk;

  always_ff @(posedge clk) begin : p_driver_and_counts
    int idx;
    data_t next_word;
    if (rst) begin
      cycle_count <= 0;
      demux_select <= 1'b0;
      all_transfer_count <= 0;
      demux_transfer_count[0] <= 0;
      demux_transfer_count[1] <= 0;
      all_expected_q.delete();
      demux_expected_q0.delete();
      demux_expected_q1.delete();
      for (idx = 0; idx < NUM_SRCS; idx++) begin
        src_valid_drv[idx] <= 1'b0;
        src_data_drv[idx] <= DATA_WIDTH'((idx + 1) << 12);
        src_accept_count[idx] <= 0;
      end
      all_to_sink.ready <= 1'b0;
      demux_to_sink[0].ready <= 1'b0;
      demux_to_sink[1].ready <= 1'b0;
    end else begin
      cycle_count <= cycle_count + 1;
      all_to_sink.ready <= (cycle_count[2:0] != 3'b011);
      demux_to_sink[0].ready <= (cycle_count[3:0] != 4'b0101);
      demux_to_sink[1].ready <= (cycle_count[3:0] != 4'b1001);

      for (idx = 0; idx < NUM_SRCS; idx++) begin
        if (!src_valid_drv[idx] && (src_accept_count[idx] < TOTAL_BEATS_PER_SRC)) begin
          src_valid_drv[idx] <= 1'b1;
          src_data_drv[idx] <= DATA_WIDTH'(((idx + 1) << 12) | src_accept_count[idx]);
        end else if (src_valid_drv[idx] && src_ready_mon[idx]) begin
          src_accept_count[idx] <= src_accept_count[idx] + 1;
          if ((src_accept_count[idx] + 1) < TOTAL_BEATS_PER_SRC) begin
            next_word = DATA_WIDTH'(((idx + 1) << 12) | (src_accept_count[idx] + 1));
            src_valid_drv[idx] <= 1'b1;
            src_data_drv[idx] <= next_word;
          end else begin
            src_valid_drv[idx] <= 1'b0;
          end
        end
      end

      if (bc_out[1].valid && bc_out[1].ready) begin
        demux_select <= ~demux_select;
      end

      if (fifo_to_bc.valid && fifo_to_bc.ready) begin
        all_expected_q.push_back(fifo_to_bc.data);
        if (demux_select == 1'b0) begin
          demux_expected_q0.push_back(fifo_to_bc.data);
        end else begin
          demux_expected_q1.push_back(fifo_to_bc.data);
        end
      end

      if (all_to_sink.valid && all_to_sink.ready) begin
                  `TB_CHECK(all_expected_q.size() > 0, $sformatf("tb_transform_fabric: sink_all transfer with empty expected queue"));
                  `TB_CHECK(all_to_sink.data == all_expected_q.pop_front(), $sformatf("tb_transform_fabric: sink_all data mismatch"));
        all_transfer_count <= all_transfer_count + 1;
      end

      if (demux_to_sink[0].valid && demux_to_sink[0].ready) begin
                  `TB_CHECK(demux_expected_q0.size() > 0, $sformatf("tb_transform_fabric: demux sink0 transfer with empty expected queue"));
                  `TB_CHECK(demux_to_sink[0].data == demux_expected_q0.pop_front(), $sformatf("tb_transform_fabric: demux sink0 data mismatch"));
        demux_transfer_count[0] <= demux_transfer_count[0] + 1;
      end

      if (demux_to_sink[1].valid && demux_to_sink[1].ready) begin
                  `TB_CHECK(demux_expected_q1.size() > 0, $sformatf("tb_transform_fabric: demux sink1 transfer with empty expected queue"));
                  `TB_CHECK(demux_to_sink[1].data == demux_expected_q1.pop_front(), $sformatf("tb_transform_fabric: demux sink1 data mismatch"));
        demux_transfer_count[1] <= demux_transfer_count[1] + 1;
      end
    end
  end

  task automatic apply_reset;
    begin
      clk = 1'b0;
      rst = 1'b1;
      repeat (6) @(posedge clk);
      rst = 1'b0;
      @(cb);
    end
  endtask

  task automatic wait_for_completion;
    int timeout_cycles;
    int min_count;
    int max_count;
    begin
      timeout_cycles = 0;
      while ((all_transfer_count < TOTAL_BEATS) && (timeout_cycles < 4096)) begin
        @(cb);
        timeout_cycles++;
      end

              `TB_CHECK(all_transfer_count == TOTAL_BEATS, $sformatf("tb_transform_fabric: timed out waiting for all transfers"));

      repeat (12) begin
        @(cb);
      end

              `TB_CHECK(all_expected_q.size() == 0, $sformatf("tb_transform_fabric: sink_all queue not empty"));
              `TB_CHECK(demux_expected_q0.size() == 0, $sformatf("tb_transform_fabric: demux queue0 not empty"));
              `TB_CHECK(demux_expected_q1.size() == 0, $sformatf("tb_transform_fabric: demux queue1 not empty"));
              `TB_CHECK((demux_transfer_count[0] + demux_transfer_count[1]) == TOTAL_BEATS, $sformatf("tb_transform_fabric: demux transfer total mismatch"));
              `TB_CHECK(demux_transfer_count[0] > 0 && demux_transfer_count[1] > 0, $sformatf("tb_transform_fabric: one demux branch was inactive"));

      min_count = src_accept_count[0];
      max_count = src_accept_count[0];
      for (int idx = 1; idx < NUM_SRCS; idx++) begin
        if (src_accept_count[idx] < min_count) begin
          min_count = src_accept_count[idx];
        end
        if (src_accept_count[idx] > max_count) begin
          max_count = src_accept_count[idx];
        end
      end

              `TB_CHECK((max_count - min_count) <= 1, $sformatf("tb_transform_fabric: arb mux fairness imbalance max=%0d min=%0d",
                    max_count, min_count));
    end
  endtask

  initial begin : test_main
    apply_reset();
    wait_for_completion();
    $display("%0t tb_transform_fabric completed successfully", $time);
    tb_finish();
  end

endmodule
