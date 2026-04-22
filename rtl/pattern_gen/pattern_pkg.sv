`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/pattern_gen/pattern_pkg.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Defines reusable pattern generator configuration types and tables.
// Key Behavior:
//   - Shared pattern-source configuration definitions used across common_sv.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

package pattern_pkg;

  import prbs_pkg::*;

  typedef enum logic [2:0] {
    PATTERN_CONST         = 3'd0,
    PATTERN_COUNTER       = 3'd1,
    PATTERN_PRBS_UNROLLED = 3'd2,
    PATTERN_PRBS_PARALLEL = 3'd3,
    PATTERN_TOGGLE        = 3'd4,
    PATTERN_RAMP_DOWN     = 3'd5,
    PATTERN_WALKING_ONE   = 3'd6,
    PATTERN_WALKING_ZERO  = 3'd7
  } pattern_kind_t;

  typedef struct packed {
    pattern_kind_t kind;
    logic [31:0]   param0;
    logic [31:0]   param1;
  } pattern_cfg_t;

  function automatic bit pattern_is_prbs(input pattern_kind_t kind);
    begin
      return (kind == PATTERN_PRBS_UNROLLED) || (kind == PATTERN_PRBS_PARALLEL);
    end
  endfunction

  function automatic bit pattern_prbs_param_is_valid(input logic [31:0] param1);
    begin
      case (param1[7:0])
        7,
        9,
        11,
        15,
        23,
        31:      return 1'b1;
        default: return 1'b0;
      endcase
    end
  endfunction

  function automatic prbs_poly_e pattern_prbs_sel(input pattern_cfg_t cfg_value);
    begin
      case (cfg_value.param1[7:0])
        7:       return PRBS7;
        9:       return PRBS9;
        11:      return PRBS11;
        15:      return PRBS15;
        23:      return PRBS23;
        default: return PRBS31;
      endcase
    end
  endfunction

  localparam int NUM_PATTERNS = 8;

  localparam pattern_cfg_t PATTERN_TABLE [0:NUM_PATTERNS-1] = '{
    '{kind: PATTERN_CONST,        param0: 32'hCAFE_BABE, param1: 32'h0000_0000},
    '{kind: PATTERN_COUNTER,      param0: 32'h0000_0010, param1: 32'h0000_0003},
    '{kind: PATTERN_PRBS_UNROLLED,param0: 32'h0000_0001, param1: 32'd7},
    '{kind: PATTERN_PRBS_PARALLEL,param0: 32'h0000_0123, param1: 32'd15},
    '{kind: PATTERN_RAMP_DOWN,    param0: 32'h0000_0020, param1: 32'h0000_0002},
    '{kind: PATTERN_WALKING_ONE,  param0: 32'h0000_0001, param1: 32'h0000_0000},
    '{kind: PATTERN_TOGGLE,       param0: 32'hAAAA_AAAA, param1: 32'h5555_5555},
    '{kind: PATTERN_WALKING_ZERO, param0: 32'h0000_0001, param1: 32'h0000_0000}
  };

endpackage
