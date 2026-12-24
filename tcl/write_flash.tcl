if {[llength $argv] != 3} {
    error "Usage: write_flash.tcl <full.bit> <combined flash size in MiB> <output directory>"
}
lassign $argv bitstream size_mib output_dir
set bitstream [file normalize $bitstream]
set output_dir [file normalize $output_dir]

if {![file isfile $bitstream] || ![string equal -nocase [file extension $bitstream] ".bit"]} {
    error "Missing configuration bitstream: $bitstream"
}
if {![string is integer -strict $size_mib] || $size_mib <= 0 ||
    ($size_mib & ($size_mib - 1)) != 0} {
    error "The combined flash size must be a positive power of two in MiB."
}
if {[file exists $output_dir]} {
    error "Flash output already exists: $output_dir. Choose another FLASH_OUT_DIR."
}

set fd [open $bitstream rb]
try {
    if {[binary scan [read $fd 2] Su prefix_length] != 1} {
        error "Invalid Vivado bitstream header: $bitstream"
    }
    seek $fd $prefix_length current
    if {[read $fd 3] ne "\x00\x01a" || [binary scan [read $fd 2] Su design_length] != 1} {
        error "Invalid Vivado bitstream header: $bitstream"
    }
    set design [read $fd $design_length]
    if {[string length $design] != $design_length || ![string match "*\x00" $design]} {
        error "Invalid Vivado bitstream header: $bitstream"
    }
    if {"PARTIAL=TRUE" in [split [string trimright $design "\x00"] ";"]} {
        error "A complete bitstream is required for flash boot: $bitstream"
    }
} finally {
    close $fd
}

set name [file rootname [file tail $bitstream]]
set staging ${output_dir}.[pid].tmp
file mkdir $staging
try {
    write_cfgmem -format mcs -interface SPIx8 -size $size_mib \
        -loadbit [list up 0x0 $bitstream] -file [file join $staging ${name}.mcs]
    foreach role {primary secondary} {
        set image [file join $staging ${name}_${role}.mcs]
        if {![file isfile $image] || [file size $image] == 0} {
            error "Vivado did not generate a SPIx8 image: $image"
        }
    }
    file rename $staging $output_dir
} finally {
    file delete -force $staging
}
puts "SPIx8 images written to $output_dir"
