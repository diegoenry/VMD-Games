# T0 · the scripted drivers (lib/driver.tcl), on the recordings' own circuits:
# the same races as the prototype's.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixture.tcl]
package require racetrack::driver
testkit begin driver
set V ::racetrack::driver

testkit same "driver_laps: a race of about 3.5 km" [lmap n {430 1165 1750 2053 2400 2757 17000} {${V}::laps_for $n}] {3 3 2 2 1 1 1}
testkit same "driver_names" [list $::racetrack::driver::NAMES $::racetrack::driver::RIVALS] {{hands-off flat-out careful expert boost} {flat-out careful expert}}

foreach {id chain} $::rtest::FIXTURES {
    set x [rtest::fixture $id]
    set c [::racetrack::car::ready [dict filter $x key n K slope grip stands pickups]]
    foreach who $::racetrack::driver::NAMES {
        set want [dict get $x races $who]
        set got [${V}::race $c $who [dict get $x laps]]
        testkit near "driver_matches_${id}_$who: the time" [dict get $got t] [dict get $want t] 0.2
        testkit same "driver_matches_${id}_$who: falls and the fence" [list [dict get $got fall] [dict get $got wall]] [list [dict get $want fall] [dict get $want wall]]
        # ten places a second, so the recorded second's is every tenth
        set far 0.0
        foreach p [dict get $want trace] {
            lassign $p t s d
            set k [expr {int(round($t * 10))}]
            if {abs($t * 10 - $k) > 1e-6 || $k >= [llength [dict get $got trace]]} { continue }
            lassign [lindex [dict get $got trace] $k] gs - gd
            set far [expr {max($far, abs($gs - $s), abs($gd - $d))}]
        }
        testkit near "driver_matches_${id}_$who: its places" $far 0 0.5
    }
}
set seen {}
proc hear {done total} { lappend ::seen $done $total }
set x [rtest::fixture 1UBQ]
set c [::racetrack::car::ready [dict filter $x key n K slope grip stands pickups]]
${V}::race $c expert 1 hear
testkit check "driver_progress: told about every second, to the end" {[llength $seen] > 60 && [lindex $seen end] == [dict get $x n] && [lindex $seen end-1] <= [lindex $seen end]}
# a long race takes its rivals long: 36 laps of ubiquitin, 40 km
set long [${V}::race $c flat-out 36]
testkit check "driver_patience: a race of [format %.0f [dict get $long t]] s is finished" {[dict get $long t] > 1500 && [dict get $long t] < Inf && [llength [dict get $long marks]] == 36}
testkit done -min 49
