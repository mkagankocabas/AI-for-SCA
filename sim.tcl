# ============================================================================
# sim.tcl - HORNET SoC uzerinde YAZILIM AES-128 davranissal simulasyonu (xsim)
#   vivado -mode batch -source sim.tcl
# Python GEREKMEZ: ELF->hex ve ciphertext karsilastirmasi burada (tcl) yapilir.
# Sentez/lisans GEREKMEZ.
# ============================================================================
set here [file normalize [file dirname [info script]]]
cd $here
file mkdir $here/reports

# ---------------------------------------------------------- ELF32 -> $readmemh
# PT_LOAD bolutlerini p_paddr'a gore yerlestirir (scripts/elf2hex.py ile ayni mantik)
proc elf_to_hex {elf imem dmem} {
    set f [open $elf rb]; fconfigure $f -translation binary
    set d [read $f]; close $f
    if {[string range $d 0 3] ne "\x7fELF"} { error "gecersiz ELF: $elf" }
    binary scan $d @28iu  e_phoff
    binary scan $d @42su  e_phentsize
    binary scan $d @44su  e_phnum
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
    emit_hex img $imem 0x00000000 0x10000
    emit_hex img $dmem 0x10000000 0x10000
    puts "SIM: ELF -> hex tamam ([array size img] bayt yuklendi)"
}
proc emit_hex {imgName out base size} {
    upvar 1 $imgName img
    set nwords [expr {$size/4}]
    set fo [open $out w]
    for {set w 0} {$w < $nwords} {incr w} {
        set word 0
        for {set bi 0} {$bi < 4} {incr bi} {
            set addr [expr {$base + $w*4 + $bi}]
            if {[info exists img($addr)]} { set word [expr {$word | ($img($addr) << (8*$bi))}] }
        }
        puts $fo [format %08x $word]
    }
    close $fo
}

if {![file exists $here/build/aes_sca.elf]} { error "build/aes_sca.elf yok - once derleme gerekli" }
elf_to_hex $here/build/aes_sca.elf $here/build/aes_sca.imem.hex $here/build/aes_sca.dmem.hex

# ---------------------------------------------------------- Vivado projesi + sim
set part "xc7a100tcsg324-1"
set proj "sim_prj"
set pdir "$here/vivado_sim"
create_project -force $proj $pdir -part $part

set rtl [list]
foreach g [list rtl/core/*.v rtl/fpu/*.v rtl/soc/*.v] {
    foreach f [glob -nocomplain $here/$g] { lappend rtl $f }
}
add_files -norecurse $rtl
set_property include_dirs [list $here/rtl/core $here/rtl/fpu] [get_filesets sources_1]

add_files -fileset sim_1 -norecurse $here/tb/soc_tb.sv
set_property include_dirs [list $here/rtl/core $here/rtl/fpu] [get_filesets sim_1]
set_property top soc_tb [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

set imem "$here/build/aes_sca.imem.hex"
set dmem "$here/build/aes_sca.dmem.hex"
set uin  "$here/test/uart_in.bin"
set popts "-testplusarg imem=$imem -testplusarg dmem=$dmem"
append popts " -testplusarg uart_in=$uin -testplusarg uart_in_block=35 -testplusarg uart_in_wait=1"
append popts " -testplusarg uart_hex -testplusarg timeout=200000"
set_property -name {xsim.simulate.xsim.more_options} -value $popts -objects [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {all} -objects [get_filesets sim_1]

puts "SIM: plusargs = $popts"
puts "SIM: davranissal simulasyon basliyor..."
launch_simulation -simset sim_1 -mode behavioral
close_sim -force

# ---------------------------------------------------------- UART bayt cikar + karsilastir
set slog "$pdir/$proj.sim/sim_1/behav/xsim/simulate.log"
if {[file exists $slog]} { file copy -force $slog $here/reports/simulate.log }
set bytes {}
if {[file exists $slog]} {
    set fh [open $slog r]; set txt [read $fh]; close $fh
    foreach ln [split $txt "\n"] {
        if {[regexp {UART byte ([0-9a-fA-F][0-9a-fA-F])} $ln -> hx]} { lappend bytes [string tolower $hx] }
    }
}
# beklenen
set ef [open $here/test/expected.txt r]; set exp [string tolower [read $ef]]; close $ef
set exp [regexp -all -inline {[0-9a-f][0-9a-f]} $exp]

set res {}
proc R {s} { global res; lappend res $s; puts $s }
R "Beklenen ([llength $exp] bayt): [join $exp { }]"
R "Alinan   ([llength $bytes] bayt): [join $bytes { }]"
R ""
set ok 1
proc chk {name a e} { global ok; set g [expr {$a eq $e}]; if {!$g} {set ok 0}; R "  \[[expr {$g?{OK}:{XX}}]\] $name  alinan=[join $a { }]  beklenen=[join $e { }]" }
if {[llength $bytes] < 3} {
    R "  \[XX\] 3 bayttan az alindi (acilis 'R' bile yok)"; set ok 0
} else {
    set b0 [lindex $bytes 0]
    if {$b0 eq "52"} { R "  \[OK\] boot self-test  alinan=52 ('R' PASS)" } else { R "  \[XX\] boot self-test  alinan=$b0 (beklenen 52 'R'); 58='X' self-test FAIL"; set ok 0 }
    chk "ping 'H'     " [lrange $bytes 1 1]  [lrange $exp 1 1]
    chk "key  'K'     " [lrange $bytes 2 2]  [lrange $exp 2 2]
    if {[llength $bytes] >= 19} { chk "ciphertext #1" [lrange $bytes 3 18]  [lrange $exp 3 18] } else { R "  \[XX\] ciphertext #1 eksik"; set ok 0 }
    if {[llength $bytes] >= 35} { chk "ciphertext #2" [lrange $bytes 19 34] [lrange $exp 19 34] } else { R "  \[XX\] ciphertext #2 eksik"; set ok 0 }
}
R ""
R "SIM_RESULT: [expr {$ok?{PASS}:{FAIL}}]"
set rf [open $here/reports/RESULT.txt w]; puts $rf [join $res "\n"]; close $rf
puts "SIM: bitti. reports/RESULT.txt yazildi."
