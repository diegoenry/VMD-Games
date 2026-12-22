# kinesinrun::sound — what is heard: the arcade part of that name, and what each event of
# this game sounds like.

package require Tcl 8.6-
package require vmdgames::arcade 0.1
package require kinesinrun::records 0.1

::vmdgames::arcade::use sound ::kinesinrun::sound [list TITLE "Kinesin Run" \
    HERE [file dirname [file dirname [file normalize [info script]]]]]
namespace eval ::kinesinrun::sound { namespace export heard }

proc ::kinesinrun::sound::names {} {
    concat {step0 step1 jump mega land hit glass smash boost gate last win lose pause} \
        [lmap i {1 2 3 4 5 6 7 8} { set i pickup$i }] [lmap i {1 2 3 4} { set i music$i }]
}

# An event of the rules, at a state.
proc ::kinesinrun::sound::heard {event st} {
    switch [lindex $event 0] {
        step { Play step[lindex $event 1] 0.22 }
        jump { Play jump 0.6 }
        mega { Play mega 0.9 }
        land { Play land [format %.2f [expr {min(1.0, 0.2 + [lindex $event 1] / 16.0)}]] }
        pickup { Play pickup[expr {max(1, min(8, [dict get $st combo]))}] 0.7 }
        hit { Play hit 1.0; if {![muted]} { Say dip } }
        shielded { Play glass 0.9 }
        smash { Play smash 0.9 }
        boost { Play boost 0.8 }
        leg { Play gate 0.8; leg [lindex $event 1] }
        lastlife { Play last 0.8; leg 1 }
        won { Play win 1.0; quiet }
        lost { Play lose 0.9; quiet }
    }
}

package provide kinesinrun::sound 0.1.0
