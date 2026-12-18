# T0 · the balance (the design's table): docking well beats docking fast, in both
# modes, on levels 2 to 5. Scripted players, 40 deals each: best docks where the most
# bonds are, glance takes the best of three places, anywhere does not look.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixture.tcl]
package require virusassembler::game
package require virusassembler::players
package require virusassembler::level
package require vmdkit::json
testkit begin balance
set P ::virusassembler::players
proc median {v} { lindex [lsort -real $v] [expr {[llength $v] / 2}] }
# (the larger shells take long in Tcl: fewer deals)
foreach {e deals par} {3DKT 40 4 1CWP 40 12 1QGT 40 16 3E8K 12 27 3J3Y 12 26} {
    set l [vatest::level $e]
    testkit check "par_$e: as the design has it ([dict get $l par])" {abs([dict get $l par] - $par) <= 1}
    foreach who {best glance anywhere} { set n($who) {}; for {set s 1} {$s <= $deals} {incr s} { lappend n($who) [dict get [${P}::whole $l calm $who 0 $s] score] } }
    testkit note "balance_$e: calm, pieces: best [median $n(best)] glance [median $n(glance)] anywhere [median $n(anywhere)]"
    if {$e eq "3DKT"} {
        testkit check "balance_$e: all close it" {[median $n(best)] <= [median $n(anywhere)]}
        continue
    }
    testkit check "balance_$e: best < glance < anywhere" {[median $n(best)] < [median $n(glance)] && [median $n(glance)] < [median $n(anywhere)]}
    foreach {who sec} {glance 7 anywhere 4} {
        set lost($who) 0; set won($who) 0
        for {set s 1} {$s <= $deals} {incr s} {
            set r [${P}::whole $l clock $who $sec $s]
            if {[dict get $r over] eq "lost"} { incr lost($who) } elseif {[dict get $r medal] in {gold silver}} { incr won($who) }
        }
    }
    testkit note "balance_$e: the clock, of $deals: glance at 7 s lost $lost(glance), won $won(glance); anywhere at 4 s lost $lost(anywhere), won $won(anywhere)"
    testkit check "balance_$e: looking loses less, and wins more" {$lost(glance) <= $lost(anywhere) && $won(glance) >= $won(anywhere)}
}
testkit done -min 14
