# odyssey::track — a leg kept so that it can be shown again (pure Tcl): the arcade part of
# that name, over whole states of the rescue. A leg has a track of its own; the replay is the
# best four seconds of the last two.

package require Tcl 8.6-
package require odyssey::rescue 0.1
package require vmdgames::arcade 0.1

::vmdgames::arcade::use track ::odyssey::track {WORTH {kite 8 exit 3 oxygen 2 near 2 decoy 1 gate 2 item 1}}
# (what they need beside the state is nothing)
proc ::odyssey::track::Press {run c key} { ::odyssey::rescue::press $run $key }
proc ::odyssey::track::Step {run c} { variable STEP; ::odyssey::rescue::step $run $STEP }

# The events that count for the replay, by the names of WORTH.
proc ::odyssey::track::told {events} {
    set out {}
    foreach e $events {
        foreach {what kind - room} $e break
        switch $what {
            took { lappend out [dict get {kite kite air oxygen log item kit item} $kind] }
            through { lappend out [dict get {exit exit valve gate} $kind] }
            decoy { lappend out decoy }
            passed { if {$room < 0.6} { lappend out near } }
        }
    }
    return $out
}

# The best moment of some tracks: {which from to}, the later of two alike.
proc ::odyssey::track::best {tracks} {
    variable WORTH
    set most -1
    set i 0
    foreach t $tracks {
        foreach {from to} [moment $t] break
        set sum 0
        foreach e [dict get $t events] { if {[lindex $e 0] >= $from && [lindex $e 0] <= $to} { incr sum [dict get $WORTH [lindex $e 1]] } }
        if {$sum >= $most} { set most $sum; set best [list $i $from $to] }
        incr i
    }
    return $best
}

package provide odyssey::track 0.1.0
