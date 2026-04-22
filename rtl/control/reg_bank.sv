`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : rtl/control/reg_bank.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Implements a simple ready/valid register bank endpoint.
// Key Behavior:
//   - Reusable common_sv module.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module reg_bank #(
  parameter int DATA_WIDTH = 32,
  parameter int NUM_REGS   = 8,
  parameter int ADDR_WIDTH = (NUM_REGS > 1) ? $clog2(NUM_REGS) : 1
) (
  input  logic clk,
  input  logic rst,
  reg_if.slave reg_bus
);

  localparam int BYTE_COUNT = DATA_WIDTH / 8;

  logic [DATA_WIDTH-1:0] regs [0:NUM_REGS-1];
  logic [DATA_WIDTH-1:0] rsp_rdata_reg;
  logic                  rsp_valid_reg;
  logic                  rsp_error_reg;
  logic                  req_accept;
  logic                  addr_valid;

  integer reg_idx;
  integer byte_idx;

  initial begin
    if ((DATA_WIDTH % 8) != 0)
      $fatal(1, "reg_bank DATA_WIDTH must be a multiple of 8");
    if (NUM_REGS < 1)
      $fatal(1, "reg_bank NUM_REGS must be >= 1");
  end

  assign req_accept = reg_bus.req_valid && reg_bus.req_ready;
  assign addr_valid = (reg_bus.req_addr < NUM_REGS);

  assign reg_bus.req_ready = !rsp_valid_reg;
  assign reg_bus.rsp_valid = rsp_valid_reg;
  assign reg_bus.rsp_rdata = rsp_rdata_reg;
  assign reg_bus.rsp_error = rsp_error_reg;

  always_ff @(posedge clk) begin
    if (rst) begin
      for (reg_idx = 0; reg_idx < NUM_REGS; reg_idx++) begin
        regs[reg_idx] <= '0;
      end
      rsp_valid_reg <= 1'b0;
      rsp_rdata_reg <= '0;
      rsp_error_reg <= 1'b0;
    end else begin
      if (rsp_valid_reg && reg_bus.rsp_ready) begin
        rsp_valid_reg <= 1'b0;
      end

      if (req_accept) begin
        rsp_valid_reg <= 1'b1;

        if (addr_valid) begin
          rsp_error_reg <= 1'b0;

          if (reg_bus.req_write) begin
            for (byte_idx = 0; byte_idx < BYTE_COUNT; byte_idx++) begin
              if (reg_bus.req_wstrb[byte_idx]) begin
                regs[reg_bus.req_addr][8*byte_idx +: 8] <= reg_bus.req_wdata[8*byte_idx +: 8];
              end
            end
            rsp_rdata_reg <= '0;
          end else begin
            rsp_rdata_reg <= regs[reg_bus.req_addr];
          end
        end else begin
          rsp_error_reg <= 1'b1;
          rsp_rdata_reg <= '0;
        end
      end
    end
  end

endmodule
