# arcade part track — a run kept so that it can be shown again (pure Tcl): the keys with the
# step they came at, and the state each second. The rules give the same run for the same keys
# and steps, so any part of it can be played from the second before.
#
# A track: {steps n keys {step {key …}} marks {step state …} events {{step kind} …}}. The game
# adds Press st c key and Step st c, each giving {state events}; c is whatever they need.
# Setting: WORTH {event points …}.

::vmdgames::arcade::first {STEP 0.0 SHOWN 480}
# (STEP: s, a step of the game; SHOWN: steps of a replay, 4 s)
set STEP [expr {1 / 120.0}]

proc new {st} { dict create steps 0 keys {} marks [list 0 $st] events {} }

# A key acted on now, with the events it gave; a step made.
proc key {var key events} {
    upvar 1 $var t
    dict update t keys keys { dict lappend keys [dict get $t steps] $key }
    Note t $events
}

proc stepped {var st events} {
    upvar 1 $var t
    dict incr t steps
    if {[dict get $t steps] % 120 == 0} { dict lappend t marks [dict get $t steps] $st }
    if {[llength $events]} { Note t $events }
}

proc Note {var events} {
    upvar 1 $var t
    variable WORTH
    foreach e $events { if {[dict exists $WORTH [lindex $e 0]]} { dict lappend t events [list [dict get $t steps] [lindex $e 0]] } }
}

# The steps worth showing, {from to}: the 4 s in which most happened, the later of two
# alike; the last 4 s when nothing did.
proc moment {t} {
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
proc at {t c step} {
    set st ""
    foreach {n mark} [dict get $t marks] { if {$n <= $step} { set from $n; set st $mark } }
    for {set i $from} {$i < $step} {incr i} { set st [lindex [next $t $c $st $i] 0] }
    return $st
}

proc next {t c st step} {
    set all {}
    if {[dict exists $t keys $step]} {
        foreach k [dict get $t keys $step] { foreach {st ev} [Press $st $c $k] break; lappend all {*}$ev }
    }
    foreach {st ev} [Step $st $c] break
    list $st [concat $all $ev]
}
