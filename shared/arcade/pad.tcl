# arcade part pad — a game controller (an Xbox controller, or any that macOS knows), by a small
# helper (pad.js, run by macOS's own osascript: nothing to install). It looks for one from when
# it is started; a controller switched on later is found too. Without one, or on another
# system, the keyboard plays the game.
#
# The helper says: ready | connected <name> | disconnected | stick <x> <y> | down <button> |
# up <button>; it is told: rumble <strength> <seconds> | quit.
#
# Settings: TITLE.

namespace export start stop state name rumble
variable BUTTONS {X Y A B LB RB LT RT MENU VIEW LEFT RIGHT UP DOWN}
# Command: the helper's, {} on other systems (tests put a stand-in there). State: off starting
# waiting connected failed. Why: of failed. Changed: a command called with the state when it
# changes. Event: a command called with stick x y, down button, up button.
::vmdgames::arcade::first {Command {} Channel "" State off Name "" Why "" Changed "" Event ""}
if {$::tcl_platform(os) eq "Darwin" && [file executable /usr/bin/osascript] && $Command eq ""} {
    set Command [list /usr/bin/osascript -l JavaScript [file join $::vmdgames::arcade::HERE pad.js]]
}

proc state {} { variable State; return $State }
proc name {} { variable Name; return $Name }
proc why {} { variable Why; return $Why }
proc pid_of {} { variable Channel; if {$Channel eq ""} { return "" }; lindex [::pid $Channel] 0 }

proc Now {state} {
    variable State
    variable Changed
    if {$state eq $State} return
    set State $state
    if {$Changed ne ""} { uplevel #0 [list {*}$Changed $state] }
}

proc start {} {
    variable State
    variable Channel
    variable Command
    if {$State in {starting waiting connected}} return
    if {![llength $Command]} { variable Why "a controller needs macOS"; Now failed; return }
    if {[catch {
        set Channel [open "|$Command 2>@1" r+]
        fconfigure $Channel -blocking 0 -buffering line -encoding utf-8
        fileevent $Channel readable [namespace current]::Read
    } err]} { Fail $err; return }
    Now starting
}

proc Read {} {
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
proc Say {args} { variable Event; if {$Event ne ""} { uplevel #0 [list {*}$Event {*}$args] } }

# The controller shaken, where it can be.
proc rumble {strength seconds} {
    variable State
    if {$State eq "connected"} { Tell "rumble $strength $seconds" }
}
proc Tell {line} {
    variable Channel
    if {$Channel ne "" && [catch { puts $Channel $line; flush $Channel } err]} { Fail $err }
}

proc Fail {why} {
    variable Why
    variable TITLE
    Close
    set Why $why
    ::vmdgames::arcade::say warning "$TITLE: no controller ($why)"
    Now failed
}

proc Close {} {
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

proc stop {} { Tell quit; Close; Now off }
