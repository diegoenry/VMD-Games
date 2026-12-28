# druginvaders — proteins come down in waves, and each gives way to one drug only: fire the
# right one. In a window of its own, with a game controller or the keyboard. It needs Tk
# and the repository's shared code, nothing else; docs/commands.md describes the commands,
# docs/facts.md where the facts told come from.

package require Tcl 8.6-
package require druginvaders::drive 0.1

package require vmdgames::arcade 0.1

namespace eval ::druginvaders { variable version 0.1.0 }
# (version, stop, press, release, sound, calm, gamepad, records and gui are the part's)
::vmdgames::arcade::use command ::druginvaders [list \
    NAME druginvaders \
    SUBCOMMANDS {play press release stop status sound calm gamepad records gui version} \
    ACTIONS $::druginvaders::drive::NAMES \
    WORDS {name key gui} \
    KINDS 3 \
    MENU {"Drug Invaders" druginvaders2}]

# The game at its title, at a level, 1 to 3; without one, the one played last.
proc ::druginvaders::cmd_play {args} {
    set n [Chosen level 3 $::druginvaders::drive::Level $args]
    set top [cmd_gui]
    ::druginvaders::drive::start $n
    return $top
}

# Where the game is.
proc ::druginvaders::cmd_status {args} {
    if {[llength $args]} { Usage status }
    set st [::druginvaders::drive::status]
    dict set st level [expr {[dict get $st level] + 1}]
    if {[dict exists $st stage]} { dict set st stage [expr {[dict get $st stage] + 1}] }
    foreach k {sound calm} { dict set st $k [lindex {off on} [dict get $st $k]] }
    return $st
}

package provide druginvaders 0.1.0
::druginvaders::Menu
