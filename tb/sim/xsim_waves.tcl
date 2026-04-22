# File        : tb/sim/xsim_waves.tcl
# Author      : Trevor Hill
# Updated By  : Codex CLI
# Description : XSIM waveform setup helpers for populating grouped debug waves from the selected testbench hierarchy.
# Key Behavior:
#   - XSIM/Vivado waveform setup helpers for common_sv debug runs.
# Changelog   :
#   - v1.0 : Initial commit

namespace eval common_sv_waves {
  proc is_meaningful_scope {scope} {
    set scope_name [file tail $scope]

    if {$scope_name eq ""} {
      return 0
    }

    if {[string match "\\\\*" $scope_name]} {
      return 0
    }

    if {[regexp {^(initial|always|fork|begin|genblk|netassign|netreassign)} $scope_name]} {
      return 0
    }

    if {[regexp {^(u_|dut$|dut_|inst_|i_)} $scope_name]} {
      return 1
    }

    return 0
  }

  proc unique_list {items} {
    set unique_items {}

    foreach item $items {
      if {$item ne "" && [lsearch -exact $unique_items $item] < 0} {
        lappend unique_items $item
      }
    }

    return $unique_items
  }

  proc ensure_wave_config {top_module wave_cfg_path} {
    set wave_cfg_obj ""

    if {[file exists $wave_cfg_path]} {
      catch {open_wave_config $wave_cfg_path}
      set wave_cfg_obj [current_wave_config]
    }

    if {$wave_cfg_obj eq ""} {
      catch {set wave_cfg_obj [create_wave_config "${top_module}_waves"]}
    }

    if {$wave_cfg_obj eq ""} {
      set wave_cfg_obj [current_wave_config]
    }

    if {$wave_cfg_obj ne ""} {
      current_wave_config $wave_cfg_obj
    }

    return $wave_cfg_obj
  }

  proc add_grouped_waves {top_module} {
    set top_path "/$top_module"
    set wave_cfg [current_wave_config]
    set top_group ""
    set child_scopes {}
    set top_objects_raw [unique_list [get_objects ${top_path}/*]]
    set top_signal_objects {}
    set direct_scopes [unique_list [get_scopes ${top_path}/*]]

    foreach scope $direct_scopes {
      if {[is_meaningful_scope $scope]} {
        lappend child_scopes $scope
      }
    }

    foreach obj $top_objects_raw {
      if {[lsearch -exact $child_scopes $obj] < 0} {
        lappend top_signal_objects $obj
      }
    }

    if {[llength $top_signal_objects] > 0} {
      set top_group [add_wave_group "tb_top" -into $wave_cfg]
      log_wave $top_signal_objects
      add_wave $top_signal_objects -into $top_group
    }

    foreach scope $child_scopes {
      set scope_name [file tail $scope]
      set scope_group [add_wave_group $scope_name -into $wave_cfg]
      set scope_objects [unique_list [get_objects ${scope}/*]]
      set filtered_scope_objects {}

      foreach obj $scope_objects {
        if {$obj ne $scope} {
          lappend filtered_scope_objects $obj
        }
      }

      if {[llength $filtered_scope_objects] > 0} {
        log_wave -r $filtered_scope_objects
        add_wave -r $filtered_scope_objects -into $scope_group
      } else {
        set nested_scopes [unique_list [get_scopes ${scope}/*]]
        set filtered_nested_scopes {}

        foreach nested_scope $nested_scopes {
          if {[is_meaningful_scope $nested_scope]} {
            lappend filtered_nested_scopes $nested_scope
          }
        }

        if {[llength $filtered_nested_scopes] > 0} {
          log_wave -r $filtered_nested_scopes
          add_wave -r $filtered_nested_scopes -into $scope_group
        } else {
          set scope_obj [get_objects $scope]
          if {[llength $scope_obj] > 0} {
            log_wave -r $scope_obj
            add_wave -r $scope_obj -into $scope_group
          }
        }
      }
    }

    if {([llength $top_signal_objects] == 0) && ([llength $child_scopes] == 0)} {
      set fallback_objects [get_objects *]
      if {[llength $fallback_objects] > 0} {
        log_wave -r $fallback_objects
        add_wave -r $fallback_objects
      }
    }
  }

  proc setup_debug_waves {top_module wave_cfg_path} {
    ensure_wave_config $top_module $wave_cfg_path
    add_grouped_waves $top_module
  }
}
