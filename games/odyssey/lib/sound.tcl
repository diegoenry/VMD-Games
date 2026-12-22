# odyssey::sound — what is heard: the arcade part of that name, and what each event of this
# game sounds like. The music has a layer more the further the rescue is; the fourth is
# Kite's own theme, from when it is found to the end.

package require Tcl 8.6-
package require vmdgames::arcade 0.1
package require odyssey::records 0.1

::vmdgames::arcade::use sound ::odyssey::sound [list TITLE Odyssey HERE [file dirname [file dirname [file normalize [info script]]]]]
namespace eval ::odyssey::sound {
    namespace export heard
    variable Low 0             ;# 1: a Focus, everything lower
}

proc ::odyssey::sound::names {} {
    concat {thrust faster slower oxygen pass near gate hit last decoy focus charge nope beat beats shrink grow kite alarm clear gold lose win pause} \
        [lmap i {1 2 3 4} { set i item$i }] [lmap i {1 2 3 4} { set i music$i }]
}

# The layers for leg index, with Kite towed or not.
proc ::odyssey::sound::layers {index towing} {
    if {$towing} { return 4 }
    lindex {1 2 2 3 3 3} $index
}

# The layers at a state of the rules (its courses 3 and 4 are both the fourth leg).
proc ::odyssey::sound::Now {st} {
    set course [dict get $st course]
    layers [expr {$course - ($course > 3)}] [dict get $st towing]
}

# Everything lower while a Focus lasts.
proc ::odyssey::sound::dimmed {on} {
    variable Low
    if {$on == $Low} return
    set Low $on
    Say "level [format %.4f [expr {[Loud] * (1 - 0.55 * $on)}]]"
}

# An event, at a state of the rules.
proc ::odyssey::sound::heard {event st} {
    lassign $event what kind i
    switch $what {
        thrust { Play thrust 0.18 }
        faster { Play faster 0.5 }
        slower { Play slower 0.45 }
        took {
            switch $kind {
                air { Play oxygen 0.8; if {[dict get $st air] >= $::odyssey::rules::LOW} { leg [Now $st] } }
                kite { Play kite 0.9; leg 4 }
                default { Play item[expr {max(1, min(4, [dict get $st made]))}] 0.7 }
            }
        }
        passed { if {[lindex $event 3] < 0.6} { Play near 0.6 } else { Play pass 0.3 } }
        through { Play gate 0.7 }
        hit { Play hit 1.0; if {![muted]} { Say dip } }
        lastshield { Play last 0.8 }
        decoy { Play decoy 0.7 }
        nope { Play nope 0.4 }
        focus { Play focus 0.7 }
        charge { Play charge 0.4 }
        beat { if {[dict get $st air] < 8} { Play beats 0.9 } else { Play beat 0.3 } }
        airlow { Play alarm 0.7; if {![dict get $st towing]} { leg 1 } }
        shrink { Play shrink 0.9 }
        grow { Play grow 0.9 }
        leg { Play [dict get {gold gold clear clear} $kind] 0.8 }
        again { Play lose 0.8; quiet }
        home { Play win 1.0 }
    }
}

package provide odyssey::sound 0.1.0
