`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/arbiter/tb_arbiter.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Procedural self-checking testbench for the arbiter primitives.
// Flow Diagram:
//   priority_req -> u_priority_arbiter -> priority_grant
//   mask_req + mask -> u_mask_arbiter -> mask_grant
//   rr_req + advance -> u_rr_arbiter -> rr_grant
// Key Behavior:
//   - Procedural self-checking testbench for common_sv verification coverage.
//   - u_priority_arbiter (priority_arbiter) : Selects the lowest-index active requester with fixed priority
//   - u_mask_arbiter (mask_arbiter) : Applies a request mask before fixed-priority arbitration
// Submodules  :
//   - u_priority_arbiter (priority_arbiter) : Selects the lowest-index active requester with fixed priority
//   - u_mask_arbiter (mask_arbiter) : Applies a request mask before fixed-priority arbitration
//   - u_rr_arbiter (rr_arbiter) : Selects the next requester using round-robin policy
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_arbiter;

  localparam int NUM_REQS = 4;
  localparam int IDX_WIDTH = (NUM_REQS > 1) ? $clog2(NUM_REQS) : 1;

  logic clk;
  logic rst;

  logic [NUM_REQS-1:0] priority_req;
  logic [NUM_REQS-1:0] priority_grant;
  logic                priority_grant_valid;
  logic [IDX_WIDTH-1:0] priority_grant_idx;

  logic [NUM_REQS-1:0] mask_req;
  logic [NUM_REQS-1:0] mask_mask;
  logic [NUM_REQS-1:0] mask_grant;
  logic                mask_grant_valid;
  logic [IDX_WIDTH-1:0] mask_grant_idx;

  logic [NUM_REQS-1:0] rr_req;
  logic                rr_advance;
  logic [NUM_REQS-1:0] rr_grant;
  logic                rr_grant_valid;
  logic [IDX_WIDTH-1:0] rr_grant_idx;

  int test_count;
  int cycle_idx;

  `TB_REPORTING("tb_arbiter", "u_priority_arbiter, u_mask_arbiter, u_rr_arbiter")

  priority_arbiter #(
    .NUM_REQS(NUM_REQS)
  ) u_priority_arbiter (
    .req        (priority_req),
    .grant      (priority_grant),
    .grant_valid(priority_grant_valid),
    .grant_idx  (priority_grant_idx)
  );

  mask_arbiter #(
    .NUM_REQS(NUM_REQS)
  ) u_mask_arbiter (
    .req        (mask_req),
    .mask       (mask_mask),
    .grant      (mask_grant),
    .grant_valid(mask_grant_valid),
    .grant_idx  (mask_grant_idx)
  );

  rr_arbiter #(
    .NUM_REQS(NUM_REQS)
  ) u_rr_arbiter (
    .clk        (clk),
    .rst       (rst),
    .req        (rr_req),
    .advance    (rr_advance),
    .grant      (rr_grant),
    .grant_valid(rr_grant_valid),
    .grant_idx  (rr_grant_idx)
  );

  always #5 clk = ~clk;

  clocking cb @(posedge clk);
    default input #1step output #1step;
    input priority_grant;
    input priority_grant_valid;
    input priority_grant_idx;
    input mask_grant;
    input mask_grant_valid;
    input mask_grant_idx;
    input rr_grant;
    input rr_grant_valid;
    input rr_grant_idx;
  endclocking

  function automatic bit is_onehot0(input logic [NUM_REQS-1:0] value);
    begin
      is_onehot0 = (value == '0) || ((value & (value - 1'b1)) == '0);
    end
  endfunction

  task automatic check_grant(
    input logic [NUM_REQS-1:0] grant,
    input logic                grant_valid,
    input logic [IDX_WIDTH-1:0] grant_idx,
    input logic [NUM_REQS-1:0] expected_grant,
    input logic                expected_valid,
    input logic [IDX_WIDTH-1:0] expected_idx,
    input string               label
  );
    begin
      `TB_CHECK(is_onehot0(grant),
                $sformatf("tb_arbiter: %s grant is not one-hot-or-zero: %b", label, grant));
      `TB_CHECK(grant == expected_grant,
                $sformatf("tb_arbiter: %s grant mismatch got=%b exp=%b", label, grant, expected_grant));
      `TB_CHECK(grant_valid == expected_valid,
                $sformatf("tb_arbiter: %s grant_valid mismatch got=%0b exp=%0b", label, grant_valid, expected_valid));
      `TB_CHECK(grant_idx == expected_idx,
                $sformatf("tb_arbiter: %s grant_idx mismatch got=%0d exp=%0d", label, grant_idx, expected_idx));
    end
  endtask

  task automatic apply_reset;
    begin
      clk = 1'b0;
      rst = 1'b1;
      priority_req = '0;
      mask_req = '0;
      mask_mask = '0;
      rr_req = '0;
      rr_advance = 1'b0;
      repeat (5) @(posedge clk);
      rst = 1'b0;
      @(cb);
    end
  endtask

  task automatic wait_cycle_settle;
    begin
      @(posedge clk);
      #1step;
    end
  endtask

  task automatic test_priority_arbiter;
    int req_idx;
    begin
      $display("%0t tb_arbiter priority_arbiter", $time);

      priority_req = '0;
      #1;
      check_grant(priority_grant, priority_grant_valid, priority_grant_idx, '0, 1'b0, '0, "priority no request");

      for (req_idx = 0; req_idx < NUM_REQS; req_idx++) begin
        priority_req = '0;
        priority_req[req_idx] = 1'b1;
        #1;
        check_grant(
          priority_grant,
          priority_grant_valid,
          priority_grant_idx,
          NUM_REQS'(1) << req_idx,
          1'b1,
          IDX_WIDTH'(req_idx),
          "priority single request"
        );
      end

      priority_req = 4'b1101;
      #1;
      check_grant(priority_grant, priority_grant_valid, priority_grant_idx, 4'b0001, 1'b1, IDX_WIDTH'(0), "priority multiple request");

      priority_req = 4'b1010;
      #1;
      check_grant(priority_grant, priority_grant_valid, priority_grant_idx, 4'b0010, 1'b1, IDX_WIDTH'(1), "priority lowest wins");

      test_count++;
    end
  endtask

  task automatic test_mask_arbiter;
    begin
      $display("%0t tb_arbiter mask_arbiter", $time);

      mask_req = 4'b1111;
      mask_mask = 4'b0100;
      #1;
      check_grant(mask_grant, mask_grant_valid, mask_grant_idx, 4'b0100, 1'b1, IDX_WIDTH'(2), "mask block requests");

      mask_req = 4'b1110;
      mask_mask = 4'b1010;
      #1;
      check_grant(mask_grant, mask_grant_valid, mask_grant_idx, 4'b0010, 1'b1, IDX_WIDTH'(1), "mask multiple eligible");

      mask_req = 4'b1111;
      mask_mask = 4'b0000;
      #1;
      check_grant(mask_grant, mask_grant_valid, mask_grant_idx, '0, 1'b0, '0, "mask no eligible");

      test_count++;
    end
  endtask

  task automatic test_rr_single_persistent;
    begin
      $display("%0t tb_arbiter rr_arbiter single persistent", $time);
      rr_req = 4'b0100;
      rr_advance = 1'b0;
      #1;
      check_grant(rr_grant, rr_grant_valid, rr_grant_idx, 4'b0100, 1'b1, IDX_WIDTH'(2), "rr single persistent initial");

      for (cycle_idx = 0; cycle_idx < 4; cycle_idx++) begin
        rr_advance = 1'b1;
        wait_cycle_settle();
        check_grant(rr_grant, rr_grant_valid, rr_grant_idx, 4'b0100, 1'b1, IDX_WIDTH'(2), "rr single persistent hold");
      end

      rr_advance = 1'b0;
      test_count++;
    end
  endtask

  task automatic test_rr_multiple_persistent;
    localparam logic [NUM_REQS-1:0] EXPECTED_GRANTS [0:7] = '{
      4'b0010,
      4'b0100,
      4'b1000,
      4'b0001,
      4'b0010,
      4'b0100,
      4'b1000,
      4'b0001
    };
    localparam logic [IDX_WIDTH-1:0] EXPECTED_IDXS [0:7] = '{
      IDX_WIDTH'(1),
      IDX_WIDTH'(2),
      IDX_WIDTH'(3),
      IDX_WIDTH'(0),
      IDX_WIDTH'(1),
      IDX_WIDTH'(2),
      IDX_WIDTH'(3),
      IDX_WIDTH'(0)
    };
    int seq_idx;
    begin
      $display("%0t tb_arbiter rr_arbiter multiple persistent", $time);
      rr_req = 4'b1111;
      rr_advance = 1'b0;
      #1;
      check_grant(rr_grant, rr_grant_valid, rr_grant_idx, EXPECTED_GRANTS[0], 1'b1, EXPECTED_IDXS[0], "rr multiple initial");

      check_grant(rr_grant, rr_grant_valid, rr_grant_idx, EXPECTED_GRANTS[0], 1'b1, EXPECTED_IDXS[0], "rr multiple sequence");

      for (seq_idx = 1; seq_idx < 8; seq_idx++) begin
        rr_advance = 1'b1;
        wait_cycle_settle();
        rr_advance = 1'b0;
        check_grant(rr_grant, rr_grant_valid, rr_grant_idx, EXPECTED_GRANTS[seq_idx], 1'b1, EXPECTED_IDXS[seq_idx], "rr multiple sequence");
      end

      test_count++;
    end
  endtask

  task automatic test_rr_sparse_and_hold;
    begin
      $display("%0t tb_arbiter rr_arbiter sparse and advance hold", $time);
      rr_req = 4'b1010;
      rr_advance = 1'b0;
      #1;
      check_grant(rr_grant, rr_grant_valid, rr_grant_idx, 4'b0010, 1'b1, IDX_WIDTH'(1), "rr sparse initial");

      repeat (3) begin
        wait_cycle_settle();
        check_grant(rr_grant, rr_grant_valid, rr_grant_idx, 4'b0010, 1'b1, IDX_WIDTH'(1), "rr advance low hold");
      end

      rr_advance = 1'b1;
      wait_cycle_settle();
      rr_advance = 1'b0;
      check_grant(rr_grant, rr_grant_valid, rr_grant_idx, 4'b1000, 1'b1, IDX_WIDTH'(3), "rr sparse skip inactive");

      rr_advance = 1'b1;
      wait_cycle_settle();
      rr_advance = 1'b0;
      check_grant(rr_grant, rr_grant_valid, rr_grant_idx, 4'b0010, 1'b1, IDX_WIDTH'(1), "rr sparse wrap");

      test_count++;
    end
  endtask

  initial begin : test_main
    test_count = 0;
    apply_reset();
    test_priority_arbiter();
    test_mask_arbiter();
    test_rr_single_persistent();

    rst = 1'b1;
    rr_req = '0;
    rr_advance = 1'b0;
    repeat (3) @(posedge clk);
    rst = 1'b0;
    @(cb);
    test_rr_multiple_persistent();

    rst = 1'b1;
    rr_req = '0;
    rr_advance = 1'b0;
    repeat (3) @(posedge clk);
    rst = 1'b0;
    @(cb);
    test_rr_sparse_and_hold();

    $display("%0t tb_arbiter completed successfully (%0d tests)", $time, test_count);
    tb_finish();
  end

endmodule
