`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/bitops/tb_bitops.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Procedural self-checking testbench for bit-manipulation primitives.
// Flow Diagram:
//   in_vec -> {u_bit_reverse, u_popcount, u_priority_encoder,
//              u_onehot_to_binary, u_leading_zero_count, u_trailing_zero_count}
//   bin_index -> u_binary_to_onehot -> onehot_vec
// Key Behavior:
//   - Procedural self-checking testbench for common_sv verification coverage.
//   - u_trailing_zero_count (trailing_zero_count) : Counts trailing zero bits in a vector
//   - u_leading_zero_count (leading_zero_count) : Counts leading zero bits in a vector
// Submodules  :
//   - u_trailing_zero_count (trailing_zero_count) : Counts trailing zero bits in a vector
//   - u_leading_zero_count (leading_zero_count) : Counts leading zero bits in a vector
//   - u_onehot_to_binary (onehot_to_binary) : Converts a one-hot vector into a binary index
//   - u_binary_to_onehot (binary_to_onehot) : Converts a binary index into a one-hot vector
//   - u_priority_encoder (priority_encoder) : Finds the lowest asserted bit and its index
//   - u_bit_reverse (bit_reverse) : Reverses bit ordering across a vector
//   - u_popcount (popcount) : Counts asserted bits in a vector
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_bitops;

  localparam int WIDTH = 8;
  localparam int COUNT_WIDTH = $clog2(WIDTH + 1);
  localparam int INDEX_WIDTH = (WIDTH > 1) ? $clog2(WIDTH) : 1;

  logic [WIDTH-1:0] in_vec;
  logic [INDEX_WIDTH-1:0] bin_index;
  logic [WIDTH-1:0] reversed_vec;
  logic [COUNT_WIDTH-1:0] popcount_value;
  logic                   priority_valid;
  logic [INDEX_WIDTH-1:0] priority_index;
  logic [INDEX_WIDTH-1:0] onehot_index;
  logic [WIDTH-1:0] onehot_vec;
  logic [COUNT_WIDTH-1:0] leading_zeroes;
  logic [COUNT_WIDTH-1:0] trailing_zeroes;

  `TB_REPORTING("tb_bitops", "u_bit_reverse, u_popcount, u_priority_encoder, u_onehot_to_binary, u_binary_to_onehot, u_leading_zero_count, u_trailing_zero_count")

  bit_reverse #(
    .WIDTH(WIDTH)
  ) u_bit_reverse (
    .in (in_vec),
    .out(reversed_vec)
  );

  popcount #(
    .WIDTH(WIDTH)
  ) u_popcount (
    .in   (in_vec),
    .count(popcount_value)
  );

  priority_encoder #(
    .WIDTH(WIDTH)
  ) u_priority_encoder (
    .in   (in_vec),
    .valid(priority_valid),
    .index(priority_index)
  );

  onehot_to_binary #(
    .WIDTH(WIDTH)
  ) u_onehot_to_binary (
    .in (in_vec),
    .out(onehot_index)
  );

  binary_to_onehot #(
    .WIDTH(WIDTH)
  ) u_binary_to_onehot (
    .in (bin_index),
    .out(onehot_vec)
  );

  leading_zero_count #(
    .WIDTH(WIDTH)
  ) u_leading_zero_count (
    .in   (in_vec),
    .count(leading_zeroes)
  );

  trailing_zero_count #(
    .WIDTH(WIDTH)
  ) u_trailing_zero_count (
    .in   (in_vec),
    .count(trailing_zeroes)
  );

  function automatic logic [WIDTH-1:0] expected_reverse(input logic [WIDTH-1:0] value);
    logic [WIDTH-1:0] result;
    int idx;
    begin
      for (idx = 0; idx < WIDTH; idx++) begin
        result[idx] = value[WIDTH-1-idx];
      end
      return result;
    end
  endfunction

  function automatic int expected_popcount(input logic [WIDTH-1:0] value);
    int result;
    int idx;
    begin
      result = 0;
      for (idx = 0; idx < WIDTH; idx++) begin
        result += value[idx];
      end
      return result;
    end
  endfunction

  function automatic int expected_priority_valid(input logic [WIDTH-1:0] value);
    begin
      return (value != '0);
    end
  endfunction

  function automatic int expected_priority_index(input logic [WIDTH-1:0] value);
    int idx;
    begin
      expected_priority_index = 0;
      for (idx = 0; idx < WIDTH; idx++) begin
        if (value[idx]) begin
          expected_priority_index = idx;
        end
      end
    end
  endfunction

  function automatic int expected_leading_zeroes(input logic [WIDTH-1:0] value);
    int idx;
    begin
      expected_leading_zeroes = WIDTH;
      for (idx = WIDTH - 1; idx >= 0; idx--) begin
        if (value[idx]) begin
          expected_leading_zeroes = WIDTH - 1 - idx;
          break;
        end
      end
    end
  endfunction

  function automatic int expected_trailing_zeroes(input logic [WIDTH-1:0] value);
    int idx;
    begin
      expected_trailing_zeroes = WIDTH;
      for (idx = 0; idx < WIDTH; idx++) begin
        if (value[idx]) begin
          expected_trailing_zeroes = idx;
          break;
        end
      end
    end
  endfunction

  task automatic check_vector(input logic [WIDTH-1:0] value);
    int exp_popcount;
    int exp_priority_valid;
    int exp_priority_index;
    int exp_lzc;
    int exp_tzc;
    begin
      in_vec = value;
      #1;

      exp_popcount = expected_popcount(value);
      exp_priority_valid = expected_priority_valid(value);
      exp_priority_index = expected_priority_index(value);
      exp_lzc = expected_leading_zeroes(value);
      exp_tzc = expected_trailing_zeroes(value);

      `TB_CHECK(reversed_vec == expected_reverse(value),
                $sformatf("bit_reverse mismatch: in=%b out=%b exp=%b", value, reversed_vec, expected_reverse(value)));
      `TB_CHECK(popcount_value == COUNT_WIDTH'(exp_popcount),
                $sformatf("popcount mismatch: in=%b out=%0d exp=%0d", value, popcount_value, exp_popcount));
      `TB_CHECK(priority_valid == exp_priority_valid,
                $sformatf("priority_encoder valid mismatch: in=%b out=%0b exp=%0d", value, priority_valid, exp_priority_valid));
      `TB_CHECK(priority_index == INDEX_WIDTH'(exp_priority_index),
                $sformatf("priority_encoder index mismatch: in=%b out=%0d exp=%0d", value, priority_index, exp_priority_index));
      `TB_CHECK(leading_zeroes == COUNT_WIDTH'(exp_lzc),
                $sformatf("leading_zero_count mismatch: in=%b out=%0d exp=%0d", value, leading_zeroes, exp_lzc));
      `TB_CHECK(trailing_zeroes == COUNT_WIDTH'(exp_tzc),
                $sformatf("trailing_zero_count mismatch: in=%b out=%0d exp=%0d", value, trailing_zeroes, exp_tzc));
    end
  endtask

  task automatic check_onehot_roundtrip(input int idx);
    logic [WIDTH-1:0] expected_onehot;
    begin
      expected_onehot = '0;
      expected_onehot[idx] = 1'b1;

      in_vec = expected_onehot;
      bin_index = INDEX_WIDTH'(idx);
      #1;

      `TB_CHECK(onehot_index == INDEX_WIDTH'(idx),
                $sformatf("onehot_to_binary mismatch: in=%b out=%0d exp=%0d", expected_onehot, onehot_index, idx));
      `TB_CHECK(onehot_vec == expected_onehot,
                $sformatf("binary_to_onehot mismatch: in=%0d out=%b exp=%b", idx, onehot_vec, expected_onehot));
    end
  endtask

  initial begin : test_main
    int idx;

    in_vec = '0;
    bin_index = '0;

    check_vector(8'b0000_0000);
    check_vector(8'b1111_1111);
    check_vector(8'b0001_0110);
    check_vector(8'b1000_0000);
    check_vector(8'b0000_0001);
    check_vector(8'b0101_1010);
    check_vector(8'b0011_1100);

    for (idx = 0; idx < WIDTH; idx++) begin
      check_vector(WIDTH'(1 << idx));
      check_onehot_roundtrip(idx);
    end

    repeat (16) begin
      check_vector($urandom);
    end

    $display("%0t tb_bitops completed successfully", $time);
    tb_finish();
  end

endmodule
