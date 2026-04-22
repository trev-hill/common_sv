`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/memory/tb_reg_bank.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Procedural self-checking testbench for the reg_bank module.
// Flow Diagram:
//   reg_bus -> u_reg_bank
// Key Behavior:
//   - Procedural self-checking testbench for common_sv verification coverage.
//   - u_reg_bank (reg_bank) : Implements a simple ready/valid register bank endpoint
//   - reg_bus (reg_if) : Direct child module used by this parent
// Submodules  :
//   - u_reg_bank (reg_bank) : Implements a simple ready/valid register bank endpoint
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_reg_bank;

  localparam int DATA_WIDTH = 32;
  localparam int NUM_REGS   = 8;
  localparam int ADDR_WIDTH = 4;
  localparam int BYTE_COUNT = DATA_WIDTH / 8;

  logic clk;
  logic rst;

  reg_if #(
    .ADDR_WIDTH(ADDR_WIDTH),
    .DATA_WIDTH(DATA_WIDTH)
  ) reg_bus();

  reg_bank #(
    .DATA_WIDTH(DATA_WIDTH),
    .NUM_REGS  (NUM_REGS),
    .ADDR_WIDTH(ADDR_WIDTH)
  ) u_reg_bank (
    .clk    (clk),
    .rst   (rst),
    .reg_bus(reg_bus)
  );

  int test_count;

  `TB_REPORTING("tb_reg_bank", "u_reg_bank")

  always #5 clk = ~clk;

  clocking cb @(posedge clk);
    default input #1step output #1step;
  endclocking

  task automatic reset_master();
    begin
      reg_bus.req_valid = 1'b0;
      reg_bus.req_write = 1'b0;
      reg_bus.req_addr  = '0;
      reg_bus.req_wdata = '0;
      reg_bus.req_wstrb = '0;
      reg_bus.rsp_ready = 1'b0;
    end
  endtask

  task automatic apply_reset();
    begin
      clk = 1'b0;
      rst = 1'b1;
      reset_master();
      repeat (5) @(posedge clk);
      rst = 1'b0;
      @(posedge clk);
    end
  endtask

  task automatic write_reg(
    input logic [ADDR_WIDTH-1:0] addr,
    input logic [DATA_WIDTH-1:0] data,
    input logic [BYTE_COUNT-1:0] wstrb,
    input logic                  expect_error
  );
    begin
      reg_bus.req_addr  = addr;
      reg_bus.req_wdata = data;
      reg_bus.req_wstrb = wstrb;
      reg_bus.req_write = 1'b1;
      reg_bus.req_valid = 1'b1;
      reg_bus.rsp_ready = 1'b1;

      do begin
        @(posedge clk);
      end while (!(reg_bus.req_valid && reg_bus.req_ready));

      #1step;
      reg_bus.req_valid = 1'b0;
      reg_bus.req_write = 1'b0;
      reg_bus.req_wstrb = '0;

      while (!reg_bus.rsp_valid) begin
        @(posedge clk);
        #1step;
      end

              `TB_CHECK(reg_bus.rsp_error == expect_error, $sformatf("tb_reg_bank: write rsp_error mismatch got=%0b exp=%0b", reg_bus.rsp_error, expect_error));
              `TB_CHECK(reg_bus.rsp_rdata == '0, $sformatf("tb_reg_bank: write response data must be zero"));

      @(posedge clk);
      #1step;
      reg_bus.rsp_ready = 1'b0;
    end
  endtask

  task automatic read_reg(
    input logic [ADDR_WIDTH-1:0] addr,
    input logic [DATA_WIDTH-1:0] expected_data,
    input logic                  expect_error
  );
    begin
      reg_bus.req_addr  = addr;
      reg_bus.req_wdata = '0;
      reg_bus.req_wstrb = '0;
      reg_bus.req_write = 1'b0;
      reg_bus.req_valid = 1'b1;
      reg_bus.rsp_ready = 1'b1;

      do begin
        @(posedge clk);
      end while (!(reg_bus.req_valid && reg_bus.req_ready));

      #1step;
      reg_bus.req_valid = 1'b0;

      while (!reg_bus.rsp_valid) begin
        @(posedge clk);
        #1step;
      end

              `TB_CHECK(reg_bus.rsp_error == expect_error, $sformatf("tb_reg_bank: read rsp_error mismatch got=%0b exp=%0b", reg_bus.rsp_error, expect_error));
              `TB_CHECK(reg_bus.rsp_rdata == expected_data, $sformatf("tb_reg_bank: read data mismatch got=%h exp=%h", reg_bus.rsp_rdata, expected_data));

      @(posedge clk);
      #1step;
      reg_bus.rsp_ready = 1'b0;
    end
  endtask

  task automatic test_basic_write_read();
    begin
      $display("%0t tb_reg_bank basic write/read", $time);
      write_reg(ADDR_WIDTH'(0), 32'h1234_5678, 4'hF, 1'b0);
      read_reg(ADDR_WIDTH'(0), 32'h1234_5678, 1'b0);
      test_count++;
    end
  endtask

  task automatic test_multiple_registers();
    int idx;
    begin
      $display("%0t tb_reg_bank multiple registers", $time);
      for (idx = 0; idx < NUM_REGS; idx++) begin
        write_reg(ADDR_WIDTH'(idx), 32'h1000_0000 + idx, 4'hF, 1'b0);
      end
      for (idx = 0; idx < NUM_REGS; idx++) begin
        read_reg(ADDR_WIDTH'(idx), 32'h1000_0000 + idx, 1'b0);
      end
      test_count++;
    end
  endtask

  task automatic test_byte_strobes();
    begin
      $display("%0t tb_reg_bank byte strobes", $time);
      write_reg(ADDR_WIDTH'(1), 32'hAABB_CCDD, 4'hF, 1'b0);
      write_reg(ADDR_WIDTH'(1), 32'h1122_3344, 4'b0101, 1'b0);
      read_reg(ADDR_WIDTH'(1), 32'hAA22_CC44, 1'b0);
      test_count++;
    end
  endtask

  task automatic test_invalid_read();
    begin
      $display("%0t tb_reg_bank invalid read", $time);
      read_reg(ADDR_WIDTH'(NUM_REGS), '0, 1'b1);
      test_count++;
    end
  endtask

  task automatic test_invalid_write();
    begin
      $display("%0t tb_reg_bank invalid write", $time);
      read_reg(ADDR_WIDTH'(2), 32'h1000_0002, 1'b0);
      write_reg(ADDR_WIDTH'(NUM_REGS), 32'hDEAD_BEEF, 4'hF, 1'b1);
      read_reg(ADDR_WIDTH'(2), 32'h1000_0002, 1'b0);
      test_count++;
    end
  endtask

  task automatic test_back_to_back();
    begin
      $display("%0t tb_reg_bank back-to-back transactions", $time);
      write_reg(ADDR_WIDTH'(3), 32'hABCD_EF01, 4'hF, 1'b0);
      write_reg(ADDR_WIDTH'(4), 32'h1357_9BDF, 4'hF, 1'b0);
      read_reg(ADDR_WIDTH'(3), 32'hABCD_EF01, 1'b0);
      read_reg(ADDR_WIDTH'(4), 32'h1357_9BDF, 1'b0);
      write_reg(ADDR_WIDTH'(4), 32'h2468_ACE0, 4'h3, 1'b0);
      read_reg(ADDR_WIDTH'(4), 32'h1357_ACE0, 1'b0);
      test_count++;
    end
  endtask

  initial begin : test_main
    test_count = 0;
    apply_reset();
    test_basic_write_read();
    test_multiple_registers();
    test_byte_strobes();
    test_invalid_read();
    test_invalid_write();
    test_back_to_back();
    $display("%0t tb_reg_bank completed successfully (%0d tests)", $time, test_count);
    tb_finish();
  end

endmodule
