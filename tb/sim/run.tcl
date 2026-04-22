# File        : tb/sim/run.tcl
# Author      : Trevor Hill
# Updated By  : Codex CLI
# Description : Vivado batch simulation entry point that discovers sources and launches the selected common_sv testbench.
# Key Behavior:
#   - Vivado batch simulation entry point for common_sv.
# Changelog   :
#   - v1.0 : Initial commit

proc repo_root {} {
  set script_dir [file dirname [file normalize [info script]]]
  return [file normalize [file join $script_dir ".." ".."]]
}

proc collect_files {root_dir} {
  set files {}

  if {![file exists $root_dir]} {
    return $files
  }

  foreach entry [lsort [glob -nocomplain -directory $root_dir *]] {
    if {[file isdirectory $entry]} {
      foreach nested_file [collect_files $entry] {
        lappend files $nested_file
      }
    } else {
      lappend files [file normalize $entry]
    }
  }

  return $files
}

proc unique_existing_dirs {paths} {
  set unique_dirs {}

  foreach path $paths {
    if {[file exists $path] && [file isdirectory $path]} {
      set normalized [file normalize $path]
      if {[lsearch -exact $unique_dirs $normalized] < 0} {
        lappend unique_dirs $normalized
      }
    }
  }

  return $unique_dirs
}

if {[info exists ::env(COMMON_SV_TOP)] && $::env(COMMON_SV_TOP) ne ""} {
  set top_module $::env(COMMON_SV_TOP)
} else {
  set top_module "tb_pipeline"
}

puts "========================================"
puts " Selected testbench: $top_module"
puts "========================================"

set repo_dir [repo_root]
set interfaces_dir [file join $repo_dir "rtl" "interfaces"]
set arbiter_dir [file join $repo_dir "rtl" "arbiter"]
set bitops_dir [file join $repo_dir "rtl" "bitops"]
set pipeline_dir [file join $repo_dir "rtl" "pipeline"]
set memory_dir [file join $repo_dir "rtl" "memory"]
set cdc_dir [file join $repo_dir "rtl" "cdc"]
set prbs_dir [file join $repo_dir "rtl" "prbs"]
set pattern_dir [file join $repo_dir "rtl" "pattern_gen"]
set control_dir [file join $repo_dir "rtl" "control"]
set timing_dir [file join $repo_dir "rtl" "timing"]
set transform_dir [file join $repo_dir "rtl" "transform"]
set checker_dir [file join $repo_dir "tb" "checkers"]
set bfm_dir [file join $repo_dir "tb" "bfm"]
set sim_tb_dir [file join $repo_dir "tb" "sim"]
set arbiter_tb_dir [file join $repo_dir "tb" "arbiter"]
set bitops_tb_dir [file join $repo_dir "tb" "bitops"]
set control_tb_dir [file join $repo_dir "tb" "control"]
set cdc_tb_dir [file join $repo_dir "tb" "cdc"]
set prbs_tb_dir [file join $repo_dir "tb" "prbs"]
set pipeline_tb_dir [file join $repo_dir "tb" "pipeline"]
set memory_tb_dir [file join $repo_dir "tb" "memory"]
set pattern_tb_dir [file join $repo_dir "tb" "pattern_gen"]
set timing_tb_dir [file join $repo_dir "tb" "timing"]
set integration_tb_dir [file join $repo_dir "tb" "integration"]
set transform_tb_dir [file join $repo_dir "tb" "transform"]
set source_files {}

set stream_if_file [file join $interfaces_dir "stream_if.sv"]
if {[file exists $stream_if_file]} {
  lappend source_files $stream_if_file
}

set reg_if_file [file join $interfaces_dir "reg_if.sv"]
if {[file exists $reg_if_file]} {
  lappend source_files $reg_if_file
}

set prbs_pkg_file [file join $prbs_dir "prbs_pkg.sv"]
if {[file exists $prbs_pkg_file]} {
  lappend source_files $prbs_pkg_file
}

set pattern_pkg_file [file join $pattern_dir "pattern_pkg.sv"]
if {[file exists $pattern_pkg_file]} {
  lappend source_files $pattern_pkg_file
}

foreach src_file [collect_files $interfaces_dir] {
  if {$src_file ne [file normalize $stream_if_file] &&
      $src_file ne [file normalize $reg_if_file] &&
      $src_file ne [file normalize $pattern_pkg_file]} {
    lappend source_files $src_file
  }
}
foreach src_file [collect_files $arbiter_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $bitops_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $prbs_dir] {
  if {$src_file ne [file normalize $prbs_pkg_file]} {
    lappend source_files $src_file
  }
}
foreach src_file [collect_files $pipeline_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $memory_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $cdc_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $control_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $timing_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $transform_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $pattern_dir] {
  if {$src_file ne [file normalize $pattern_pkg_file]} {
    lappend source_files $src_file
  }
}
foreach src_file [collect_files $checker_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $bfm_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $arbiter_tb_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $bitops_tb_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $control_tb_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $cdc_tb_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $prbs_tb_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $pipeline_tb_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $memory_tb_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $pattern_tb_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $timing_tb_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $integration_tb_dir] {
  lappend source_files $src_file
}
foreach src_file [collect_files $transform_tb_dir] {
  lappend source_files $src_file
}

set source_files [lsort -unique $source_files]
set include_dirs [unique_existing_dirs [list \
  $interfaces_dir $arbiter_dir $bitops_dir $pipeline_dir $memory_dir \
  $cdc_dir $prbs_dir $pattern_dir $control_dir $timing_dir \
  $transform_dir $checker_dir $bfm_dir $sim_tb_dir $arbiter_tb_dir $bitops_tb_dir \
  $control_tb_dir $cdc_tb_dir $prbs_tb_dir $pipeline_tb_dir \
  $memory_tb_dir $pattern_tb_dir $timing_tb_dir $integration_tb_dir \
  $transform_tb_dir]]

set top_found 0
foreach src_file $source_files {
  if {[file tail $src_file] eq "${top_module}.sv"} {
    set top_found 1
    break
  }
}

if {!$top_found} {
  puts stderr "ERROR: Top module source file not found for '$top_module'"
  exit 1
}

puts "INFO: Total source files collected: [llength $source_files]"

if {[llength $source_files] == 0} {
  puts stderr "ERROR: No source files were collected for top '$top_module'."
  exit 1
}

source [file join $repo_dir "tb" "sim" "run_tb_common.tcl"]
common_sv_tb::run $top_module $source_files $include_dirs
