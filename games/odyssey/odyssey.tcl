# odyssey — a rescue in the blood that shrinks into a red cell, among its hemoglobins, in
# VMD's window. Built on VMDKit (the repository's vendor/vmdkit); docs/commands.md describes the
# commands, docs/facts.md where the facts told after a rescue come from.

package require Tcl 8.6-
package require vmdkit
vmdkit need Odyssey 1.9
package require odyssey::drive 0.1

namespace eval ::odyssey {
    variable version 0.1.0
    # (subcommands go to cmd_<name>: some are named like Tcl's commands, T-NS2)
    variable SUBCOMMANDS {play press pause stop status sound calm gamepad records gui version}
    variable ACTIONS {left right up down act faster slower focus go pause lab 1 2 3}
    namespace ensemble create -command ::odyssey \
        -map [dict create {*}[concat {*}[lmap c $SUBCOMMANDS {list $c ::odyssey::cmd_$c}]]]
}

proc ::odyssey::Fail {kind text} { return -level 2 -code error -errorcode [list ODYSSEY $kind] "odyssey $text" }
proc ::odyssey::Usage {call} { return -level 2 -code error -errorcode {ODYSSEY USAGE} "wrong # args: should be \"odyssey $call\"" }
proc ::odyssey::Closed {} { expr {[dict get [::odyssey::drive::status] state] eq "closed"} }

# Odyssey's version.
proc ::odyssey::cmd_version {args} { if {[llength $args]} { Usage version }; variable version; return $version }

# The game opened at its title, at a difficulty, 1 to 3; without one, the one flown last.
proc ::odyssey::cmd_play {args} {
    if {[llength $args] > 1} { Usage "play ?difficulty?" }
    set n [expr {$::odyssey::drive::Last + 1}]
    if {[llength $args]} { set n [lindex $args 0] }
    if {![regexp {^[1-3]$} $n]} { Fail VALUE "play: there is no difficulty $n: 1 to 3" }
    ::odyssey::drive::start [expr {$n - 1}]
}

# What a key does, by its name.
proc ::odyssey::cmd_press {args} {
    variable ACTIONS
    if {[llength $args] != 1} { Usage "press action" }
    set action [lindex $args 0]
    if {$action ni $ACTIONS} { Fail VALUE "press: no action \"$action\": [join $ACTIONS {, }]" }
    if {[Closed]} { Fail STATE "press: no game is open (odyssey play)" }
    ::odyssey::drive::press $action
}

# A flight stopped where it is, or gone on with.
proc ::odyssey::cmd_pause {args} {
    if {[llength $args]} { Usage pause }
    if {[Closed]} { Fail STATE "pause: no game is open (odyssey play)" }
    ::odyssey::drive::press pause
}

# The game closed, VMD as it was found.
proc ::odyssey::cmd_stop {args} { if {[llength $args]} { Usage stop }; ::odyssey::drive::stop; return "" }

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

proc ::odyssey::Switch {name words} {
    if {[llength $words] > 1} { return -level 2 -code error -errorcode {ODYSSEY USAGE} "wrong # args: should be \"odyssey $name ?on|off?\"" }
    set on ""
    if {[llength $words]} {
        if {![string is boolean -strict [lindex $words 0]]} {
            return -level 2 -code error -errorcode {ODYSSEY VALUE} "odyssey $name: on or off, not \"[lindex $words 0]\""
        }
        set on [expr {!![lindex $words 0]}]
    }
    if {[::odyssey::drive::$name $on]} { return on }
    return off
}
# Sound and music, on or off; kept for the next time.
proc ::odyssey::cmd_sound {args} { Switch sound $args }
# Without kicks, dips, view changes and flashes; kept for the next time.
proc ::odyssey::cmd_calm {args} { Switch calm $args }

# A game controller, on or off: a helper that is started only when asked for. What it is:
# off, starting, waiting, connected or failed.
proc ::odyssey::cmd_gamepad {args} {
    if {[llength $args] > 1} { Usage "gamepad ?on|off?" }
    if {![llength $args]} { return [::odyssey::drive::gamepad] }
    if {![string is boolean -strict [lindex $args 0]]} { Fail VALUE "gamepad: on or off, not \"[lindex $args 0]\"" }
    ::odyssey::drive::gamepad [expr {!![lindex $args 0]}]
}

# The best rescue at each difficulty, difficulty → record; clear forgets them.
proc ::odyssey::cmd_records {args} {
    if {[llength $args] > 1} { Usage "records ?clear?" }
    if {[llength $args]} {
        if {[lindex $args 0] ne "clear"} { Fail VALUE "records: clear, not \"[lindex $args 0]\"" }
        ::odyssey::records::clear
        return ""
    }
    set out {}
    foreach n {0 1 2} { if {[set r [::odyssey::records::best $n]] ne ""} { dict set out [expr {$n + 1}] $r } }
    return $out
}

# The panel.
proc ::odyssey::cmd_gui {args} {
    if {[llength $args]} { Usage gui }
    package require odyssey::gui 0.1
    ::odyssey::gui::show
}

# A key pressed in VMD's 3D window during a game: the panel's, which is opened when it is
# not there and has the keyboard from then on.
proc ::odyssey::from_display {keysym} {
    package require odyssey::gui 0.1
    ::odyssey::gui::from_display $keysym
}

package provide odyssey 0.1.0

# VMD's Extensions menu: Visualization/Odyssey, when VMD has a window (after the
# package is provided: VMD requires it again).
if {[info commands ::vmd_install_extension] ne "" && [info commands ::tk] ne ""} {
    catch {::vmd_install_extension odyssey ::odyssey::cmd_gui "Visualization/Odyssey" odyssey2}
}
