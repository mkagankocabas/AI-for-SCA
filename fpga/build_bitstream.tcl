# build_bitstream.tcl - HORNET + gomulu yazilim AES firmware'i -> Nexys 4 DDR bitstream
#   vivado -mode batch -source fpga/build_bitstream.tcl
# Girdi : build/aes_sca.elf (run_all.bat uretir)
# Cikti : output/hornet_aes_sw.bit, reports/fpga_*.rpt, reports/sim_fpga_top.log
set root [file normalize [file join [file dirname [info script]] ..]]
cd $root
file mkdir $root/reports $root/output $root/build

proc elf_to_mem {elf imem dmem} {
    set f [open $elf rb]; fconfigure $f -translation binary
    set d [read $f]; close $f
    if {[string range $d 0 3] ne "\x7fELF"} { error "gecersiz ELF: $elf" }
    binary scan $d @28iu e_phoff
    binary scan $d @42su e_phentsize
    binary scan $d @44su e_phnum
    array set img {}
    for {set i 0} {$i < $e_phnum} {incr i} {
        set off [expr {$e_phoff + $i*$e_phentsize}]
        binary scan $d "@${off}iuiuiuiuiu" p_type p_offset p_vaddr p_paddr p_filesz
        if {$p_type != 1 || $p_filesz == 0} continue
        set seg [string range $d $p_offset [expr {$p_offset + $p_filesz - 1}]]
        binary scan $seg cu* bytes
        set a $p_paddr
        foreach b $bytes { set img($a) $b; incr a }
    }
    emit_mem img $imem 0x00000000 0x10000
    emit_mem img $dmem 0x10000000 0x10000
    puts "FPGA: ELF -> mem ([array size img] bayt)"
}
proc emit_mem {imgName out base size} {
    upvar 1 $imgName img
    set fo [open $out w]
    for {set w 0} {$w < [expr {$size/4}]} {incr w} {
        set word 0
        for {set bi 0} {$bi < 4} {incr bi} {
            set addr [expr {$base + $w*4 + $bi}]
            if {[info exists img($addr)]} { set word [expr {$word | ($img($addr) << (8*$bi))}] }
        }
        puts $fo [format %08x $word]
    }
    close $fo
}
proc run_ok {run} {
    if {[get_property PROGRESS [get_runs $run]] ne "100%"} {
        error "$run basarisiz: [get_property DIRECTORY [get_runs $run]]/runme.log"
    }
}

if {![file exists $root/build/aes_sca.elf]} { error "build/aes_sca.elf yok - once run_all.bat" }
set imem $root/build/aes_sca_imem.mem
set dmem $root/build/aes_sca_dmem.mem
elf_to_mem $root/build/aes_sca.elf $imem $dmem

create_project -force hornet_aes_fpga $root/vivado_fpga -part xc7a100tcsg324-1
set rtl [list]
foreach g {rtl/core/*.v rtl/fpu/*.v rtl/soc/*.v} { foreach f [glob -nocomplain $root/$g] { lappend rtl $f } }
lappend rtl $root/fpga/hornet_nexys4ddr_top.v
add_files -norecurse $rtl
add_files -norecurse [list $imem $dmem]
set_property include_dirs [list $root/rtl/core $root/rtl/fpu] [get_filesets sources_1]
set_property top hornet_nexys4ddr_top [get_filesets sources_1]
add_files -fileset constrs_1 -norecurse $root/fpga/hornet_nexys4ddr.xdc

add_files -fileset sim_1 -norecurse $root/fpga/tb_hornet_nexys4ddr_top.sv
set_property include_dirs [list $root/rtl/core $root/rtl/fpu] [get_filesets sim_1]
set_property top tb_hornet_nexys4ddr_top [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {all} -objects [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# ---- kart tepe modulu simulasyonu (gercek baud)
launch_simulation -simset sim_1 -mode behavioral
close_sim -force
set log [file join $root vivado_fpga hornet_aes_fpga.sim sim_1 behav xsim simulate.log]
file copy -force $log $root/reports/sim_fpga_top.log
set fh [open $log r]; set txt [read $fh]; close $fh
if {[string first "SIM_RESULT: PASS" $txt] < 0} { error "Tepe modul simulasyonu basarisiz: reports/sim_fpga_top.log" }
puts "### SIMULASYON BASARILI: tb_hornet_nexys4ddr_top"

# ---- sentez + implementasyon + bitstream
launch_runs synth_1 -jobs 4
wait_on_run synth_1
run_ok synth_1
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
run_ok impl_1

open_run impl_1
report_timing_summary -max_paths 10 -file $root/reports/fpga_timing_summary.rpt
report_utilization -file $root/reports/fpga_utilization.rpt
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
file copy -force [file join $root vivado_fpga hornet_aes_fpga.runs impl_1 hornet_nexys4ddr_top.bit] $root/output/hornet_aes_sw.bit
puts "### TAMAMLANDI  WNS=$wns ns"
puts "### Bitstream: $root/output/hornet_aes_sw.bit"
