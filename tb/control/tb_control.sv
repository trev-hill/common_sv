`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/control/tb_control.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Procedural self-checking testbench for reg_if control-path primitives.
// Flow Diagram:
//   bank_bus -> u_bank
//   slice_up_bus -> u_slice -> slice_down_bus -> u_slice_bank
//   decoder_up_bus -> u_decoder -> decoder_down_bus[0/1] -> u_decoder_bank0/1
//   mux_up_bus[0/1] -> u_mux -> mux_down_bus -> u_mux_bank
//   demux_up_bus -> u_demux -> demux_down_bus[0/1] -> u_demux_bank0/1
// Key Behavior:
//   - Procedural self-checking testbench for common_sv verification coverage.
//   - u_decoder (reg_decoder) : Decodes address bits into downstream reg_if selection
//   - u_slice (reg_slice) : Adds a one-deep request/response pipeline stage on reg_if
// Submodules  :
//   - u_decoder (reg_decoder) : Decodes address bits into downstream reg_if selection
//   - u_demux (reg_demux) : Routes one reg_if request path to the selected downstream branch
//   - u_slice (reg_slice) : Adds a one-deep request/response pipeline stage on reg_if
//   - u_bank (reg_bank) : Implements a simple ready/valid register bank endpoint
//   - u_slice_bank (reg_bank) : Implements a simple ready/valid register bank endpoint
//   - u_decoder_bank0 (reg_bank) : Implements a simple ready/valid register bank endpoint
//   - u_decoder_bank1 (reg_bank) : Implements a simple ready/valid register bank endpoint
//   - u_mux_bank (reg_bank) : Implements a simple ready/valid register bank endpoint
//   - u_demux_bank0 (reg_bank) : Implements a simple ready/valid register bank endpoint
//   - u_demux_bank1 (reg_bank) : Implements a simple ready/valid register bank endpoint
//   - u_mux (reg_mux) : Selects one reg_if master path to the shared downstream target
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_control;

  localparam int DATA_WIDTH = 32;
  localparam int ADDR_WIDTH = 4;
  localparam int BYTE_COUNT = DATA_WIDTH / 8;

  logic clk;
  logic rst;
  int test_count;

  `TB_REPORTING("tb_control", "u_bank, u_slice, u_decoder, u_mux, u_demux, u_slice_bank, u_decoder_bank0, u_decoder_bank1, u_mux_bank, u_demux_bank0, u_demux_bank1")

  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) bank_bus();

  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) slice_up_bus();
  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) slice_down_bus();

  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) decoder_up_bus();
  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) decoder_down_bus[2]();

  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) mux_up_bus[2]();
  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) mux_down_bus();

  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) demux_up_bus();
  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) demux_down_bus[2]();

  logic [0:0] mux_select;
  logic [0:0] demux_select;

  reg_bank #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_REGS  (8),
    .ADDR_WIDTH(ADDR_WIDTH)
  ) u_bank (
    .clk    (clk),
    .rst   (rst),
    .reg_bus(bank_bus)
  );

  reg_slice #(
    .ADDR_WIDTH(ADDR_WIDTH),
    .DATA_WIDTH(DATA_WIDTH)
  ) u_slice (
    .clk       (clk),
    .rst      (rst),
    .upstream  (slice_up_bus),
    .downstream(slice_down_bus)
  );

  reg_bank #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_REGS  (8),
    .ADDR_WIDTH(ADDR_WIDTH)
  ) u_slice_bank (
    .clk    (clk),
    .rst   (rst),
    .reg_bus(slice_down_bus)
  );

  reg_decoder #(
    .ADDR_WIDTH(ADDR_WIDTH),
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_OUTPUTS(2),
    .SEL_ADDR_WIDTH(1)
  ) u_decoder (
    .clk       (clk),
    .rst      (rst),
    .upstream  (decoder_up_bus),
    .downstream(decoder_down_bus)
  );

  reg_bank #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_REGS  (8),
    .ADDR_WIDTH(ADDR_WIDTH)
  ) u_decoder_bank0 (
    .clk    (clk),
    .rst   (rst),
    .reg_bus(decoder_down_bus[0])
  );

  reg_bank #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_REGS  (8),
    .ADDR_WIDTH(ADDR_WIDTH)
  ) u_decoder_bank1 (
    .clk    (clk),
    .rst   (rst),
    .reg_bus(decoder_down_bus[1])
  );

  reg_mux #(
    .ADDR_WIDTH(ADDR_WIDTH),
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_INPUTS(2)
  ) u_mux (
    .clk       (clk),
    .rst      (rst),
    .select    (mux_select),
    .upstreams (mux_up_bus),
    .downstream(mux_down_bus)
  );

  reg_bank #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_REGS  (8),
    .ADDR_WIDTH(ADDR_WIDTH)
  ) u_mux_bank (
    .clk    (clk),
    .rst   (rst),
    .reg_bus(mux_down_bus)
  );

  reg_demux #(
    .ADDR_WIDTH (ADDR_WIDTH),
    .DATA_WIDTH (DATA_WIDTH),
    .NUM_OUTPUTS(2)
  ) u_demux (
    .clk       (clk),
    .rst      (rst),
    .select    (demux_select),
    .upstream  (demux_up_bus),
    .downstreams(demux_down_bus)
  );

  reg_bank #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_REGS  (8),
    .ADDR_WIDTH(ADDR_WIDTH)
  ) u_demux_bank0 (
    .clk    (clk),
    .rst   (rst),
    .reg_bus(demux_down_bus[0])
  );

  reg_bank #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_REGS  (8),
    .ADDR_WIDTH(ADDR_WIDTH)
  ) u_demux_bank1 (
    .clk    (clk),
    .rst   (rst),
    .reg_bus(demux_down_bus[1])
  );

  always #5 clk = ~clk;

  clocking cb @(posedge clk);
    default input #1step output #1step;
  endclocking

  task automatic init_master(
    ref logic                  req_valid,
    ref logic                  req_write,
    ref logic [ADDR_WIDTH-1:0] req_addr,
    ref logic [DATA_WIDTH-1:0] req_wdata,
    ref logic [BYTE_COUNT-1:0] req_wstrb,
    ref logic                  rsp_ready
  );
    begin
      req_valid = 1'b0;
      req_write = 1'b0;
      req_addr  = '0;
      req_wdata = '0;
      req_wstrb = '0;
      rsp_ready = 1'b0;
    end
  endtask

  task automatic apply_reset();
    begin
      clk = 1'b0;
      rst = 1'b1;
      mux_select = '0;
      demux_select = '0;
      init_master(bank_bus.req_valid, bank_bus.req_write, bank_bus.req_addr, bank_bus.req_wdata, bank_bus.req_wstrb, bank_bus.rsp_ready);
      init_master(slice_up_bus.req_valid, slice_up_bus.req_write, slice_up_bus.req_addr, slice_up_bus.req_wdata, slice_up_bus.req_wstrb, slice_up_bus.rsp_ready);
      init_master(decoder_up_bus.req_valid, decoder_up_bus.req_write, decoder_up_bus.req_addr, decoder_up_bus.req_wdata, decoder_up_bus.req_wstrb, decoder_up_bus.rsp_ready);
      init_master(mux_up_bus[0].req_valid, mux_up_bus[0].req_write, mux_up_bus[0].req_addr, mux_up_bus[0].req_wdata, mux_up_bus[0].req_wstrb, mux_up_bus[0].rsp_ready);
      init_master(mux_up_bus[1].req_valid, mux_up_bus[1].req_write, mux_up_bus[1].req_addr, mux_up_bus[1].req_wdata, mux_up_bus[1].req_wstrb, mux_up_bus[1].rsp_ready);
      init_master(demux_up_bus.req_valid, demux_up_bus.req_write, demux_up_bus.req_addr, demux_up_bus.req_wdata, demux_up_bus.req_wstrb, demux_up_bus.rsp_ready);
      repeat (5) @(posedge clk);
      rst = 1'b0;
      @(posedge clk);
    end
  endtask

  task automatic reg_write(
    ref logic                  req_valid,
    ref logic                  req_write,
    ref logic [ADDR_WIDTH-1:0] req_addr,
    ref logic [DATA_WIDTH-1:0] req_wdata,
    ref logic [BYTE_COUNT-1:0] req_wstrb,
    ref logic                  req_ready,
    ref logic                  rsp_valid,
    ref logic                  rsp_ready,
    ref logic [DATA_WIDTH-1:0] rsp_rdata,
    ref logic                  rsp_error,
    input logic [ADDR_WIDTH-1:0] addr,
    input logic [DATA_WIDTH-1:0] data,
    input logic [BYTE_COUNT-1:0] wstrb,
    input logic                  expect_error
  );
    begin
      req_addr  = addr;
      req_wdata = data;
      req_wstrb = wstrb;
      req_write = 1'b1;
      req_valid = 1'b1;
      rsp_ready = 1'b1;

      do begin
        @(posedge clk);
      end while (!(req_valid && req_ready));

      #1step;
      req_valid = 1'b0;
      req_write = 1'b0;
      req_wstrb = '0;

      while (!rsp_valid) begin
        @(posedge clk);
        #1step;
      end

              `TB_CHECK(rsp_error == expect_error, $sformatf("tb_control: write rsp_error mismatch"));
              `TB_CHECK(rsp_rdata == '0, $sformatf("tb_control: write response data must be zero"));

      @(posedge clk);
      #1step;
      rsp_ready = 1'b0;
    end
  endtask

  task automatic reg_read(
    ref logic                  req_valid,
    ref logic                  req_write,
    ref logic [ADDR_WIDTH-1:0] req_addr,
    ref logic [DATA_WIDTH-1:0] req_wdata,
    ref logic [BYTE_COUNT-1:0] req_wstrb,
    ref logic                  req_ready,
    ref logic                  rsp_valid,
    ref logic                  rsp_ready,
    ref logic [DATA_WIDTH-1:0] rsp_rdata,
    ref logic                  rsp_error,
    input logic [ADDR_WIDTH-1:0] addr,
    input logic [DATA_WIDTH-1:0] expected_data,
    input logic                  expect_error
  );
    begin
      req_addr  = addr;
      req_wdata = '0;
      req_wstrb = '0;
      req_write = 1'b0;
      req_valid = 1'b1;
      rsp_ready = 1'b1;

      do begin
        @(posedge clk);
      end while (!(req_valid && req_ready));

      #1step;
      req_valid = 1'b0;

      while (!rsp_valid) begin
        @(posedge clk);
        #1step;
      end

              `TB_CHECK(rsp_error == expect_error, $sformatf("tb_control: read rsp_error mismatch"));
              `TB_CHECK(rsp_rdata == expected_data, $sformatf("tb_control: read data mismatch got=%h exp=%h", rsp_rdata, expected_data));

      @(posedge clk);
      #1step;
      rsp_ready = 1'b0;
    end
  endtask

  task automatic test_reg_bank();
    begin
      $display("%0t tb_control reg_bank", $time);
      reg_write(bank_bus.req_valid, bank_bus.req_write, bank_bus.req_addr, bank_bus.req_wdata, bank_bus.req_wstrb, bank_bus.req_ready, bank_bus.rsp_valid, bank_bus.rsp_ready, bank_bus.rsp_rdata, bank_bus.rsp_error, 4'd0, 32'h1234_5678, 4'hF, 1'b0);
      reg_read(bank_bus.req_valid, bank_bus.req_write, bank_bus.req_addr, bank_bus.req_wdata, bank_bus.req_wstrb, bank_bus.req_ready, bank_bus.rsp_valid, bank_bus.rsp_ready, bank_bus.rsp_rdata, bank_bus.rsp_error, 4'd0, 32'h1234_5678, 1'b0);
      reg_write(bank_bus.req_valid, bank_bus.req_write, bank_bus.req_addr, bank_bus.req_wdata, bank_bus.req_wstrb, bank_bus.req_ready, bank_bus.rsp_valid, bank_bus.rsp_ready, bank_bus.rsp_rdata, bank_bus.rsp_error, 4'd1, 32'hAABB_CCDD, 4'hF, 1'b0);
      reg_write(bank_bus.req_valid, bank_bus.req_write, bank_bus.req_addr, bank_bus.req_wdata, bank_bus.req_wstrb, bank_bus.req_ready, bank_bus.rsp_valid, bank_bus.rsp_ready, bank_bus.rsp_rdata, bank_bus.rsp_error, 4'd1, 32'h1122_3344, 4'b0101, 1'b0);
      reg_read(bank_bus.req_valid, bank_bus.req_write, bank_bus.req_addr, bank_bus.req_wdata, bank_bus.req_wstrb, bank_bus.req_ready, bank_bus.rsp_valid, bank_bus.rsp_ready, bank_bus.rsp_rdata, bank_bus.rsp_error, 4'd1, 32'hAA22_CC44, 1'b0);
      reg_read(bank_bus.req_valid, bank_bus.req_write, bank_bus.req_addr, bank_bus.req_wdata, bank_bus.req_wstrb, bank_bus.req_ready, bank_bus.rsp_valid, bank_bus.rsp_ready, bank_bus.rsp_rdata, bank_bus.rsp_error, 4'd8, '0, 1'b1);
      reg_write(bank_bus.req_valid, bank_bus.req_write, bank_bus.req_addr, bank_bus.req_wdata, bank_bus.req_wstrb, bank_bus.req_ready, bank_bus.rsp_valid, bank_bus.rsp_ready, bank_bus.rsp_rdata, bank_bus.rsp_error, 4'd8, 32'hDEAD_BEEF, 4'hF, 1'b1);
      reg_read(bank_bus.req_valid, bank_bus.req_write, bank_bus.req_addr, bank_bus.req_wdata, bank_bus.req_wstrb, bank_bus.req_ready, bank_bus.rsp_valid, bank_bus.rsp_ready, bank_bus.rsp_rdata, bank_bus.rsp_error, 4'd1, 32'hAA22_CC44, 1'b0);
      test_count++;
    end
  endtask

  task automatic test_reg_decoder();
    begin
      $display("%0t tb_control reg_decoder", $time);
      reg_write(decoder_up_bus.req_valid, decoder_up_bus.req_write, decoder_up_bus.req_addr, decoder_up_bus.req_wdata, decoder_up_bus.req_wstrb, decoder_up_bus.req_ready, decoder_up_bus.rsp_valid, decoder_up_bus.rsp_ready, decoder_up_bus.rsp_rdata, decoder_up_bus.rsp_error, 4'b0001, 32'hAAAA_0001, 4'hF, 1'b0);
      reg_write(decoder_up_bus.req_valid, decoder_up_bus.req_write, decoder_up_bus.req_addr, decoder_up_bus.req_wdata, decoder_up_bus.req_wstrb, decoder_up_bus.req_ready, decoder_up_bus.rsp_valid, decoder_up_bus.rsp_ready, decoder_up_bus.rsp_rdata, decoder_up_bus.rsp_error, 4'b1001, 32'hBBBB_0002, 4'hF, 1'b0);
      reg_read(decoder_up_bus.req_valid, decoder_up_bus.req_write, decoder_up_bus.req_addr, decoder_up_bus.req_wdata, decoder_up_bus.req_wstrb, decoder_up_bus.req_ready, decoder_up_bus.rsp_valid, decoder_up_bus.rsp_ready, decoder_up_bus.rsp_rdata, decoder_up_bus.rsp_error, 4'b0001, 32'hAAAA_0001, 1'b0);
      reg_read(decoder_up_bus.req_valid, decoder_up_bus.req_write, decoder_up_bus.req_addr, decoder_up_bus.req_wdata, decoder_up_bus.req_wstrb, decoder_up_bus.req_ready, decoder_up_bus.rsp_valid, decoder_up_bus.rsp_ready, decoder_up_bus.rsp_rdata, decoder_up_bus.rsp_error, 4'b1001, 32'hBBBB_0002, 1'b0);
              `TB_CHECK(!decoder_down_bus[1].req_valid, $sformatf("tb_control: decoder non-selected downstream saw req_valid"));
      test_count++;
    end
  endtask

  task automatic test_reg_slice();
    begin
      $display("%0t tb_control reg_slice", $time);
      reg_write(slice_up_bus.req_valid, slice_up_bus.req_write, slice_up_bus.req_addr, slice_up_bus.req_wdata, slice_up_bus.req_wstrb, slice_up_bus.req_ready, slice_up_bus.rsp_valid, slice_up_bus.rsp_ready, slice_up_bus.rsp_rdata, slice_up_bus.rsp_error, 4'd2, 32'hCAFE_0001, 4'hF, 1'b0);
      reg_read(slice_up_bus.req_valid, slice_up_bus.req_write, slice_up_bus.req_addr, slice_up_bus.req_wdata, slice_up_bus.req_wstrb, slice_up_bus.req_ready, slice_up_bus.rsp_valid, slice_up_bus.rsp_ready, slice_up_bus.rsp_rdata, slice_up_bus.rsp_error, 4'd2, 32'hCAFE_0001, 1'b0);
      reg_write(slice_up_bus.req_valid, slice_up_bus.req_write, slice_up_bus.req_addr, slice_up_bus.req_wdata, slice_up_bus.req_wstrb, slice_up_bus.req_ready, slice_up_bus.rsp_valid, slice_up_bus.rsp_ready, slice_up_bus.rsp_rdata, slice_up_bus.rsp_error, 4'd3, 32'hCAFE_0002, 4'hF, 1'b0);
      reg_read(slice_up_bus.req_valid, slice_up_bus.req_write, slice_up_bus.req_addr, slice_up_bus.req_wdata, slice_up_bus.req_wstrb, slice_up_bus.req_ready, slice_up_bus.rsp_valid, slice_up_bus.rsp_ready, slice_up_bus.rsp_rdata, slice_up_bus.rsp_error, 4'd3, 32'hCAFE_0002, 1'b0);

      slice_up_bus.req_addr  = 4'd4;
      slice_up_bus.req_wdata = 32'hCAFE_0003;
      slice_up_bus.req_wstrb = 4'hF;
      slice_up_bus.req_write = 1'b1;
      slice_up_bus.req_valid = 1'b1;
      slice_up_bus.rsp_ready = 1'b0;
      do begin
        @(posedge clk);
      end while (!(slice_up_bus.req_valid && slice_up_bus.req_ready));
      #1step;
      slice_up_bus.req_valid = 1'b0;
      slice_up_bus.req_write = 1'b0;
      slice_up_bus.req_wstrb = '0;
      while (!slice_up_bus.rsp_valid) begin
        @(posedge clk);
        #1step;
      end
              `TB_CHECK(slice_up_bus.rsp_rdata == '0, $sformatf("tb_control: slice write response data must be zero"));
      repeat (3) begin
        @(cb);
                  `TB_CHECK(slice_up_bus.rsp_valid, $sformatf("tb_control: slice response did not hold while rsp_ready low"));
      end
      slice_up_bus.rsp_ready = 1'b1;
      @(posedge clk);
      #1step;
      slice_up_bus.rsp_ready = 1'b0;
      reg_read(slice_up_bus.req_valid, slice_up_bus.req_write, slice_up_bus.req_addr, slice_up_bus.req_wdata, slice_up_bus.req_wstrb, slice_up_bus.req_ready, slice_up_bus.rsp_valid, slice_up_bus.rsp_ready, slice_up_bus.rsp_rdata, slice_up_bus.rsp_error, 4'd4, 32'hCAFE_0003, 1'b0);
      test_count++;
    end
  endtask

  task automatic test_reg_mux();
    begin
      $display("%0t tb_control reg_mux", $time);
      mux_select = 1'b0;
      reg_write(mux_up_bus[0].req_valid, mux_up_bus[0].req_write, mux_up_bus[0].req_addr, mux_up_bus[0].req_wdata, mux_up_bus[0].req_wstrb, mux_up_bus[0].req_ready, mux_up_bus[0].rsp_valid, mux_up_bus[0].rsp_ready, mux_up_bus[0].rsp_rdata, mux_up_bus[0].rsp_error, 4'd1, 32'h1111_0001, 4'hF, 1'b0);
      reg_read(mux_up_bus[0].req_valid, mux_up_bus[0].req_write, mux_up_bus[0].req_addr, mux_up_bus[0].req_wdata, mux_up_bus[0].req_wstrb, mux_up_bus[0].req_ready, mux_up_bus[0].rsp_valid, mux_up_bus[0].rsp_ready, mux_up_bus[0].rsp_rdata, mux_up_bus[0].rsp_error, 4'd1, 32'h1111_0001, 1'b0);
              `TB_CHECK(!mux_up_bus[1].req_ready, $sformatf("tb_control: non-selected mux upstream should not see req_ready"));
              `TB_CHECK(!mux_up_bus[1].rsp_valid, $sformatf("tb_control: non-selected mux upstream should not see rsp_valid"));

      mux_select = 1'b1;
      reg_write(mux_up_bus[1].req_valid, mux_up_bus[1].req_write, mux_up_bus[1].req_addr, mux_up_bus[1].req_wdata, mux_up_bus[1].req_wstrb, mux_up_bus[1].req_ready, mux_up_bus[1].rsp_valid, mux_up_bus[1].rsp_ready, mux_up_bus[1].rsp_rdata, mux_up_bus[1].rsp_error, 4'd2, 32'h2222_0002, 4'hF, 1'b0);
      reg_read(mux_up_bus[1].req_valid, mux_up_bus[1].req_write, mux_up_bus[1].req_addr, mux_up_bus[1].req_wdata, mux_up_bus[1].req_wstrb, mux_up_bus[1].req_ready, mux_up_bus[1].rsp_valid, mux_up_bus[1].rsp_ready, mux_up_bus[1].rsp_rdata, mux_up_bus[1].rsp_error, 4'd2, 32'h2222_0002, 1'b0);
              `TB_CHECK(!mux_up_bus[0].req_ready, $sformatf("tb_control: deselected mux upstream leaked req_ready"));
      test_count++;
    end
  endtask

  task automatic test_reg_demux();
    begin
      $display("%0t tb_control reg_demux", $time);
      demux_select = 1'b0;
      reg_write(demux_up_bus.req_valid, demux_up_bus.req_write, demux_up_bus.req_addr, demux_up_bus.req_wdata, demux_up_bus.req_wstrb, demux_up_bus.req_ready, demux_up_bus.rsp_valid, demux_up_bus.rsp_ready, demux_up_bus.rsp_rdata, demux_up_bus.rsp_error, 4'd1, 32'h3333_0001, 4'hF, 1'b0);
      reg_read(demux_up_bus.req_valid, demux_up_bus.req_write, demux_up_bus.req_addr, demux_up_bus.req_wdata, demux_up_bus.req_wstrb, demux_up_bus.req_ready, demux_up_bus.rsp_valid, demux_up_bus.rsp_ready, demux_up_bus.rsp_rdata, demux_up_bus.rsp_error, 4'd1, 32'h3333_0001, 1'b0);
              `TB_CHECK(!demux_down_bus[1].req_valid, $sformatf("tb_control: demux non-selected downstream saw req_valid"));

      demux_select = 1'b1;
      reg_write(demux_up_bus.req_valid, demux_up_bus.req_write, demux_up_bus.req_addr, demux_up_bus.req_wdata, demux_up_bus.req_wstrb, demux_up_bus.req_ready, demux_up_bus.rsp_valid, demux_up_bus.rsp_ready, demux_up_bus.rsp_rdata, demux_up_bus.rsp_error, 4'd2, 32'h4444_0002, 4'hF, 1'b0);
      reg_read(demux_up_bus.req_valid, demux_up_bus.req_write, demux_up_bus.req_addr, demux_up_bus.req_wdata, demux_up_bus.req_wstrb, demux_up_bus.req_ready, demux_up_bus.rsp_valid, demux_up_bus.rsp_ready, demux_up_bus.rsp_rdata, demux_up_bus.rsp_error, 4'd2, 32'h4444_0002, 1'b0);
              `TB_CHECK(!demux_down_bus[0].req_valid, $sformatf("tb_control: demux non-selected downstream leaked req_valid"));
      test_count++;
    end
  endtask

  initial begin : test_main
    test_count = 0;
    apply_reset();
    test_reg_bank();
    test_reg_decoder();
    test_reg_slice();
    test_reg_mux();
    test_reg_demux();
    $display("%0t tb_control completed successfully (%0d tests)", $time, test_count);
    tb_finish();
  end

endmodule
