`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/timing/tb_timing.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Procedural self-checking testbench for timing-control primitives.
// Flow Diagram:
//   pulse_enable -> u_pulse_gen -> pulse_out
//   pulse1_enable -> u_pulse_gen_period1 -> pulse1_out
//   clk/rst -> u_clk_divider -> clk_div_out
//   edge_signal_in -> u_edge_detect -> rise_pulse/fall_pulse
//   timer_enable + timer_max_value -> u_timer -> timer_done
//   frac_enable -> u_rate_gen_frac -> frac_pulse
// Key Behavior:
//   - Procedural self-checking testbench for common_sv verification coverage.
//   - u_rate_gen_frac (rate_gen_frac) : Generates fractional-rate enable pulses using an accumulator
//   - u_clk_divider (clk_divider) : Generates a slower free-running divided clock
// Submodules  :
//   - u_rate_gen_frac (rate_gen_frac) : Generates fractional-rate enable pulses using an accumulator
//   - u_edge_detect (edge_detect) : Detects rising and falling edges on a sampled signal
//   - u_clk_divider (clk_divider) : Generates a slower free-running divided clock
//   - u_pulse_gen (pulse_gen) : Generates a periodic one-cycle enable pulse
//   - u_pulse_gen_period1 (pulse_gen) : Generates a periodic one-cycle enable pulse
//   - u_timer (timer) : Counts enabled cycles and emits a terminal pulse
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_timing;

  localparam int CLK_PERIOD_NS = 10;
  localparam int TIMER_WIDTH = 4;

  logic clk;
  logic rst;

  logic pulse_enable;
  logic pulse_out;

  logic pulse1_enable;
  logic pulse1_out;

  logic clk_div_out;

  logic edge_signal_in;
  logic rise_pulse;
  logic fall_pulse;

  logic timer_enable;
  logic [TIMER_WIDTH-1:0] timer_max_value;
  logic timer_done;

  logic frac_enable;
  logic frac_pulse;

  `TB_REPORTING("tb_timing", "u_pulse_gen, u_pulse_gen_period1, u_clk_divider, u_edge_detect, u_timer, u_rate_gen_frac")

  pulse_gen #(
    .PERIOD(4)
  ) u_pulse_gen (
    .clk   (clk),
    .rst  (rst),
    .enable(pulse_enable),
    .pulse (pulse_out)
  );

  pulse_gen #(
    .PERIOD(1)
  ) u_pulse_gen_period1 (
    .clk   (clk),
    .rst  (rst),
    .enable(pulse1_enable),
    .pulse (pulse1_out)
  );

  clk_divider #(
    .DIVISOR(6)
  ) u_clk_divider (
    .clk    (clk),
    .rst   (rst),
    .clk_out(clk_div_out)
  );

  edge_detect u_edge_detect (
    .clk       (clk),
    .rst      (rst),
    .signal_in (edge_signal_in),
    .rise_pulse(rise_pulse),
    .fall_pulse(fall_pulse)
  );

  timer #(
    .WIDTH(TIMER_WIDTH)
  ) u_timer (
    .clk      (clk),
    .rst     (rst),
    .enable   (timer_enable),
    .max_value(timer_max_value),
    .done     (timer_done)
  );

  rate_gen_frac #(
    .ACCUM_WIDTH(8),
    .RATE(8'h60)
  ) u_rate_gen_frac (
    .clk   (clk),
    .rst  (rst),
    .enable(frac_enable),
    .pulse (frac_pulse)
  );

  always #(CLK_PERIOD_NS / 2) clk = ~clk;

  clocking cb @(posedge clk);
    default input #1step output #1step;
  endclocking

  task automatic wait_posedge_count(input int cycles);
    int idx;
    begin
      for (idx = 0; idx < cycles; idx++) begin
        @(cb);
      end
    end
  endtask

  task automatic check_pulse_gen_period4;
    int cycle_idx;
    begin
      $display("%0t Checking pulse_gen PERIOD=4", $time);
      pulse_enable = 1'b1;

      for (cycle_idx = 0; cycle_idx < 10; cycle_idx++) begin
        @(cb);
        if (((cycle_idx + 1) % 4) == 0) begin
                      `TB_CHECK(pulse_out, $sformatf("pulse_gen PERIOD=4 missed pulse on enabled cycle %0d", cycle_idx + 1));
        end else begin
                      `TB_CHECK(!pulse_out, $sformatf("pulse_gen PERIOD=4 asserted unexpectedly on enabled cycle %0d", cycle_idx + 1));
        end
      end

      pulse_enable = 1'b0;
      wait_posedge_count(3);
              `TB_CHECK(!pulse_out, $sformatf("pulse_gen asserted while disabled"));

      pulse_enable = 1'b1;
      @(cb);
              `TB_CHECK(!pulse_out, $sformatf("pulse_gen did not hold count while disabled"));
      @(cb);
              `TB_CHECK(pulse_out, $sformatf("pulse_gen did not resume from held count after re-enable"));
    end
  endtask

  task automatic check_pulse_gen_period1;
    int cycle_idx;
    begin
      $display("%0t Checking pulse_gen PERIOD=1", $time);
      pulse1_enable = 1'b1;

      for (cycle_idx = 0; cycle_idx < 4; cycle_idx++) begin
        @(cb);
                  `TB_CHECK(pulse1_out, $sformatf("pulse_gen PERIOD=1 failed to pulse on cycle %0d", cycle_idx + 1));
      end

      pulse1_enable = 1'b0;
      @(cb);
              `TB_CHECK(!pulse1_out, $sformatf("pulse_gen PERIOD=1 asserted while disabled"));
    end
  endtask

  task automatic check_clk_divider;
    int posedge_count;
    int toggle_count;
    int cycles_since_toggle;
    logic prev_clk_div_out;
    begin
      $display("%0t Checking clk_divider DIVISOR=6", $time);
      prev_clk_div_out = clk_div_out;
      toggle_count = 0;
      cycles_since_toggle = 0;

      for (posedge_count = 0; posedge_count < 18; posedge_count++) begin
        @(cb);
        cycles_since_toggle++;
        if (clk_div_out != prev_clk_div_out) begin
          toggle_count++;
          if (toggle_count > 1) begin
                      `TB_CHECK(cycles_since_toggle == 3, $sformatf("clk_divider toggled after %0d cycles instead of 3", cycles_since_toggle));
          end
          cycles_since_toggle = 0;
          prev_clk_div_out = clk_div_out;
        end
      end

              `TB_CHECK(toggle_count == 6, $sformatf("clk_divider toggle count mismatch: got %0d expected 6", toggle_count));
    end
  endtask

  task automatic check_edge_detect;
    begin
      $display("%0t Checking edge_detect", $time);
      edge_signal_in = 1'b0;
      @(cb);
              `TB_CHECK(!rise_pulse && !fall_pulse, $sformatf("edge_detect asserted unexpectedly at idle"));

      edge_signal_in = 1'b1;
      @(cb);
              `TB_CHECK(rise_pulse && !fall_pulse, $sformatf("edge_detect failed to flag rising edge"));

      @(cb);
              `TB_CHECK(!rise_pulse && !fall_pulse, $sformatf("edge_detect pulses lasted longer than one cycle after rising edge"));

      edge_signal_in = 1'b0;
      @(cb);
              `TB_CHECK(!rise_pulse && fall_pulse, $sformatf("edge_detect failed to flag falling edge"));

      @(cb);
              `TB_CHECK(!rise_pulse && !fall_pulse, $sformatf("edge_detect pulses lasted longer than one cycle after falling edge"));
    end
  endtask

  task automatic check_timer;
    begin
      $display("%0t Checking timer", $time);

      timer_enable = 1'b1;
      timer_max_value = TIMER_WIDTH'(3);
      @(cb);
              `TB_CHECK(!timer_done, $sformatf("timer asserted done too early on cycle 1"));
      @(cb);
              `TB_CHECK(!timer_done, $sformatf("timer asserted done too early on cycle 2"));
      @(cb);
              `TB_CHECK(!timer_done, $sformatf("timer asserted done too early on cycle 3"));
      @(cb);
              `TB_CHECK(timer_done, $sformatf("timer missed done pulse at max_value=3"));

      timer_enable = 1'b0;
      @(cb);
              `TB_CHECK(!timer_done, $sformatf("timer asserted done while disabled"));

      timer_max_value = TIMER_WIDTH'(1);
      timer_enable = 1'b1;
      @(cb);
              `TB_CHECK(!timer_done, $sformatf("timer asserted done too early at max_value=1"));
      @(cb);
              `TB_CHECK(timer_done, $sformatf("timer missed done pulse at max_value=1"));
    end
  endtask

  task automatic check_rate_gen_frac;
    int cycle_idx;
    int pulse_count;
    begin
      $display("%0t Checking rate_gen_frac", $time);
      frac_enable = 1'b1;
      pulse_count = 0;

      for (cycle_idx = 0; cycle_idx < 8; cycle_idx++) begin
        @(cb);
        pulse_count += frac_pulse;

        case (cycle_idx)
          0:                `TB_CHECK(!frac_pulse, $sformatf("rate_gen_frac overflowed too early on cycle 1"));
          1:                `TB_CHECK(!frac_pulse, $sformatf("rate_gen_frac overflowed too early on cycle 2"));
          2:                `TB_CHECK(frac_pulse, $sformatf("rate_gen_frac missed overflow pulse on cycle 3"));
          3:                `TB_CHECK(!frac_pulse, $sformatf("rate_gen_frac overflowed unexpectedly on cycle 4"));
          4:                `TB_CHECK(!frac_pulse, $sformatf("rate_gen_frac overflowed unexpectedly on cycle 5"));
          5:                `TB_CHECK(frac_pulse, $sformatf("rate_gen_frac missed overflow pulse on cycle 6"));
          6:                `TB_CHECK(!frac_pulse, $sformatf("rate_gen_frac overflowed unexpectedly on cycle 7"));
          7:                `TB_CHECK(frac_pulse, $sformatf("rate_gen_frac missed overflow pulse on cycle 8"));
        endcase
      end

              `TB_CHECK(pulse_count == 3, $sformatf("rate_gen_frac pulse count mismatch: got %0d expected 3", pulse_count));

      frac_enable = 1'b0;
      @(cb);
              `TB_CHECK(!frac_pulse, $sformatf("rate_gen_frac asserted while disabled"));
    end
  endtask

  initial begin : test_main
    clk = 1'b0;
    rst = 1'b1;
    pulse_enable = 1'b0;
    pulse1_enable = 1'b0;
    edge_signal_in = 1'b0;
    timer_enable = 1'b0;
    timer_max_value = '0;
    frac_enable = 1'b0;

    wait_posedge_count(4);
    rst = 1'b0;
    @(posedge clk);

    fork
      begin : pulse_gen_period4_group
        check_pulse_gen_period4();
      end

      begin : pulse_gen_period1_group
        check_pulse_gen_period1();
      end

      begin : clk_divider_group
        check_clk_divider();
      end

      begin : edge_detect_group
        check_edge_detect();
      end

      begin : timer_group
        check_timer();
      end

      begin : rate_gen_frac_group
        check_rate_gen_frac();
      end
    join

    $display("%0t tb_timing completed successfully", $time);
    tb_finish();
  end

endmodule
