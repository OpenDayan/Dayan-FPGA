set partial_uram [get_cells -hierarchical -filter {NAME =~ */rvtng/uram && REF_NAME =~ *PartialURAM}]
if {[llength $partial_uram] != 1} {
    error "Expected exactly one PartialURAM instance for AXVU13P MAT 4x placement, found [llength $partial_uram]"
}

# Keep the wide URAM read response paths near the SLR0 bank placement.
set_property USER_SLR_ASSIGNMENT SLR0 $partial_uram
puts "Applied USER_SLR_ASSIGNMENT=SLR0 to $partial_uram"
