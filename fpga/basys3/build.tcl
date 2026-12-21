# Run from any directory: vivado -mode batch -source fpga/basys3/build.tcl
set root [file normalize [file join [file dirname [info script]] ../..]]
set out [file join $root build basys3]
file mkdir $out
set bitfile [file join $out basys3_spi_loopback.bit]
# A failed build must not leave an old bitstream that could be programmed.
file delete -force $bitfile
read_verilog -sv [file join $root rtl spi_master.sv]
read_verilog -sv [file join $root fpga basys3 basys3_spi_loopback.sv]
read_xdc [file join $root fpga basys3 basys3.xdc]
synth_design -top basys3_spi_loopback -part xc7a35tcpg236-1
opt_design
place_design
route_design
report_utilization -file [file join $out utilization.rpt]
report_timing_summary -report_unconstrained -file [file join $out timing.rpt]
report_drc -file [file join $out drc.rpt]
foreach delay {max min} {
    set paths [get_timing_paths -delay_type $delay -max_paths 1]
    if {[llength $paths] == 0} { error "No constrained $delay timing path" }
    set slack [get_property SLACK [lindex $paths 0]]
    if {$slack < 0} { error "$delay timing failed: $slack ns" }
}
write_bitstream -force $bitfile
puts "Created $bitfile (review timing/DRC reports before lab use)"
