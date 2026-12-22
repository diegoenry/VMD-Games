# kinesinrun — Kinesin Run: a motor protein carries its cargo along a microtubule, in VMD's
# window. Built on VMDKit (the repository's vendor/vmdkit); docs/commands.md describes the
# commands, docs/facts.md where the facts told after a delivery come from.

package require Tcl 8.6-
package require vmdkit
vmdkit need KinesinRun 1.9
package require kinesinrun::drive 0.1

namespace eval ::kinesinrun {
    variable version 0.1.0
    # (subcommands go to cmd_<name>: some are named like Tcl's commands, T-NS2)
    variable SUBCOMMANDS {play press pause stop status sound calm records gui version}
    variable ACTIONS {left right jump mega land boost go pause flyover}
    namespace ensemble create -command ::kinesinrun \
        -map [dict create {*}[concat {*}[lmap c $SUBCOMMANDS {list $c ::kinesinrun::cmd_$c}]]]
}

proc ::kinesinrun::Fail {kind text} { return -level 2 -code error -errorcode [list KINESINRUN $kind] "kinesinrun $text" }
proc ::kinesinrun::Usage {call} { return -level 2 -code error -errorcode {KINESINRUN USAGE} "wrong # args: should be \"kinesinrun $call\"" }
proc ::kinesinrun::Closed {} { expr {[dict get [::kinesinrun::drive::status] state] eq "closed"} }

# Kinesin Run's version.
proc ::kinesinrun::cmd_version {args} { if {[llength $args]} { Usage version }; variable version; return $version }

# The game opened at a circuit's title, 1 to 6; without one, the circuit played last.
proc ::kinesinrun::cmd_play {args} {
    if {[llength $args] > 1} { Usage "play ?circuit?" }
    set n [expr {$::kinesinrun::drive::Last + 1}]
    if {[llength $args]} { set n [lindex $args 0] }
    if {![regexp {^[1-6]$} $n]} { Fail VALUE "play: there is no circuit $n: 1 to 6" }
    ::kinesinrun::drive::start [expr {$n - 1}]
}

# What a key does, by its name.
proc ::kinesinrun::cmd_press {args} {
    variable ACTIONS
    if {[llength $args] != 1} { Usage "press action" }
    set action [lindex $args 0]
    if {$action ni $ACTIONS} { Fail VALUE "press: no action \"$action\": [join $ACTIONS {, }]" }
    if {[Closed]} { Fail STATE "press: no game is open (kinesinrun play)" }
    ::kinesinrun::drive::press $action
}

# A run stopped where it is, or gone on with.
proc ::kinesinrun::cmd_pause {args} {
    if {[llength $args]} { Usage pause }
    if {[Closed]} { Fail STATE "pause: no game is open (kinesinrun play)" }
    ::kinesinrun::drive::press pause
}

# The game closed, VMD as it was found.
proc ::kinesinrun::cmd_stop {args} { if {[llength $args]} { Usage stop }; ::kinesinrun::drive::stop; return "" }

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

proc ::kinesinrun::Switch {name words} {
    if {[llength $words] > 1} { return -level 2 -code error -errorcode {KINESINRUN USAGE} "wrong # args: should be \"kinesinrun $name ?on|off?\"" }
    set on ""
    if {[llength $words]} {
        if {![string is boolean -strict [lindex $words 0]]} {
            return -level 2 -code error -errorcode {KINESINRUN VALUE} "kinesinrun $name: on or off, not \"[lindex $words 0]\""
        }
        set on [expr {!![lindex $words 0]}]
    }
    if {[::kinesinrun::drive::$name $on]} { return on }
    return off
}
# Sound and music, on or off; kept for the next time.
proc ::kinesinrun::cmd_sound {args} { Switch sound $args }
# Without kicks, dips, view changes and flashes; kept for the next time.
proc ::kinesinrun::cmd_calm {args} { Switch calm $args }

# The best delivery of each circuit, circuit → record; clear forgets them.
proc ::kinesinrun::cmd_records {args} {
    if {[llength $args] > 1} { Usage "records ?clear?" }
    if {[llength $args]} {
        if {[lindex $args 0] ne "clear"} { Fail VALUE "records: clear, not \"[lindex $args 0]\"" }
        ::kinesinrun::records::clear
        return ""
    }
    set out {}
    foreach n {0 1 2 3 4 5} { if {[set r [::kinesinrun::records::best $n]] ne ""} { dict set out [expr {$n + 1}] $r } }
    return $out
}

# The panel.
proc ::kinesinrun::cmd_gui {args} {
    if {[llength $args]} { Usage gui }
    package require kinesinrun::gui 0.1
    ::kinesinrun::gui::show
}

# A key pressed in VMD's 3D window during a game: the panel's, which is opened when it is
# not there and has the keyboard from then on.
proc ::kinesinrun::from_display {keysym} {
    package require kinesinrun::gui 0.1
    ::kinesinrun::gui::from_display $keysym
}

package provide kinesinrun 0.1.0

# VMD's Extensions menu: Visualization/Kinesin Run, when VMD has a window (after the
# package is provided: VMD requires it again).
if {[info commands ::vmd_install_extension] ne "" && [info commands ::tk] ne ""} {
    catch {::vmd_install_extension kinesinrun ::kinesinrun::cmd_gui "Visualization/Kinesin Run"}
}
