#!./vivado_wrapper.sh

set tcl_dir [file dirname [info script]]
source ${tcl_dir}/common.tcl

if {$argc != 1} {
    puts "Usage: set_clk.tcl <clk_freq_mhz>"
} else {

    safe_open_project ${project_dir}/${project_name}.xpr

    safe_open_bd_design $soc_bd_file

    set clk_freq_mhz [lindex $argv 0]

    set fold_mat [llength [get_bd_pins -quiet ${dut_mod_name}_0/clock_mat_fast]]
    configure_cluster_clocks [get_bd_cells $clk_wiz_path] $clk_freq_mhz $fold_mat

    validate_bd_design -force
    save_bd_design [current_bd_design]
    safe_close_bd_design

    generate_target -force synthesis [get_files $soc_bd_file]

    safe_close_project
}
