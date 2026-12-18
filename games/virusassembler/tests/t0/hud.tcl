# T0 · the HUD's arithmetic and words (lib/hud.tcl).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixture.tcl]
package require virusassembler::hud
package require virusassembler::players
package require vmdkit::json
testkit begin hud
set H ::virusassembler::hud
set G ::virusassembler::game
set P ::virusassembler::players
foreach {w h hh d want} {1100 700 6.0 -2.0 {0.0471429 0.03} 700 1100 6.0 -2.0 {0.0190909 0.03} 1200 750 4.0 -1.0 {0.0426667 0.0266667}} {
    foreach g [dict values [${H}::layout $w $h $hh $d]] x $want { testkit near "hud_layout: $w × $h, height $hh, distance $d" $g $x 1e-6 }
}
foreach e $vatest::ENTRIES {
    set l [vatest::level $e]
    set cells [${H}::net_points $l {0.2 0.1 0.5 0.3}]
    set out 0
    foreach p $cells { foreach {x y} $p { if {$x < 0.2 - 1e-9 || $x > 0.5 + 1e-9 || $y < 0.1 - 1e-9 || $y > 0.3 + 1e-9} { incr out } } }
    testkit same "hud_net_$e: a cell a capsomer, all in the box" [list [llength $cells] $out [lmap p $cells {expr {[llength $p] / 2}}]] [list [dict get $l n] 0 [dict get $l ring]]
}
testkit same "hud_words: the time" [lmap t {0 9.87 65.44 754.36} {${H}::clock_words $t}] {0:00.0 0:09.9 1:05.4 12:34.4}
set l [vatest::level 1QGT]
set g [${G}::start $l calm 2]
set g [${G}::dock $g {*}[${P}::choose $g best]]
set g [${G}::dock $g {*}[${P}::choose $g best]]
set seen [dict create]
dict for {sites x} [${G}::places_of $g] { lassign [${H}::place_words $g {*}[lindex [dict get $x at] 0]] words shade; dict set seen $shade $words }
foreach s [${G}::stands $g] { foreach sp {0 1 2 3 4 5} { if {![dict get [${G}::here $g $s $sp] fits]} { lassign [${H}::place_words $g $s $sp] words shade; dict set seen $shade $words } } }
testkit check "hud_words: a place that holds, one that will tremble, one that does not fit ($seen)" {[lsort [dict keys $seen]] eq {green red yellow} && [string match "* bonds: holds" [dict get $seen green]] && [string match "* will tremble" [dict get $seen yellow]] && [dict get $seen red] eq "does not fit"}
testkit same "hud_words: one bond" [${H}::bonds_words 1 1] "1 bond: holds"
testkit same "hud_words: the first piece" [${H}::bonds_words 0 1] "anywhere will do"
testkit same "hud_words: what wins gold and silver" [list [${H}::marks_words $l clock] [${H}::marks_words $l calm]] {{gold 1:36  silver 3:12} {gold 18  silver 23}}
testkit done -min 16
