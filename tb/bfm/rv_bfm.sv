`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : tb/bfm/rv_bfm.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Lightweight bus functional model for driving and sampling stream_if traffic.
// Key Behavior:
//   - Reusable bus functional model for common_sv testbenches.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module rv_bfm #(
  parameter int DATA_WIDTH = 32
) (
  input logic clk,
  input logic rst,
  stream_if bus
);

  task automatic reset_master();
    begin
      bus.valid <= 1'b0;
      bus.data  <= '0;
      bus.last  <= 1'b0;
      bus.id    <= '0;
      bus.user  <= '0;
    end
  endtask

  task automatic send_beat(input logic [DATA_WIDTH-1:0] data);
    begin
      bus.valid <= 1'b1;
      bus.data  <= data;
      bus.last  <= 1'b0;
      bus.id    <= '0;
      bus.user  <= '0;

      do @(posedge clk);
      while (!bus.ready);

      bus.valid <= 1'b0;
      bus.data  <= '0;
    end
  endtask

  task automatic recv_beat(output logic [DATA_WIDTH-1:0] data);
    begin
      bus.ready <= 1'b1;

      do @(posedge clk);
      while (!bus.valid);

      data = bus.data;
      bus.ready <= 1'b0;
    end
  endtask

  task automatic wait_transfer();
    begin
      do @(posedge clk);
      while (!(bus.valid && bus.ready));
    end
  endtask

endmodule
