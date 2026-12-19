# T0 · chromosome rides without VMD: the NDB text read, the track, the seat,
# the contacts, the stops and the colours, against what the website's code
# made of the same synthetic models (tests/fixtures/chrom_*.json).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark::chromosome
testkit begin chromosome
set C ::foldpark::chromosome

testkit same cases [llength [::fptest::chromosomes]] 14
foreach c [::fptest::chromosomes] {
    set s [::fptest::chromosome $c]
    set ref [::fptest::json chrom_$c.json]
    testkit same ${c}_pieces [lmap h [dict get $s chains] {dict get $h id}] [lmap p [dict get $ref parsed] {dict get $p id}]
    testkit near ${c}_scale [expr {[dict get $s scale] / [dict get $ref scale]}] 1.0 1e-9
}
foreach c {walk_s90_c short_s90_c split_s90_c loop_s90_c} {
    set beads {}
    foreach h [dict get [::fptest::chromosome $c] chains] {
        lappend beads [lmap r [dict get $h residues] {list [dict get $r resSeq] [dict get $r resName] [dict get $r startBp] [dict get $r endBp]}]
    }
    testkit same ${c}_beads $beads [lmap p [dict get [::fptest::json chrom_$c.json] parsed] {dict get $p beads}]
}
set walkText [::fptest::ndb synthetic_walk.ndb]
testkit same title [dict get [${C}::parse $walkText] title] "FoldPark test walk"
testkit same types [lmap t {0 6 A1 {} B2} {${C}::compartment $t}] {A1 NA A1 NA B2}
testkit err malformed {${C}::parse "CHROM  1 A1 X\n" bad.ndb} "bad.ndb: line 1: *" {FOLDPARK VALUE*}
testkit err not_ndb {${C}::parse "ATOM      1  CA  ALA A   1\n" a.ndb} "a.ndb: no CHROM records*" {FOLDPARK VALUE*}
testkit err empty {${C}::parse "" e.ndb} "e.ndb: no CHROM records*" {FOLDPARK VALUE*}
set same {}
for {set k 1} {$k <= 5} {incr k} { lappend same [dict create resSeq $k type A1 x 1.0 y 1.0 z 1.0 startBp "" endBp ""] }
testkit err one_point {${C}::structure [list chr1 $same]} "*no track to ride*" {FOLDPARK VALUE*}
testkit same crlf [${C}::parse [string map {\n \r\n} $walkText]] [${C}::parse $walkText]
testkit same first_model_only [${C}::parse "$walkText\nMODEL 2\n$walkText"] [${C}::parse $walkText]
# TER, a coordinate that is no number, and a number skipped each break a chain
set line {CHROM %d A1 X %d %s 0 0}
set cut {}
foreach k {1 2 3 4 5 6 7 8 9 10 11 12} {
    set x $k
    if {$k == 5} { set x nan }
    append cut [format $line $k $k $x] \n
    if {$k == 8} { append cut "TER\n" }
}
testkit same breaks [lmap h [dict get [${C}::structure [dict get [${C}::parse $cut] polymers]] chains] {dict get $h id}] {{X (1–4)} {X (9–12)}}
testkit done -min 40
