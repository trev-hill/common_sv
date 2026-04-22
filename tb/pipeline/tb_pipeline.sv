`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/pipeline/tb_pipeline.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Procedural self-checking testbench for ready/valid pipeline stages.
// Flow Diagram:
//   slice path: u_slice_bfm -> slice_sink_if -> u_slice -> slice_source_if
//   skid  path: u_skid_bfm  -> skid_sink_if  -> u_skid  -> skid_source_if
// Key Behavior:
//   - Procedural self-checking testbench for common_sv verification coverage.
//   - slice_sink_if (stream_if) : Direct child module used by this parent
//   - slice_source_if (stream_if) : Direct child module used by this parent
// Submodules  :
//   - u_slice (rv_slice) : Adds a one-deep elastic stage on a ready/valid stream
//   - u_skid (rv_skid) : Captures one stalled beat to break ready timing paths
//   - u_slice_bfm (rv_bfm) : Drives and samples a simple ready/valid stream interface
//   - u_skid_bfm (rv_bfm) : Drives and samples a simple ready/valid stream interface
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_pipeline;

  localparam int DATA_WIDTH = 32;
  localparam int META_WIDTH = 1;

  logic clk;
  logic rst;
  int cycle_count;

  `TB_REPORTING("tb_pipeline", "u_slice, u_skid, u_slice_bfm, u_skid_bfm")

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (META_WIDTH),
    .USER_WIDTH(META_WIDTH)
  ) slice_sink_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (META_WIDTH),
    .USER_WIDTH(META_WIDTH)
  ) slice_source_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (META_WIDTH),
    .USER_WIDTH(META_WIDTH)
  ) skid_sink_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (META_WIDTH),
    .USER_WIDTH(META_WIDTH)
  ) skid_source_if();

  rv_slice u_slice (
    .clk   (clk),
    .rst  (rst),
    .sink  (slice_sink_if),
    .source(slice_source_if)
  );

  rv_skid u_skid (
    .clk   (clk),
    .rst  (rst),
    .sink  (skid_sink_if),
    .source(skid_source_if)
  );

  rv_bfm #(
    .DATA_WIDTH(DATA_WIDTH)
  ) u_slice_bfm (
    .clk (clk),
    .rst(rst),
    .bus (slice_sink_if)
  );

  rv_bfm #(
    .DATA_WIDTH(DATA_WIDTH)
  ) u_skid_bfm (
    .clk (clk),
    .rst(rst),
    .bus (skid_sink_if)
  );

  logic [DATA_WIDTH-1:0] slice_expected_q[$];
  logic [DATA_WIDTH-1:0] skid_expected_q[$];
  int slice_transfer_cycles[$];
  int skid_transfer_cycles[$];
  int slice_recv_count;
  int skid_recv_count;

  always #5 clk = ~clk;

  always_ff @(posedge clk) begin
    if (rst) begin
      cycle_count <= 0;
    end else begin
      cycle_count <= cycle_count + 1;
    end
  end

  always_ff @(posedge clk) begin
    logic [DATA_WIDTH-1:0] expected_data;

    if (rst) begin
      slice_expected_q.delete();
      slice_transfer_cycles.delete();
      slice_recv_count <= 0;
    end else if (slice_source_if.valid && slice_source_if.ready) begin
              `TB_CHECK(slice_expected_q.size() > 0, $sformatf("tb_pipeline: slice output transfer with empty expected queue"));

      expected_data = slice_expected_q.pop_front();
              `TB_CHECK(slice_source_if.data == expected_data, $sformatf("tb_pipeline: slice data mismatch got=%h exp=%h", slice_source_if.data, expected_data));

      slice_transfer_cycles.push_back(cycle_count);
      slice_recv_count <= slice_recv_count + 1;
    end
  end

  always_ff @(posedge clk) begin
    logic [DATA_WIDTH-1:0] expected_data;

    if (rst) begin
      skid_expected_q.delete();
      skid_transfer_cycles.delete();
      skid_recv_count <= 0;
    end else if (skid_source_if.valid && skid_source_if.ready) begin
              `TB_CHECK(skid_expected_q.size() > 0, $sformatf("tb_pipeline: skid output transfer with empty expected queue"));

      expected_data = skid_expected_q.pop_front();
              `TB_CHECK(skid_source_if.data == expected_data, $sformatf("tb_pipeline: skid data mismatch got=%h exp=%h", skid_source_if.data, expected_data));

      skid_transfer_cycles.push_back(cycle_count);
      skid_recv_count <= skid_recv_count + 1;
    end
  end

  task automatic reset_dut();
    begin
      clk = 1'b0;
      rst = 1'b1;
      slice_source_if.ready = 1'b0;
      skid_source_if.ready = 1'b0;
      u_slice_bfm.reset_master();
      u_skid_bfm.reset_master();
      repeat (5) @(posedge clk);
      rst = 1'b0;
      @(posedge clk);
    end
  endtask

  task automatic wait_cycles(input int count);
    int idx;
    begin
      for (idx = 0; idx < count; idx++) begin
        @(posedge clk);
      end
    end
  endtask

  task automatic send_slice(input logic [DATA_WIDTH-1:0] data);
    begin
      slice_expected_q.push_back(data);
      u_slice_bfm.send_beat(data);
    end
  endtask

  task automatic send_skid(input logic [DATA_WIDTH-1:0] data);
    begin
      skid_expected_q.push_back(data);
      u_skid_bfm.send_beat(data);
    end
  endtask

  task automatic wait_for_slice_count(input int target_count);
    begin
      wait (slice_recv_count == target_count);
      @(posedge clk);
    end
  endtask

  task automatic wait_for_skid_count(input int target_count);
    begin
      wait (skid_recv_count == target_count);
      @(posedge clk);
    end
  endtask

  task automatic clear_slice_history();
    begin
      slice_transfer_cycles.delete();
      slice_recv_count = 0;
      slice_expected_q.delete();
    end
  endtask

  task automatic clear_skid_history();
    begin
      skid_transfer_cycles.delete();
      skid_recv_count = 0;
      skid_expected_q.delete();
    end
  endtask

  task automatic check_consecutive_cycles(input string name, input int transfer_cycles[$]);
    int idx;
    begin
      for (idx = 1; idx < transfer_cycles.size(); idx++) begin
                  `TB_CHECK((transfer_cycles[idx] - transfer_cycles[idx-1]) == 1, $sformatf("tb_pipeline: %s did not sustain 1 beat/cycle throughput", name));
      end
    end
  endtask

  task automatic test_basic_pass_through();
    begin
      $display("%0t tb_pipeline basic pass-through", $time);
      clear_slice_history();
      clear_skid_history();
      slice_source_if.ready = 1'b1;
      skid_source_if.ready = 1'b1;

      fork
        begin
          for (int idx = 0; idx < 8; idx++) begin
            send_slice(32'h1000_0000 + idx);
          end
        end
        begin
          for (int idx = 0; idx < 8; idx++) begin
            send_skid(32'h2000_0000 + idx);
          end
        end
      join

      wait_for_slice_count(8);
      wait_for_skid_count(8);
      check_consecutive_cycles("rv_slice", slice_transfer_cycles);
      check_consecutive_cycles("rv_skid", skid_transfer_cycles);
    end
  endtask

  task automatic test_downstream_stall();
    begin
      $display("%0t tb_pipeline downstream stall", $time);
      clear_slice_history();
      clear_skid_history();

      fork
        begin
          for (int idx = 0; idx < 24; idx++) begin
            send_slice(32'h3000_0000 + idx);
          end
        end
        begin
          for (int idx = 0; idx < 24; idx++) begin
            send_skid(32'h4000_0000 + idx);
          end
        end
        begin
          while (slice_recv_count < 24 || skid_recv_count < 24) begin
            @(posedge clk);
            slice_source_if.ready <= ($urandom_range(0, 3) != 0);
            skid_source_if.ready <= ($urandom_range(0, 3) != 0);
          end
          slice_source_if.ready <= 1'b1;
          skid_source_if.ready <= 1'b1;
        end
      join

      wait_for_slice_count(24);
      wait_for_skid_count(24);
              `TB_CHECK(slice_expected_q.size() == 0, $sformatf("tb_pipeline: slice expected queue not empty after stall test"));
              `TB_CHECK(skid_expected_q.size() == 0, $sformatf("tb_pipeline: skid expected queue not empty after stall test"));
    end
  endtask

  task automatic test_burst();
    begin
      $display("%0t tb_pipeline burst test", $time);
      clear_slice_history();
      clear_skid_history();

      fork
        begin
          for (int burst_idx = 0; burst_idx < 4; burst_idx++) begin
            for (int beat_idx = 0; beat_idx < 4; beat_idx++) begin
              send_slice(32'h5000_0000 + (burst_idx * 4) + beat_idx);
            end
            wait_cycles(2);
          end
        end
        begin
          for (int burst_idx = 0; burst_idx < 4; burst_idx++) begin
            for (int beat_idx = 0; beat_idx < 4; beat_idx++) begin
              send_skid(32'h6000_0000 + (burst_idx * 4) + beat_idx);
            end
            wait_cycles(2);
          end
        end
        begin
          while (slice_recv_count < 16 || skid_recv_count < 16) begin
            @(posedge clk);
            slice_source_if.ready <= ((cycle_count % 3) != 0);
            skid_source_if.ready <= ((cycle_count % 4) != 0);
          end
          slice_source_if.ready <= 1'b1;
          skid_source_if.ready <= 1'b1;
        end
      join

      wait_for_slice_count(16);
      wait_for_skid_count(16);
    end
  endtask

  task automatic test_edge_cases();
    begin
      $display("%0t tb_pipeline edge cases", $time);

      clear_slice_history();
      clear_skid_history();
      slice_source_if.ready = 1'b1;
      skid_source_if.ready = 1'b1;

      send_slice(32'h7000_0001);
      send_skid(32'h8000_0001);
      wait_for_slice_count(1);
      wait_for_skid_count(1);

      clear_slice_history();
      clear_skid_history();

      fork
        begin
          for (int idx = 0; idx < 64; idx++) begin
            send_slice(32'h7100_0000 + idx);
          end
        end
        begin
          for (int idx = 0; idx < 64; idx++) begin
            send_skid(32'h8100_0000 + idx);
          end
        end
        begin
          while (slice_recv_count < 64 || skid_recv_count < 64) begin
            @(posedge clk);
            slice_source_if.ready <= cycle_count[0];
            skid_source_if.ready <= ~cycle_count[0];
          end
          slice_source_if.ready <= 1'b1;
          skid_source_if.ready <= 1'b1;
        end
      join

      wait_for_slice_count(64);
      wait_for_skid_count(64);
    end
  endtask

  initial begin : test_main
    reset_dut();
    test_basic_pass_through();
    test_downstream_stall();
    test_burst();
    test_edge_cases();
    $display("%0t tb_pipeline completed successfully", $time);
    tb_finish();
  end

endmodule
