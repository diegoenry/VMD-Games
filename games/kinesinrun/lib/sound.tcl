# kinesinrun::sound — what is heard. It listens to the events of the game and tells one
# small program (sound.js, run by macOS's own osascript) what to play. Where there is no
# such program, or it fails, the game goes on in silence and says so once.

package require Tcl 8.6-
package require vmdkit
vmdkit need KinesinRun 1.9
package require kinesinrun::records 0.1

namespace eval ::kinesinrun::sound {
    namespace export start stop heard leg mute muted state quiet
    variable HERE [file dirname [file dirname [file normalize [info script]]]]
    # the player's command; {} on other systems. (Tests put a stand-in here.)
    variable Command {}
    if {$::tcl_platform(os) eq "Darwin" && [file executable /usr/bin/osascript]} {
        set Command [list /usr/bin/osascript -l JavaScript [file join $HERE lib sound.js] [file join $HERE sounds]]
    }
    variable Level 0.55
    variable State off         ;# off starting on failed
    variable Channel ""
    variable Layers 0
    variable Changed ""        ;# a command called when there is sound, or none any more
    variable Answer ""         ;# the last line it said, for tests
}

proc ::kinesinrun::sound::names {} {
    concat {step0 step1 jump mega land hit glass smash boost gate last win lose pause} \
        [lmap i {1 2 3 4 5 6 7 8} { set i pickup$i }] [lmap i {1 2 3 4} { set i music$i }]
}
proc ::kinesinrun::sound::state {} { variable State; return $State }
proc ::kinesinrun::sound::muted {} { expr {![::kinesinrun::records::choice sound 1]} }
proc ::kinesinrun::sound::player_pid {} { variable Channel; lindex [::pid $Channel] 0 }

proc ::kinesinrun::sound::start {} {
    variable State
    variable Channel
    variable Command
    variable Layers
    if {$State in {starting on}} return
    set State off
    set Layers 0
    if {![llength $Command]} return
    if {[catch {
        set Channel [open "|$Command 2>@1" r+]
        fconfigure $Channel -blocking 0 -buffering line -encoding utf-8
        fileevent $Channel readable ::kinesinrun::sound::Read
    } err]} { Fail $err; return }
    set State starting
}

proc ::kinesinrun::sound::Read {} {
    variable State
    variable Channel
    variable Answer
    if {[catch { gets $Channel line } n]} { Fail $line; return }
    if {$n < 0} {
        if {[eof $Channel]} { Fail "its player ended" }
        return
    }
    if {$line eq "ready"} {
        set State on
        Tell
        Say "level [Loud]"
        Music
        return
    }
    if {$State eq "starting" || [string match "error*" $line]} { Fail $line; return }
    set Answer $line
}

# No sound from now on; said once.
proc ::kinesinrun::sound::Fail {why} {
    variable State
    Close
    set State failed
    vmdkit log warning "Kinesin Run: no sound ($why)"
    Tell
}
proc ::kinesinrun::sound::Tell {} { variable Changed; if {$Changed ne ""} { uplevel #0 $Changed } }
proc ::kinesinrun::sound::Close {} {
    variable Channel
    if {$Channel eq ""} return
    set ch $Channel
    set Channel ""
    # (not waited for: it ends when its input does)
    catch { fconfigure $ch -blocking 0 }
    catch { fileevent $ch readable {} }
    catch { close $ch }
}

proc ::kinesinrun::sound::Say {line} {
    variable State
    variable Channel
    if {$State ne "on"} return
    if {[catch { puts $Channel $line; flush $Channel } err]} { Fail $err }
}
proc ::kinesinrun::sound::Loud {} { variable Level; if {[muted]} { return 0 }; return $Level }
proc ::kinesinrun::sound::Music {} { variable Layers; if {![muted]} { Say "music $Layers" } }
proc ::kinesinrun::sound::Play {name volume} { if {![muted]} { Say "play $name $volume" } }

# The music of leg n: one layer more in each; quiet: none.
proc ::kinesinrun::sound::leg {n} { variable Layers; set Layers $n; Music }
proc ::kinesinrun::sound::quiet {} { leg 0 }

# Silence on or off, kept for the next time.
proc ::kinesinrun::sound::mute {on} {
    ::kinesinrun::records::choose sound [expr {!$on}]
    Say "level [Loud]"
    Music
}

proc ::kinesinrun::sound::stop {} {
    variable State
    if {$State eq "on"} { Say quit }
    Close
    set State off
}

# An event of the rules, at a state.
proc ::kinesinrun::sound::heard {event st} {
    switch [lindex $event 0] {
        step { Play step[lindex $event 1] 0.22 }
        jump { Play jump 0.6 }
        mega { Play mega 0.9 }
        land { Play land [format %.2f [expr {min(1.0, 0.2 + [lindex $event 1] / 16.0)}]] }
        pickup { Play pickup[expr {max(1, min(8, [dict get $st combo]))}] 0.7 }
        hit { Play hit 1.0; if {![muted]} { Say dip } }
        shielded { Play glass 0.9 }
        smash { Play smash 0.9 }
        boost { Play boost 0.8 }
        leg { Play gate 0.8; leg [lindex $event 1] }
        lastlife { Play last 0.8; leg 1 }
        won { Play win 1.0; quiet }
        lost { Play lose 0.9; quiet }
    }
}

package provide kinesinrun::sound 0.1.0
