#!./vivado_wrapper.sh

set tcl_dir [file dirname [info script]]
source ${tcl_dir}/common.tcl

safe_open_project ${project_dir}/${project_name}.xpr
safe_open_bd_design $soc_bd_file

set_property CONFIG.NUM_SI [expr {${dut_axi_m_num} + 1}] [get_bd_cells smartconnect_0]

set dut_reference $dut_mod_name
if {$fpga_dfx} {
    set dut_reference NpuDfxBoundary
}
create_bd_cell -type module -reference $dut_reference ${dut_mod_name}_0

connect_bd_intf_net [get_bd_intf_pins ${dut_mod_name}_0/s_axi] [get_bd_intf_pins smartconnect_1/M01_AXI]

# Connect each DUT master AXI interface to a slave port of smartconnect_0.
# S00_AXI is already occupied by smartconnect_1, so DUT masters use S01_AXI, S02_AXI, ...
set dut_axi_s_start 1
foreach m_name ${dut_axi_m_names} {
    set s_idx [format "%02d" $dut_axi_s_start]
    connect_bd_intf_net [get_bd_intf_pins ${dut_mod_name}_0/${m_name}] [get_bd_intf_pins smartconnect_0/S${s_idx}_AXI]
    incr dut_axi_s_start
}
set cluster_clk_pin [get_bd_pins clk_wiz_0/clk_out1]
if {$dut_mod_name eq "ClusterWrapper"} {
    set uncore_clk_pin [get_bd_pins ${dut_mod_name}_0/clock_uncore]
    connect_bd_net $cluster_clk_pin [get_bd_pins ${dut_mod_name}_0/clock_core]
} else {
    set uncore_clk_pin [get_bd_pins ${dut_mod_name}_0/clock]
}
connect_bd_net $cluster_clk_pin $uncore_clk_pin
set mat_fast_pin [get_bd_pins -quiet ${dut_mod_name}_0/clock_mat_fast]
set fold_mat [llength $mat_fast_pin]
if {[info exists ::env(FPGA_FREQ)] || $fold_mat} {
    set wizard [get_bd_cells $clk_wiz_path]
    set main_mhz [get_property CONFIG.CLKOUT1_REQUESTED_OUT_FREQ $wizard]
    if {[info exists ::env(FPGA_FREQ)]} {
        set main_mhz $::env(FPGA_FREQ)
    }
    configure_cluster_clocks $wizard $main_mhz $fold_mat
}
if {$fold_mat} {
    connect_bd_net [get_bd_pins clk_wiz_0/clk_out2] $mat_fast_pin
}
set dut_reset_pin [get_bd_pins proc_sys_reset_0/bus_struct_reset]
connect_bd_net [get_bd_pins ${dut_mod_name}_0/reset] $dut_reset_pin
if {[info exists dut_int_name]} {
    connect_bd_net [get_bd_pins ${dut_mod_name}_0/$dut_int_name] [get_bd_pins ${pcie_dma_hier}/usr_irq_req]
}

if {$fpga_dfx} {
    if {$dfx_transport eq "mcap"} {
        npu_dfx_add_mcap_control ${dut_mod_name}_0 $uncore_clk_pin $dut_reset_pin
    } else {
        npu_dfx_add_vio ${dut_mod_name}_0 $uncore_clk_pin
    }
}

if {$fpga_ila} {
    source ${root_dir}/debug/add_ila.tcl
    npu_add_cluster_ila ${dut_mod_name}_0 \
        ${root_dir}/src/rtl/debug/ila_probes.tcl $fpga_ila_depth \
        [get_bd_pins proc_sys_reset_0/peripheral_aresetn] $uncore_clk_pin
}

regenerate_bd_layout

foreach m_name ${dut_axi_m_names} {
    assign_bd_address -target_address_space /${dut_mod_name}_0/${m_name} [get_bd_addr_segs ddr4/ddr4_0/C0_DDR4_MEMORY_MAP/C0_DDR4_ADDRESS_BLOCK] -force
}
assign_bd_address -target_address_space $host_axi_addr_space [get_bd_addr_segs ${dut_mod_name}_0/s_axi/reg0] -force


assign_bd_address -offset ${dut_addr_offset} -range ${dut_addr_range} [get_bd_addr_segs ${host_axi_addr_space}/SEG_${dut_mod_name}_0_reg0]

assign_bd_address -offset ${ddr_addr_offset} -range ${ddr_addr_range} [get_bd_addr_segs ${host_axi_addr_space}/SEG_ddr4_0_C0_DDR4_ADDRESS_BLOCK]
assign_bd_address -offset ${ddr_addr_offset} -range ${ddr_addr_range} [get_bd_addr_segs ddr4/ddr4_0/C0_DDR4_MEMORY_MAP/C0_DDR4_ADDRESS_BLOCK]

validate_bd_design -force
if {$fpga_ila} {
    npu_check_cluster_ila ${root_dir}/src/rtl/debug/ila_probes.tcl
}
save_bd_design [current_bd_design]

safe_close_bd_design
safe_close_project
