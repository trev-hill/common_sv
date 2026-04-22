`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/transform/tb_transform.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Procedural self-checking testbench for transform-path ready/valid primitives.
// Flow Diagram:
//   gearbox paths: sink_if -> {u_gb_eq,u_gb_up,u_gb_down} -> source_if
//   mux path     : mux_sinks[0/1] -> u_mux -> mux_source
//   demux path   : demux_sink -> u_demux -> demux_sources[0/1]
//   bcast path   : bc_sink -> u_broadcast -> bc_sources[0/1]
//   arb path     : arb_sinks[0:2] -> u_arb_mux -> arb_source
//   arb hold bug : arb_hold_sinks[0:3] -> u_arb_mux_hold_bug -> arb_hold_source
// Key Behavior:
//   - Procedural self-checking testbench for common_sv verification coverage.
//   - u_broadcast (rv_broadcast) : Replicates one ready/valid stream to all output branches
//   - u_arb_mux (rv_arb_mux) : Combines round-robin arbitration with held stream selection
// Submodules  :
//   - u_broadcast (rv_broadcast) : Replicates one ready/valid stream to all output branches
//   - u_arb_mux (rv_arb_mux) : Combines round-robin arbitration with held stream selection
//   - u_gb_eq (rv_gearbox) : Packs or unpacks stream widths while preserving ordering
//   - u_gb_up (rv_gearbox) : Packs or unpacks stream widths while preserving ordering
//   - u_gb_down (rv_gearbox) : Packs or unpacks stream widths while preserving ordering
//   - u_demux (rv_demux) : Routes one ready/valid input stream to the selected output branch
//   - u_bfm_eq (rv_bfm) : Drives and samples a simple ready/valid stream interface
//   - u_bfm_up (rv_bfm) : Drives and samples a simple ready/valid stream interface
//   - u_bfm_down (rv_bfm) : Drives and samples a simple ready/valid stream interface
//   - u_bfm_mux0 (rv_bfm) : Drives and samples a simple ready/valid stream interface
//   - u_bfm_mux1 (rv_bfm) : Drives and samples a simple ready/valid stream interface
//   - u_bfm_demux (rv_bfm) : Drives and samples a simple ready/valid stream interface
//   - u_bfm_bc (rv_bfm) : Drives and samples a simple ready/valid stream interface
//   - u_mux (rv_mux) : Routes one selected ready/valid input stream to the shared output
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_transform;

  localparam int DATA32 = 32;
  localparam int DATA128 = 128;
  localparam int ARB_INPUTS = 3;
  localparam int ARB_HOLD_BUG_INPUTS = 4;

  logic clk;
  logic rst;

  stream_if #(.DATA_WIDTH(DATA32),  .ID_WIDTH(1), .USER_WIDTH(1)) gb_eq_sink();
  stream_if #(.DATA_WIDTH(DATA32),  .ID_WIDTH(1), .USER_WIDTH(1)) gb_eq_source();
  stream_if #(.DATA_WIDTH(DATA32),  .ID_WIDTH(1), .USER_WIDTH(1)) gb_up_sink();
  stream_if #(.DATA_WIDTH(DATA128), .ID_WIDTH(1), .USER_WIDTH(1)) gb_up_source();
  stream_if #(.DATA_WIDTH(DATA128), .ID_WIDTH(1), .USER_WIDTH(1)) gb_down_sink();
  stream_if #(.DATA_WIDTH(DATA32),  .ID_WIDTH(1), .USER_WIDTH(1)) gb_down_source();

  stream_if #(.DATA_WIDTH(DATA32), .ID_WIDTH(1), .USER_WIDTH(1)) mux_sinks[2]();
  stream_if #(.DATA_WIDTH(DATA32), .ID_WIDTH(1), .USER_WIDTH(1)) mux_source();
  logic [0:0] mux_select;

  stream_if #(.DATA_WIDTH(DATA32), .ID_WIDTH(1), .USER_WIDTH(1)) demux_sink();
  stream_if #(.DATA_WIDTH(DATA32), .ID_WIDTH(1), .USER_WIDTH(1)) demux_sources[2]();
  logic [0:0] demux_select;

  stream_if #(.DATA_WIDTH(DATA32), .ID_WIDTH(1), .USER_WIDTH(1)) bc_sink();
  stream_if #(.DATA_WIDTH(DATA32), .ID_WIDTH(1), .USER_WIDTH(1)) bc_sources[2]();

  stream_if #(.DATA_WIDTH(DATA32), .ID_WIDTH(1), .USER_WIDTH(1)) arb_sinks[ARB_INPUTS]();
  stream_if #(.DATA_WIDTH(DATA32), .ID_WIDTH(1), .USER_WIDTH(1)) arb_source();
  logic [ARB_INPUTS-1:0]       arb_valid_drv;
  logic [ARB_INPUTS-1:0]       arb_last_drv;
  logic [ARB_INPUTS-1:0]       arb_id_drv;
  logic [ARB_INPUTS-1:0]       arb_user_drv;
  logic [DATA32-1:0]           arb_data_drv [ARB_INPUTS];
  logic [ARB_INPUTS-1:0]       arb_ready_mon;

  stream_if #(.DATA_WIDTH(DATA32), .ID_WIDTH(2), .USER_WIDTH(1)) arb_hold_sinks[ARB_HOLD_BUG_INPUTS]();
  stream_if #(.DATA_WIDTH(DATA32), .ID_WIDTH(2), .USER_WIDTH(1)) arb_hold_source();
  logic [ARB_HOLD_BUG_INPUTS-1:0] arb_hold_valid_drv;
  logic [ARB_HOLD_BUG_INPUTS-1:0] arb_hold_last_drv;
  logic [ARB_HOLD_BUG_INPUTS-1:0] arb_hold_user_drv;
  logic [1:0]                     arb_hold_id_drv [ARB_HOLD_BUG_INPUTS];
  logic [DATA32-1:0]              arb_hold_data_drv [ARB_HOLD_BUG_INPUTS];
  logic [ARB_HOLD_BUG_INPUTS-1:0] arb_hold_ready_mon;

  rv_gearbox #(
    .IN_WIDTH (DATA32),
    .OUT_WIDTH(DATA32),
    .ID_WIDTH (1),
    .USER_WIDTH(1)
  ) u_gb_eq (
    .clk   (clk),
    .rst  (rst),
    .sink  (gb_eq_sink),
    .source(gb_eq_source)
  );

  rv_gearbox #(
    .IN_WIDTH (DATA32),
    .OUT_WIDTH(DATA128),
    .ID_WIDTH (1),
    .USER_WIDTH(1)
  ) u_gb_up (
    .clk   (clk),
    .rst  (rst),
    .sink  (gb_up_sink),
    .source(gb_up_source)
  );

  rv_gearbox #(
    .IN_WIDTH (DATA128),
    .OUT_WIDTH(DATA32),
    .ID_WIDTH (1),
    .USER_WIDTH(1)
  ) u_gb_down (
    .clk   (clk),
    .rst  (rst),
    .sink  (gb_down_sink),
    .source(gb_down_source)
  );

  rv_mux #(
    .DATA_WIDTH(DATA32),
    .NUM_INPUTS(2)
  ) u_mux (
    .clk   (clk),
    .rst  (rst),
    .select(mux_select),
    .sinks (mux_sinks),
    .source(mux_source)
  );

  rv_demux #(
    .DATA_WIDTH (DATA32),
    .NUM_OUTPUTS(2)
  ) u_demux (
    .clk   (clk),
    .rst  (rst),
    .select(demux_select),
    .sink  (demux_sink),
    .sources(demux_sources)
  );

  rv_broadcast #(
    .DATA_WIDTH (DATA32),
    .NUM_OUTPUTS(2)
  ) u_broadcast (
    .clk   (clk),
    .rst  (rst),
    .sink  (bc_sink),
    .sources(bc_sources)
  );

  rv_arb_mux #(
    .DATA_WIDTH(DATA32),
    .NUM_INPUTS(ARB_INPUTS)
  ) u_arb_mux (
    .clk   (clk),
    .rst   (rst),
    .sinks (arb_sinks),
    .source(arb_source)
  );

  rv_arb_mux #(
    .DATA_WIDTH(DATA32),
    .NUM_INPUTS(ARB_HOLD_BUG_INPUTS)
  ) u_arb_mux_hold_bug (
    .clk   (clk),
    .rst   (rst),
    .sinks (arb_hold_sinks),
    .source(arb_hold_source)
  );

  genvar arb_idx;
  generate
    for (arb_idx = 0; arb_idx < ARB_INPUTS; arb_idx++) begin : gen_arb_tb_if
      assign arb_sinks[arb_idx].valid = arb_valid_drv[arb_idx];
      assign arb_sinks[arb_idx].data  = arb_data_drv[arb_idx];
      assign arb_sinks[arb_idx].last  = arb_last_drv[arb_idx];
      assign arb_sinks[arb_idx].id    = arb_id_drv[arb_idx];
      assign arb_sinks[arb_idx].user  = arb_user_drv[arb_idx];
      assign arb_ready_mon[arb_idx]   = arb_sinks[arb_idx].ready;
    end
  endgenerate

  genvar arb_hold_idx;
  generate
    for (arb_hold_idx = 0; arb_hold_idx < ARB_HOLD_BUG_INPUTS; arb_hold_idx++) begin : gen_arb_hold_tb_if
      assign arb_hold_sinks[arb_hold_idx].valid = arb_hold_valid_drv[arb_hold_idx];
      assign arb_hold_sinks[arb_hold_idx].data  = arb_hold_data_drv[arb_hold_idx];
      assign arb_hold_sinks[arb_hold_idx].last  = arb_hold_last_drv[arb_hold_idx];
      assign arb_hold_sinks[arb_hold_idx].id    = arb_hold_id_drv[arb_hold_idx];
      assign arb_hold_sinks[arb_hold_idx].user  = arb_hold_user_drv[arb_hold_idx];
      assign arb_hold_ready_mon[arb_hold_idx]   = arb_hold_sinks[arb_hold_idx].ready;
    end
  endgenerate

  rv_bfm #(.DATA_WIDTH(DATA32))  u_bfm_eq      (.clk(clk), .rst(rst), .bus(gb_eq_sink));
  rv_bfm #(.DATA_WIDTH(DATA32))  u_bfm_up      (.clk(clk), .rst(rst), .bus(gb_up_sink));
  rv_bfm #(.DATA_WIDTH(DATA128)) u_bfm_down    (.clk(clk), .rst(rst), .bus(gb_down_sink));
  rv_bfm #(.DATA_WIDTH(DATA32))  u_bfm_mux0    (.clk(clk), .rst(rst), .bus(mux_sinks[0]));
  rv_bfm #(.DATA_WIDTH(DATA32))  u_bfm_mux1    (.clk(clk), .rst(rst), .bus(mux_sinks[1]));
  rv_bfm #(.DATA_WIDTH(DATA32))  u_bfm_demux   (.clk(clk), .rst(rst), .bus(demux_sink));
  rv_bfm #(.DATA_WIDTH(DATA32))  u_bfm_bc      (.clk(clk), .rst(rst), .bus(bc_sink));

  logic [DATA32-1:0] eq_expected_q[$];
  logic [DATA128-1:0] up_expected_q[$];
  logic [DATA32-1:0] down_expected_q[$];
  logic [DATA32-1:0] mux_expected_q[$];
  logic [DATA32-1:0] demux_expected_q0[$];
  logic [DATA32-1:0] demux_expected_q1[$];
  logic [DATA32-1:0] bc_expected_q[$];
  int arb_accept_count[ARB_INPUTS];
  int arb_output_count;

  `TB_REPORTING("tb_transform", "u_gb_eq, u_gb_up, u_gb_down, u_mux, u_demux, u_broadcast, u_arb_mux, u_arb_mux_hold_bug, u_bfm_eq, u_bfm_up, u_bfm_down, u_bfm_mux0, u_bfm_mux1, u_bfm_demux, u_bfm_bc")

  always #5 clk = ~clk;

  clocking cb @(posedge clk);
    default input #1step output #1step;
  endclocking

  task automatic wait_cycles(input int count);
    int idx;
    begin
      for (idx = 0; idx < count; idx++) begin
        @(cb);
      end
    end
  endtask

  task automatic wait_stream32_transfer(
    ref logic [DATA32-1:0] data,
    ref logic              valid,
    ref logic              ready,
    output logic [DATA32-1:0] observed_data
  );
    begin
      do begin
        @(posedge clk);
        observed_data = data;
      end while (!(valid && ready));
    end
  endtask

  task automatic wait_stream128_transfer(
    ref logic [DATA128-1:0] data,
    ref logic               valid,
    ref logic               ready,
    output logic [DATA128-1:0] observed_data
  );
    begin
      do begin
        @(posedge clk);
        observed_data = data;
      end while (!(valid && ready));
    end
  endtask

  task automatic wait_arb_transfer(
    output logic [DATA32-1:0] observed_data,
    output logic [ARB_INPUTS-1:0] observed_ready
  );
    begin
      do begin
        @(posedge clk);
        observed_data = arb_source.data;
        observed_ready = arb_ready_mon;
      end while (!(arb_source.valid && arb_source.ready));
    end
  endtask

  task automatic wait_arb_hold_transfer(
    output logic [DATA32-1:0] observed_data,
    output logic [1:0]        observed_id
  );
    begin
      do begin
        @(posedge clk);
        observed_data = arb_hold_source.data;
        observed_id = arb_hold_source.id;
      end while (!(arb_hold_source.valid && arb_hold_source.ready));
    end
  endtask

  task automatic reset_all();
    int idx;
    begin
      clk = 1'b0;
      rst = 1'b1;
      mux_select = '0;
      demux_select = '0;
      gb_eq_source.ready = 1'b0;
      gb_up_source.ready = 1'b0;
      gb_down_source.ready = 1'b0;
      mux_source.ready = 1'b0;
      demux_sources[0].ready = 1'b0;
      demux_sources[1].ready = 1'b0;
      bc_sources[0].ready = 1'b0;
      bc_sources[1].ready = 1'b0;
      arb_source.ready = 1'b0;
      arb_hold_source.ready = 1'b0;
      for (idx = 0; idx < ARB_INPUTS; idx++) begin
        arb_valid_drv[idx] = 1'b0;
        arb_data_drv[idx] = '0;
        arb_last_drv[idx] = '0;
        arb_id_drv[idx] = '0;
        arb_user_drv[idx] = '0;
        arb_accept_count[idx] = 0;
      end
      for (idx = 0; idx < ARB_HOLD_BUG_INPUTS; idx++) begin
        arb_hold_valid_drv[idx] = 1'b0;
        arb_hold_data_drv[idx] = '0;
        arb_hold_last_drv[idx] = '0;
        arb_hold_id_drv[idx] = '0;
        arb_hold_user_drv[idx] = '0;
      end
      arb_output_count = 0;
      u_bfm_eq.reset_master();
      u_bfm_up.reset_master();
      u_bfm_down.reset_master();
      u_bfm_mux0.reset_master();
      u_bfm_mux1.reset_master();
      u_bfm_demux.reset_master();
      u_bfm_bc.reset_master();
      eq_expected_q.delete();
      up_expected_q.delete();
      down_expected_q.delete();
      mux_expected_q.delete();
      demux_expected_q0.delete();
      demux_expected_q1.delete();
      bc_expected_q.delete();
      repeat (5) @(posedge clk);
      rst = 1'b0;
      @(posedge clk);
    end
  endtask

  task automatic arb_set_word(
    input int idx,
    input logic [DATA32-1:0] data
  );
    begin
      arb_valid_drv[idx] = 1'b1;
      arb_data_drv[idx] = data;
      arb_last_drv[idx] = 1'b0;
      arb_id_drv[idx] = idx[0];
      arb_user_drv[idx] = 1'b0;
    end
  endtask

  task automatic arb_drop_word(input int idx);
    begin
      arb_valid_drv[idx] = 1'b0;
      arb_data_drv[idx] = '0;
    end
  endtask

  task automatic arb_hold_set_word(
    input int idx,
    input logic [DATA32-1:0] data
  );
    begin
      arb_hold_valid_drv[idx] = 1'b1;
      arb_hold_data_drv[idx] = data;
      arb_hold_last_drv[idx] = 1'b0;
      arb_hold_id_drv[idx] = 2'(idx);
      arb_hold_user_drv[idx] = 1'b0;
    end
  endtask

  task automatic arb_hold_drop_word(input int idx);
    begin
      arb_hold_valid_drv[idx] = 1'b0;
      arb_hold_data_drv[idx] = '0;
    end
  endtask

  task automatic arb_expect_transfer(
    input int expected_idx,
    input logic [DATA32-1:0] expected_data
  );
    int idx;
    logic [DATA32-1:0] observed_data;
    logic [ARB_INPUTS-1:0] observed_ready;
    begin
      wait_arb_transfer(observed_data, observed_ready);
              `TB_CHECK(observed_data == expected_data, $sformatf("tb_transform: arb mux data mismatch got=%h exp=%h", observed_data, expected_data));
      for (idx = 0; idx < ARB_INPUTS; idx++) begin
        if (idx == expected_idx) begin
                      `TB_CHECK(observed_ready[idx], $sformatf("tb_transform: expected selected arb input %0d not ready", idx));
        end else begin
                      `TB_CHECK(!observed_ready[idx], $sformatf("tb_transform: non-selected arb input %0d should not be ready", idx));
        end
      end
      arb_accept_count[expected_idx] = arb_accept_count[expected_idx] + 1;
      arb_output_count = arb_output_count + 1;
      #1step;
      arb_drop_word(expected_idx);
    end
  endtask

  task automatic test_gearbox_equal();
    logic [DATA32-1:0] expected_data;
    logic [DATA32-1:0] observed_data;
    int send_idx;
    int recv_idx;
    begin
      $display("%0t tb_transform gearbox equal-width", $time);
      gb_eq_source.ready = 1'b1;

      fork
        begin
          for (send_idx = 0; send_idx < 4; send_idx++) begin
            u_bfm_eq.send_beat(32'h0100_0000 + send_idx);
          end
        end
        begin
          for (recv_idx = 0; recv_idx < 4; recv_idx++) begin
            wait_stream32_transfer(gb_eq_source.data, gb_eq_source.valid, gb_eq_source.ready, observed_data);
            expected_data = 32'h0100_0000 + recv_idx;
                          `TB_CHECK(observed_data == expected_data, $sformatf("tb_transform: equal gearbox mismatch got=%h exp=%h", observed_data, expected_data));
          end
        end
      join
    end
  endtask

  task automatic test_gearbox_upsize();
    logic [DATA128-1:0] expected_word;
    logic [DATA128-1:0] observed_word;
    begin
      $display("%0t tb_transform gearbox upsize", $time);
      gb_up_source.ready = 1'b0;
      up_expected_q.delete();
      expected_word = {32'h0000_0004, 32'h0000_0003, 32'h0000_0002, 32'h0000_0001};
      up_expected_q.push_back(expected_word);
      expected_word = {32'h0000_0008, 32'h0000_0007, 32'h0000_0006, 32'h0000_0005};
      up_expected_q.push_back(expected_word);

      fork
        begin
          u_bfm_up.send_beat(32'h0000_0001);
          u_bfm_up.send_beat(32'h0000_0002);
          u_bfm_up.send_beat(32'h0000_0003);
          u_bfm_up.send_beat(32'h0000_0004);
          u_bfm_up.send_beat(32'h0000_0005);
          u_bfm_up.send_beat(32'h0000_0006);
          u_bfm_up.send_beat(32'h0000_0007);
          u_bfm_up.send_beat(32'h0000_0008);
        end
        begin
          while (!gb_up_source.valid) begin
            @(cb);
          end
                      `TB_CHECK(gb_up_source.valid, $sformatf("tb_transform: upsized output not held under backpressure"));
                      `TB_CHECK(gb_up_source.data == up_expected_q[0], $sformatf("tb_transform: upsized held data mismatch"));
          gb_up_source.ready = 1'b1;
          while (up_expected_q.size() > 0) begin
            wait_stream128_transfer(gb_up_source.data, gb_up_source.valid, gb_up_source.ready, observed_word);
            expected_word = up_expected_q.pop_front();
                          `TB_CHECK(observed_word == expected_word, $sformatf("tb_transform: upsized data mismatch got=%h exp=%h", observed_word, expected_word));
          end
        end
      join
    end
  endtask

  task automatic test_gearbox_downsize();
    logic [DATA32-1:0] expected_data;
    logic [DATA32-1:0] observed_data;
    begin
      $display("%0t tb_transform gearbox downsize", $time);
      gb_down_source.ready = 1'b0;
      down_expected_q.delete();
      down_expected_q.push_back(32'h1111_1111);
      down_expected_q.push_back(32'h2222_2222);
      down_expected_q.push_back(32'h3333_3333);
      down_expected_q.push_back(32'h4444_4444);

      fork
        begin
          u_bfm_down.send_beat(128'h4444_4444_3333_3333_2222_2222_1111_1111);
        end
        begin
          while (!gb_down_source.valid) begin
            @(cb);
          end
                      `TB_CHECK(gb_down_source.valid, $sformatf("tb_transform: downsized output not held under backpressure"));
                      `TB_CHECK(gb_down_source.data == 32'h1111_1111, $sformatf("tb_transform: downsized first slice mismatch"));
          gb_down_source.ready = 1'b1;
          while (down_expected_q.size() > 0) begin
            wait_stream32_transfer(gb_down_source.data, gb_down_source.valid, gb_down_source.ready, observed_data);
            expected_data = down_expected_q.pop_front();
                          `TB_CHECK(observed_data == expected_data, $sformatf("tb_transform: downsized data mismatch got=%h exp=%h", observed_data, expected_data));
          end
        end
      join
    end
  endtask

  task automatic test_mux();
    logic [DATA32-1:0] expected_data;
    logic [DATA32-1:0] observed_data;
    begin
      $display("%0t tb_transform mux", $time);
      mux_source.ready = 1'b1;
      mux_expected_q.delete();

      mux_select = 1'b0;
      #1step;
              `TB_CHECK(!mux_sinks[1].ready, $sformatf("tb_transform: non-selected mux input should not be ready"));
      mux_expected_q.push_back(32'hAAAA_0001);
      fork
        begin
          u_bfm_mux0.send_beat(32'hAAAA_0001);
        end
        begin
          wait_stream32_transfer(mux_source.data, mux_source.valid, mux_source.ready, observed_data);
          expected_data = mux_expected_q.pop_front();
                    `TB_CHECK(observed_data == expected_data, $sformatf("tb_transform: mux select 0 mismatch"));
        end
      join

      mux_select = 1'b1;
      #1step;
              `TB_CHECK(!mux_sinks[0].ready, $sformatf("tb_transform: deselected mux input leaked ready"));
      mux_expected_q.push_back(32'hBBBB_0002);
      fork
        begin
          u_bfm_mux1.send_beat(32'hBBBB_0002);
        end
        begin
          wait_stream32_transfer(mux_source.data, mux_source.valid, mux_source.ready, observed_data);
          expected_data = mux_expected_q.pop_front();
                    `TB_CHECK(observed_data == expected_data, $sformatf("tb_transform: mux select 1 mismatch"));
        end
      join
    end
  endtask

  task automatic test_demux();
    logic [DATA32-1:0] expected_data;
    begin
      $display("%0t tb_transform demux", $time);
      demux_sources[0].ready = 1'b1;
      demux_sources[1].ready = 1'b0;
      demux_select = 1'b0;
      demux_expected_q0.delete();
      demux_expected_q1.delete();

      demux_expected_q0.push_back(32'hCAFE_0001);
      u_bfm_demux.send_beat(32'hCAFE_0001);
      @(cb);
              `TB_CHECK(!demux_sources[1].valid, $sformatf("tb_transform: demux leaked valid to output 1"));
      if (demux_sources[0].valid && demux_sources[0].ready) begin
        expected_data = demux_expected_q0.pop_front();
                  `TB_CHECK(demux_sources[0].data == expected_data, $sformatf("tb_transform: demux output 0 mismatch"));
      end

      demux_sources[0].ready = 1'b0;
      demux_sources[1].ready = 1'b1;
      demux_select = 1'b1;
      demux_expected_q1.push_back(32'hCAFE_0002);
      u_bfm_demux.send_beat(32'hCAFE_0002);
      @(cb);
              `TB_CHECK(!demux_sources[0].valid, $sformatf("tb_transform: demux leaked valid to output 0"));
      if (demux_sources[1].valid && demux_sources[1].ready) begin
        expected_data = demux_expected_q1.pop_front();
                  `TB_CHECK(demux_sources[1].data == expected_data, $sformatf("tb_transform: demux output 1 mismatch"));
      end
    end
  endtask

  task automatic test_broadcast();
    logic [DATA32-1:0] expected_data;
    begin
      $display("%0t tb_transform broadcast", $time);
      bc_sources[0].ready = 1'b1;
      bc_sources[1].ready = 1'b0;
      bc_expected_q.delete();
      bc_expected_q.push_back(32'hFACE_0001);

      fork
        begin
          u_bfm_bc.send_beat(32'hFACE_0001);
        end
        begin
          wait_cycles(3);
                      `TB_CHECK(!bc_sink.ready, $sformatf("tb_transform: broadcast sink should stall until all outputs ready"));
                      `TB_CHECK(bc_sources[0].valid && bc_sources[1].valid, $sformatf("tb_transform: broadcast outputs should present valid together"));
          bc_sources[1].ready = 1'b1;
          @(cb);
          if (bc_sources[0].valid && bc_sources[0].ready && bc_sources[1].valid && bc_sources[1].ready) begin
            expected_data = bc_expected_q.pop_front();
                          `TB_CHECK(bc_sources[0].data == expected_data, $sformatf("tb_transform: broadcast output 0 mismatch"));
                          `TB_CHECK(bc_sources[1].data == expected_data, $sformatf("tb_transform: broadcast output 1 mismatch"));
          end
        end
      join
    end
  endtask

  task automatic test_rv_arb_mux();
    begin
      $display("%0t tb_transform rv_arb_mux", $time);
      arb_source.ready = 1'b1;

      // rr_arbiter searches from the requester after pointer 0 after reset,
      // so equal contenders are served in 1, 2, 0 order on the first round.
      arb_set_word(0, 32'hA000_0000);
      arb_set_word(1, 32'hB000_0001);
      arb_set_word(2, 32'hC000_0002);
      arb_expect_transfer(1, 32'hB000_0001);
      arb_expect_transfer(2, 32'hC000_0002);
      arb_expect_transfer(0, 32'hA000_0000);

      arb_set_word(0, 32'hA100_0010);
      arb_set_word(1, 32'hB100_0011);
      arb_source.ready = 1'b0;
      wait_cycles(3);
      #1step;
              `TB_CHECK(arb_source.valid, $sformatf("tb_transform: arb mux should hold valid while backpressured"));
              `TB_CHECK(arb_source.data == 32'hB100_0011, $sformatf("tb_transform: arb mux did not hold selected payload under backpressure"));
              `TB_CHECK(!arb_ready_mon[0] && !arb_ready_mon[1] && !arb_ready_mon[2], $sformatf("tb_transform: arb mux ready should stay low while stalled"));

      arb_source.ready = 1'b1;
      arb_expect_transfer(1, 32'hB100_0011);
      arb_expect_transfer(0, 32'hA100_0010);

      arb_set_word(0, 32'h0100_0000);
      arb_set_word(1, 32'h0100_0001);
      arb_set_word(2, 32'h0100_0002);
      arb_expect_transfer(1, 32'h0100_0001);

      arb_set_word(1, 32'h0200_0001);
      arb_expect_transfer(2, 32'h0100_0002);

      arb_set_word(2, 32'h0200_0002);
      arb_expect_transfer(0, 32'h0100_0000);

      arb_set_word(0, 32'h0200_0000);
      arb_expect_transfer(1, 32'h0200_0001);
      arb_expect_transfer(2, 32'h0200_0002);
      arb_expect_transfer(0, 32'h0200_0000);

              `TB_CHECK(arb_accept_count[0] == 4, $sformatf("tb_transform: arb mux source 0 count mismatch got=%0d exp=4", arb_accept_count[0]));
              `TB_CHECK(arb_accept_count[1] == 4, $sformatf("tb_transform: arb mux source 1 count mismatch got=%0d exp=4", arb_accept_count[1]));
              `TB_CHECK(arb_accept_count[2] == 3, $sformatf("tb_transform: arb mux source 2 count mismatch got=%0d exp=3", arb_accept_count[2]));
              `TB_CHECK(arb_output_count == 11, $sformatf("tb_transform: arb mux output count mismatch got=%0d exp=11", arb_output_count));
      #1step;
              `TB_CHECK(!arb_source.valid, $sformatf("tb_transform: arb mux output should go idle after all transfers"));
    end
  endtask

  task automatic test_rv_arb_mux_held_selection_pointer_update;
    logic [DATA32-1:0] held_data;
    logic [1:0]        held_id;
    logic [DATA32-1:0] observed_data;
    logic [1:0]        observed_id;
    begin
      $display("%0t tb_transform rv_arb_mux held selection/pointer update", $time);

      arb_hold_source.ready = 1'b0;
      arb_hold_set_word(3, 32'hD300_0003);

      @(posedge clk);
      #1step;
              `TB_CHECK(arb_hold_source.valid, $sformatf("tb_transform: held arb mux did not present the initial stalled beat"));
              `TB_CHECK(arb_hold_source.data == 32'hD300_0003, $sformatf("tb_transform: held arb mux initial source mismatch"));
              `TB_CHECK(arb_hold_source.id == 2'd3, $sformatf("tb_transform: held arb mux initial id mismatch"));

      held_data = arb_hold_source.data;
      held_id   = arb_hold_source.id;

      arb_hold_set_word(1, 32'hB100_0001);
      arb_hold_set_word(2, 32'hC200_0002);

      repeat (2) begin
        @(posedge clk);
        #1step;
                `TB_CHECK(arb_hold_source.valid, $sformatf("tb_transform: held arb mux valid deasserted during stall"));
                `TB_CHECK(arb_hold_source.data == held_data, $sformatf("tb_transform: held arb mux payload changed during stall"));
                `TB_CHECK(arb_hold_source.id == held_id, $sformatf("tb_transform: held arb mux id changed during stall"));
                `TB_CHECK(arb_hold_ready_mon == '0, $sformatf("tb_transform: held arb mux ready should stay low while stalled"));
      end

      arb_hold_source.ready = 1'b1;
      wait_arb_hold_transfer(observed_data, observed_id);
              `TB_CHECK(observed_data == 32'hD300_0003, $sformatf("tb_transform: held arb mux first transfer was not the originally held source"));
              `TB_CHECK(observed_id == 2'd3, $sformatf("tb_transform: held arb mux first transfer id mismatch"));

      #1step;
      arb_hold_drop_word(3);

      wait_arb_hold_transfer(observed_data, observed_id);
              `TB_CHECK(observed_data == 32'hB100_0001, $sformatf("tb_transform: held arb mux pointer-update bug detected; expected next source=1 after held source 3 transfer, got data=%h id=%0d",
            observed_data, observed_id));
              `TB_CHECK(observed_id == 2'd1, $sformatf("tb_transform: held arb mux pointer-update bug detected; expected next source id=1 after held source 3 transfer, got=%0d",
            observed_id));

      #1step;
      arb_hold_drop_word(1);
      arb_hold_drop_word(2);

      @(posedge clk);
              `TB_CHECK(!arb_hold_source.valid, $sformatf("tb_transform: held arb mux should return idle after requests are dropped"));
    end
  endtask
  initial begin : test_main
    reset_all();
    test_gearbox_equal();
    test_gearbox_upsize();
    test_gearbox_downsize();
    test_mux();
    test_demux();
    test_broadcast();
    reset_all();
    test_rv_arb_mux();
    reset_all();
    test_rv_arb_mux_held_selection_pointer_update();
    $display("%0t tb_transform completed successfully", $time);
    tb_finish();
  end

endmodule
