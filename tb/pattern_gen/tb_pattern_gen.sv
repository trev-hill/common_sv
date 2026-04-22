`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/pattern_gen/tb_pattern_gen.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Procedural self-checking testbench for the ready/valid pattern generator.
// Flow Diagram:
//   tid -> u_pattern_gen -> source_if
// Key Behavior:
//   - Procedural self-checking testbench for common_sv verification coverage.
//   - u_pattern_gen (rv_pattern_gen) : Generates a selected deterministic stream pattern
//   - source_if (stream_if) : Direct child module used by this parent
// Submodules  :
//   - u_pattern_gen (rv_pattern_gen) : Generates a selected deterministic stream pattern
//   - u_ref_prbs_unrolled (rv_prbs_unrolled) : Generates a serial-equivalent unrolled PRBS ready/valid stream
//   - u_ref_prbs_parallel (rv_prbs_parallel) : Generates a lane-based PRBS ready/valid traffic stream
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_pattern_gen;

  import pattern_pkg::*;
  import prbs_pkg::*;

  localparam int DATA_WIDTH = 32;
  localparam logic [7:0] TID_CONST         = 8'd0;
  localparam logic [7:0] TID_COUNTER       = 8'd1;
  localparam logic [7:0] TID_PRBS_UNROLLED = 8'd2;
  localparam logic [7:0] TID_PRBS_PARALLEL = 8'd3;
  localparam logic [7:0] TID_RAMP_DOWN     = 8'd4;
  localparam logic [7:0] TID_WALKING_ONE   = 8'd5;
  localparam logic [7:0] TID_TOGGLE        = 8'd6;
  localparam logic [7:0] TID_WALKING_ZERO  = 8'd7;
  localparam prbs_poly_e UNROLLED_PRBS_SEL = pattern_prbs_sel(PATTERN_TABLE[TID_PRBS_UNROLLED]);
  localparam prbs_poly_e PARALLEL_PRBS_SEL = pattern_prbs_sel(PATTERN_TABLE[TID_PRBS_PARALLEL]);

  logic clk;
  logic rst;
  logic [7:0] tid;

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (8),
    .USER_WIDTH(8)
  ) source_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) ref_unrolled_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) ref_parallel_if();

  rv_pattern_gen #(
    .DATA_WIDTH(DATA_WIDTH)
  ) u_pattern_gen (
    .clk   (clk),
    .rst  (rst),
    .tid   (tid),
    .source(source_if)
  );

  rv_prbs_unrolled #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (UNROLLED_PRBS_SEL)
  ) u_ref_prbs_unrolled (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (1'b1),
    .seed     (PATTERN_TABLE[TID_PRBS_UNROLLED].param0[30:0]),
    .seed_load(1'b0),
    .source   (ref_unrolled_if)
  );

  rv_prbs_parallel #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PARALLEL_PRBS_SEL)
  ) u_ref_prbs_parallel (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (1'b1),
    .seed     (PATTERN_TABLE[TID_PRBS_PARALLEL].param0[30:0]),
    .seed_load(1'b0),
    .source   (ref_parallel_if)
  );

  `TB_REPORTING("tb_pattern_gen", "u_pattern_gen")

  always #5 clk = ~clk;

  clocking cb @(posedge clk);
    default input #1step output #1step;
  endclocking

  task automatic apply_reset(input logic [7:0] tid_value);
    begin
      tid = tid_value;
      rst = 1'b1;
      source_if.ready = 1'b0;
      ref_unrolled_if.ready = 1'b0;
      ref_parallel_if.ready = 1'b0;
      repeat (5) @(posedge clk);
      rst = 1'b0;
      do begin
        @(cb);
      end while (!source_if.valid);
              `TB_CHECK(source_if.valid, $sformatf("tb_pattern_gen: source.valid not asserted after reset"));
    end
  endtask

  task automatic check_transfer(
    input logic [DATA_WIDTH-1:0] expected_data,
    input logic [7:0]            expected_id
  );
    begin
      source_if.ready = 1'b1;
      do begin
        @(cb);
      end while (!(source_if.valid && source_if.ready));

              `TB_CHECK(source_if.data == expected_data, $sformatf("tb_pattern_gen: data mismatch got=%h exp=%h", source_if.data, expected_data));
              `TB_CHECK(source_if.id == expected_id, $sformatf("tb_pattern_gen: id mismatch got=%0d exp=%0d", source_if.id, expected_id));
              `TB_CHECK(source_if.last == 1'b0, $sformatf("tb_pattern_gen: last must remain low"));
              `TB_CHECK(source_if.user == 8'h00, $sformatf("tb_pattern_gen: user must remain zero"));
    end
  endtask

  task automatic check_stall_hold(
    input logic [DATA_WIDTH-1:0] expected_data,
    input logic [7:0]            expected_id
  );
    begin
      source_if.ready = 1'b0;
      repeat (3) begin
        @(cb);
                  `TB_CHECK(source_if.valid, $sformatf("tb_pattern_gen: valid deasserted while stalled"));
                  `TB_CHECK(source_if.data == expected_data, $sformatf("tb_pattern_gen: data changed while stalled got=%h exp=%h", source_if.data, expected_data));
                  `TB_CHECK(source_if.id == expected_id, $sformatf("tb_pattern_gen: id changed while stalled got=%0d exp=%0d", source_if.id, expected_id));
                  `TB_CHECK(source_if.last == 1'b0, $sformatf("tb_pattern_gen: last changed while stalled"));
                  `TB_CHECK(source_if.user == 8'h00, $sformatf("tb_pattern_gen: user changed while stalled"));
      end
    end
  endtask

  task automatic check_prbs_transfer(
    ref logic                  ref_ready,
    ref logic                  ref_valid,
    ref logic [DATA_WIDTH-1:0] ref_data,
    input logic [7:0]          expected_id
  );
    logic [DATA_WIDTH-1:0] observed_source_data;
    logic [DATA_WIDTH-1:0] observed_ref_data;
    begin
      source_if.ready = 1'b1;
      ref_ready = 1'b1;
      do begin
        @(posedge clk);
        observed_source_data = source_if.data;
        observed_ref_data = ref_data;
      end while (!(source_if.valid && source_if.ready && ref_valid && ref_ready));

              `TB_CHECK(observed_source_data == observed_ref_data, $sformatf("tb_pattern_gen: PRBS data mismatch got=%h exp=%h", observed_source_data, observed_ref_data));
              `TB_CHECK(source_if.id == expected_id, $sformatf("tb_pattern_gen: PRBS id mismatch got=%0d exp=%0d", source_if.id, expected_id));
              `TB_CHECK(source_if.last == 1'b0, $sformatf("tb_pattern_gen: PRBS last must remain low"));
              `TB_CHECK(source_if.user == 8'h00, $sformatf("tb_pattern_gen: PRBS user must remain zero"));
    end
  endtask

  task automatic check_prbs_stall_hold(
    ref logic                  ref_ready,
    ref logic                  ref_valid,
    ref logic [DATA_WIDTH-1:0] ref_data,
    input logic [7:0]          expected_id
  );
    begin
      source_if.ready = 1'b0;
      ref_ready = 1'b0;
      repeat (3) begin
        @(cb);
                  `TB_CHECK(source_if.valid, $sformatf("tb_pattern_gen: PRBS valid deasserted while stalled"));
                  `TB_CHECK(ref_valid, $sformatf("tb_pattern_gen: reference PRBS valid deasserted while stalled"));
                  `TB_CHECK(source_if.data == ref_data, $sformatf("tb_pattern_gen: PRBS data changed while stalled got=%h exp=%h", source_if.data, ref_data));
                  `TB_CHECK(source_if.id == expected_id, $sformatf("tb_pattern_gen: PRBS id changed while stalled got=%0d exp=%0d", source_if.id, expected_id));
                  `TB_CHECK(source_if.last == 1'b0, $sformatf("tb_pattern_gen: PRBS last changed while stalled"));
                  `TB_CHECK(source_if.user == 8'h00, $sformatf("tb_pattern_gen: PRBS user changed while stalled"));
      end
    end
  endtask

  task automatic test_const();
    int idx;
    logic [DATA_WIDTH-1:0] expected_data;
    begin
      $display("%0t tb_pattern_gen const", $time);
      apply_reset(TID_CONST);
      expected_data = DATA_WIDTH'(PATTERN_TABLE[TID_CONST].param0);
      check_stall_hold(expected_data, TID_CONST);
      for (idx = 0; idx < 4; idx++) begin
        check_transfer(expected_data, TID_CONST);
      end
    end
  endtask

  task automatic test_counter();
    int idx;
    logic [DATA_WIDTH-1:0] expected_data;
    begin
      $display("%0t tb_pattern_gen counter", $time);
      apply_reset(TID_COUNTER);
      expected_data = DATA_WIDTH'(PATTERN_TABLE[TID_COUNTER].param0);
      check_stall_hold(expected_data, TID_COUNTER);
      expected_data = expected_data + DATA_WIDTH'(PATTERN_TABLE[TID_COUNTER].param1);
      for (idx = 0; idx < 6; idx++) begin
        check_transfer(expected_data, TID_COUNTER);
        expected_data = expected_data + DATA_WIDTH'(PATTERN_TABLE[TID_COUNTER].param1);
      end
    end
  endtask

  task automatic test_prbs_unrolled();
    int idx;
    begin
      $display("%0t tb_pattern_gen prbs unrolled", $time);
      apply_reset(TID_PRBS_UNROLLED);
      check_prbs_stall_hold(ref_unrolled_if.ready, ref_unrolled_if.valid, ref_unrolled_if.data, TID_PRBS_UNROLLED);
      for (idx = 0; idx < 8; idx++) begin
        check_prbs_transfer(ref_unrolled_if.ready, ref_unrolled_if.valid, ref_unrolled_if.data, TID_PRBS_UNROLLED);
      end
    end
  endtask

  task automatic test_prbs_parallel();
    int idx;
    begin
      $display("%0t tb_pattern_gen prbs parallel", $time);
      apply_reset(TID_PRBS_PARALLEL);
      check_prbs_stall_hold(ref_parallel_if.ready, ref_parallel_if.valid, ref_parallel_if.data, TID_PRBS_PARALLEL);
      for (idx = 0; idx < 8; idx++) begin
        check_prbs_transfer(ref_parallel_if.ready, ref_parallel_if.valid, ref_parallel_if.data, TID_PRBS_PARALLEL);
      end
    end
  endtask

  task automatic test_toggle();
    int idx;
    logic [DATA_WIDTH-1:0] expected_data;
    begin
      $display("%0t tb_pattern_gen toggle", $time);
      apply_reset(TID_TOGGLE);
      expected_data = DATA_WIDTH'(PATTERN_TABLE[TID_TOGGLE].param0);
      check_stall_hold(expected_data, TID_TOGGLE);
      expected_data = DATA_WIDTH'(PATTERN_TABLE[TID_TOGGLE].param1);
      for (idx = 0; idx < 6; idx++) begin
        check_transfer(expected_data, TID_TOGGLE);
        if (expected_data == DATA_WIDTH'(PATTERN_TABLE[TID_TOGGLE].param0)) begin
          expected_data = DATA_WIDTH'(PATTERN_TABLE[TID_TOGGLE].param1);
        end else begin
          expected_data = DATA_WIDTH'(PATTERN_TABLE[TID_TOGGLE].param0);
        end
      end
    end
  endtask

  task automatic test_multiple_tids();
    begin
      $display("%0t tb_pattern_gen multiple tids", $time);

      apply_reset(TID_RAMP_DOWN);
      check_stall_hold(DATA_WIDTH'(PATTERN_TABLE[TID_RAMP_DOWN].param0), TID_RAMP_DOWN);
      check_transfer(DATA_WIDTH'(PATTERN_TABLE[TID_RAMP_DOWN].param0) - DATA_WIDTH'(PATTERN_TABLE[TID_RAMP_DOWN].param1), TID_RAMP_DOWN);
      check_transfer(DATA_WIDTH'(PATTERN_TABLE[TID_RAMP_DOWN].param0) - (DATA_WIDTH'(PATTERN_TABLE[TID_RAMP_DOWN].param1) << 1), TID_RAMP_DOWN);

      apply_reset(TID_WALKING_ONE);
      check_stall_hold(32'h0000_0001, TID_WALKING_ONE);
      check_transfer(32'h0000_0002, TID_WALKING_ONE);
      check_transfer(32'h0000_0004, TID_WALKING_ONE);
      check_transfer(32'h0000_0008, TID_WALKING_ONE);

      apply_reset(TID_WALKING_ZERO);
      check_stall_hold(32'hFFFF_FFFE, TID_WALKING_ZERO);
      check_transfer(32'hFFFF_FFFD, TID_WALKING_ZERO);
      check_transfer(32'hFFFF_FFFB, TID_WALKING_ZERO);
      check_transfer(32'hFFFF_FFF7, TID_WALKING_ZERO);
    end
  endtask

  initial begin : test_main
    clk = 1'b0;
    rst = 1'b1;
    tid = 8'd0;
    source_if.ready = 1'b0;
    ref_unrolled_if.ready = 1'b0;
    ref_parallel_if.ready = 1'b0;

    test_const();
    test_counter();
    test_prbs_unrolled();
    test_prbs_parallel();
    test_toggle();
    test_multiple_tids();

    $display("%0t tb_pattern_gen completed successfully", $time);
    tb_finish();
  end

endmodule
