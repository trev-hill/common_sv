`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/prbs/tb_prbs.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Procedural self-checking testbench for PRBS sources and PRBS checkers.
// Flow Diagram:
//   unrolled path: u_gen -> unrolled stream -> u_chk
//   unrolled error path: u_chk_gen -> modified stream -> u_err_chk
//   parallel paths: {u_par_chk_gen,u_par_a,u_par_b} -> parallel streams -> checker/compare logic
//   reference model: u_tb_lfsr -> expected PRBS state/data
// Key Behavior:
//   - Procedural self-checking testbench for common_sv verification coverage.
//   - u_par_chk (prbs_parallel_chk) : Checks lane-based PRBS stream data against expected state
//   - u_chk (prbs_unrolled_chk) : Checks unrolled PRBS stream data against expected state
// Submodules  :
//   - u_par_chk (prbs_parallel_chk) : Checks lane-based PRBS stream data against expected state
//   - u_chk (prbs_unrolled_chk) : Checks unrolled PRBS stream data against expected state
//   - u_err_chk (prbs_unrolled_chk) : Checks unrolled PRBS stream data against expected state
//   - u_par_a (rv_prbs_parallel) : Generates a lane-based PRBS ready/valid traffic stream
//   - u_par_b (rv_prbs_parallel) : Generates a lane-based PRBS ready/valid traffic stream
//   - u_par_chk_gen (rv_prbs_parallel) : Generates a lane-based PRBS ready/valid traffic stream
//   - u_gen (rv_prbs_unrolled) : Generates a serial-equivalent unrolled PRBS ready/valid stream
//   - u_chk_gen (rv_prbs_unrolled) : Generates a serial-equivalent unrolled PRBS ready/valid stream
//   - u_tb_lfsr (prbs_lfsr) : Generates a PRBS word and next state from the current state
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_prbs;

  import prbs_pkg::*;

  localparam int DATA_WIDTH = 16;
  localparam prbs_poly_e PRBS_SEL = PRBS15;
  localparam logic [30:0] SEED = 31'h0000_0001;
  localparam logic [30:0] RESEED = 31'h0000_1234;
  localparam logic [30:0] BACKPRESSURE_RESEED = 31'h0000_4321;

  logic clk;
  logic rst;
  logic gen_clk_en;
  logic [30:0] gen_seed;
  logic        gen_seed_load;
  logic par_clk_en;
  logic [30:0] par_seed;
  logic        par_seed_load;
  logic par_chk_clk_en;
  logic [30:0] par_chk_seed;
  logic        par_chk_seed_load;
  logic chk_clk_en;
  logic [30:0] chk_seed;
  logic        chk_seed_load;

  stream_if #(.DATA_WIDTH(DATA_WIDTH)) unrolled_bus();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) par_a_bus();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) par_b_bus();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) par_chk_bus();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) chk_bus();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) err_bus();

  logic chk_match;
  logic chk_error;
  logic chk_sticky_error;
  logic [31:0] chk_error_count;
  logic chk_locked;

  logic err_match;
  logic err_error;
  logic err_sticky_error;
  logic [31:0] err_error_count;
  logic err_locked;
  logic par_chk_match;
  logic par_chk_error;
  logic par_chk_sticky_error;
  logic [31:0] par_chk_error_count;
  logic par_chk_locked;

  logic [30:0] expected_state;
  logic [30:0] next_state;
  logic [DATA_WIDTH-1:0] expected_word;
  int test_count;

  `TB_REPORTING("tb_prbs", "u_gen, u_par_a, u_par_b, u_par_chk_gen, u_chk_gen, u_chk, u_err_chk, u_par_chk, u_tb_lfsr")

  rv_prbs_unrolled #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_gen (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (gen_clk_en),
    .seed     (gen_seed),
    .seed_load(gen_seed_load),
    .source(unrolled_bus)
  );

  rv_prbs_parallel #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_par_a (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (par_clk_en),
    .seed     (par_seed),
    .seed_load(par_seed_load),
    .source(par_a_bus)
  );

  rv_prbs_parallel #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_par_b (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (par_clk_en),
    .seed     (par_seed),
    .seed_load(par_seed_load),
    .source(par_b_bus)
  );

  rv_prbs_parallel #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_par_chk_gen (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (par_chk_clk_en),
    .seed     (par_chk_seed),
    .seed_load(par_chk_seed_load),
    .source(par_chk_bus)
  );

  rv_prbs_unrolled #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_chk_gen (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (chk_clk_en),
    .seed     (chk_seed),
    .seed_load(chk_seed_load),
    .source(chk_bus)
  );

  prbs_unrolled_chk #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_chk (
    .clk         (clk),
    .rst         (rst),
    .seed        (chk_seed),
    .stream      (chk_bus),
    .match       (chk_match),
    .error       (chk_error),
    .sticky_error(chk_sticky_error),
    .error_count (chk_error_count),
    .locked      (chk_locked)
  );

  prbs_unrolled_chk #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_err_chk (
    .clk         (clk),
    .rst         (rst),
    .seed        (chk_seed),
    .stream      (err_bus),
    .match       (err_match),
    .error       (err_error),
    .sticky_error(err_sticky_error),
    .error_count (err_error_count),
    .locked      (err_locked)
  );

  prbs_parallel_chk #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_par_chk (
    .clk         (clk),
    .rst         (rst),
    .seed        (par_chk_seed),
    .stream      (par_chk_bus),
    .match       (par_chk_match),
    .error       (par_chk_error),
    .sticky_error(par_chk_sticky_error),
    .error_count (par_chk_error_count),
    .locked      (par_chk_locked)
  );

  prbs_lfsr #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS_SEL)
  ) u_tb_lfsr (
    .state_in (expected_state),
    .data_out (expected_word),
    .state_out(next_state)
  );

  assign chk_bus.ready = 1'b1;
  assign par_chk_bus.ready = 1'b1;
  assign err_bus.ready = 1'b1;

  always #5 clk = ~clk;

  clocking cb @(posedge clk);
    default input #1step output #1step;
  endclocking

  task automatic apply_reset;
    begin
      clk = 1'b0;
      rst = 1'b1;
      gen_clk_en = 1'b0;
      gen_seed = SEED;
      gen_seed_load = 1'b0;
      par_clk_en = 1'b0;
      par_seed = SEED;
      par_seed_load = 1'b0;
      par_chk_clk_en = 1'b0;
      par_chk_seed = SEED;
      par_chk_seed_load = 1'b0;
      chk_clk_en = 1'b0;
      chk_seed = SEED;
      chk_seed_load = 1'b0;
      unrolled_bus.ready = 1'b0;
      par_a_bus.ready = 1'b0;
      par_b_bus.ready = 1'b0;
      err_bus.valid = 1'b0;
      err_bus.data  = '0;
      err_bus.last  = 1'b0;
      err_bus.id    = '0;
      err_bus.user  = '0;
      expected_state = prbs_sanitize_seed(PRBS_SEL, SEED);
      repeat (5) @(posedge clk);
      rst = 1'b0;
      @(cb);
    end
  endtask

  task automatic test_parallel_checker_pass;
    int beat_idx;
    begin
      $display("%0t tb_prbs parallel checker pass", $time);
      par_chk_clk_en = 1'b1;

      for (beat_idx = 0; beat_idx < 8; beat_idx++) begin
        @(cb);
                  `TB_CHECK(!par_chk_error, $sformatf("tb_prbs: parallel checker flagged error on good data"));
      end

              `TB_CHECK(par_chk_locked, $sformatf("tb_prbs: parallel checker did not report lock on good data"));
              `TB_CHECK(!par_chk_sticky_error, $sformatf("tb_prbs: parallel checker sticky_error set on good data"));
              `TB_CHECK(par_chk_error_count == 32'd0, $sformatf("tb_prbs: parallel checker error_count nonzero on good data"));

      test_count++;
    end
  endtask

  task automatic advance_expected;
    begin
      expected_state = next_state;
    end
  endtask

  task automatic set_expected_state(input logic [30:0] state_value);
    begin
      expected_state = state_value;
      #0;
    end
  endtask

  task automatic wait_unrolled_transfer(output logic [DATA_WIDTH-1:0] observed_word);
    begin
      do begin
        @(posedge clk);
        observed_word = unrolled_bus.data;
      end while (!(unrolled_bus.valid && unrolled_bus.ready && !gen_seed_load));
    end
  endtask

  task automatic test_generator_clk_en_launch;
    begin
      $display("%0t tb_prbs generator clk_en launch", $time);
      expected_state = prbs_sanitize_seed(PRBS_SEL, SEED);
      unrolled_bus.ready = 1'b1;
      gen_clk_en = 1'b0;

      repeat (3) begin
        @(cb);
                  `TB_CHECK(!unrolled_bus.valid, $sformatf("tb_prbs: generator asserted valid while clk_en=0 and idle"));
      end

      gen_clk_en = 1'b1;
      @(cb);
              `TB_CHECK(unrolled_bus.valid, $sformatf("tb_prbs: generator did not launch when clk_en asserted"));
              `TB_CHECK(unrolled_bus.data == expected_word, $sformatf("tb_prbs: generator launched wrong first word"));

      test_count++;
    end
  endtask

  task automatic test_generator_sequence;
    int beat_idx;
    logic [DATA_WIDTH-1:0] observed_word;
    begin
      $display("%0t tb_prbs generator sequence", $time);
      expected_state = prbs_sanitize_seed(PRBS_SEL, SEED);
      gen_clk_en = 1'b1;
      unrolled_bus.ready = 1'b1;

      for (beat_idx = 0; beat_idx < 8; beat_idx++) begin
        wait_unrolled_transfer(observed_word);
                  `TB_CHECK(observed_word == expected_word, $sformatf("tb_prbs: generator data mismatch got=%h exp=%h", observed_word, expected_word));
        advance_expected();
      end

      test_count++;
    end
  endtask

  task automatic test_generator_backpressure;
    logic [DATA_WIDTH-1:0] held_word;
    begin
      $display("%0t tb_prbs generator backpressure", $time);
      expected_state = prbs_sanitize_seed(PRBS_SEL, SEED);
      gen_clk_en = 1'b1;
      unrolled_bus.ready = 1'b1;

      @(cb);
              `TB_CHECK(unrolled_bus.data == expected_word, $sformatf("tb_prbs: generator initial word mismatch before stall"));

      unrolled_bus.ready = 1'b0;
      held_word = unrolled_bus.data;
      repeat (4) begin
        @(cb);
                  `TB_CHECK(unrolled_bus.valid, $sformatf("tb_prbs: generator deasserted valid during stall"));
                  `TB_CHECK(unrolled_bus.data == held_word, $sformatf("tb_prbs: generator data changed during stall"));
      end

      unrolled_bus.ready = 1'b1;
      @(cb);
              `TB_CHECK(unrolled_bus.data == held_word, $sformatf("tb_prbs: stalled word changed on release"));
      advance_expected();

      @(cb);
              `TB_CHECK(unrolled_bus.data == expected_word, $sformatf("tb_prbs: generator did not advance after released transfer"));
      advance_expected();

      test_count++;
    end
  endtask

  task automatic test_generator_reseed;
    logic [30:0] reseed_state;
    logic [DATA_WIDTH-1:0] observed_word;
    begin
      $display("%0t tb_prbs generator reseed", $time);
      expected_state = prbs_sanitize_seed(PRBS_SEL, SEED);
      gen_clk_en = 1'b1;
      unrolled_bus.ready = 1'b1;

      wait_unrolled_transfer(observed_word);
              `TB_CHECK(observed_word == expected_word, $sformatf("tb_prbs: generator first word mismatch before reseed"));
      advance_expected();

      reseed_state = prbs_sanitize_seed(PRBS_SEL, RESEED);
      gen_seed = RESEED;
      gen_seed_load = 1'b1;
      @(posedge clk);
      #1step;
      gen_seed_load = 1'b0;
      set_expected_state(reseed_state);
              `TB_CHECK(unrolled_bus.valid, $sformatf("tb_prbs: generator valid deasserted on reseed"));
              `TB_CHECK(unrolled_bus.data == expected_word, $sformatf("tb_prbs: generator did not present reseeded word"));

      wait_unrolled_transfer(observed_word);
              `TB_CHECK(observed_word == expected_word, $sformatf("tb_prbs: reseeded transfer mismatch"));
      advance_expected();

      wait_unrolled_transfer(observed_word);
              `TB_CHECK(observed_word == expected_word, $sformatf("tb_prbs: generator did not advance from reseeded state"));
      advance_expected();

      test_count++;
    end
  endtask

  task automatic test_generator_reseed_backpressure;
    logic [30:0] reseed_state;
    logic [DATA_WIDTH-1:0] held_word;
    logic [DATA_WIDTH-1:0] observed_word;
    begin
      $display("%0t tb_prbs generator reseed while stalled", $time);
      expected_state = prbs_sanitize_seed(PRBS_SEL, SEED);
      gen_clk_en = 1'b1;
      unrolled_bus.ready = 1'b1;

      wait_unrolled_transfer(observed_word);
              `TB_CHECK(observed_word == expected_word, $sformatf("tb_prbs: generator first word mismatch before stalled reseed"));

      unrolled_bus.ready = 1'b0;
      reseed_state = prbs_sanitize_seed(PRBS_SEL, BACKPRESSURE_RESEED);
      gen_seed = BACKPRESSURE_RESEED;
      gen_seed_load = 1'b1;
      @(posedge clk);
      #1step;
      gen_seed_load = 1'b0;
      set_expected_state(reseed_state);
      held_word = expected_word;
              `TB_CHECK(unrolled_bus.valid, $sformatf("tb_prbs: generator valid deasserted during stalled reseed"));
              `TB_CHECK(unrolled_bus.data == held_word, $sformatf("tb_prbs: generator did not update to reseeded word while stalled"));

      repeat (3) begin
        @(posedge clk);
        #1step;
                  `TB_CHECK(unrolled_bus.valid, $sformatf("tb_prbs: generator deasserted valid during stalled reseed hold"));
                  `TB_CHECK(unrolled_bus.data == held_word, $sformatf("tb_prbs: generator data changed during stalled reseed hold"));
      end

      unrolled_bus.ready = 1'b1;
      wait_unrolled_transfer(observed_word);
              `TB_CHECK(observed_word == held_word, $sformatf("tb_prbs: stalled reseeded word changed on release"));
      advance_expected();

      wait_unrolled_transfer(observed_word);
              `TB_CHECK(observed_word == expected_word, $sformatf("tb_prbs: generator did not advance after stalled reseed transfer"));
      advance_expected();

      test_count++;
    end
  endtask

  task automatic test_generator_clk_en_hold_and_idle;
    logic [DATA_WIDTH-1:0] held_word;
    begin
      $display("%0t tb_prbs generator clk_en hold and idle", $time);
      expected_state = prbs_sanitize_seed(PRBS_SEL, SEED);
      gen_clk_en = 1'b1;
      unrolled_bus.ready = 1'b1;

      @(cb);
              `TB_CHECK(unrolled_bus.valid && (unrolled_bus.data == expected_word), $sformatf("tb_prbs: generator failed to present first beat"));

      unrolled_bus.ready = 1'b0;
      gen_clk_en = 1'b0;
      held_word = unrolled_bus.data;
      repeat (3) begin
        @(cb);
                  `TB_CHECK(unrolled_bus.valid, $sformatf("tb_prbs: generator dropped valid on held beat with clk_en=0"));
                  `TB_CHECK(unrolled_bus.data == held_word, $sformatf("tb_prbs: generator changed payload on held beat with clk_en=0"));
      end

      unrolled_bus.ready = 1'b1;
      @(cb);
              `TB_CHECK(!unrolled_bus.valid, $sformatf("tb_prbs: generator did not return idle after transfer with clk_en=0"));

      gen_clk_en = 1'b1;
      advance_expected();
      @(cb);
              `TB_CHECK(unrolled_bus.valid, $sformatf("tb_prbs: generator did not relaunch after re-enabling clk_en"));
              `TB_CHECK(unrolled_bus.data == expected_word, $sformatf("tb_prbs: generator relaunched wrong next beat"));

      test_count++;
    end
  endtask

  task automatic test_parallel_repeatability;
    logic [DATA_WIDTH-1:0] prev_word;
    bit changed;
    int beat_idx;
    begin
      $display("%0t tb_prbs parallel repeatability", $time);
      par_clk_en = 1'b1;
      par_seed = SEED;
      par_seed_load = 1'b0;
      par_a_bus.ready = 1'b1;
      par_b_bus.ready = 1'b1;
      changed = 1'b0;
      prev_word = '0;

      for (beat_idx = 0; beat_idx < 8; beat_idx++) begin
        @(cb);
                  `TB_CHECK(par_a_bus.valid && par_b_bus.valid, $sformatf("tb_prbs: parallel generators did not assert valid"));
                  `TB_CHECK(par_a_bus.data == par_b_bus.data, $sformatf("tb_prbs: parallel generators mismatch got=%h exp=%h", par_a_bus.data, par_b_bus.data));
        if ((beat_idx > 0) && (par_a_bus.data != prev_word)) begin
          changed = 1'b1;
        end
        prev_word = par_a_bus.data;
      end

              `TB_CHECK(changed, $sformatf("tb_prbs: parallel generator output did not change across beats"));
      test_count++;
    end
  endtask

  task automatic test_parallel_reseed_backpressure;
    logic [DATA_WIDTH-1:0] pre_reseed_word;
    logic [DATA_WIDTH-1:0] held_word;
    begin
      $display("%0t tb_prbs parallel reseed while stalled", $time);
      par_clk_en = 1'b1;
      par_seed = SEED;
      par_seed_load = 1'b0;
      par_a_bus.ready = 1'b1;
      par_b_bus.ready = 1'b1;

      @(cb);
              `TB_CHECK(par_a_bus.valid && par_b_bus.valid, $sformatf("tb_prbs: parallel generators not valid before reseed"));
              `TB_CHECK(par_a_bus.data == par_b_bus.data, $sformatf("tb_prbs: parallel generators mismatch before reseed"));
      pre_reseed_word = par_a_bus.data;

      par_a_bus.ready = 1'b0;
      par_b_bus.ready = 1'b0;
      par_seed = RESEED;
      par_seed_load = 1'b1;
      @(cb);
      par_seed_load = 1'b0;
      held_word = par_a_bus.data;
              `TB_CHECK(par_a_bus.valid && par_b_bus.valid, $sformatf("tb_prbs: parallel generators deasserted valid on reseed"));
              `TB_CHECK(par_a_bus.data == par_b_bus.data, $sformatf("tb_prbs: parallel generators mismatch after reseed"));
              `TB_CHECK(held_word != pre_reseed_word, $sformatf("tb_prbs: parallel reseed did not change output pattern"));

      repeat (3) begin
        @(cb);
                  `TB_CHECK(par_a_bus.data == held_word, $sformatf("tb_prbs: parallel generator A changed during stall"));
                  `TB_CHECK(par_b_bus.data == held_word, $sformatf("tb_prbs: parallel generator B changed during stall"));
      end

      par_a_bus.ready = 1'b1;
      par_b_bus.ready = 1'b1;
      @(cb);
              `TB_CHECK(par_a_bus.data == par_b_bus.data, $sformatf("tb_prbs: parallel generators mismatch after stalled release"));
              `TB_CHECK(par_a_bus.data != held_word, $sformatf("tb_prbs: parallel generator did not advance after stalled release"));
      test_count++;
    end
  endtask

  task automatic test_parallel_clk_en_behavior;
    logic [DATA_WIDTH-1:0] held_word;
    begin
      $display("%0t tb_prbs parallel clk_en behavior", $time);
      par_clk_en = 1'b0;
      par_seed = SEED;
      par_seed_load = 1'b0;
      par_a_bus.ready = 1'b1;
      par_b_bus.ready = 1'b1;

      repeat (3) begin
        @(cb);
                  `TB_CHECK(!par_a_bus.valid && !par_b_bus.valid, $sformatf("tb_prbs: parallel generators asserted valid while clk_en=0 and idle"));
      end

      par_clk_en = 1'b1;
      @(cb);
              `TB_CHECK(par_a_bus.valid && par_b_bus.valid, $sformatf("tb_prbs: parallel generators did not launch when clk_en asserted"));
              `TB_CHECK(par_a_bus.data == par_b_bus.data, $sformatf("tb_prbs: parallel generators mismatch on launch"));

      par_a_bus.ready = 1'b0;
      par_b_bus.ready = 1'b0;
      par_clk_en = 1'b0;
      held_word = par_a_bus.data;
      repeat (3) begin
        @(cb);
                  `TB_CHECK(par_a_bus.valid && par_b_bus.valid, $sformatf("tb_prbs: parallel generators dropped valid on held beat"));
                  `TB_CHECK(par_a_bus.data == held_word, $sformatf("tb_prbs: parallel generator A changed payload on held beat"));
                  `TB_CHECK(par_b_bus.data == held_word, $sformatf("tb_prbs: parallel generator B changed payload on held beat"));
      end

      par_a_bus.ready = 1'b1;
      par_b_bus.ready = 1'b1;
      @(cb);
              `TB_CHECK(!par_a_bus.valid && !par_b_bus.valid, $sformatf("tb_prbs: parallel generators did not return idle after transfer with clk_en=0"));

      par_clk_en = 1'b1;
      @(cb);
              `TB_CHECK(par_a_bus.valid && par_b_bus.valid, $sformatf("tb_prbs: parallel generators did not relaunch after re-enabling clk_en"));
              `TB_CHECK(par_a_bus.data == par_b_bus.data, $sformatf("tb_prbs: parallel generators mismatch after relaunch"));

      test_count++;
    end
  endtask

  task automatic test_checker_pass;
    int beat_idx;
    begin
      $display("%0t tb_prbs checker pass", $time);
      for (beat_idx = 0; beat_idx < 8; beat_idx++) begin
        @(cb);
                  `TB_CHECK(!chk_error, $sformatf("tb_prbs: checker flagged error on good data"));
      end

              `TB_CHECK(chk_locked, $sformatf("tb_prbs: checker did not report lock on good data"));
              `TB_CHECK(!chk_sticky_error, $sformatf("tb_prbs: checker sticky_error set on good data"));
              `TB_CHECK(chk_error_count == 32'd0, $sformatf("tb_prbs: checker error_count nonzero on good data"));

      test_count++;
    end
  endtask

  task automatic test_checker_error;
    int beat_idx;
    logic [30:0] err_state;
    logic [DATA_WIDTH-1:0] corrupt_word;
    logic observed_match;
    logic observed_error;
    begin
      $display("%0t tb_prbs checker error", $time);
      err_state = prbs_sanitize_seed(PRBS_SEL, SEED);
      err_bus.valid = 1'b1;

      for (beat_idx = 0; beat_idx < 6; beat_idx++) begin
        corrupt_word = expected_word;
        if (beat_idx == 2) begin
          corrupt_word[0] = ~corrupt_word[0];
        end

        err_bus.data = corrupt_word;
        @(posedge clk);
        observed_match = err_match;
        observed_error = err_error;

        if (beat_idx == 2) begin
                      `TB_CHECK(observed_error, $sformatf("tb_prbs: checker did not flag corrupted data"));
        end else begin
                      `TB_CHECK(observed_match, $sformatf("tb_prbs: checker failed to match good data at beat %0d", beat_idx));
        end

        err_state = next_state;
        set_expected_state(err_state);
      end

      err_bus.valid = 1'b0;
      err_bus.data = '0;
      @(cb);

              `TB_CHECK(err_sticky_error, $sformatf("tb_prbs: checker sticky_error did not latch"));
              `TB_CHECK(err_error_count == 32'd1, $sformatf("tb_prbs: checker error_count mismatch got=%0d exp=1", err_error_count));
              `TB_CHECK(err_locked, $sformatf("tb_prbs: checker did not relock after resumed good data"));

      test_count++;
    end
  endtask

  initial begin : test_main
    test_count = 0;
    apply_reset();
    test_generator_clk_en_launch();
    test_generator_sequence();

    rst = 1'b1;
    gen_clk_en = 1'b0;
    repeat (3) @(posedge clk);
    rst = 1'b0;
    @(cb);
    test_generator_clk_en_hold_and_idle();

    rst = 1'b1;
    gen_clk_en = 1'b0;
    repeat (3) @(posedge clk);
    rst = 1'b0;
    @(cb);
    test_generator_sequence();

    rst = 1'b1;
    gen_clk_en = 1'b0;
    unrolled_bus.ready = 1'b0;
    repeat (3) @(posedge clk);
    rst = 1'b0;
    @(cb);
    test_generator_backpressure();

    rst = 1'b1;
    gen_clk_en = 1'b0;
    gen_seed = SEED;
    gen_seed_load = 1'b0;
    repeat (3) @(posedge clk);
    rst = 1'b0;
    @(cb);
    test_generator_reseed();

    rst = 1'b1;
    gen_clk_en = 1'b0;
    gen_seed = SEED;
    gen_seed_load = 1'b0;
    repeat (3) @(posedge clk);
    rst = 1'b0;
    @(cb);
    test_generator_reseed_backpressure();

    rst = 1'b1;
    par_clk_en = 1'b0;
    par_a_bus.ready = 1'b0;
    par_b_bus.ready = 1'b0;
    par_seed = SEED;
    par_seed_load = 1'b0;
    repeat (3) @(posedge clk);
    rst = 1'b0;
    @(cb);
    test_parallel_clk_en_behavior();

    rst = 1'b1;
    par_clk_en = 1'b0;
    par_a_bus.ready = 1'b0;
    par_b_bus.ready = 1'b0;
    par_seed = SEED;
    par_seed_load = 1'b0;
    repeat (3) @(posedge clk);
    rst = 1'b0;
    @(cb);
    test_parallel_repeatability();

    rst = 1'b1;
    par_clk_en = 1'b0;
    par_a_bus.ready = 1'b0;
    par_b_bus.ready = 1'b0;
    par_seed = SEED;
    par_seed_load = 1'b0;
    repeat (3) @(posedge clk);
    rst = 1'b0;
    @(cb);
    test_parallel_reseed_backpressure();

    rst = 1'b1;
    par_chk_clk_en = 1'b0;
    par_chk_seed = SEED;
    par_chk_seed_load = 1'b0;
    repeat (3) @(posedge clk);
    rst = 1'b0;
    @(cb);
    test_parallel_checker_pass();

    rst = 1'b1;
    chk_clk_en = 1'b0;
    unrolled_bus.ready = 1'b0;
    err_bus.valid = 1'b0;
    repeat (3) @(posedge clk);
    rst = 1'b0;
    @(cb);
    chk_clk_en = 1'b1;
    test_checker_pass();

    rst = 1'b1;
    chk_clk_en = 1'b0;
    err_bus.valid = 1'b0;
    expected_state = prbs_sanitize_seed(PRBS_SEL, SEED);
    repeat (3) @(posedge clk);
    rst = 1'b0;
    @(cb);
    chk_clk_en = 1'b1;
    test_checker_error();

    $display("%0t tb_prbs completed successfully (%0d tests)", $time, test_count);
    tb_finish();
  end

endmodule
