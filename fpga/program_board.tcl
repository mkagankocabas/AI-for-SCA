# program_board.tcl - output/hornet_aes_sw.bit dosyasini Nexys 4 DDR'a yukler
set root [file normalize [file join [file dirname [info script]] ..]]
set bit  [file join $root output hornet_aes_sw.bit]
if {![file exists $bit]} { error "Bitstream yok: $bit" }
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
