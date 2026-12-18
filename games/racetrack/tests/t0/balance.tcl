# T0 · the balance: driving well pays, on the plugin's own circuits with their
# hills and slippery road (the design's table, "How we know it worked"). A
# change that makes crashing pay again fails here.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests residues.tcl]
package require racetrack::circuit
package require racetrack::features
package require racetrack::driver
testkit begin balance

foreach {id chain} {1UBQ A 1MBN {} 1EMA A 1CLL {} 1AOI A 1UBQ_CA {}} {
    set residues [rtest::residues $id.pdb $chain]
    set c [::racetrack::car::ready [::racetrack::circuit::build $residues \
        [::racetrack::features::flex [lmap r $residues {dict get $r b}] bfactor]]]
    set laps [::racetrack::driver::laps_for [dict get $c n]]
    foreach who $::racetrack::driver::NAMES { set raced($who) [::racetrack::driver::race $c $who $laps] }
    set best [dict get $raced(expert) t]
    foreach who $::racetrack::driver::NAMES { set behind($who) [expr {100.0 * ([dict get $raced($who) t] / $best - 1)}] }
    testkit note [format "%-8s %4d m × %d: expert %.1f s, careful %+.1f%%, flat-out %+.1f%%, hands-off %+.0f%%, boost %+.1f%%" \
        $id [dict get $c n] $laps $best $behind(careful) $behind(flat-out) $behind(hands-off) $behind(boost)]
    testkit check "balance_careful_$id: 3% behind the expert or more" {$behind(careful) >= 3}
    testkit check "balance_flatout_$id: 5% behind the expert or more" {$behind(flat-out) >= 5}
    testkit check "balance_flatout_$id: never ahead of the careful one" {$behind(flat-out) >= $behind(careful)}
    testkit check "balance_handsoff_$id: half as long again, or never there" {$behind(hands-off) >= 50}
    testkit check "balance_boost_$id: from 1% slower to 16% faster" {$behind(boost) <= 1 && $behind(boost) >= -16}
    testkit same "balance_falls_$id: the expert and the careful one never fall" [list [dict get $raced(expert) fall] [dict get $raced(careful) fall]] {0 0}
    # every loop and jump from its restart, 60 m before it at 18 m/s
    set stuck {}
    foreach o [dict get $c stands] {
        set car [dict replace [::racetrack::car::new 9] s [expr {[dict get $c n] + [lindex $o 1] - 60.0}] v 18.0 lap 1]
        set brief [::racetrack::driver::brief expert $c]
        for {set i 0} {$i < 900 && [dict get $car s] < [dict get $c n] + [lindex $o 1] + 1} {incr i} {
            lassign [::racetrack::driver::input expert $brief $car $c] in car
            set car [::racetrack::car::tick $car $in $c]
            if {[dict get $car down] > 0} { lappend stuck $o; break }
        }
    }
    testkit same "balance_restart_$id: every loop and jump made from its restart" $stuck {}
}
testkit done -min 42
