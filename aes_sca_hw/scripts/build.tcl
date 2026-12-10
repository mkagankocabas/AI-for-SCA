# ==============================================================================
# build.tcl  -  Tam akis: proje + 2 simulasyon + sentez + yerlesim + bitstream
#   vivado -mode batch -source scripts/build.tcl            (tam akis)
#   vivado -mode batch -source scripts/build.tcl -tclargs sim   (yalniz simulasyon)
# Cikti: output/aes_sca_hw.bit ,  raporlar: reports/
# ==============================================================================
set script_dir [file dirname [file normalize [info script]]]
set only_sim 0
if {[info exists argv] && [lsearch -exact $argv sim] >= 0} { set only_sim 1 }
source [file join $script_dir create_project.tcl]

set rep_dir [file join $root reports]
set out_dir [file join $root output]
file mkdir $rep_dir
file mkdir $out_dir

proc run_failed {run} {
    global proj_dir proj_name
    set rl [file join $proj_dir $proj_name.runs $run runme.log]
    set msg "$run basarisiz. Ayrinti: $rl"
    if {[file exists $rl]} {
        set fh [open $rl r]; set t [read $fh]; close $fh
        if {[string match -nocase "*valid license was not found*" $t]} {
            set msg "LISANS HATASI: Vivado 2026.1 sentez icin 'BASIC' lisans dosyasi ister.\
                     README > 'Vivado lisansi' bolumune bakin. Simulasyonlar reports/ altinda PASS."
        }
    }
    error $msg
}

# ---- Simulasyonlar ----
set sim_ok 1
foreach tb {tb_aes128_core tb_aes_sca_top} {
    set_property top $tb [get_filesets sim_1]
    update_compile_order -fileset sim_1
    launch_simulation -simset sim_1 -mode behavioral
    close_sim -force
    set log [file join $proj_dir $proj_name.sim sim_1 behav xsim simulate.log]
    file copy -force $log [file join $rep_dir sim_$tb.log]
    set fh [open $log r]; set txt [read $fh]; close $fh
    if {[string first "SIM_RESULT: PASS" $txt] >= 0} {
        puts "### SIMULASYON BASARILI: $tb"
    } else {
        puts "### SIMULASYON BASARISIZ: $tb"; set sim_ok 0
    }
}
set_property top tb_aes128_core [get_filesets sim_1]
update_compile_order -fileset sim_1
if {!$sim_ok} { error "Simulasyon basarisiz. Ayrinti: reports/sim_*.log" }
if {$only_sim} { puts "### Yalniz simulasyon istendi; tamamlandi."; return }

# ---- Sentez ----
launch_runs synth_1 -jobs 4
catch { wait_on_run synth_1 }
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} { run_failed synth_1 }

# ---- Yerlesim + bitstream ----
launch_runs impl_1 -to_step write_bitstream -jobs 4
catch { wait_on_run impl_1 }
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} { run_failed impl_1 }

# ---- Raporlar ----
open_run impl_1
report_timing_summary -max_paths 10 -file [file join $rep_dir timing_summary.rpt]
report_utilization -file [file join $rep_dir utilization.rpt]
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set bit_src [file join $proj_dir $proj_name.runs impl_1 aes_sca_top.bit]
file copy -force $bit_src [file join $out_dir aes_sca_hw.bit]
puts "### TAMAMLANDI  WNS=$wns ns"
puts "### Bitstream: [file join $out_dir aes_sca_hw.bit]"
