`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// File        : tb/checkers/route_checker.sv
// Author      : Trevor Hill
// Updated By  : Codex CLI
// Description : Reusable checker for select-based mux and demux routing behavior.
// Key Behavior:
//   - Reusable checker for select-based mux/demux routing.
// Changelog   :
//   - v1.0 : Initial commit
////////////////////////////////////////////////////////////////////////////////

module route_checker #(
  parameter int NUM_ROUTES = 2,
  parameter bit DEMUX_MODE = 1'b0
) (
  input logic clk,
  input logic rst,
  input logic [((NUM_ROUTES > 1) ? $clog2(NUM_ROUTES) : 1)-1:0] select,
  stream_if.monitor routes [NUM_ROUTES],
  stream_if.monitor single
);

  localparam int DATA_WIDTH = $bits(single.data);
  localparam int ID_WIDTH   = $bits(single.id);
  localparam int USER_WIDTH = $bits(single.user);

  typedef struct packed {
    logic [DATA_WIDTH-1:0] data;
    logic                  last;
    logic [ID_WIDTH-1:0]   id;
    logic [USER_WIDTH-1:0] user;
  } payload_t;

  payload_t single_payload;
  payload_t route_payload [NUM_ROUTES];
  logic [NUM_ROUTES-1:0] route_transfer;
  logic [NUM_ROUTES-1:0] route_valid;
  logic [NUM_ROUTES-1:0] route_ready;

  genvar idx;
  generate
    for (idx = 0; idx < NUM_ROUTES; idx++) begin : g_route_chk
      assign route_valid[idx] = routes[idx].valid;
      assign route_ready[idx] = routes[idx].ready;
      assign route_transfer[idx] = route_valid[idx] && route_ready[idx];

      always_comb begin
        route_payload[idx] = '{
          data: routes[idx].data,
          last: routes[idx].last,
          id:   routes[idx].id,
          user: routes[idx].user
        };
      end
    end
  endgenerate

  always_comb begin
    single_payload = '{
      data: single.data,
      last: single.last,
      id:   single.id,
      user: single.user
    };
  end

  always_ff @(posedge clk) begin
    if (!rst) begin
      if (DEMUX_MODE) begin
        assert (single.ready == route_ready[select])
          else $fatal(1, "route_checker: demux ready mismatch on selected route");

        for (int route_idx = 0; route_idx < NUM_ROUTES; route_idx++) begin
          if (route_idx == select) begin
            assert (route_valid[route_idx] == single.valid)
              else $fatal(1, "route_checker: demux selected route valid mismatch");
            if (route_valid[route_idx]) begin
              assert (route_payload[route_idx] == single_payload)
                else $fatal(1, "route_checker: demux selected route payload mismatch");
            end
          end else begin
            assert (!route_valid[route_idx])
              else $fatal(1, "route_checker: demux unselected route %0d asserted valid", route_idx);
            assert (!route_transfer[route_idx])
              else $fatal(1, "route_checker: demux unselected route %0d transferred", route_idx);
          end
        end

        if (single.valid && single.ready) begin
          assert (route_transfer[select])
            else $fatal(1, "route_checker: demux selected route missed transfer");
        end
      end else begin
        assert (route_ready[select] == single.ready)
          else $fatal(1, "route_checker: mux ready mismatch on selected route");

        for (int route_idx = 0; route_idx < NUM_ROUTES; route_idx++) begin
          if (route_idx == select) begin
            assert (single.valid == route_valid[route_idx])
              else $fatal(1, "route_checker: mux selected route valid mismatch");
            if (single.valid) begin
              assert (single_payload == route_payload[route_idx])
                else $fatal(1, "route_checker: mux selected route payload mismatch");
            end
          end else begin
            assert (!route_ready[route_idx])
              else $fatal(1, "route_checker: mux unselected route %0d saw ready", route_idx);
            assert (!route_transfer[route_idx])
              else $fatal(1, "route_checker: mux unselected route %0d transferred", route_idx);
          end
        end

        if (single.valid && single.ready) begin
          assert (route_transfer[select])
            else $fatal(1, "route_checker: mux selected route missed transfer");
        end
      end
    end
  end

endmodule
