`ifndef COMMON_SV_TB_REPORT_MACROS_SVH
`define COMMON_SV_TB_REPORT_MACROS_SVH

`define TB_REPORTING(_tb_name, _tb_modules) \
  string tb_name = _tb_name; \
  string tb_modules = _tb_modules; \
  int unsigned assert_count = 0; \
  int unsigned pass_count = 0; \
  bit test_failed = 1'b0; \
  bit tb_report_printed = 1'b0; \
  string tb_result_file; \
  task automatic tb_note_check(input bit cond, input string msg); \
    begin \
      assert_count++; \
      if (cond) begin \
        pass_count++; \
      end else begin \
        test_failed = 1'b1; \
        $error("%s", msg); \
      end \
    end \
  endtask \
  task automatic tb_emit_report; \
    integer tb_result_fd; \
    begin \
      if (!tb_report_printed) begin \
        tb_report_printed = 1'b1; \
        tb_result_file = {_tb_name, "_result.log"}; \
        $display("========================================"); \
        $display("TB_NAME: %s", tb_name); \
        $display("TB_RESULT: %s", test_failed ? "FAILED" : "SUCCESS"); \
        $display("TB_ASSERTS: %0d/%0d", pass_count, assert_count); \
        $display("TB_MODULES: %s", tb_modules); \
        $display("========================================"); \
        tb_result_fd = $fopen(tb_result_file, "w"); \
        if (tb_result_fd != 0) begin \
          $fdisplay(tb_result_fd, "TB_NAME: %s", tb_name); \
          $fdisplay(tb_result_fd, "TB_RESULT: %s", test_failed ? "FAILED" : "SUCCESS"); \
          $fdisplay(tb_result_fd, "TB_ASSERTS: %0d/%0d", pass_count, assert_count); \
          $fdisplay(tb_result_fd, "TB_MODULES: %s", tb_modules); \
          $fclose(tb_result_fd); \
        end \
      end \
    end \
  endtask \
  task automatic tb_finish; \
    begin \
      tb_emit_report(); \
      if (test_failed) begin \
        $fatal(1, "%s reported failure", tb_name); \
      end else begin \
        $finish; \
      end \
    end \
  endtask

`define TB_CHECK(_cond, _msg) \
  tb_note_check((_cond), (_msg))

`endif
