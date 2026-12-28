# kinesinrun — Kinesin Run: a motor protein carries its cargo along a microtubule, in VMD's
# window. It needs VMD and the repository's shared code, nothing else; docs/commands.md
# describes the commands, docs/facts.md where the facts told after a delivery come from.

package require Tcl 8.6-
package require kinesinrun::drive 0.1

package require vmdgames::arcade 0.1

namespace eval ::kinesinrun { variable version 0.1.0 }
# (version, stop, press, pause, sound, calm, records, gui and from_display are the
# part's)
::vmdgames::arcade::use command ::kinesinrun {
    NAME kinesinrun
    SUBCOMMANDS {play press pause stop status sound calm records gui version}
    ACTIONS {left right jump mega land boost go pause flyover}
    WORDS {action action play}
    KINDS 6
    MENU {"Kinesin Run"}
}

# The game opened at a circuit's title, 1 to 6; without one, the circuit played last.
proc ::kinesinrun::cmd_play {args} { ::kinesinrun::drive::start [Chosen circuit 6 $::kinesinrun::drive::Last $args] }

# Where the game is.
proc ::kinesinrun::cmd_status {args} {
    if {[llength $args]} { Usage status }
    set st [::kinesinrun::drive::status]
    if {[dict get $st state] eq "closed"} { return $st }
    set c [dict get $st circuit]
    set out [dict create state [dict get $st state] circuit [expr {[dict get $c n] + 1}]]
    foreach k {name length goal pickups} { dict set out $k [dict get $c $k] }
    foreach k {s lane life atp score count over cause medal sound} { dict set out $k [dict get $st $k] }
    # (the runner counts on past 12, and below 0)
    dict set out lane [expr {[dict get $st lane] % 13}]
    dict set out calm [lindex {off on} [dict get $st calm]]
    return $out
}

package provide kinesinrun 0.1.0
::kinesinrun::Menu
