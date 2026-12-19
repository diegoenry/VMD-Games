# T0 · the track's colours: the value each sample takes in the rainbow,
# hydrophobicity and B-factor modes, as the website's _computeSampleColors
# takes it (tests/fixtures/case_*.json), and the VMD colour each value gets.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark::track
package require foldpark::colors
testkit begin colors
set K ::foldpark::colors

testkit same colors_modes [${K}::modes {chain {isChromosome 0}}] {ss rainbow hydro bfactor}
foreach c [::fptest::cases] {
    set ref [::fptest::fixture $c]
    set in [dict get $ref input]
    set opts [dict get $in options]
    set t [::foldpark::track::build [::fptest::structure $c] [dict get $in chainId] \
        -smoothing [dict get $opts smoothing] -closed [dict get $opts closeLoop]]
    set stride [dict get $ref track stride]
    foreach mode {rainbow hydro bfactor} {
        set mine {}
        set all [${K}::values $t $mode]
        for {set i 0} {$i < [llength $all]} {incr i $stride} { lappend mine [lindex $all $i] }
        set worst 0.0
        set liftsAgree 1
        foreach a $mine b [dict get $ref colors $mode] {
            if {$b eq ""} {
                if {$a ne "LIFT"} { set liftsAgree 0 }
            } else {
                set worst [expr {max($worst, abs($a - $b))}]
            }
        }
        testkit near ${c}_$mode $worst 0 1e-6
        testkit check ${c}_${mode}_lift {$liftsAgree}
    }
    set ss [${K}::values $t ss]
    testkit same ${c}_ss [lsort -unique $ss] [lsort -unique [lmap m [dict get $t sampleMeta] {dict get $m ss}]]
}
testkit same colors_vmd_rainbow_0 [${K}::vmd 0.0 rainbow] 33
testkit same colors_vmd_rainbow_1 [${K}::vmd 1.0 rainbow] 1056
testkit same colors_vmd_half [${K}::vmd 0.5 hydro] [expr {33 + int(0.5 * 1023)}]
testkit same colors_vmd_helix [${K}::vmd HELIX ss] magenta
testkit same colors_vmd_ss [lmap s {SHEET LOOP DNA LIFT} {${K}::vmd $s ss}] {yellow cyan purple silver}
testkit same colors_vmd_lift_value [${K}::vmd LIFT bfactor] silver
testkit err colors_mode_refused {${K}::values $t sideways} *sideways* {FOLDPARK VALUE*}
testkit done -min 80
