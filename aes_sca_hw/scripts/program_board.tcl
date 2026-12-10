# ==============================================================================
# program_board.tcl  -  output/aes_sca_hw.bit dosyasini Nexys 4 DDR'a yukler
#   vivado -mode batch -source scripts/program_board.tcl
# ==============================================================================
set script_dir [file dirname [file normalize [info script]]]
set root [file normalize [file join $script_dir ..]]
set bit  [file join $root output aes_sca_hw.bit]
if {![file exists $bit]} { error "Bitstream yok: $bit  (once build.bat calistirin)" }

open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target
set dev [lindex [get_hw_devices xc7a100t*] 0]
current_hw_device $dev
refresh_hw_device -update_hw_probes false $dev
set_property PROGRAM.FILE $bit $dev
program_hw_devices $dev
puts "### Kart programlandi: $bit"
close_hw_target
disconnect_hw_server
close_hw_manager
