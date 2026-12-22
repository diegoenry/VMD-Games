# druginvaders::pad — a game controller (an Xbox controller, or any that macOS knows), by a
# small helper (pad.js, run by macOS's own osascript: nothing to install). It looks for one
# from when the game opens; a controller switched on later is found too. Without one, or on
# another system, the keyboard plays the game.
#
# The helper says: ready | connected <name> | disconnected | stick <x> <y> | down <button> |
# up <button>; it is told: rumble <strength> <seconds> | quit.

package require Tcl 8.6-
package require vmdkit

namespace eval ::druginvaders::pad {
    namespace export start stop state name rumble
    variable BUTTONS {X Y A B LB RB LT RT MENU VIEW LEFT RIGHT UP DOWN}
    variable Command {}        ;# the helper's (tests put a stand-in there)
    variable Channel ""
    variable State off         ;# off starting waiting connected failed
    variable Name ""
    variable Why ""
    variable Changed ""        ;# a command called with the state when it changes
    variable Event ""          ;# a command called with stick x y, down button, up button
    if {$::tcl_platform(os) eq "Darwin" && [file executable /usr/bin/osascript] && $Command eq ""} {
        set Command [list /usr/bin/osascript -l JavaScript [file join [file dirname [file normalize [info script]]] pad.js]]
    }
}

proc ::druginvaders::pad::state {} { variable State; return $State }
proc ::druginvaders::pad::name {} { variable Name; return $Name }
proc ::druginvaders::pad::why {} { variable Why; return $Why }

proc ::druginvaders::pad::Now {state} {
    variable State
    variable Changed
    if {$state eq $State} return
    set State $state
    if {$Changed ne ""} { uplevel #0 [list {*}$Changed $state] }
}

proc ::druginvaders::pad::start {} {
    variable State
    variable Channel
    variable Command
    if {$State in {starting waiting connected}} return
    if {![llength $Command]} { variable Why "a controller needs macOS"; Now failed; return }
    if {[catch {
        set Channel [open "|$Command 2>@1" r+]
        fconfigure $Channel -blocking 0 -buffering line -encoding utf-8
        fileevent $Channel readable ::druginvaders::pad::Read
    } err]} { Fail $err; return }
    Now starting
}

proc ::druginvaders::pad::Read {} {
    variable Channel
    variable BUTTONS
    variable Event
    variable Name
    variable State
    # (a few lines at a time: the game goes on meanwhile)
    for {set i 0} {$i < 32 && $Channel ne ""} {incr i} {
        if {[catch { gets $Channel line } n]} { Fail $line; return }
        if {$n < 0} {
            if {[eof $Channel]} { Fail "its helper ended" }
            return
        }
        switch -regexp -matchvar m -- $line {
            {^ready$} { if {$State eq "starting"} { Now waiting } }
            {^disconnected$} { set Name ""; Now waiting }
            {^connected (.*)$} { set Name [lindex $m 1]; Now connected }
            {^stick (-?[0-9.]+) (-?[0-9.]+)$} {
                if {[string is double -strict [lindex $m 1]] && [string is double -strict [lindex $m 2]]} { Say stick [lindex $m 1] [lindex $m 2] }
            }
            {^(down|up) ([A-Z]+)$} { if {[lindex $m 2] in $BUTTONS} { Say [lindex $m 1] [lindex $m 2] } }
            {^error } { Fail [string range $line 6 end]; return }
        }
    }
}
proc ::druginvaders::pad::Say {args} { variable Event; if {$Event ne ""} { uplevel #0 [list {*}$Event {*}$args] } }

# The controller shaken, where it can be.
proc ::druginvaders::pad::rumble {strength seconds} {
    variable State
    if {$State eq "connected"} { Tell "rumble $strength $seconds" }
}
proc ::druginvaders::pad::Tell {line} {
    variable Channel
    if {$Channel ne "" && [catch { puts $Channel $line; flush $Channel } err]} { Fail $err }
}

proc ::druginvaders::pad::Fail {why} {
    variable Why
    Close
    set Why $why
    vmdkit log warning "Drug Invaders: no controller ($why)"
    Now failed
}

proc ::druginvaders::pad::Close {} {
    variable Channel
    variable Name ""
    if {$Channel eq ""} return
    set ch $Channel
    set Channel ""
    # (not waited for: it ends when its input does)
    catch { fconfigure $ch -blocking 0 }
    catch { fileevent $ch readable {} }
    catch { close $ch }
}

proc ::druginvaders::pad::stop {} { Tell quit; Close; Now off }

package provide druginvaders::pad 0.1.0
