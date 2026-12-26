# kinesinquest — a platformer: a motor protein that is small and folded alone, and big while it
# carries a cargo. In a window of its own, with a game controller or the keyboard. Built on
# VMDKit (the repository's vendor/vmdkit); docs/commands.md describes the commands,
# docs/facts.md where the facts told come from.

package require Tcl 8.6-
package require vmdkit
vmdkit need KinesinQuest 1.9
package require kinesinquest::drive 0.1

namespace eval ::kinesinquest {
    variable version 0.1.0
    # (subcommands go to cmd_<name>: some are named like Tcl's commands, T-NS2)
    variable SUBCOMMANDS {gui play press release stop status sound calm gamepad records version}
    namespace ensemble create -command ::kinesinquest \
        -map [dict create {*}[concat {*}[lmap c $SUBCOMMANDS {list $c ::kinesinquest::cmd_$c}]]]
}

proc ::kinesinquest::Fail {kind text} { return -level 2 -code error -errorcode [list KINESINQUEST $kind] "kinesinquest $text" }
proc ::kinesinquest::Usage {call} { return -level 2 -code error -errorcode {KINESINQUEST USAGE} "wrong # args: should be \"kinesinquest $call\"" }

# Kinesin Quest's version.
proc ::kinesinquest::cmd_version {args} { if {[llength $args]} { Usage version }; variable version; return $version }

# The window, with the game at its title.
proc ::kinesinquest::cmd_gui {args} {
    if {[llength $args]} { Usage gui }
    if {[catch { package require Tk } err]} { Fail STATE "gui: it needs a window ($err)" }
    package require kinesinquest::gui 0.1
    ::kinesinquest::gui::show
}

# A level, from its start, whether or not it was reached yet.
proc ::kinesinquest::cmd_play {args} {
    if {[llength $args] != 1} { Usage "play level" }
    set n [lindex $args 0]
    set most [llength [::kinesinquest::level::names]]
    if {![string is integer -strict $n] || $n < 1 || $n > $most} { Fail VALUE "play: a level is 1 to $most, not \"$n\"" }
    if {[::kinesinquest::drive::state] eq "closed"} { Fail STATE "play: no game is open (kinesinquest gui)" }
    ::kinesinquest::drive::play_level [expr {$n - 1}]
    return ""
}

proc ::kinesinquest::Named {call words} {
    if {[llength $words] != 1} { return -level 2 -code error -errorcode {KINESINQUEST USAGE} "wrong # args: should be \"kinesinquest $call name\"" }
    set name [lindex $words 0]
    if {$name ni $::kinesinquest::drive::NAMES} { return -level 2 -code error -errorcode {KINESINQUEST VALUE} "kinesinquest $call: no key \"$name\": [join $::kinesinquest::drive::NAMES {, }]" }
    if {[::kinesinquest::drive::state] eq "closed"} { return -level 2 -code error -errorcode {KINESINQUEST STATE} "kinesinquest $call: no game is open (kinesinquest gui)" }
    return $name
}
# A key or button down, by what it does; and up again.
proc ::kinesinquest::cmd_press {args} { ::kinesinquest::drive::press [Named press $args]; return "" }
proc ::kinesinquest::cmd_release {args} { ::kinesinquest::drive::release [Named release $args]; return "" }

# The game closed, and its window.
proc ::kinesinquest::cmd_stop {args} { if {[llength $args]} { Usage stop }; ::kinesinquest::drive::stop; return "" }

# Where the game is.
proc ::kinesinquest::cmd_status {args} {
    if {[llength $args]} { Usage status }
    set st [::kinesinquest::drive::status]
    if {[dict exists $st level]} { dict set st level [expr {[dict get $st level] + 1}] }
    foreach k {sound calm} { dict set st $k [lindex {off on} [dict get $st $k]] }
    return $st
}

proc ::kinesinquest::Switch {name words} {
    if {[llength $words] > 1} { return -level 2 -code error -errorcode {KINESINQUEST USAGE} "wrong # args: should be \"kinesinquest $name ?on|off?\"" }
    set on ""
    if {[llength $words]} {
        if {![string is boolean -strict [lindex $words 0]]} { return -level 2 -code error -errorcode {KINESINQUEST VALUE} "kinesinquest $name: on or off, not \"[lindex $words 0]\"" }
        set on [expr {!![lindex $words 0]}]
    }
    ::kinesinquest::drive::$name $on
}
# Sound and music, on or off; kept for the next time.
proc ::kinesinquest::cmd_sound {args} { lindex {off on} [Switch sound $args] }
# Without shaking, blinking and rumble; kept for the next time.
proc ::kinesinquest::cmd_calm {args} { lindex {off on} [Switch calm $args] }
# The controller: off, starting, waiting, connected or failed.
proc ::kinesinquest::cmd_gamepad {args} { Switch gamepad $args }

# The best run of each level, level → record; clear forgets them.
proc ::kinesinquest::cmd_records {args} {
    if {[llength $args] > 1} { Usage "records ?clear?" }
    if {[llength $args]} {
        if {[lindex $args 0] ne "clear"} { Fail VALUE "records: clear, not \"[lindex $args 0]\"" }
        ::kinesinquest::records::clear
        return ""
    }
    set all {}
    for {set n 0} {$n < [llength [::kinesinquest::level::names]]} {incr n} { set r [::kinesinquest::records::best $n]; if {$r ne ""} { dict set all [expr {$n + 1}] $r } }
    return $all
}

package provide kinesinquest 0.1.0

# VMD's Extensions menu: Visualization/Kinesin Quest, when VMD has a window (after the
# package is provided: VMD requires it again).
if {[info commands ::vmd_install_extension] ne "" && [info commands ::tk] ne ""} {
    catch {::vmd_install_extension kinesinquest ::kinesinquest::cmd_gui "Visualization/Kinesin Quest" kinesinquest}
}
