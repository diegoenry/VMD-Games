# odyssey::pad — a game controller, on macOS, by a small helper written in Swift
# (gamepad.swift) that is started only when asked for and needs Apple's developer tools. It
# says one action a line; each does what the key does. When it dies or the controller goes,
# the game pauses and says so.

package require Tcl 8.6-
package require vmdkit

namespace eval ::odyssey::pad {
    namespace export start stop state pid_of
    variable HERE [file dirname [file normalize [info script]]]
    variable ACTIONS {left right up down act go pause lab focus faster slower}
    variable Command {}        ;# the helper's (tests put a stand-in there)
    variable Channel ""
    variable State off         ;# off starting waiting connected failed
    variable Why ""            ;# of failed
    variable Changed ""        ;# a command called with the state when it changes
    variable Press ""          ;# a command called with an action
}

proc ::odyssey::pad::state {} { variable State; return $State }
proc ::odyssey::pad::why {} { variable Why; return $Why }
proc ::odyssey::pad::pid_of {} { variable Channel; if {$Channel eq ""} { return "" }; lindex [::pid $Channel] 0 }

proc ::odyssey::pad::Now {state} {
    variable State
    variable Changed
    if {$state eq $State} return
    set State $state
    if {$Changed ne ""} { uplevel #0 [list {*}$Changed $state] }
}

# The helper's command, or an error that says what is missing.
proc ::odyssey::pad::Helper {} {
    variable Command
    variable HERE
    if {[llength $Command]} { return $Command }
    if {$::tcl_platform(os) ne "Darwin"} { error "a controller needs macOS" }
    # (without the tools macOS's swift opens a window that offers to install them)
    if {[catch { exec /usr/bin/xcode-select -p 2>/dev/null }] || ![file executable /usr/bin/swift]} { error "a controller needs Apple's developer tools (xcode-select --install)" }
    list /usr/bin/swift [file join $HERE gamepad.swift]
}

proc ::odyssey::pad::start {} {
    variable State
    variable Channel
    if {$State in {starting waiting connected}} return
    if {[catch {
        set Channel [open "|[Helper] 2>/dev/null" r+]
        fconfigure $Channel -blocking 0 -buffering line
        fileevent $Channel readable ::odyssey::pad::Read
    } err]} { Fail $err; return }
    Now starting
}

proc ::odyssey::pad::Read {} {
    variable Channel
    variable ACTIONS
    variable Press
    # (a few lines at a time: the game goes on meanwhile)
    for {set i 0} {$i < 32 && $Channel ne ""} {incr i} {
        if {[catch { gets $Channel line } n]} { Fail $line; return }
        if {$n < 0} {
            if {[eof $Channel]} { Fail "its helper ended" }
            return
        }
        switch $line {
            ready - disconnected { Now waiting }
            connected { Now connected }
            default { if {$line in $ACTIONS && $Press ne ""} { uplevel #0 [list {*}$Press $line] } }
        }
    }
}

proc ::odyssey::pad::Fail {why} {
    variable Why
    Close
    set Why $why
    vmdkit log warning "Odyssey: no controller ($why)"
    Now failed
}

proc ::odyssey::pad::Close {} {
    variable Channel
    if {$Channel eq ""} return
    set ch $Channel
    set Channel ""
    # (its input ends, which ends the helper; but Apple's swift reads none while it is
    # starting. The pid is surely the helper's: it is given back only by close)
    foreach p [::pid $ch] { catch { exec /bin/sh -c "kill $p" 2>/dev/null } }
    catch { fconfigure $ch -blocking 0 }
    catch { fileevent $ch readable {} }
    catch { close $ch }
}

proc ::odyssey::pad::stop {} { Close; Now off }

package provide odyssey::pad 0.1.0
