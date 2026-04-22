`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/prbs/prbs_pkg.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Defines shared PRBS types and helper functions.
// Key Behavior:
//   - Shared PRBS definitions and helper functions for the reusable PRBS subsystem.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

package prbs_pkg;

  typedef enum int unsigned {
    PRBS7  = 7,
    PRBS9  = 9,
    PRBS11 = 11,
    PRBS15 = 15,
    PRBS23 = 23,
    PRBS31 = 31
  } prbs_poly_e;

  function automatic int prbs_state_width(input prbs_poly_e prbs_sel);
    begin
      case (prbs_sel)
        PRBS7:  return 7;
        PRBS9:  return 9;
        PRBS11: return 11;
        PRBS15: return 15;
        PRBS23: return 23;
        PRBS31: return 31;
        default: return 31;
      endcase
    end
  endfunction

  function automatic int prbs_tap_index(input prbs_poly_e prbs_sel);
    begin
      case (prbs_sel)
        PRBS7:  return 5;   // x^7  + x^6  + 1
        PRBS9:  return 4;   // x^9  + x^5  + 1
        PRBS11: return 8;   // x^11 + x^9  + 1
        PRBS15: return 13;  // x^15 + x^14 + 1
        PRBS23: return 17;  // x^23 + x^18 + 1
        PRBS31: return 27; // x^31 + x^28 + 1
        default: return 31;
      endcase
    end
  endfunction

  function automatic logic [30:0] prbs_state_mask(input prbs_poly_e prbs_sel);
    logic [30:0] mask_value;
    int bit_idx;
    begin
      mask_value = '0;
      for (bit_idx = 0; bit_idx < prbs_state_width(prbs_sel); bit_idx++) begin
        mask_value[bit_idx] = 1'b1;
      end
      return mask_value;
    end
  endfunction

  function automatic logic [30:0] prbs_default_seed(input prbs_poly_e prbs_sel);
    logic [30:0] seed_value;
    begin
      seed_value = '0;
      seed_value[0] = 1'b1;
      return seed_value;
    end
  endfunction

  function automatic logic [30:0] prbs_sanitize_seed(
    input prbs_poly_e       prbs_sel,
    input logic [30:0]      seed_in
  );
    logic [30:0] masked_seed;
    begin
      masked_seed = seed_in & prbs_state_mask(prbs_sel);
      if (masked_seed == '0) begin
        masked_seed = prbs_default_seed(prbs_sel);
      end
      return masked_seed;
    end
  endfunction

  function automatic logic [30:0] prbs_lane_seed(
    input prbs_poly_e       prbs_sel,
    input logic [30:0]      base_seed,
    input int unsigned      lane_idx
  );
    logic [30:0] mask;
    logic [30:0] seed0;
    logic [30:0] lane_word;
    logic [30:0] mix;
    begin
      mask  = prbs_state_mask(prbs_sel);
      seed0 = prbs_sanitize_seed(prbs_sel, base_seed);

      lane_word = 31'(lane_idx + 1);
      lane_word = lane_word ^ ((lane_word << 4) & mask);
      lane_word = lane_word ^ (lane_word >> 2);

      mix = (seed0 ^ lane_word) & mask;

      return prbs_sanitize_seed(prbs_sel, mix);
    end
  endfunction

  function automatic logic prbs_output_bit(
    input prbs_poly_e       prbs_sel,
    input logic [30:0]      state_in
  );
    logic [30:0] state_value;
    begin
      state_value = prbs_sanitize_seed(prbs_sel, state_in);
      return state_value[0];
    end
  endfunction

  function automatic logic [30:0] prbs_step_state(
    input prbs_poly_e       prbs_sel,
    input logic [30:0]      state_in
  );
    logic [30:0] state_value;
    logic [30:0] next_state;
    logic        feedback_bit;
    int          width_sel;
    int          tap_idx;
    begin
      state_value = prbs_sanitize_seed(prbs_sel, state_in);
      width_sel = prbs_state_width(prbs_sel);
      tap_idx = prbs_tap_index(prbs_sel);

      feedback_bit = state_value[0] ^ state_value[tap_idx];
      next_state = state_value >> 1;
      next_state[width_sel - 1] = feedback_bit;
      next_state = next_state & prbs_state_mask(prbs_sel);

      if (next_state == '0) begin
        next_state = prbs_default_seed(prbs_sel);
      end

      return next_state;
    end
  endfunction

endpackage
