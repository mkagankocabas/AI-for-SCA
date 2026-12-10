# ==============================================================================
# create_project.tcl  -  DONANIM AES SCA hedefi icin Vivado projesi
#   vivado -mode batch -source scripts/create_project.tcl
# ==============================================================================
set script_dir [file dirname [file normalize [info script]]]
set root       [file normalize [file join $script_dir ..]]
set proj_name  aes_sca_hw
set proj_dir   [file join $root vivado]
set part       xc7a100tcsg324-1

create_project $proj_name $proj_dir -part $part -force
set_property target_language    Verilog [current_project]
set_property simulator_language Verilog [current_project]

# Sentezlenebilir kaynaklar (MMIO wrapper sim/entegrasyon icin dahil)
add_files -norecurse -fileset sources_1 [list \
    [file join $root rtl aes128_core.v] \
    [file join $root rtl uart_rx.v] \
    [file join $root rtl uart_tx.v] \
    [file join $root rtl aes_sca_top.v] \
    [file join $root rtl aes_mmio.v] ]
set_property top aes_sca_top [get_filesets sources_1]

add_files -norecurse -fileset constrs_1 [file join $root constraints nexys4ddr_sca.xdc]

add_files -norecurse -fileset sim_1 [list \
    [file join $root tb tb_aes128_core.v] \
    [file join $root tb tb_aes_sca_top.v] ]
set_property top     tb_aes128_core [get_filesets sim_1]
set_property top_lib xil_defaultlib [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {all} -objects [get_filesets sim_1]

update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "Proje olusturuldu: [file join $proj_dir $proj_name.xpr]"
