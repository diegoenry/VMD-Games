# kinesinrun::track — a run kept so that it can be shown again (pure Tcl): the keys with
# the step they came at, and the state each second. The rules give the same run for the
# same keys and steps, so any part of it can be played from the second before.
#
# A track: {steps n keys {step {key …}} marks {step state …} events {{step kind} …}}.

package require Tcl 8.6-
package require kinesinrun::rules 0.1

namespace eval ::kinesinrun::track {
    variable STEP [expr {1 / 120.0}]   ;# s: a step of the game
    variable SHOWN 480                 ;# steps of a replay: 4 s
    variable WORTH {pickup 1 smash 2 mega 1 shielded 1 clear 0.25}
}

proc ::kinesinrun::track::new {st} { dict create steps 0 keys {} marks [list 0 $st] events {} }

# A key acted on now, with the events it gave; a step made.
proc ::kinesinrun::track::key {var key events} {
    upvar 1 $var t
    dict update t keys keys { dict lappend keys [dict get $t steps] $key }
    Note t $events
}
proc ::kinesinrun::track::stepped {var st events} {
    upvar 1 $var t
    dict incr t steps
    if {[dict get $t steps] % 120 == 0} { dict lappend t marks [dict get $t steps] $st }
    if {[llength $events]} { Note t $events }
}
proc ::kinesinrun::track::Note {var events} {
    upvar 1 $var t
    variable WORTH
    foreach e $events { if {[dict exists $WORTH [lindex $e 0]]} { dict lappend t events [list [dict get $t steps] [lindex $e 0]] } }
}

# The steps worth showing, {from to}: the 4 s in which most happened, the later of two
# alike; the last 4 s when nothing did.
proc ::kinesinrun::track::moment {t} {
    variable SHOWN
    variable WORTH
    set last [dict get $t steps]
    if {$last <= $SHOWN} { return [list 0 $last] }
    set best 0
    set at [list [expr {$last - $SHOWN}] $last]
    set events [dict get $t events]
    foreach e $events {
        # (half a second is left after the last thing)
        set to [expr {max($SHOWN, min($last, [lindex $e 0] + 60))}]
        set from [expr {$to - $SHOWN}]
        set sum 0
        foreach o $events { if {[lindex $o 0] >= $from && [lindex $o 0] <= $to} { set sum [expr {$sum + [dict get $WORTH [lindex $o 1]]}] } }
        if {$sum >= $best} { set best $sum; set at [list $from $to] }
    }
    return $at
}

# The state at a step; the state and events of the step after it.
proc ::kinesinrun::track::at {t c step} {
    set st ""
    foreach {n mark} [dict get $t marks] { if {$n <= $step} { set from $n; set st $mark } }
    for {set i $from} {$i < $step} {incr i} { lassign [next $t $c $st $i] st }
    return $st
}
proc ::kinesinrun::track::next {t c st step} {
    variable STEP
    set all {}
    if {[dict exists $t keys $step]} {
        foreach k [dict get $t keys $step] { lassign [::kinesinrun::rules::press $st $c $k] st ev; lappend all {*}$ev }
    }
    lassign [::kinesinrun::rules::step $st $c $STEP] st ev
    list $st [concat $all $ev]
}

package provide kinesinrun::track 0.1.0
