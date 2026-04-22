`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/integration/tb_memory_bram_path.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Integration testbench for a FIFO-backed BRAM storage path.
// Flow Diagram:
//   counter source -> u_fifo -> local BRAM write control -> u_bram -> readback checks
// Key Behavior:
//   - counter source -> rv_fifo -> local BRAM writer -> bram_sdp readback check
//   - u_fifo_chk (fifo_checker) : Checks FIFO ordering between input and output streams
//   - src_to_fifo (stream_if) : Direct child module used by this parent
// Submodules  :
//   - u_fifo_chk (fifo_checker) : Checks FIFO ordering between input and output streams
//   - u_bram (bram_sdp) : Direct child module used by this parent
//   - u_fifo (rv_fifo) : Buffers ready/valid traffic with ordered storage
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_memory_bram_path;

  localparam int DATA_WIDTH = 16;
  localparam int FIFO_DEPTH = 16;
  localparam int TOTAL_WRITES = 32;
  localparam int BRAM_DEPTH = 64;
  localparam int ADDR_WIDTH = $clog2(BRAM_DEPTH);

  logic clk;
  logic rst;
  int cycle_count;
  int src_transfer_count;
  int wr_transfer_count;
  int backlog_count;
  int max_backlog_count;

  `TB_REPORTING("tb_memory_bram_path", "u_fifo, u_bram, u_fifo_chk")

  stream_if #(.DATA_WIDTH(DATA_WIDTH)) src_to_fifo();
  stream_if #(.DATA_WIDTH(DATA_WIDTH)) fifo_to_writer();

  logic                 bram_wr_en;
  logic [ADDR_WIDTH-1:0] bram_wr_addr;
  logic [DATA_WIDTH-1:0] bram_wr_data;
  logic                 bram_rd_en;
  logic [ADDR_WIDTH-1:0] bram_rd_addr;
  logic [DATA_WIDTH-1:0] bram_rd_data;

  logic [DATA_WIDTH-1:0] expected_mem [0:TOTAL_WRITES-1];

  rv_fifo #(
    .DATA_WIDTH(DATA_WIDTH),
    .DEPTH     (FIFO_DEPTH)
  ) u_fifo (
    .clk   (clk),
    .rst   (rst),
    .sink  (src_to_fifo),
    .source(fifo_to_writer)
  );

  bram_sdp #(
    .DATA_WIDTH(DATA_WIDTH),
    .DEPTH     (BRAM_DEPTH)
  ) u_bram (
    .clk    (clk),
    .wr_en  (bram_wr_en),
    .wr_addr(bram_wr_addr),
    .wr_data(bram_wr_data),
    .rd_en  (bram_rd_en),
    .rd_addr(bram_rd_addr),
    .rd_data(bram_rd_data)
  );

  fifo_checker u_fifo_chk (
    .clk   (clk),
    .rst   (rst),
    .sink  (src_to_fifo),
    .source(fifo_to_writer)
  );

  assign src_to_fifo.last = 1'b0;
  assign src_to_fifo.id   = '0;
  assign src_to_fifo.user = '0;

  always #5 clk = ~clk;

  always_ff @(posedge clk) begin
    if (rst) begin
      cycle_count <= 0;
      src_transfer_count <= 0;
      wr_transfer_count <= 0;
      backlog_count <= 0;
      max_backlog_count <= 0;
      src_to_fifo.valid <= 1'b0;
      src_to_fifo.data <= 16'h0100;
      bram_wr_en <= 1'b0;
      bram_wr_addr <= '0;
      bram_wr_data <= '0;
      bram_rd_en <= 1'b0;
      bram_rd_addr <= '0;
    end else begin
      cycle_count <= cycle_count + 1;
      bram_wr_en <= 1'b0;
      bram_rd_en <= 1'b0;

      if (!src_to_fifo.valid && (src_transfer_count < TOTAL_WRITES)) begin
        src_to_fifo.valid <= 1'b1;
        src_to_fifo.data <= DATA_WIDTH'(16'h0100 + src_transfer_count);
      end else if (src_to_fifo.valid && src_to_fifo.ready) begin
        src_transfer_count <= src_transfer_count + 1;
        if ((src_transfer_count + 1) < TOTAL_WRITES) begin
          src_to_fifo.valid <= 1'b1;
          src_to_fifo.data <= DATA_WIDTH'(16'h0100 + src_transfer_count + 1);
        end else begin
          src_to_fifo.valid <= 1'b0;
        end
      end

      if (fifo_to_writer.valid && fifo_to_writer.ready) begin
        expected_mem[wr_transfer_count] <= fifo_to_writer.data;
        bram_wr_en <= 1'b1;
        bram_wr_addr <= ADDR_WIDTH'(wr_transfer_count);
        bram_wr_data <= fifo_to_writer.data;
        wr_transfer_count <= wr_transfer_count + 1;
      end

      case ({src_to_fifo.valid && src_to_fifo.ready, fifo_to_writer.valid && fifo_to_writer.ready})
        2'b10: backlog_count <= backlog_count + 1;
        2'b01: backlog_count <= backlog_count - 1;
        default: backlog_count <= backlog_count;
      endcase

      if ((src_to_fifo.valid && src_to_fifo.ready) && !(fifo_to_writer.valid && fifo_to_writer.ready)) begin
        if ((backlog_count + 1) > max_backlog_count) begin
          max_backlog_count <= backlog_count + 1;
        end
      end else if (backlog_count > max_backlog_count) begin
        max_backlog_count <= backlog_count;
      end
    end
  end

  assign fifo_to_writer.ready = (cycle_count[2:0] != 3'b110);

  task automatic apply_reset;
    begin
      clk = 1'b0;
      rst = 1'b1;
      repeat (6) @(posedge clk);
      rst = 1'b0;
      @(cb);
    end
  endtask

  task automatic wait_for_store_complete;
    int timeout_cycles;
    begin
      timeout_cycles = 0;
      while ((wr_transfer_count < TOTAL_WRITES) && (timeout_cycles < 2048)) begin
        @(cb);
        timeout_cycles++;
      end

              `TB_CHECK(wr_transfer_count == TOTAL_WRITES, $sformatf("tb_memory_bram_path: timed out during store phase"));
    end
  endtask

  task automatic readback_and_check;
    int addr_idx;
    begin
      for (addr_idx = 0; addr_idx < TOTAL_WRITES; addr_idx++) begin
        bram_rd_en = 1'b1;
        bram_rd_addr = ADDR_WIDTH'(addr_idx);
        @(cb);
                  `TB_CHECK(bram_rd_data == expected_mem[addr_idx], $sformatf("tb_memory_bram_path: readback mismatch addr=%0d got=%h exp=%h",
                      addr_idx, bram_rd_data, expected_mem[addr_idx]));
        bram_rd_en = 1'b0;
      end
    end
  endtask

  initial begin : test_main
    apply_reset();
    wait_for_store_complete();

    repeat (8) begin
      @(cb);
    end

    readback_and_check();

          `TB_CHECK(src_transfer_count == TOTAL_WRITES, $sformatf("tb_memory_bram_path: source transfer count mismatch"));
          `TB_CHECK(max_backlog_count > 0, $sformatf("tb_memory_bram_path: fifo backlog never grew under backpressure"));

    $display("%0t tb_memory_bram_path completed successfully", $time);
    tb_finish();
  end

endmodule
