# File        : tb/sim/run_tb_common.tcl
# Author      : Trevor Hill
# Updated By  : Codex CLI
# Description : Shared Vivado/XSim helper procedures for the common_sv batch and debug simulation flow.
# Key Behavior:
#   - Common Vivado batch helper for common_sv testbenches.
# Changelog   :
#   - v1.0 : Initial commit

namespace eval common_sv_tb {
  proc transcript_paths {xsim_dir} {
    return [list \
      [file normalize [file join $xsim_dir "simulate.log"]] \
      [file normalize [file join $xsim_dir "xsim.log"]] \
      [file normalize [file join $xsim_dir "simulate_gui.stdout.log"]] \
    ]
  }

  proc result_banner_path {xsim_dir top_module} {
    return [file normalize [file join $xsim_dir "${top_module}_result.log"]]
  }

  proc collect_matching_lines {file_path patterns} {
    set matches {}

    if {![file exists $file_path]} {
      return $matches
    }

    set fh [open $file_path r]
    set contents [split [read $fh] "\n"]
    close $fh

    foreach raw_line $contents {
      set line [string trim $raw_line]
      foreach pattern $patterns {
        if {[regexp -nocase $pattern $line]} {
          lappend matches $line
          break
        }
      }
    }

    return $matches
  }

  proc collect_matching_text_lines {text patterns} {
    set matches {}

    foreach raw_line [split $text "\n"] {
      set line [string trim $raw_line]
      foreach pattern $patterns {
        if {[regexp -nocase $pattern $line]} {
          lappend matches $line
          break
        }
      }
    }

    return $matches
  }

  proc analyze_sim_transcript {top_module xsim_dir {transcript_text ""}} {
    set result_banner [result_banner_path $xsim_dir $top_module]
    set tb_result_lines [collect_matching_lines $result_banner [list {^TB_RESULT:\s+}]]
    set tb_assert_lines [collect_matching_lines $result_banner [list {^TB_ASSERTS:\s+}]]
    set checked_transcripts {}
    set runtime_error_lines {}
    set matched_transcript ""
    set search_patterns [list \
      {^TB_RESULT:\s+FAILED$} \
      {^ERROR:} \
      {^Error:} \
      {^Fatal:} \
      {\$fatal} \
      {assertion.*failed} \
      {error: reported failure$} \
    ]

    if {$transcript_text ne ""} {
      set runtime_error_lines [collect_matching_text_lines $transcript_text $search_patterns]

      if {[llength $runtime_error_lines] > 0} {
        set matched_transcript "simulate.sh stdout"
      }
    }

    if {$matched_transcript eq ""} {
      foreach transcript [transcript_paths $xsim_dir] {
        if {![file exists $transcript]} {
          continue
        }

        lappend checked_transcripts $transcript

        set runtime_error_lines [collect_matching_lines $transcript $search_patterns]

        if {[llength $runtime_error_lines] > 0} {
          set matched_transcript $transcript
          break
        }
      }
    }

    if {[llength $tb_result_lines] == 0} {
      error "Missing TB_RESULT banner in $result_banner"
    }

    if {[llength $tb_assert_lines] == 0} {
      error "Missing TB_ASSERTS banner in $result_banner"
    }

    set result_line [lindex $tb_result_lines end]
    if {![regexp {^TB_RESULT:\s+SUCCESS$} $result_line]} {
      if {[lsearch -exact $runtime_error_lines $result_line] < 0} {
        lappend runtime_error_lines $result_line
      }
    }

    if {[llength $runtime_error_lines] > 0} {
      set detail [join $runtime_error_lines "\n"]
      error "Simulation transcript reported failures for top '$top_module' in $matched_transcript:\n$detail"
    }
  }

  proc repo_root {} {
    set script_dir [file dirname [file normalize [info script]]]
    return [file normalize [file join $script_dir ".." ".."]]
  }

  proc project_root {} {
    return [file normalize [file join [repo_root] ".vivado"]]
  }

  proc project_dir {top_module} {
    return [file normalize [file join [project_root] $top_module]]
  }

  proc sim_tcl_path {top_module} {
    return [file normalize [file join [project_root] "${top_module}_xsim_batch.tcl"]]
  }

  proc debug_enabled {} {
    return [expr {
      [info exists ::env(COMMON_SV_DEBUG)] &&
      $::env(COMMON_SV_DEBUG) ne "" &&
      $::env(COMMON_SV_DEBUG) ne "0"
    }]
  }

  proc runfor_value {} {
    if {[info exists ::env(COMMON_SV_RUNFOR)] && $::env(COMMON_SV_RUNFOR) ne ""} {
      return $::env(COMMON_SV_RUNFOR)
    }

    return ""
  }

  proc wave_helper_tcl_path {} {
    return [file normalize [file join [repo_root] "tb" "sim" "xsim_waves.tcl"]]
  }

  proc wave_setup_tcl_path {top_module} {
    return [file normalize [file join [xsim_script_dir $top_module] "${top_module}_waves.tcl"]]
  }

  proc write_wave_setup_tcl {top_module} {
    set wave_setup_tcl [wave_setup_tcl_path $top_module]
    set wave_helper_tcl [wave_helper_tcl_path]
    set wave_cfg [file join [xsim_script_dir $top_module] "${top_module}.wcfg"]
    set wave_fh [open $wave_setup_tcl w]

    puts $wave_fh "source [list $wave_helper_tcl]"
    puts $wave_fh "common_sv_waves::setup_debug_waves $top_module [list $wave_cfg]"

    close $wave_fh

    return $wave_setup_tcl
  }

  proc write_sim_tcl {top_module} {
    set sim_tcl [sim_tcl_path $top_module]
    set sim_fh [open $sim_tcl w]
    set runfor [runfor_value]
    set wave_cfg [file join [xsim_script_dir $top_module] "${top_module}.wcfg"]
    set wave_setup_tcl [wave_setup_tcl_path $top_module]

    if {[debug_enabled]} {
      puts $sim_fh "source [list $wave_setup_tcl]"
    }

    if {$runfor ne ""} {
      puts $sim_fh "run $runfor"
    } else {
      puts $sim_fh "run all"
    }

    if {[debug_enabled]} {
      puts $sim_fh "catch {save_wave_config [list $wave_cfg]}"
      puts $sim_fh "puts \"INFO: Wave config saved to [file normalize $wave_cfg]\""
    } else {
      puts $sim_fh "exit"
    }

    close $sim_fh
  }

  proc xsim_script_dir {top_module} {
    return [file normalize [file join [project_dir $top_module] "${top_module}.sim" "sim_1" "behav" "xsim"]]
  }

  proc batch_snapshot_name {top_module} {
    return "${top_module}_batch_behav"
  }

  proc vivado_lib_dir {} {
    return "/tools/AMDDesignTools/2025.2/Vivado/lib/lnx64.o"
  }

  proc is_hdl_file {filename} {
    set ext [string tolower [file extension $filename]]
    return [expr {
      $ext eq ".sv" ||
      $ext eq ".svh" ||
      $ext eq ".v" ||
      $ext eq ".vh" ||
      $ext eq ".vp" ||
      $ext eq ".vhd" ||
      $ext eq ".vhdl"
    }]
  }

  proc normalize_file_list {paths} {
    set normalized {}

    foreach path $paths {
      lappend normalized [file normalize $path]
    }

    return $normalized
  }

  proc cleanup {top_module} {
    catch {close_sim}
    catch {close_project}

    set sim_tcl [sim_tcl_path $top_module]
    set project_dir [project_dir $top_module]

    if {[file exists $sim_tcl]} {
      file delete -force $sim_tcl
    }

    if {[file exists $project_dir]} {
      file delete -force $project_dir
    }
  }

  proc run {top_module source_files {include_dirs {}}} {
    set part_name "xc7z020clg400-1"
    set project_dir [project_dir $top_module]
    set sim_tcl [sim_tcl_path $top_module]
    set xsim_dir [xsim_script_dir $top_module]
    set wave_setup_tcl [wave_setup_tcl_path $top_module]
    set wave_cfg [file join $xsim_dir "${top_module}.wcfg"]
    set hdl_files {}
    set runtime_files {}
    set prev_dir [pwd]

    if {[llength $source_files] == 0} {
      puts stderr "ERROR: No source files were provided for top '$top_module'."
      exit 1
    }

    foreach src_file [normalize_file_list $source_files] {
      if {![file exists $src_file]} {
        puts stderr "ERROR: Source file not found: $src_file"
        exit 1
      }

      if {[is_hdl_file $src_file]} {
        lappend hdl_files $src_file
      } else {
        lappend runtime_files $src_file
      }
    }

    if {[llength $hdl_files] == 0} {
      puts stderr "ERROR: No HDL source files were provided for top '$top_module'."
      exit 1
    }

    set normalized_include_dirs [normalize_file_list $include_dirs]

    if {[catch {
      file mkdir [project_root]

      if {[file exists $project_dir]} {
        file delete -force $project_dir
      }

      create_project -force $top_module $project_dir -part $part_name
      set_property target_language Verilog [current_project]

      add_files -fileset sim_1 $hdl_files

      if {[llength $normalized_include_dirs] > 0} {
        set_property include_dirs $normalized_include_dirs [get_filesets sim_1]
      }

      set_property top $top_module [get_filesets sim_1]
      update_compile_order -fileset sim_1

      launch_simulation -scripts_only -simset sim_1 -mode behavioral

      if {![file exists $xsim_dir]} {
        error "Generated xsim script directory not found: $xsim_dir"
      }

      if {[debug_enabled]} {
        set wave_setup_tcl [write_wave_setup_tcl $top_module]
        puts "INFO: Generated wave setup Tcl at $wave_setup_tcl"
      }
      write_sim_tcl $top_module

      file copy -force $sim_tcl [file join $xsim_dir "${top_module}.tcl"]

      foreach runtime_file $runtime_files {
        file copy -force $runtime_file [file join $xsim_dir [file tail $runtime_file]]
      }

      cd $prev_dir
      close_project
      cd $xsim_dir

      if {[catch {exec bash compile.sh} compile_err compile_opts]} {
        return -options $compile_opts $compile_err
      }

      if {[debug_enabled]} {
        if {[catch {exec bash elaborate.sh} elaborate_err elaborate_opts]} {
          return -options $elaborate_opts $elaborate_err
        }

        set debug_launch_cmd [format {cd %s && nohup xsim %s_behav -gui -tclbatch %s.tcl -log simulate.log > simulate_gui.stdout.log 2>&1 &} \
                              [list $xsim_dir] $top_module $top_module]
        puts "INFO: Debug mode enabled for top '$top_module'."
        puts "INFO: Launching xsim GUI in background from $xsim_dir"
        puts "INFO: Wave setup Tcl preserved at $wave_setup_tcl"
        puts "INFO: Wave config preserved at $wave_cfg"
        puts "INFO: Preserving simulation artifacts under $project_dir"
        if {[catch {exec bash -lc $debug_launch_cmd} simulate_err simulate_opts]} {
          return -options $simulate_opts $simulate_err
        }
      } else {
        set batch_snapshot [batch_snapshot_name $top_module]
        set batch_axsim [file normalize [file join $xsim_dir "xsim.dir" $batch_snapshot "axsim"]]
        set batch_elab_cmd [list xelab --incr --debug off --relax --mt 8 \
                                 -L xil_defaultlib -L uvm -L unisims_ver -L unimacro_ver -L secureip \
                                 --snapshot $batch_snapshot -a \
                                 "xil_defaultlib.${top_module}" xil_defaultlib.glbl \
                                 -log elaborate.log]
        set batch_sim_cmd [format {cd %s && export LD_LIBRARY_PATH=%s${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH} && %s -tclbatch %s.tcl > simulate.log 2>&1} \
                           [list $xsim_dir] [list [vivado_lib_dir]] [list $batch_axsim] $top_module]

        if {[catch {exec {*}$batch_elab_cmd} elaborate_err elaborate_opts]} {
          return -options $elaborate_opts $elaborate_err
        }

        if {![file exists $batch_axsim]} {
          error "Batch simulator executable not found: $batch_axsim"
        }

        set batch_sim_status [catch {exec bash -lc $batch_sim_cmd} simulate_err simulate_opts]
        if {$batch_sim_status != 0 && ![file exists [result_banner_path $xsim_dir $top_module]]} {
          puts stderr "INFO: Batch simulator exited non-zero before reporting a TB result banner."
        }
        analyze_sim_transcript $top_module $xsim_dir
      }

      cd $prev_dir
    } err opts]} {
      catch {cd $prev_dir}
      puts stderr "ERROR: Vivado simulation failed for top '$top_module'"
      puts stderr $err
      if {[debug_enabled]} {
        puts stderr "INFO: Preserving debug artifacts under [project_dir $top_module]"
      } elseif {[string match "Missing TB_RESULT banner*" $err] || [string match "Missing TB_ASSERTS banner*" $err] || [string match "Simulation transcript reported failures*" $err]} {
        puts stderr "INFO: Preserving simulation artifacts under [project_dir $top_module] for reporting debug"
      } else {
        cleanup $top_module
      }
      exit 1
    }

    if {[debug_enabled]} {
      puts "INFO: Debug artifacts preserved under [project_dir $top_module]"
    } else {
      cleanup $top_module
    }
    puts "INFO: Vivado simulation completed successfully for top '$top_module'."
    exit 0
  }
}
