`timescale 1ns / 1ps

`include "tb_report_macros.svh"

////////////////////////////////////////////////////////////////////////////////
// File        : tb/memory/tb_memory.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Procedural self-checking testbench for ready/valid FIFO and BRAM primitives.
// Flow Diagram:
//   fifo_sink_if -> u_fifo -> fifo_source_if
//   afifo_sink_if/afifo_src_clk -> u_afifo -> afifo_source_if/afifo_dst_clk
//   sp BRAM path : TB write/read stimulus -> u_bram_sp
//   sdp BRAM path: TB write port + read port stimulus -> u_bram_sdp
// Key Behavior:
//   - Procedural self-checking testbench for common_sv verification coverage.
//   - fifo_sink_if (stream_if) : Direct child module used by this parent
//   - fifo_source_if (stream_if) : Direct child module used by this parent
// Submodules  :
//   - u_bram_sdp (bram_sdp) : Direct child module used by this parent
//   - u_afifo (rv_afifo) : Cross-domain ready/valid FIFO wrapper with CDC output bridge
//   - u_afifo_bfm (rv_bfm) : Drives the async FIFO input stream in the input domain
//   - u_fifo (rv_fifo) : Buffers ready/valid traffic with ordered storage
//   - u_bram_sp (bram_sp) : Direct child module used by this parent
//   - u_fifo_bfm (rv_bfm) : Drives and samples a simple ready/valid stream interface
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module tb_memory;

  localparam int DATA_WIDTH = 32;
  localparam int META_WIDTH = 1;
  localparam int DEPTH = 4;
  localparam int AFIFO_SRC_CLK_PERIOD_NS = 8;
  localparam int AFIFO_DST_CLK_PERIOD_NS = 14;
  localparam int BRAM_DEPTH = 16;
  localparam int BRAM_ADDR_WIDTH = $clog2(BRAM_DEPTH);

  logic clk;
  logic rst;
  logic afifo_src_clk;
  logic afifo_src_rst;
  logic afifo_dst_clk;
  logic afifo_dst_rst;
  int cycle_count;

  `TB_REPORTING("tb_memory", "u_fifo, u_fifo_bfm, u_afifo, u_afifo_bfm, u_bram_sp, u_bram_sdp")

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (META_WIDTH),
    .USER_WIDTH(META_WIDTH)
  ) fifo_sink_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (META_WIDTH),
    .USER_WIDTH(META_WIDTH)
  ) fifo_source_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (META_WIDTH),
    .USER_WIDTH(META_WIDTH)
  ) afifo_sink_if();

  stream_if #(
    .DATA_WIDTH(DATA_WIDTH),
    .ID_WIDTH  (META_WIDTH),
    .USER_WIDTH(META_WIDTH)
  ) afifo_source_if();

  rv_fifo #(
    .DATA_WIDTH(DATA_WIDTH),
    .DEPTH     (DEPTH)
  ) u_fifo (
    .clk   (clk),
    .rst  (rst),
    .sink  (fifo_sink_if),
    .source(fifo_source_if)
  );

  rv_bfm #(
    .DATA_WIDTH(DATA_WIDTH)
  ) u_fifo_bfm (
    .clk (clk),
    .rst(rst),
    .bus (fifo_sink_if)
  );

  rv_afifo #(
    .DATA_WIDTH(DATA_WIDTH),
    .DEPTH     (DEPTH)
  ) u_afifo (
    .src_clk (afifo_src_clk),
    .src_rst (afifo_src_rst),
    .dst_clk (afifo_dst_clk),
    .dst_rst (afifo_dst_rst),
    .sink   (afifo_sink_if),
    .source (afifo_source_if)
  );

  rv_bfm #(
    .DATA_WIDTH(DATA_WIDTH)
  ) u_afifo_bfm (
    .clk (afifo_src_clk),
    .rst(afifo_src_rst),
    .bus (afifo_sink_if)
  );

  logic [DATA_WIDTH-1:0] expected_q[$];
  int recv_count;
  int send_count;
  logic [DATA_WIDTH-1:0] afifo_expected_q[$];
  int afifo_recv_count;
  int afifo_send_count;

  logic                      bram_sp_en;
  logic                      bram_sp_we;
  logic [BRAM_ADDR_WIDTH-1:0] bram_sp_addr;
  logic [DATA_WIDTH-1:0]     bram_sp_wdata;
  logic [DATA_WIDTH-1:0]     bram_sp_rdata;

  logic                      bram_sdp_wr_en;
  logic [BRAM_ADDR_WIDTH-1:0] bram_sdp_wr_addr;
  logic [DATA_WIDTH-1:0]     bram_sdp_wr_data;
  logic                      bram_sdp_rd_en;
  logic [BRAM_ADDR_WIDTH-1:0] bram_sdp_rd_addr;
  logic [DATA_WIDTH-1:0]     bram_sdp_rd_data;

  bram_sp #(
    .DATA_WIDTH(DATA_WIDTH),
    .DEPTH     (BRAM_DEPTH)
  ) u_bram_sp (
    .clk  (clk),
    .en   (bram_sp_en),
    .we   (bram_sp_we),
    .addr (bram_sp_addr),
    .wdata(bram_sp_wdata),
    .rdata(bram_sp_rdata)
  );

  bram_sdp #(
    .DATA_WIDTH(DATA_WIDTH),
    .DEPTH     (BRAM_DEPTH)
  ) u_bram_sdp (
    .clk    (clk),
    .wr_en  (bram_sdp_wr_en),
    .wr_addr(bram_sdp_wr_addr),
    .wr_data(bram_sdp_wr_data),
    .rd_en  (bram_sdp_rd_en),
    .rd_addr(bram_sdp_rd_addr),
    .rd_data(bram_sdp_rd_data)
  );

  always #5 clk = ~clk;
  always #(AFIFO_SRC_CLK_PERIOD_NS / 2) afifo_src_clk = ~afifo_src_clk;
  always #(AFIFO_DST_CLK_PERIOD_NS / 2) afifo_dst_clk = ~afifo_dst_clk;

  clocking cb @(posedge clk);
    default input #1step output #1step;
  endclocking

  always_ff @(posedge clk) begin
    if (rst) begin
      cycle_count <= 0;
    end else begin
      cycle_count <= cycle_count + 1;
    end
  end

  always_ff @(posedge clk) begin
    logic [DATA_WIDTH-1:0] expected_data;

    if (rst) begin
      expected_q.delete();
      recv_count <= 0;
      send_count <= 0;
    end else begin
      if (fifo_sink_if.valid && fifo_sink_if.ready) begin
        expected_q.push_back(fifo_sink_if.data);
        send_count <= send_count + 1;
      end

      if (fifo_source_if.valid && fifo_source_if.ready) begin
                  `TB_CHECK(expected_q.size() > 0, $sformatf("tb_memory: output transfer with empty expected queue"));

        expected_data = expected_q.pop_front();
                  `TB_CHECK(fifo_source_if.data == expected_data, $sformatf("tb_memory: FIFO data mismatch got=%h exp=%h", fifo_source_if.data, expected_data));

        recv_count <= recv_count + 1;
      end
    end
  end

  always_ff @(posedge afifo_src_clk) begin
    if (afifo_src_rst) begin
      afifo_expected_q.delete();
      afifo_send_count <= 0;
    end else begin
      if (afifo_sink_if.valid && afifo_sink_if.ready) begin
        afifo_expected_q.push_back(afifo_sink_if.data);
        afifo_send_count <= afifo_send_count + 1;
      end
    end
  end

  always_ff @(posedge afifo_dst_clk) begin
    logic [DATA_WIDTH-1:0] expected_data;

    if (afifo_dst_rst) begin
      afifo_recv_count <= 0;
    end else begin
      if (afifo_source_if.valid && afifo_source_if.ready) begin
        `TB_CHECK(afifo_expected_q.size() > 0, $sformatf("tb_memory: async FIFO output transfer with empty expected queue"));

        expected_data = afifo_expected_q.pop_front();
        `TB_CHECK(afifo_source_if.data == expected_data, $sformatf("tb_memory: async FIFO data mismatch got=%h exp=%h", afifo_source_if.data, expected_data));

        afifo_recv_count <= afifo_recv_count + 1;
      end
    end
  end

  task automatic reset_dut();
    begin
      clk = 1'b0;
      rst = 1'b1;
      afifo_src_clk = 1'b0;
      afifo_src_rst = 1'b1;
      afifo_dst_clk = 1'b0;
      afifo_dst_rst = 1'b1;
      fifo_source_if.ready = 1'b0;
      afifo_source_if.ready = 1'b0;
      bram_sp_en = 1'b0;
      bram_sp_we = 1'b0;
      bram_sp_addr = '0;
      bram_sp_wdata = '0;
      bram_sdp_wr_en = 1'b0;
      bram_sdp_wr_addr = '0;
      bram_sdp_wr_data = '0;
      bram_sdp_rd_en = 1'b0;
      bram_sdp_rd_addr = '0;
      u_fifo_bfm.reset_master();
      u_afifo_bfm.reset_master();
      repeat (5) @(posedge clk);
      repeat (5) @(posedge afifo_src_clk);
      repeat (5) @(posedge afifo_dst_clk);
      rst = 1'b0;
      afifo_src_rst = 1'b0;
      afifo_dst_rst = 1'b0;
      @(posedge clk);
      @(posedge afifo_dst_clk);
    end
  endtask

  task automatic wait_cycles(input int count);
    int idx;
    begin
      for (idx = 0; idx < count; idx++) begin
        @(cb);
      end
    end
  endtask

  task automatic wait_recv_count(input int target_count);
    begin
      wait (recv_count == target_count);
      @(posedge clk);
    end
  endtask

  task automatic clear_history();
    begin
      expected_q.delete();
      recv_count = 0;
      send_count = 0;
    end
  endtask

  task automatic wait_async_in_cycles(input int count);
    int idx;
    begin
      for (idx = 0; idx < count; idx++) begin
        @(posedge afifo_src_clk);
      end
    end
  endtask

  task automatic wait_async_out_cycles(input int count);
    int idx;
    begin
      for (idx = 0; idx < count; idx++) begin
        @(posedge afifo_dst_clk);
      end
    end
  endtask

  task automatic wait_afifo_recv_count(input int target_count);
    begin
      wait (afifo_recv_count == target_count);
      @(posedge afifo_dst_clk);
    end
  endtask

  task automatic clear_afifo_history();
    begin
      afifo_expected_q.delete();
      afifo_recv_count = 0;
      afifo_send_count = 0;
    end
  endtask

  task automatic bram_sp_write(
    input logic [BRAM_ADDR_WIDTH-1:0] addr,
    input logic [DATA_WIDTH-1:0] data
  );
    begin
      bram_sp_en = 1'b1;
      bram_sp_we = 1'b1;
      bram_sp_addr = addr;
      bram_sp_wdata = data;
      @(cb);
      bram_sp_en = 1'b0;
      bram_sp_we = 1'b0;
    end
  endtask

  task automatic bram_sp_read_and_check(
    input logic [BRAM_ADDR_WIDTH-1:0] addr,
    input logic [DATA_WIDTH-1:0] expected_data
  );
    begin
      bram_sp_en = 1'b1;
      bram_sp_we = 1'b0;
      bram_sp_addr = addr;
      @(cb);
              `TB_CHECK(bram_sp_rdata == expected_data, $sformatf("tb_memory: bram_sp read mismatch addr=%0d got=%h exp=%h", addr, bram_sp_rdata, expected_data));
      bram_sp_en = 1'b0;
    end
  endtask

  task automatic bram_sdp_write(
    input logic [BRAM_ADDR_WIDTH-1:0] addr,
    input logic [DATA_WIDTH-1:0] data
  );
    begin
      bram_sdp_wr_en = 1'b1;
      bram_sdp_wr_addr = addr;
      bram_sdp_wr_data = data;
      @(cb);
      bram_sdp_wr_en = 1'b0;
    end
  endtask

  task automatic bram_sdp_read_and_check(
    input logic [BRAM_ADDR_WIDTH-1:0] addr,
    input logic [DATA_WIDTH-1:0] expected_data
  );
    begin
      bram_sdp_rd_en = 1'b1;
      bram_sdp_rd_addr = addr;
      @(cb);
              `TB_CHECK(bram_sdp_rd_data == expected_data, $sformatf("tb_memory: bram_sdp read mismatch addr=%0d got=%h exp=%h", addr, bram_sdp_rd_data, expected_data));
      bram_sdp_rd_en = 1'b0;
    end
  endtask

  task automatic test_basic_fifo();
    int idx;
    begin
      $display("%0t tb_memory basic fifo", $time);
      clear_history();
      fifo_source_if.ready = 1'b0;

      for (idx = 0; idx < 3; idx++) begin
        u_fifo_bfm.send_beat(32'h1000_0000 + idx);
      end

      @(cb);
              `TB_CHECK(send_count == 3, $sformatf("tb_memory: expected 3 writes in basic FIFO test"));

      fifo_source_if.ready = 1'b1;
      wait_recv_count(3);
              `TB_CHECK(expected_q.size() == 0, $sformatf("tb_memory: expected queue not empty after basic FIFO test"));
    end
  endtask

  task automatic test_simultaneous_read_write();
    int idx;
    begin
      $display("%0t tb_memory simultaneous read/write", $time);
      clear_history();
      fifo_source_if.ready = 1'b1;

      for (idx = 0; idx < 12; idx++) begin
        u_fifo_bfm.send_beat(32'h2000_0000 + idx);
      end

      wait_recv_count(12);
              `TB_CHECK(expected_q.size() == 0, $sformatf("tb_memory: expected queue not empty after simultaneous read/write"));
    end
  endtask

  task automatic test_full_condition();
    int idx;
    begin
      $display("%0t tb_memory full condition", $time);
      clear_history();
      fifo_source_if.ready = 1'b0;

      for (idx = 0; idx < DEPTH; idx++) begin
        u_fifo_bfm.send_beat(32'h3000_0000 + idx);
      end

      @(cb);
              `TB_CHECK(!fifo_sink_if.ready, $sformatf("tb_memory: sink.ready should deassert when FIFO is full"));
              `TB_CHECK(send_count == DEPTH, $sformatf("tb_memory: write count mismatch while filling FIFO"));

      fifo_source_if.ready = 1'b1;
      wait_recv_count(DEPTH);
              `TB_CHECK(!fifo_source_if.valid, $sformatf("tb_memory: source.valid should deassert after draining full FIFO"));
    end
  endtask

  task automatic test_empty_condition();
    begin
      $display("%0t tb_memory empty condition", $time);
      clear_history();
      fifo_source_if.ready = 1'b1;
      wait_cycles(3);
              `TB_CHECK(!fifo_source_if.valid, $sformatf("tb_memory: source.valid asserted while FIFO is empty"));
    end
  endtask

  task automatic test_random_stress();
    int idx;
    int target_send_count;
    int start_cycle;
    begin
      $display("%0t tb_memory random stress", $time);
      clear_history();
      fifo_source_if.ready = 1'b0;
      target_send_count = 256;
      start_cycle = cycle_count;

      fork
        begin
          for (idx = 0; idx < target_send_count; idx++) begin
            wait_cycles($urandom_range(0, 3));
            u_fifo_bfm.send_beat(32'h4000_0000 + idx);
          end
        end
        begin
          while (recv_count < target_send_count) begin
            @(posedge clk);
            fifo_source_if.ready <= ($urandom_range(0, 2) != 0);
          end
          fifo_source_if.ready <= 1'b0;
        end
      join

      wait_recv_count(target_send_count);
              `TB_CHECK(send_count == target_send_count, $sformatf("tb_memory: random stress write count mismatch"));
              `TB_CHECK(expected_q.size() == 0, $sformatf("tb_memory: expected queue not empty after random stress"));
              `TB_CHECK((cycle_count - start_cycle) > target_send_count, $sformatf("tb_memory: random stress did not run long enough"));
    end
  endtask

  task automatic test_async_fifo_basic();
    int idx;
    begin
      $display("%0t tb_memory async fifo basic", $time);
      clear_afifo_history();
      afifo_source_if.ready = 1'b0;

      for (idx = 0; idx < 3; idx++) begin
        u_afifo_bfm.send_beat(32'h5000_0000 + idx);
      end

      wait_async_out_cycles(4);
      `TB_CHECK(afifo_recv_count == 0, $sformatf("tb_memory: async FIFO should hold output when ready is low"));

      afifo_source_if.ready = 1'b1;
      wait_afifo_recv_count(3);
      `TB_CHECK(afifo_expected_q.size() == 0, $sformatf("tb_memory: async FIFO expected queue not empty after basic test"));
      afifo_source_if.ready = 1'b0;
    end
  endtask

  task automatic test_async_fifo_backpressure();
    int idx;
    int target_send_count;
    begin
      $display("%0t tb_memory async fifo backpressure", $time);
      clear_afifo_history();
      afifo_source_if.ready = 1'b0;
      target_send_count = 128;

      fork
        begin
          for (idx = 0; idx < target_send_count; idx++) begin
            wait_async_in_cycles($urandom_range(0, 2));
            u_afifo_bfm.send_beat(32'h6000_0000 + idx);
          end
        end

        begin
          while (afifo_recv_count < target_send_count) begin
            @(posedge afifo_dst_clk);
            afifo_source_if.ready <= ($urandom_range(0, 3) != 0);
          end
          afifo_source_if.ready <= 1'b0;
        end
      join

      wait_afifo_recv_count(target_send_count);
      `TB_CHECK(afifo_send_count == target_send_count, $sformatf("tb_memory: async FIFO write count mismatch"));
      `TB_CHECK(afifo_expected_q.size() == 0, $sformatf("tb_memory: async FIFO expected queue not empty after backpressure test"));
    end
  endtask

  task automatic test_bram_sp();
    begin
      $display("%0t tb_memory bram_sp", $time);
      bram_sp_write(BRAM_ADDR_WIDTH'(0), 32'h1111_AAAA);
              `TB_CHECK(bram_sp_rdata == 32'h1111_AAAA, $sformatf("tb_memory: bram_sp write-first mismatch at addr 0"));

      bram_sp_write(BRAM_ADDR_WIDTH'(3), 32'h3333_CCCC);
      bram_sp_write(BRAM_ADDR_WIDTH'(7), 32'h7777_EEEE);

      bram_sp_read_and_check(BRAM_ADDR_WIDTH'(0), 32'h1111_AAAA);
      bram_sp_read_and_check(BRAM_ADDR_WIDTH'(3), 32'h3333_CCCC);
      bram_sp_read_and_check(BRAM_ADDR_WIDTH'(7), 32'h7777_EEEE);
      bram_sp_read_and_check(BRAM_ADDR_WIDTH'(3), 32'h3333_CCCC);
    end
  endtask

  task automatic test_bram_sdp();
    begin
      $display("%0t tb_memory bram_sdp", $time);
      bram_sdp_write(BRAM_ADDR_WIDTH'(1), 32'hABCD_0001);
      bram_sdp_write(BRAM_ADDR_WIDTH'(5), 32'hABCD_0005);
      bram_sdp_write(BRAM_ADDR_WIDTH'(9), 32'hABCD_0009);

      bram_sdp_read_and_check(BRAM_ADDR_WIDTH'(1), 32'hABCD_0001);
      bram_sdp_read_and_check(BRAM_ADDR_WIDTH'(5), 32'hABCD_0005);
      bram_sdp_read_and_check(BRAM_ADDR_WIDTH'(9), 32'hABCD_0009);

      bram_sdp_wr_en = 1'b1;
      bram_sdp_wr_addr = BRAM_ADDR_WIDTH'(5);
      bram_sdp_wr_data = 32'hDEAD_BEEF;
      bram_sdp_rd_en = 1'b1;
      bram_sdp_rd_addr = BRAM_ADDR_WIDTH'(5);
      @(cb);
              `TB_CHECK(bram_sdp_rd_data == 32'hDEAD_BEEF, $sformatf("tb_memory: bram_sdp same-address read/write mismatch"));
      bram_sdp_wr_en = 1'b0;
      bram_sdp_rd_en = 1'b0;

      bram_sdp_read_and_check(BRAM_ADDR_WIDTH'(5), 32'hDEAD_BEEF);
    end
  endtask

  initial begin : test_main
    reset_dut();

    fork
      begin : fifo_test_group
        test_basic_fifo();
        test_simultaneous_read_write();
        test_full_condition();
        test_empty_condition();
        test_random_stress();
      end

      begin : afifo_test_group
        test_async_fifo_basic();
        test_async_fifo_backpressure();
      end

      begin : bram_sp_test_group
        test_bram_sp();
      end

      begin : bram_sdp_test_group
        test_bram_sdp();
      end
    join

    $display("%0t tb_memory completed successfully", $time);
    tb_finish();
  end

endmodule
