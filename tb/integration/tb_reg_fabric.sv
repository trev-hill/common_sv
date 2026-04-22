`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/integration/tb_reg_fabric.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Integration testbench for a composed reg_if mux, slice, demux, decoder, and banks.
// Flow Diagram:
//   master_bus[0/1] -> u_mux -> u_slice -> u_demux
//   u_demux[0] -> u_bank_branch0
//   u_demux[1] -> u_decoder -> {u_bank_dec0,u_bank_dec1}
// Key Behavior:
//   - 2x master -> reg_mux -> reg_slice -> reg_demux
//   - u_decoder (reg_decoder) : Decodes address bits into downstream reg_if selection
//   - u_slice (reg_slice) : Adds a one-deep request/response pipeline stage on reg_if
// Submodules  :
//   - u_decoder (reg_decoder) : Decodes address bits into downstream reg_if selection
//   - u_demux (reg_demux) : Routes one reg_if request path to the selected downstream branch
//   - u_slice (reg_slice) : Adds a one-deep request/response pipeline stage on reg_if
//   - u_bank_branch0 (reg_bank) : Implements a simple ready/valid register bank endpoint
//   - u_bank_dec0 (reg_bank) : Implements a simple ready/valid register bank endpoint
//   - u_bank_dec1 (reg_bank) : Implements a simple ready/valid register bank endpoint
//   - u_mux (reg_mux) : Selects one reg_if master path to the shared downstream target
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_reg_fabric;

  localparam int ADDR_WIDTH = 4;
  localparam int DATA_WIDTH = 32;
  localparam int BYTE_COUNT = DATA_WIDTH / 8;

  logic clk;
  logic rst;
  logic [0:0] master_select;
  logic [0:0] branch_select;
  int completed_ops;

  `TB_REPORTING("tb_reg_fabric", "u_mux, u_slice, u_demux, u_decoder, u_bank_branch0, u_bank_dec0, u_bank_dec1")

  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) masters[2]();
  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) mux_to_slice();
  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) slice_to_demux();
  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) demux_out[2]();
  reg_if #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) decoder_out[2]();

  reg_mux #(
    .ADDR_WIDTH(ADDR_WIDTH),
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_INPUTS(2)
  ) u_mux (
    .clk       (clk),
    .rst       (rst),
    .select    (master_select),
    .upstreams (masters),
    .downstream(mux_to_slice)
  );

  reg_slice #(
    .ADDR_WIDTH(ADDR_WIDTH),
    .DATA_WIDTH(DATA_WIDTH)
  ) u_slice (
    .clk       (clk),
    .rst       (rst),
    .upstream  (mux_to_slice),
    .downstream(slice_to_demux)
  );

  reg_demux #(
    .ADDR_WIDTH (ADDR_WIDTH),
    .DATA_WIDTH (DATA_WIDTH),
    .NUM_OUTPUTS(2)
  ) u_demux (
    .clk        (clk),
    .rst        (rst),
    .select     (branch_select),
    .upstream   (slice_to_demux),
    .downstreams(demux_out)
  );

  reg_bank #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_REGS  (8),
    .ADDR_WIDTH(ADDR_WIDTH)
  ) u_bank_branch0 (
    .clk    (clk),
    .rst    (rst),
    .reg_bus(demux_out[0])
  );

  reg_decoder #(
    .ADDR_WIDTH    (ADDR_WIDTH),
    .DATA_WIDTH    (DATA_WIDTH),
    .NUM_OUTPUTS   (2),
    .SEL_ADDR_WIDTH(1)
  ) u_decoder (
    .clk       (clk),
    .rst       (rst),
    .upstream  (demux_out[1]),
    .downstream(decoder_out)
  );

  reg_bank #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_REGS  (8),
    .ADDR_WIDTH(ADDR_WIDTH-1)
  ) u_bank_dec0 (
    .clk    (clk),
    .rst    (rst),
    .reg_bus(decoder_out[0])
  );

  reg_bank #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_REGS  (8),
    .ADDR_WIDTH(ADDR_WIDTH-1)
  ) u_bank_dec1 (
    .clk    (clk),
    .rst    (rst),
    .reg_bus(decoder_out[1])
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
      req_addr = '0;
      req_wdata = '0;
      req_wstrb = '0;
      rsp_ready = 1'b0;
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
    input logic [DATA_WIDTH-1:0] data
  );
    begin
      req_valid = 1'b1;
      req_write = 1'b1;
      req_addr = addr;
      req_wdata = data;
      req_wstrb = '1;
      rsp_ready = 1'b1;

      do begin
        @(posedge clk);
      end while (!(req_valid && req_ready));

      req_valid = 1'b0;
      req_write = 1'b0;
      req_wstrb = '0;

      do begin
        @(cb);
      end while (!rsp_valid);

              `TB_CHECK(!rsp_error, $sformatf("tb_reg_fabric: unexpected write rsp_error"));
              `TB_CHECK(rsp_rdata == '0, $sformatf("tb_reg_fabric: write response data must be zero"));

      @(posedge clk);
      rsp_ready = 1'b0;
      completed_ops++;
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
    input logic [DATA_WIDTH-1:0] expected_data
  );
    begin
      req_valid = 1'b1;
      req_write = 1'b0;
      req_addr = addr;
      req_wdata = '0;
      req_wstrb = '0;
      rsp_ready = 1'b1;

      do begin
        @(posedge clk);
      end while (!(req_valid && req_ready));

      req_valid = 1'b0;

      do begin
        @(cb);
      end while (!rsp_valid);

              `TB_CHECK(!rsp_error, $sformatf("tb_reg_fabric: unexpected read rsp_error"));
              `TB_CHECK(rsp_rdata == expected_data, $sformatf("tb_reg_fabric: read mismatch got=%h exp=%h", rsp_rdata, expected_data));

      @(posedge clk);
      rsp_ready = 1'b0;
      completed_ops++;
    end
  endtask

  task automatic apply_reset;
    begin
      clk = 1'b0;
      rst = 1'b1;
      master_select = 1'b0;
      branch_select = 1'b0;
      completed_ops = 0;
      init_master(masters[0].req_valid, masters[0].req_write, masters[0].req_addr,
                  masters[0].req_wdata, masters[0].req_wstrb, masters[0].rsp_ready);
      init_master(masters[1].req_valid, masters[1].req_write, masters[1].req_addr,
                  masters[1].req_wdata, masters[1].req_wstrb, masters[1].rsp_ready);
      repeat (6) @(posedge clk);
      rst = 1'b0;
      @(cb);
    end
  endtask

  task automatic test_master_and_branch0;
    begin
      $display("%0t tb_reg_fabric branch0 via master0", $time);
      master_select = 1'b0;
      branch_select = 1'b0;

      reg_write(masters[0].req_valid, masters[0].req_write, masters[0].req_addr,
                masters[0].req_wdata, masters[0].req_wstrb, masters[0].req_ready,
                masters[0].rsp_valid, masters[0].rsp_ready, masters[0].rsp_rdata,
                masters[0].rsp_error, 4'd2, 32'h1111_2222);
      reg_read(masters[0].req_valid, masters[0].req_write, masters[0].req_addr,
               masters[0].req_wdata, masters[0].req_wstrb, masters[0].req_ready,
               masters[0].rsp_valid, masters[0].rsp_ready, masters[0].rsp_rdata,
               masters[0].rsp_error, 4'd2, 32'h1111_2222);
    end
  endtask

  task automatic test_master_select_isolation;
    begin
      $display("%0t tb_reg_fabric master selection isolation", $time);
      master_select = 1'b0;
      masters[1].req_valid = 1'b1;
      masters[1].req_write = 1'b1;
      masters[1].req_addr = 4'd1;
      masters[1].req_wdata = 32'hDEAD_BEEF;
      masters[1].req_wstrb = '1;
      @(cb);
              `TB_CHECK(!masters[1].req_ready, $sformatf("tb_reg_fabric: unselected master saw req_ready"));
      masters[1].req_valid = 1'b0;
      masters[1].req_write = 1'b0;
      masters[1].req_wstrb = '0;
    end
  endtask

  task automatic test_decoder_branch_via_master1;
    begin
      $display("%0t tb_reg_fabric decoder branch via master1", $time);
      master_select = 1'b1;
      branch_select = 1'b1;

      reg_write(masters[1].req_valid, masters[1].req_write, masters[1].req_addr,
                masters[1].req_wdata, masters[1].req_wstrb, masters[1].req_ready,
                masters[1].rsp_valid, masters[1].rsp_ready, masters[1].rsp_rdata,
                masters[1].rsp_error, 4'b0001, 32'hAAAA_0001);
      reg_write(masters[1].req_valid, masters[1].req_write, masters[1].req_addr,
                masters[1].req_wdata, masters[1].req_wstrb, masters[1].req_ready,
                masters[1].rsp_valid, masters[1].rsp_ready, masters[1].rsp_rdata,
                masters[1].rsp_error, 4'b1001, 32'hBBBB_0002);
      reg_read(masters[1].req_valid, masters[1].req_write, masters[1].req_addr,
               masters[1].req_wdata, masters[1].req_wstrb, masters[1].req_ready,
               masters[1].rsp_valid, masters[1].rsp_ready, masters[1].rsp_rdata,
               masters[1].rsp_error, 4'b0001, 32'hAAAA_0001);
      reg_read(masters[1].req_valid, masters[1].req_write, masters[1].req_addr,
               masters[1].req_wdata, masters[1].req_wstrb, masters[1].req_ready,
               masters[1].rsp_valid, masters[1].rsp_ready, masters[1].rsp_rdata,
               masters[1].rsp_error, 4'b1001, 32'hBBBB_0002);
    end
  endtask

  task automatic test_cross_checks;
    begin
      $display("%0t tb_reg_fabric cross checks", $time);
      master_select = 1'b0;
      branch_select = 1'b0;
      reg_read(masters[0].req_valid, masters[0].req_write, masters[0].req_addr,
               masters[0].req_wdata, masters[0].req_wstrb, masters[0].req_ready,
               masters[0].rsp_valid, masters[0].rsp_ready, masters[0].rsp_rdata,
               masters[0].rsp_error, 4'd2, 32'h1111_2222);

      master_select = 1'b1;
      branch_select = 1'b1;
      reg_read(masters[1].req_valid, masters[1].req_write, masters[1].req_addr,
               masters[1].req_wdata, masters[1].req_wstrb, masters[1].req_ready,
               masters[1].rsp_valid, masters[1].rsp_ready, masters[1].rsp_rdata,
               masters[1].rsp_error, 4'b0001, 32'hAAAA_0001);
    end
  endtask

  initial begin : test_main
    apply_reset();
    test_master_and_branch0();
    test_master_select_isolation();
    test_decoder_branch_via_master1();
    test_cross_checks();

          `TB_CHECK(completed_ops == 8, $sformatf("tb_reg_fabric: completed op count mismatch got=%0d exp=8", completed_ops));

    $display("%0t tb_reg_fabric completed successfully", $time);
    tb_finish();
  end

endmodule
