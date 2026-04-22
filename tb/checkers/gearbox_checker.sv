`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : tb/checkers/gearbox_checker.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Reusable checker for gearbox ordering and width-conversion behavior.
// Key Behavior:
//   - Reusable ordering checker for rv_gearbox.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module gearbox_checker #(
  parameter int IN_WIDTH  = 8,
  parameter int OUT_WIDTH = 32
) (
  input logic clk,
  input logic rst,
  stream_if.monitor sink,
  stream_if.monitor source
);

  localparam bit UPSIZE_MODE    = (IN_WIDTH < OUT_WIDTH);
  localparam bit DOWNSIZE_MODE  = (IN_WIDTH > OUT_WIDTH);
  localparam int UPSIZE_RATIO   = UPSIZE_MODE ? (OUT_WIDTH / IN_WIDTH) : 1;
  localparam int DOWNSIZE_RATIO = DOWNSIZE_MODE ? (IN_WIDTH / OUT_WIDTH) : 1;
  localparam int COUNT_WIDTH    = (DOWNSIZE_RATIO > 1) ? $clog2(DOWNSIZE_RATIO) : 1;

  logic [IN_WIDTH-1:0] input_q[$];
  logic [IN_WIDTH-1:0] active_word_reg;
  logic                active_word_valid_reg;
  logic [COUNT_WIDTH-1:0] active_slice_reg;

  initial begin
    if (!(((IN_WIDTH % OUT_WIDTH) == 0) || ((OUT_WIDTH % IN_WIDTH) == 0)))
      $fatal(1, "gearbox_checker width ratio must be an integer multiple");
    if ($bits(sink.data) != IN_WIDTH)
      $fatal(1, "gearbox_checker IN_WIDTH must match sink data width");
    if ($bits(source.data) != OUT_WIDTH)
      $fatal(1, "gearbox_checker OUT_WIDTH must match source data width");
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      input_q.delete();
      active_word_reg <= '0;
      active_word_valid_reg <= 1'b0;
      active_slice_reg <= '0;
    end else begin
      if (sink.valid && sink.ready) begin
        input_q.push_back(sink.data);
      end

      if (source.valid && source.ready) begin
        if (IN_WIDTH == OUT_WIDTH) begin
          assert (input_q.size() > 0)
            else $fatal(1, "gearbox_checker: output transfer with empty equal-width queue");
          assert (source.data == input_q[0][OUT_WIDTH-1:0])
            else $fatal(1, "gearbox_checker: equal-width data mismatch");
          void'(input_q.pop_front());
        end else if (UPSIZE_MODE) begin
          assert (input_q.size() >= UPSIZE_RATIO)
            else $fatal(1, "gearbox_checker: not enough narrow beats to form wide output");

          for (int slice_idx = 0; slice_idx < UPSIZE_RATIO; slice_idx++) begin
            assert (source.data[slice_idx*IN_WIDTH +: IN_WIDTH] == input_q[slice_idx])
              else $fatal(1, "gearbox_checker: upsized slice %0d mismatch", slice_idx);
          end

          for (int slice_idx = 0; slice_idx < UPSIZE_RATIO; slice_idx++) begin
            void'(input_q.pop_front());
          end
        end else begin
          if (active_word_valid_reg) begin
            assert (source.data == active_word_reg[active_slice_reg*OUT_WIDTH +: OUT_WIDTH])
              else $fatal(1, "gearbox_checker: downsized slice %0d mismatch", active_slice_reg);

            if (active_slice_reg == COUNT_WIDTH'(DOWNSIZE_RATIO - 1)) begin
              active_word_valid_reg <= 1'b0;
              active_slice_reg <= '0;
            end else begin
              active_slice_reg <= active_slice_reg + 1'b1;
            end
          end else begin
            assert (input_q.size() > 0)
              else $fatal(1, "gearbox_checker: output transfer with empty downsized queue");
            assert (source.data == input_q[0][0 +: OUT_WIDTH])
              else $fatal(1, "gearbox_checker: downsized first slice mismatch");

            if (DOWNSIZE_RATIO == 1) begin
              void'(input_q.pop_front());
            end else begin
              active_word_reg <= input_q.pop_front();
              active_word_valid_reg <= 1'b1;
              active_slice_reg <= COUNT_WIDTH'(1);
            end
          end
        end
      end
    end
  end

endmodule
