`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/cdc/tb_cdc.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Procedural self-checking testbench for CDC synchronizer modules.
// Flow Diagram:
//   d_async -> u_bit_sync -> q_sync
//   d_bus_async -> u_bus_sync -> q_bus_sync
//   arst -> u_reset_sync -> rst_sync
//   src_event/src_clk -> u_toggle_sync -> dst_toggle_sync
//   src_pulse/src_clk -> u_pulse_sync -> dst_pulse
// Key Behavior:
//   - Procedural self-checking testbench for common_sv verification coverage.
//   - u_toggle_sync (toggle_sync) : Transfers source-domain events by synchronizing a toggle level
//   - u_pulse_sync (pulse_sync) : Direct child module used by this parent
// Submodules  :
//   - u_toggle_sync (toggle_sync) : Transfers source-domain events by synchronizing a toggle level
//   - u_pulse_sync (pulse_sync) : Direct child module used by this parent
//   - u_reset_sync (reset_sync) : Asserts reset asynchronously and deasserts it synchronously
//   - u_bus_sync (bus_sync) : Synchronizes each bit of a multi-bit level signal independently
//   - u_bit_sync (bit_sync) : Synchronizes a single asynchronous bit into the local clock domain
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_cdc;

  localparam int MAIN_CLK_PERIOD_NS = 10;
  localparam int SRC_CLK_PERIOD_NS = 8;
  localparam int DST_CLK_PERIOD_NS = 14;
  localparam int SYNC_STAGES = 2;

  logic clk;
  logic rst;

  logic d_async;
  logic q_sync;
  logic [3:0] d_bus_async;
  logic [3:0] q_bus_sync;

  logic arst;
  logic rst_sync;

  logic src_clk;
  logic src_rst;
  logic src_event;
  logic dst_clk;
  logic dst_rst;
  logic dst_toggle_sync;

  logic src_pulse;
  logic dst_pulse;

  int test_count;

  `TB_REPORTING("tb_cdc", "u_bit_sync, u_bus_sync, u_reset_sync, u_toggle_sync, u_pulse_sync")

  bit_sync #(
    .STAGES     (SYNC_STAGES),
    .RESET_VALUE(1)
  ) u_bit_sync (
    .clk    (clk),
    .rst   (rst),
    .d_async(d_async),
    .q_sync (q_sync)
  );

  bus_sync #(
    .WIDTH      (4),
    .STAGES     (SYNC_STAGES),
    .RESET_VALUE(4'b1010)
  ) u_bus_sync (
    .clk    (clk),
    .rst   (rst),
    .d_async(d_bus_async),
    .q_sync (q_bus_sync)
  );

  reset_sync #(
    .STAGES(SYNC_STAGES)
  ) u_reset_sync (
    .clk (clk),
    .arst(arst),
    .rst (rst_sync)
  );

  toggle_sync #(
    .STAGES(SYNC_STAGES)
  ) u_toggle_sync (
    .src_clk        (src_clk),
    .src_rst       (src_rst),
    .src_event      (src_event),
    .dst_clk        (dst_clk),
    .dst_rst       (dst_rst),
    .dst_toggle_sync(dst_toggle_sync)
  );

  pulse_sync #(
    .STAGES(SYNC_STAGES)
  ) u_pulse_sync (
    .src_clk  (src_clk),
    .src_rst (src_rst),
    .src_pulse(src_pulse),
    .dst_clk  (dst_clk),
    .dst_rst (dst_rst),
    .dst_pulse(dst_pulse)
  );

  always #(MAIN_CLK_PERIOD_NS / 2) clk = ~clk;
  always #(SRC_CLK_PERIOD_NS / 2) src_clk = ~src_clk;
  always #(DST_CLK_PERIOD_NS / 2) dst_clk = ~dst_clk;

  clocking cb @(posedge clk);
    default input #1step output #1step;
  endclocking

  clocking cb_src @(posedge src_clk);
    default input #1step output #1step;
  endclocking

  clocking cb_dst @(posedge dst_clk);
    default input #1step output #1step;
  endclocking

  task automatic apply_main_reset;
    begin
      clk = 1'b0;
      rst = 1'b1;
      d_async = 1'b0;
      d_bus_async = 4'b0000;
      arst = 1'b1;
      repeat (5) @(posedge clk);
      rst = 1'b0;
      arst = 1'b0;
      @(cb);
    end
  endtask

  task automatic apply_cross_reset;
    begin
      src_clk = 1'b0;
      dst_clk = 1'b0;
      src_rst = 1'b1;
      dst_rst = 1'b1;
      src_event = 1'b0;
      src_pulse = 1'b0;
      repeat (5) @(posedge src_clk);
      repeat (5) @(posedge dst_clk);
      src_rst = 1'b0;
      dst_rst = 1'b0;
      @(posedge src_clk);
      @(cb_dst);
    end
  endtask

  task automatic check_bit_sync;
    int settle_cycles;
    begin
      $display("%0t tb_cdc bit_sync", $time);
      `TB_CHECK(q_sync == 1'b1, "tb_cdc: bit_sync reset value mismatch");

      d_async = 1'b0;
      settle_cycles = 0;
      while ((q_sync != 1'b0) && (settle_cycles < 8)) begin
        @(cb);
        settle_cycles++;
      end
      `TB_CHECK(q_sync == 1'b0, "tb_cdc: bit_sync failed to follow low level");

      d_async = 1'b1;
      settle_cycles = 0;
      while ((q_sync != 1'b1) && (settle_cycles < 8)) begin
        @(cb);
        settle_cycles++;
      end
      `TB_CHECK(q_sync == 1'b1, "tb_cdc: bit_sync failed to follow high level");

      rst = 1'b1;
      @(cb);
      `TB_CHECK(q_sync == 1'b1, "tb_cdc: bit_sync did not reset to RESET_VALUE");
      repeat (3) @(posedge clk);
      rst = 1'b0;
      @(cb);
      test_count++;
    end
  endtask

  task automatic check_bus_sync;
    int settle_cycles;
    begin
      $display("%0t tb_cdc bus_sync", $time);
      `TB_CHECK(q_bus_sync == 4'b1010, "tb_cdc: bus_sync reset value mismatch");

      d_bus_async = 4'b0101;
      settle_cycles = 0;
      while ((q_bus_sync != 4'b0101) && (settle_cycles < 8)) begin
        @(cb);
        settle_cycles++;
      end
      `TB_CHECK(q_bus_sync == 4'b0101, "tb_cdc: bus_sync failed to follow first level");

      d_bus_async = 4'b1100;
      settle_cycles = 0;
      while ((q_bus_sync != 4'b1100) && (settle_cycles < 8)) begin
        @(cb);
        settle_cycles++;
      end
      `TB_CHECK(q_bus_sync == 4'b1100, "tb_cdc: bus_sync failed to follow second level");

      rst = 1'b1;
      @(cb);
      `TB_CHECK(q_bus_sync == 4'b1010, "tb_cdc: bus_sync did not reset to RESET_VALUE");
      repeat (3) @(posedge clk);
      rst = 1'b0;
      @(cb);
      test_count++;
    end
  endtask

  task automatic check_reset_sync;
    int cycle_count;
    begin
      $display("%0t tb_cdc reset_sync", $time);
      arst = 1'b1;
      #1;
      `TB_CHECK(rst_sync == 1'b1, "tb_cdc: reset_sync did not assert high immediately");

      arst = 1'b0;
      for (cycle_count = 0; cycle_count < (SYNC_STAGES - 1); cycle_count++) begin
        @(cb);
        `TB_CHECK(rst_sync == 1'b1, "tb_cdc: reset_sync deasserted too early");
      end
      @(cb);
      `TB_CHECK(rst_sync == 1'b0, "tb_cdc: reset_sync did not deassert after expected cycles");
      test_count++;
    end
  endtask

  task automatic drive_src_event;
    begin
      @(posedge src_clk);
      src_event <= 1'b1;
      @(posedge src_clk);
      src_event <= 1'b0;
    end
  endtask

  task automatic drive_src_pulse;
    begin
      @(posedge src_clk);
      src_pulse <= 1'b1;
      @(posedge src_clk);
      src_pulse <= 1'b0;
    end
  endtask

  task automatic wait_for_toggle_change(input logic expected_value);
    int wait_cycles;
    begin
      wait_cycles = 0;
      while ((dst_toggle_sync != expected_value) && (wait_cycles < 16)) begin
        @(cb_dst);
        wait_cycles++;
      end
      `TB_CHECK(dst_toggle_sync == expected_value, "tb_cdc: toggle_sync missed event");
    end
  endtask

  task automatic check_toggle_sync;
    begin
      $display("%0t tb_cdc toggle_sync", $time);
      `TB_CHECK(dst_toggle_sync == 1'b0, "tb_cdc: toggle_sync reset value mismatch");

      drive_src_event();
      wait_for_toggle_change(1'b1);
      repeat (3) begin
        @(cb_dst);
        `TB_CHECK(dst_toggle_sync == 1'b1, "tb_cdc: toggle_sync did not remain stable between events");
      end

      drive_src_event();
      wait_for_toggle_change(1'b0);

      drive_src_event();
      wait_for_toggle_change(1'b1);
      test_count++;
    end
  endtask

  task automatic check_pulse_sync;
    int pulse_count;
    int event_idx;
    bit pulse_seen;
    int wait_cycles;
    begin
      $display("%0t tb_cdc pulse_sync", $time);
      pulse_count = 0;

      for (event_idx = 0; event_idx < 3; event_idx++) begin
        drive_src_pulse();

        pulse_seen = 1'b0;
        for (wait_cycles = 0; wait_cycles < 8; wait_cycles++) begin
          @(cb_dst);
          if (!pulse_seen && dst_pulse) begin
            pulse_seen = 1'b1;
            pulse_count++;
            @(cb_dst);
            `TB_CHECK(!dst_pulse, "tb_cdc: dst_pulse wider than one destination cycle");
          end
        end

        `TB_CHECK(pulse_seen, $sformatf("tb_cdc: pulse_sync missed source pulse %0d", event_idx));
      end

      `TB_CHECK(pulse_count == 3,
                $sformatf("tb_cdc: pulse_sync pulse count mismatch got=%0d exp=3", pulse_count));
      test_count++;
    end
  endtask

  initial begin : test_main
    test_count = 0;
    apply_main_reset();
    check_bit_sync();
    check_bus_sync();
    check_reset_sync();

    apply_cross_reset();
    check_toggle_sync();
    check_pulse_sync();

    $display("%0t tb_cdc completed successfully (%0d tests)", $time, test_count);
    tb_finish();
  end

endmodule
