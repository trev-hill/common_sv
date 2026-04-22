`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/pattern_gen/rv_pattern_gen.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Generates deterministic ready/valid stream patterns selected by transaction ID.
// Key Behavior:
//   - Reusable ready/valid pattern source.
//   - Local non-PRBS patterns are generated internally.
//   - PRBS patterns compose from rv_prbs_unrolled and rv_prbs_parallel instances.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_pattern_gen #(
  parameter int DATA_WIDTH = 32
) (
  input  logic clk,
  input  logic rst,
  input  logic [7:0] tid,
  stream_if.source source
);

  import pattern_pkg::*;
  import prbs_pkg::*;

  pattern_cfg_t cfg;
  pattern_cfg_t cfg_reg;

  logic [DATA_WIDTH-1:0] local_state_reg;
  logic [DATA_WIDTH-1:0] local_next_state;
  logic [DATA_WIDTH-1:0] local_current_data;
  logic [DATA_WIDTH-1:0] local_next_data;
  logic [DATA_WIDTH-1:0] local_data_reg;
  logic [DATA_WIDTH-1:0] selected_prbs_data;
  logic                  local_valid_reg;
  logic                  selected_prbs_valid;
  logic                  local_selected;
  logic                  local_transfer;
  logic [7:0]            tid_reg;

  prbs_poly_e            prbs_sel_reg;
  logic                  prbs_unrolled_selected;
  logic                  prbs_parallel_selected;
  logic                  prbs_unrolled7_selected;
  logic                  prbs_unrolled9_selected;
  logic                  prbs_unrolled11_selected;
  logic                  prbs_unrolled15_selected;
  logic                  prbs_unrolled23_selected;
  logic                  prbs_unrolled31_selected;
  logic                  prbs_parallel7_selected;
  logic                  prbs_parallel9_selected;
  logic                  prbs_parallel11_selected;
  logic                  prbs_parallel15_selected;
  logic                  prbs_parallel23_selected;
  logic                  prbs_parallel31_selected;

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) prbs_unrolled7_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) prbs_unrolled9_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) prbs_unrolled11_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) prbs_unrolled15_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) prbs_unrolled23_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) prbs_unrolled31_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) prbs_parallel7_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) prbs_parallel9_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) prbs_parallel11_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) prbs_parallel15_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) prbs_parallel23_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (1),
    .USER_WIDTH(1)
  ) prbs_parallel31_if();

  integer pattern_idx;

  function automatic logic [DATA_WIDTH-1:0] walking_next(input logic [DATA_WIDTH-1:0] state_value);
    logic [DATA_WIDTH-1:0] next_value;
    begin
      if (state_value == '0) begin
        next_value = {{(DATA_WIDTH-1){1'b0}}, 1'b1};
      end else if (state_value[DATA_WIDTH-1]) begin
        next_value = {{(DATA_WIDTH-1){1'b0}}, 1'b1};
      end else begin
        next_value = state_value << 1;
      end
      return next_value;
    end
  endfunction

  function automatic logic [DATA_WIDTH-1:0] init_state(input pattern_cfg_t cfg_value);
    logic [DATA_WIDTH-1:0] value;
    begin
      case (cfg_value.kind)
        PATTERN_CONST: begin
          value = DATA_WIDTH'(cfg_value.param0);
        end
        PATTERN_COUNTER: begin
          value = DATA_WIDTH'(cfg_value.param0);
        end
        PATTERN_TOGGLE: begin
          value = DATA_WIDTH'(cfg_value.param0);
        end
        PATTERN_RAMP_DOWN: begin
          value = DATA_WIDTH'(cfg_value.param0);
        end
        PATTERN_WALKING_ONE,
        PATTERN_WALKING_ZERO: begin
          value = DATA_WIDTH'(cfg_value.param0);
          if (value == '0) begin
            value = {{(DATA_WIDTH-1){1'b0}}, 1'b1};
          end
        end
        default: begin
          value = DATA_WIDTH'(cfg_value.param0);
        end
      endcase
      return value;
    end
  endfunction

  function automatic logic [DATA_WIDTH-1:0] output_data_from_state(
    input pattern_cfg_t            cfg_value,
    input logic [DATA_WIDTH-1:0]   state_value
  );
    logic [DATA_WIDTH-1:0] value;
    begin
      case (cfg_value.kind)
        PATTERN_CONST: begin
          value = DATA_WIDTH'(cfg_value.param0);
        end
        PATTERN_WALKING_ZERO: begin
          value = ~state_value;
        end
        default: begin
          value = state_value;
        end
      endcase
      return value;
    end
  endfunction

  initial begin
    if (DATA_WIDTH < 1)
      $fatal(1, "rv_pattern_gen DATA_WIDTH must be >= 1");
    if ($bits(source.data) != DATA_WIDTH)
      $fatal(1, "rv_pattern_gen DATA_WIDTH must match stream_if data width");

    for (pattern_idx = 0; pattern_idx < NUM_PATTERNS; pattern_idx++) begin
      if (pattern_is_prbs(PATTERN_TABLE[pattern_idx].kind) &&
          !pattern_prbs_param_is_valid(PATTERN_TABLE[pattern_idx].param1)) begin
        $fatal(1, "rv_pattern_gen unsupported PRBS polynomial encoding %0d for PATTERN_TABLE[%0d]",
               PATTERN_TABLE[pattern_idx].param1[7:0], pattern_idx);
      end
    end
  end

  always_comb begin
    if (tid < NUM_PATTERNS) begin
      cfg = PATTERN_TABLE[tid];
    end else begin
      cfg = PATTERN_TABLE[0];
    end
  end

  always_comb begin
    local_current_data = output_data_from_state(cfg_reg, local_state_reg);
  end

  always_comb begin
    case (cfg_reg.kind)
      PATTERN_CONST: begin
        local_next_state = local_state_reg;
      end
      PATTERN_COUNTER: begin
        local_next_state = local_state_reg + DATA_WIDTH'(cfg_reg.param1);
      end
      PATTERN_TOGGLE: begin
        if (local_state_reg == DATA_WIDTH'(cfg_reg.param0)) begin
          local_next_state = DATA_WIDTH'(cfg_reg.param1);
        end else begin
          local_next_state = DATA_WIDTH'(cfg_reg.param0);
        end
      end
      PATTERN_RAMP_DOWN: begin
        local_next_state = local_state_reg - DATA_WIDTH'(cfg_reg.param1);
      end
      PATTERN_WALKING_ONE,
      PATTERN_WALKING_ZERO: begin
        local_next_state = walking_next(local_state_reg);
      end
      default: begin
        local_next_state = local_state_reg;
      end
    endcase
  end

  always_comb begin
    local_next_data = output_data_from_state(cfg_reg, local_next_state);
  end

  assign local_selected = !pattern_is_prbs(cfg_reg.kind);
  assign local_transfer = local_selected && local_valid_reg && source.ready;
  assign prbs_sel_reg = pattern_prbs_sel(cfg_reg);

  assign prbs_unrolled_selected = (cfg_reg.kind == PATTERN_PRBS_UNROLLED);
  assign prbs_parallel_selected = (cfg_reg.kind == PATTERN_PRBS_PARALLEL);

  assign prbs_unrolled7_selected  = prbs_unrolled_selected && (prbs_sel_reg == PRBS7);
  assign prbs_unrolled9_selected  = prbs_unrolled_selected && (prbs_sel_reg == PRBS9);
  assign prbs_unrolled11_selected = prbs_unrolled_selected && (prbs_sel_reg == PRBS11);
  assign prbs_unrolled15_selected = prbs_unrolled_selected && (prbs_sel_reg == PRBS15);
  assign prbs_unrolled23_selected = prbs_unrolled_selected && (prbs_sel_reg == PRBS23);
  assign prbs_unrolled31_selected = prbs_unrolled_selected && (prbs_sel_reg == PRBS31);

  assign prbs_parallel7_selected  = prbs_parallel_selected && (prbs_sel_reg == PRBS7);
  assign prbs_parallel9_selected  = prbs_parallel_selected && (prbs_sel_reg == PRBS9);
  assign prbs_parallel11_selected = prbs_parallel_selected && (prbs_sel_reg == PRBS11);
  assign prbs_parallel15_selected = prbs_parallel_selected && (prbs_sel_reg == PRBS15);
  assign prbs_parallel23_selected = prbs_parallel_selected && (prbs_sel_reg == PRBS23);
  assign prbs_parallel31_selected = prbs_parallel_selected && (prbs_sel_reg == PRBS31);

  assign prbs_unrolled7_if.ready   = source.ready && prbs_unrolled7_selected;
  assign prbs_unrolled9_if.ready   = source.ready && prbs_unrolled9_selected;
  assign prbs_unrolled11_if.ready  = source.ready && prbs_unrolled11_selected;
  assign prbs_unrolled15_if.ready  = source.ready && prbs_unrolled15_selected;
  assign prbs_unrolled23_if.ready  = source.ready && prbs_unrolled23_selected;
  assign prbs_unrolled31_if.ready  = source.ready && prbs_unrolled31_selected;
  assign prbs_parallel7_if.ready   = source.ready && prbs_parallel7_selected;
  assign prbs_parallel9_if.ready   = source.ready && prbs_parallel9_selected;
  assign prbs_parallel11_if.ready  = source.ready && prbs_parallel11_selected;
  assign prbs_parallel15_if.ready  = source.ready && prbs_parallel15_selected;
  assign prbs_parallel23_if.ready  = source.ready && prbs_parallel23_selected;
  assign prbs_parallel31_if.ready  = source.ready && prbs_parallel31_selected;

  rv_prbs_unrolled #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS7)
  ) u_prbs_unrolled7 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (prbs_unrolled7_selected),
    .seed     (cfg.param0[30:0]),
    .seed_load(1'b0),
    .source   (prbs_unrolled7_if)
  );

  rv_prbs_unrolled #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS9)
  ) u_prbs_unrolled9 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (prbs_unrolled9_selected),
    .seed     (cfg.param0[30:0]),
    .seed_load(1'b0),
    .source   (prbs_unrolled9_if)
  );

  rv_prbs_unrolled #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS11)
  ) u_prbs_unrolled11 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (prbs_unrolled11_selected),
    .seed     (cfg.param0[30:0]),
    .seed_load(1'b0),
    .source   (prbs_unrolled11_if)
  );

  rv_prbs_unrolled #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS15)
  ) u_prbs_unrolled15 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (prbs_unrolled15_selected),
    .seed     (cfg.param0[30:0]),
    .seed_load(1'b0),
    .source   (prbs_unrolled15_if)
  );

  rv_prbs_unrolled #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS23)
  ) u_prbs_unrolled23 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (prbs_unrolled23_selected),
    .seed     (cfg.param0[30:0]),
    .seed_load(1'b0),
    .source   (prbs_unrolled23_if)
  );

  rv_prbs_unrolled #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS31)
  ) u_prbs_unrolled31 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (prbs_unrolled31_selected),
    .seed     (cfg.param0[30:0]),
    .seed_load(1'b0),
    .source   (prbs_unrolled31_if)
  );

  rv_prbs_parallel #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS7)
  ) u_prbs_parallel7 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (prbs_parallel7_selected),
    .seed     (cfg.param0[30:0]),
    .seed_load(1'b0),
    .source   (prbs_parallel7_if)
  );

  rv_prbs_parallel #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS9)
  ) u_prbs_parallel9 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (prbs_parallel9_selected),
    .seed     (cfg.param0[30:0]),
    .seed_load(1'b0),
    .source   (prbs_parallel9_if)
  );

  rv_prbs_parallel #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS11)
  ) u_prbs_parallel11 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (prbs_parallel11_selected),
    .seed     (cfg.param0[30:0]),
    .seed_load(1'b0),
    .source   (prbs_parallel11_if)
  );

  rv_prbs_parallel #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS15)
  ) u_prbs_parallel15 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (prbs_parallel15_selected),
    .seed     (cfg.param0[30:0]),
    .seed_load(1'b0),
    .source   (prbs_parallel15_if)
  );

  rv_prbs_parallel #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS23)
  ) u_prbs_parallel23 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (prbs_parallel23_selected),
    .seed     (cfg.param0[30:0]),
    .seed_load(1'b0),
    .source   (prbs_parallel23_if)
  );

  rv_prbs_parallel #(
    .DATA_WIDTH(DATA_WIDTH),
    .PRBS_SEL  (PRBS31)
  ) u_prbs_parallel31 (
    .clk      (clk),
    .rst      (rst),
    .clk_en   (prbs_parallel31_selected),
    .seed     (cfg.param0[30:0]),
    .seed_load(1'b0),
    .source   (prbs_parallel31_if)
  );

  always_comb begin
    selected_prbs_valid = 1'b0;
    selected_prbs_data = '0;

    case (cfg_reg.kind)
      PATTERN_PRBS_UNROLLED: begin
        case (prbs_sel_reg)
          PRBS7: begin
            selected_prbs_valid = prbs_unrolled7_if.valid;
            selected_prbs_data = prbs_unrolled7_if.data;
          end
          PRBS9: begin
            selected_prbs_valid = prbs_unrolled9_if.valid;
            selected_prbs_data = prbs_unrolled9_if.data;
          end
          PRBS11: begin
            selected_prbs_valid = prbs_unrolled11_if.valid;
            selected_prbs_data = prbs_unrolled11_if.data;
          end
          PRBS15: begin
            selected_prbs_valid = prbs_unrolled15_if.valid;
            selected_prbs_data = prbs_unrolled15_if.data;
          end
          PRBS23: begin
            selected_prbs_valid = prbs_unrolled23_if.valid;
            selected_prbs_data = prbs_unrolled23_if.data;
          end
          default: begin
            selected_prbs_valid = prbs_unrolled31_if.valid;
            selected_prbs_data = prbs_unrolled31_if.data;
          end
        endcase
      end
      PATTERN_PRBS_PARALLEL: begin
        case (prbs_sel_reg)
          PRBS7: begin
            selected_prbs_valid = prbs_parallel7_if.valid;
            selected_prbs_data = prbs_parallel7_if.data;
          end
          PRBS9: begin
            selected_prbs_valid = prbs_parallel9_if.valid;
            selected_prbs_data = prbs_parallel9_if.data;
          end
          PRBS11: begin
            selected_prbs_valid = prbs_parallel11_if.valid;
            selected_prbs_data = prbs_parallel11_if.data;
          end
          PRBS15: begin
            selected_prbs_valid = prbs_parallel15_if.valid;
            selected_prbs_data = prbs_parallel15_if.data;
          end
          PRBS23: begin
            selected_prbs_valid = prbs_parallel23_if.valid;
            selected_prbs_data = prbs_parallel23_if.data;
          end
          default: begin
            selected_prbs_valid = prbs_parallel31_if.valid;
            selected_prbs_data = prbs_parallel31_if.data;
          end
        endcase
      end
      default: begin
        selected_prbs_valid = 1'b0;
        selected_prbs_data = '0;
      end
    endcase
  end

  assign source.valid = local_selected ? local_valid_reg : selected_prbs_valid;
  assign source.data  = local_selected ? local_data_reg : selected_prbs_data;
  assign source.last  = 1'b0;
  assign source.id    = tid_reg;
  assign source.user  = '0;

  always_ff @(posedge clk) begin
    if (rst) begin
      cfg_reg         <= cfg;
      tid_reg         <= tid;
      local_state_reg <= init_state(cfg);
      local_data_reg  <= output_data_from_state(cfg, init_state(cfg));
      local_valid_reg <= 1'b0;
    end else if (local_selected) begin
      local_valid_reg <= 1'b1;

      if (local_transfer) begin
        local_state_reg <= local_next_state;
        local_data_reg  <= local_next_data;
      end else begin
        local_data_reg <= local_current_data;
      end
    end else begin
      local_valid_reg <= 1'b0;
    end
  end

  property p_tid_stable;
    @(posedge clk)
    disable iff (rst)
    $stable(tid);
  endproperty

  assert property (p_tid_stable)
    else $error("rv_pattern_gen: tid changed without reset");

endmodule
