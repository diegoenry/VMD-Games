# T0 · the contact map and the guided stops, as the website's
# contactMapMath.js and tourStops.js make them (tests/fixtures/case_*.json):
# every bin of the map, the pairs counted, and each stop's place, label,
# kind, title and text word for word.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark::track
package require foldpark::contacts
package require foldpark::tour
testkit begin contacts_tour

foreach c [::fptest::cases] {
    set ref [::fptest::fixture $c]
    set in [dict get $ref input]
    set opts [dict get $in options]
    set t [::foldpark::track::build [::fptest::structure $c] [dict get $in chainId] \
        -smoothing [dict get $opts smoothing] -closed [dict get $opts closeLoop]]
    set xyz [::foldpark::contacts::coords [dict get $t residues]]
    set map [::foldpark::contacts::map $xyz]
    set want [dict get $ref contacts]
    set B [dict get $map bins]
    testkit same ${c}_bins $B [dict get $want bins]
    testkit same ${c}_cutoff [dict get $map cutoff] 8
    testkit same ${c}_pairs [dict get $map pairs] [dict get $want pairs]
    set rows {}
    set occ [dict get $map occupied]
    for {set r 0} {$r < $B} {incr r} { lappend rows [join [lrange $occ [expr {$r * $B}] [expr {($r + 1) * $B - 1}]] ""] }
    testkit same ${c}_map $rows [dict get $want rows]

    set stops [::foldpark::tour::stops $t]
    set wantStops [dict get $ref stops]
    testkit same ${c}_stop_count [llength $stops] [llength $wantStops]
    foreach k {label kind title text partnerLabel} {
        testkit same ${c}_stop_$k [lmap s $stops {dict get $s $k}] [lmap s $wantStops {dict get $s $k}]
    }
    set M [dict get $t M]
    set worst 0.0
    foreach s $stops w $wantStops {
        set worst [expr {max($worst, abs([dict get $s u] - [dict get $w u]))}]
        foreach k {partnerU} {
            if {([dict get $s $k] eq "") != ([dict get $w $k] eq "")} { set worst Inf }
            if {[dict get $w $k] ne ""} { set worst [expr {max($worst, abs([dict get $s $k] - [dict get $w $k]))}] }
        }
    }
    testkit check ${c}_stop_u {$worst <= 1.0 / $M}
}

set t [::foldpark::track::build [::fptest::structure 1UBQ_A_s62_c] A]
set xyz [::foldpark::contacts::coords [dict get $t residues]]
set p [::foldpark::contacts::partners $xyz 10]
testkit check contacts_partners_gap {[llength $p] > 0 && [lsearch -all -inline -not [lmap j $p {expr {abs($j - 10) >= 4}}] 1] eq ""}
testkit same contacts_partners_outside [::foldpark::contacts::partners $xyz -1] ""
set chain [dict get $t chain]
testkit same tour_label_protein [::foldpark::tour::residue_label $chain {resName ALA resSeq 23 iCode ""}] "Ala 23"
testkit same tour_label_nucleic [::foldpark::tour::residue_label [dict replace $chain isNucleic 1] {resName DA resSeq 5 iCode B}] "DA 5B"
testkit same tour_tofixed_tie [::foldpark::tour::tofixed 2.25 1] 2.3
testkit same tour_tofixed_below [::foldpark::tour::tofixed 0.15 1] 0.1
testkit same tour_thousands [::foldpark::tour::thousands 1234567] 1,234,567
testkit done -min 120
