# Execute only after reviewing successful implementation and wiring.
set root [file normalize [file join [file dirname [info script]] ../..]]
set bitfile [file join $root build basys3 basys3_spi_loopback.bit]
if {![file exists $bitfile]} { error "Build first; no generated bitstream" }
open_hw_manager
connect_hw_server
open_hw_target
set devices [get_hw_devices -quiet xc7a35t*]
if {[llength $devices] != 1 || [llength [get_hw_devices]] != 1} {
    error "Connect exactly one Basys 3 XC7A35T device; no other boards"
}
set device [lindex $devices 0]
current_hw_device $device
refresh_hw_device -update_hw_probes false $device
set_property PROGRAM.FILE $bitfile $device
program_hw_devices $device
close_hw_manager
