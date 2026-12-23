# druginvaders — proteins come down in waves, and each gives way to one drug only: fire the
# right one. In a window of its own, with a game controller or the keyboard. Built on VMDKit
# (the repository's vendor/vmdkit); docs/commands.md describes the commands, docs/facts.md
# where the facts told come from.

package require Tcl 8.6-
package require vmdkit
vmdkit need DrugInvaders 1.9
package require druginvaders::drive 0.1

namespace eval ::druginvaders {
    variable version 0.1.0
    # (subcommands go to cmd_<name>: some are named like Tcl's commands, T-NS2)
    variable SUBCOMMANDS {play press release stop status sound calm gamepad records gui version}
    namespace ensemble create -command ::druginvaders \
        -map [dict create {*}[concat {*}[lmap c $SUBCOMMANDS {list $c ::druginvaders::cmd_$c}]]]
}

proc ::druginvaders::Fail {kind text} { return -level 2 -code error -errorcode [list DRUGINVADERS $kind] "druginvaders $text" }
proc ::druginvaders::Usage {call} { return -level 2 -code error -errorcode {DRUGINVADERS USAGE} "wrong # args: should be \"druginvaders $call\"" }

# Drug Invaders' version.
proc ::druginvaders::cmd_version {args} { if {[llength $args]} { Usage version }; variable version; return $version }

# The window, with the game at its title.
proc ::druginvaders::cmd_gui {args} {
    if {[llength $args]} { Usage gui }
    if {[catch { package require Tk } err]} { Fail STATE "gui: it needs a window ($err)" }
    package require druginvaders::gui 0.1
    ::druginvaders::gui::show
}

# The game at its title, at a level, 1 to 3; without one, the one played last.
proc ::druginvaders::cmd_play {args} {
    if {[llength $args] > 1} { Usage "play ?level?" }
    set n [expr {$::druginvaders::drive::Level + 1}]
    if {[llength $args]} { set n [lindex $args 0] }
    if {![regexp {^[1-3]$} $n]} { Fail VALUE "play: there is no level $n: 1 to 3" }
    set top [cmd_gui]
    ::druginvaders::drive::start [expr {$n - 1}]
    return $top
}

proc ::druginvaders::Named {call words} {
    if {[llength $words] != 1} { return -level 2 -code error -errorcode {DRUGINVADERS USAGE} "wrong # args: should be \"druginvaders $call name\"" }
    set name [lindex $words 0]
    if {$name ni $::druginvaders::drive::NAMES} { return -level 2 -code error -errorcode {DRUGINVADERS VALUE} "druginvaders $call: no key \"$name\": [join $::druginvaders::drive::NAMES {, }]" }
    if {[::druginvaders::drive::state] eq "closed"} { return -level 2 -code error -errorcode {DRUGINVADERS STATE} "druginvaders $call: no game is open (druginvaders gui)" }
    return $name
}
# A key or button down, by what it does; and up again.
proc ::druginvaders::cmd_press {args} { ::druginvaders::drive::press [Named press $args]; return "" }
proc ::druginvaders::cmd_release {args} { ::druginvaders::drive::release [Named release $args]; return "" }

# The game closed, and its window.
proc ::druginvaders::cmd_stop {args} { if {[llength $args]} { Usage stop }; ::druginvaders::drive::stop; return "" }

# Where the game is.
proc ::druginvaders::cmd_status {args} {
    if {[llength $args]} { Usage status }
    set st [::druginvaders::drive::status]
    dict set st level [expr {[dict get $st level] + 1}]
    if {[dict exists $st stage]} { dict set st stage [expr {[dict get $st stage] + 1}] }
    foreach k {sound calm} { dict set st $k [lindex {off on} [dict get $st $k]] }
    return $st
}

proc ::druginvaders::Switch {name words} {
    if {[llength $words] > 1} { return -level 2 -code error -errorcode {DRUGINVADERS USAGE} "wrong # args: should be \"druginvaders $name ?on|off?\"" }
    set on ""
    if {[llength $words]} {
        if {![string is boolean -strict [lindex $words 0]]} { return -level 2 -code error -errorcode {DRUGINVADERS VALUE} "druginvaders $name: on or off, not \"[lindex $words 0]\"" }
        set on [expr {!![lindex $words 0]}]
    }
    ::druginvaders::drive::$name $on
}
# Sound and music, on or off; kept for the next time.
proc ::druginvaders::cmd_sound {args} { lindex {off on} [Switch sound $args] }
# Without shaking, flashing and rumble; kept for the next time.
proc ::druginvaders::cmd_calm {args} { lindex {off on} [Switch calm $args] }
# The controller: off, starting, waiting, connected or failed.
proc ::druginvaders::cmd_gamepad {args} { Switch gamepad $args }

# The best run at each level, level → record; clear forgets them.
proc ::druginvaders::cmd_records {args} {
    if {[llength $args] > 1} { Usage "records ?clear?" }
    if {[llength $args]} {
        if {[lindex $args 0] ne "clear"} { Fail VALUE "records: clear, not \"[lindex $args 0]\"" }
        ::druginvaders::records::clear
        return ""
    }
    set out {}
    foreach n {0 1 2} { if {[set r [::druginvaders::records::best $n]] ne ""} { dict set out [expr {$n + 1}] $r } }
    return $out
}

package provide druginvaders 0.1.0

# VMD's Extensions menu: Visualization/Drug Invaders, when VMD has a window (after the
# package is provided: VMD requires it again).
if {[info commands ::vmd_install_extension] ne "" && [info commands ::tk] ne ""} {
    catch {::vmd_install_extension druginvaders ::druginvaders::cmd_gui "Visualization/Drug Invaders" druginvaders2}
}
