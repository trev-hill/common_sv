`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/integration/tb_gearbox_path.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Integration testbench for a FIFO-to-gearbox-to-slice stream path.
// Flow Diagram:
//   counter source -> u_fifo -> u_gearbox(8->32) -> u_slice -> sink/checkers
// Key Behavior:
//   - counter source -> rv_fifo -> rv_gearbox(8->32) -> rv_slice -> sink
//   - u_gearbox_chk (gearbox_checker) : Checks gearbox ordering and width adaptation semantics
//   - u_out_rv_chk (rv_checker) : Asserts ready/valid protocol stability properties
// Submodules  :
//   - u_gearbox_chk (gearbox_checker) : Checks gearbox ordering and width adaptation semantics
//   - u_out_rv_chk (rv_checker) : Asserts ready/valid protocol stability properties
//   - u_gearbox (rv_gearbox) : Packs or unpacks stream widths while preserving ordering
//   - u_slice (rv_slice) : Adds a one-deep elastic stage on a ready/valid stream
//   - u_fifo (rv_fifo) : Buffers ready/valid traffic with ordered storage
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_gearbox_path;

  localparam int IN_WIDTH = 8;
  localparam int OUT_WIDTH = 32;
  localparam int FIFO_DEPTH = 8;
  localparam int TOTAL_INPUT_BEATS = 64;
  localparam int EXPECTED_OUTPUT_BEATS = TOTAL_INPUT_BEATS / (OUT_WIDTH / IN_WIDTH);

  logic clk;
  logic rst;
  int cycle_count;
  int src_transfer_count;
  int sink_transfer_count;

  `TB_REPORTING("tb_gearbox_path", "u_fifo, u_gearbox, u_slice, u_gearbox_chk, u_out_rv_chk")

  stream_if #(.DATA_WIDTH(IN_WIDTH))  src_to_fifo();
  stream_if #(.DATA_WIDTH(IN_WIDTH))  fifo_to_gb();
  stream_if #(.DATA_WIDTH(OUT_WIDTH)) gb_to_slice();
  stream_if #(.DATA_WIDTH(OUT_WIDTH)) slice_to_sink();

  rv_fifo #(
    .DATA_WIDTH(IN_WIDTH),
    .DEPTH     (FIFO_DEPTH)
  ) u_fifo (
    .clk   (clk),
    .rst   (rst),
    .sink  (src_to_fifo),
    .source(fifo_to_gb)
  );

  rv_gearbox #(
    .IN_WIDTH (IN_WIDTH),
    .OUT_WIDTH(OUT_WIDTH)
  ) u_gearbox (
    .clk   (clk),
    .rst   (rst),
    .sink  (fifo_to_gb),
    .source(gb_to_slice)
  );

  rv_slice u_slice (
    .clk   (clk),
    .rst   (rst),
    .sink  (gb_to_slice),
    .source(slice_to_sink)
  );

  gearbox_checker #(
    .IN_WIDTH (IN_WIDTH),
    .OUT_WIDTH(OUT_WIDTH)
  ) u_gearbox_chk (
    .clk   (clk),
    .rst   (rst),
    .sink  (fifo_to_gb),
    .source(slice_to_sink)
  );

  rv_checker #(
    .DATA_WIDTH(OUT_WIDTH)
  ) u_out_rv_chk (
    .clk(clk),
    .rst(rst),
    .bus(slice_to_sink)
  );

  assign src_to_fifo.last = 1'b0;
  assign src_to_fifo.id   = '0;
  assign src_to_fifo.user = '0;

  always #5 clk = ~clk;

  always_ff @(posedge clk) begin
    if (rst) begin
      cycle_count <= 0;
      src_transfer_count <= 0;
      sink_transfer_count <= 0;
      src_to_fifo.valid <= 1'b0;
      src_to_fifo.data <= 8'h01;
      slice_to_sink.ready <= 1'b0;
    end else begin
      cycle_count <= cycle_count + 1;
      slice_to_sink.ready <= (cycle_count[2:0] != 3'b101);

      if (!src_to_fifo.valid && (src_transfer_count < TOTAL_INPUT_BEATS)) begin
        src_to_fifo.valid <= 1'b1;
        src_to_fifo.data <= IN_WIDTH'(src_transfer_count + 1);
      end else if (src_to_fifo.valid && src_to_fifo.ready) begin
        src_transfer_count <= src_transfer_count + 1;
        if ((src_transfer_count + 1) < TOTAL_INPUT_BEATS) begin
          src_to_fifo.valid <= 1'b1;
          src_to_fifo.data <= IN_WIDTH'(src_transfer_count + 2);
        end else begin
          src_to_fifo.valid <= 1'b0;
        end
      end

      if (slice_to_sink.valid && slice_to_sink.ready) begin
        sink_transfer_count <= sink_transfer_count + 1;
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
    begin
      timeout_cycles = 0;
      while ((sink_transfer_count < EXPECTED_OUTPUT_BEATS) && (timeout_cycles < 2048)) begin
        @(cb);
        timeout_cycles++;
      end

              `TB_CHECK(sink_transfer_count == EXPECTED_OUTPUT_BEATS, $sformatf("tb_gearbox_path: timed out waiting for output beats"));

      repeat (8) begin
        @(cb);
      end

              `TB_CHECK(!src_to_fifo.valid, $sformatf("tb_gearbox_path: source did not go idle"));
              `TB_CHECK(!fifo_to_gb.valid, $sformatf("tb_gearbox_path: fifo output did not go idle"));
              `TB_CHECK(!gb_to_slice.valid, $sformatf("tb_gearbox_path: gearbox output did not go idle"));
              `TB_CHECK(!slice_to_sink.valid, $sformatf("tb_gearbox_path: sink path did not go idle"));
    end
  endtask

  initial begin : test_main
    apply_reset();
    wait_for_completion();

          `TB_CHECK(src_transfer_count == TOTAL_INPUT_BEATS, $sformatf("tb_gearbox_path: source transfer count mismatch got=%0d exp=%0d",
                  src_transfer_count, TOTAL_INPUT_BEATS));
          `TB_CHECK(sink_transfer_count == EXPECTED_OUTPUT_BEATS, $sformatf("tb_gearbox_path: sink transfer count mismatch got=%0d exp=%0d",
                  sink_transfer_count, EXPECTED_OUTPUT_BEATS));

    $display("%0t tb_gearbox_path completed successfully", $time);
    tb_finish();
  end

endmodule
