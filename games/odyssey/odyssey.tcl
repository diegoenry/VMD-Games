# odyssey — a rescue in the blood that shrinks into a red cell, among its hemoglobins, in
# VMD's window. It needs VMD and the repository's shared code, nothing else; docs/commands.md
# describes the commands, docs/facts.md where the facts told after a rescue come from.

package require Tcl 8.6-
package require odyssey::drive 0.1

package require vmdgames::arcade 0.1

namespace eval ::odyssey { variable version 0.1.0 }
# (version, stop, press, pause, sound, calm, gamepad, records, gui and from_display are the
# part's)
::vmdgames::arcade::use command ::odyssey {
    NAME odyssey
    SUBCOMMANDS {play press pause stop status sound calm gamepad records gui version}
    ACTIONS {left right up down act faster slower focus go pause lab 1 2 3}
    WORDS {action action play}
    KINDS 3
    MENU {Odyssey odyssey2}
}

# The game opened at its title, at a difficulty, 1 to 3; without one, the one flown last.
proc ::odyssey::cmd_play {args} { ::odyssey::drive::start [Chosen difficulty 3 $::odyssey::drive::Last $args] }

# Where the game is.
proc ::odyssey::cmd_status {args} {
    if {[llength $args]} { Usage status }
    set st [::odyssey::drive::status]
    if {[dict get $st state] eq "closed"} { return $st }
    set out [dict create state [dict get $st state] difficulty [expr {[dict get $st level] + 1}] leg [expr {[dict get $st index] + 1}]]
    foreach {name k} {s s length length air air shields lives charges charges done made quota quota
            golds golds retries retries medal medal sound sound gamepad gamepad} { dict set out $name [dict get $st $k] }
    dict set out score [expr {[dict get $st bank] + [dict get $st points] * ([dict get $st state] in {flight paused scene})}]
    dict set out calm [lindex {off on} [dict get $st calm]]
    return $out
}

package provide odyssey 0.1.0
::odyssey::Menu
