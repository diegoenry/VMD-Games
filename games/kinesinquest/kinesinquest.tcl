# kinesinquest — a platformer: a motor protein that is small and folded alone, and big while it
# carries a cargo. In a window of its own, with a game controller or the keyboard. It needs
# Tk and the repository's shared code, nothing else; docs/commands.md describes the commands,
# docs/facts.md where the facts told come from.

package require Tcl 8.6-
package require kinesinquest::drive 0.1

package require vmdgames::arcade 0.1

namespace eval ::kinesinquest { variable version 0.1.0 }
# (version, stop, press, release, sound, calm, gamepad, records and gui are the part's)
::vmdgames::arcade::use command ::kinesinquest [list \
    NAME kinesinquest \
    SUBCOMMANDS {gui play press release stop status sound calm gamepad records version} \
    ACTIONS $::kinesinquest::drive::NAMES \
    WORDS {name key gui} \
    KINDS [llength [::kinesinquest::level::names]] \
    MENU {"Kinesin Quest" kinesinquest}]

# A level, from its start, whether or not it was reached yet.
proc ::kinesinquest::cmd_play {args} {
    variable KINDS
    if {[llength $args] != 1} { Usage "play level" }
    set n [lindex $args 0]
    if {![string is integer -strict $n] || $n < 1 || $n > $KINDS} { Fail VALUE "play: a level is 1 to $KINDS, not \"$n\"" }
    Open play
    ::kinesinquest::drive::play_level [expr {$n - 1}]
    return ""
}

# Where the game is.
proc ::kinesinquest::cmd_status {args} {
    if {[llength $args]} { Usage status }
    set st [::kinesinquest::drive::status]
    if {[dict exists $st level]} { dict set st level [expr {[dict get $st level] + 1}] }
    foreach k {sound calm} { dict set st $k [lindex {off on} [dict get $st $k]] }
    return $st
}

package provide kinesinquest 0.1.0
::kinesinquest::Menu
