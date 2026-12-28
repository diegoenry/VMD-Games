# arcade part sound — what is heard: one small program (sound.js, run by macOS's own
# osascript) is told what to play. Where there is no such program, or it fails, the game
# goes on in silence and says so once. The game adds heard, which turns events into Play.
#
# Settings: TITLE; HERE the folder that holds the game's sounds folder.

namespace export start stop leg mute muted state quiet
# Command: the player's, {} on other systems (tests put a stand-in there). State: off starting
# on failed. Changed: a command called when there is sound, or none any more. Answer: the last
# line it said, for tests.
::vmdgames::arcade::first {Command {} Level 0.55 State off Channel "" Layers 0 Changed "" Answer ""}
if {$::tcl_platform(os) eq "Darwin" && [file executable /usr/bin/osascript] && $Command eq ""} {
    set Command [list /usr/bin/osascript -l JavaScript [file join $::vmdgames::arcade::HERE sound.js] [file join $HERE sounds]]
}

proc state {} { variable State; return $State }

proc muted {} { expr {![@GAME@::records::choice sound 1]} }

proc player_pid {} { variable Channel; lindex [::pid $Channel] 0 }

proc start {} {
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
        fileevent $Channel readable [namespace current]::Read
    } err]} { Fail $err; return }
    set State starting
}

proc Read {} {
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
proc Fail {why} {
    variable State
    variable TITLE
    Close
    set State failed
    ::vmdgames::arcade::say warning "$TITLE: no sound ($why)"
    Tell
}

proc Tell {} { variable Changed; if {$Changed ne ""} { uplevel #0 $Changed } }

proc Close {} {
    variable Channel
    if {$Channel eq ""} return
    set ch $Channel
    set Channel ""
    # (not waited for: it ends when its input does)
    catch { fconfigure $ch -blocking 0 }
    catch { fileevent $ch readable {} }
    catch { close $ch }
}

proc Say {line} {
    variable State
    variable Channel
    if {$State ne "on"} return
    if {[catch { puts $Channel $line; flush $Channel } err]} { Fail $err }
}

proc Loud {} { variable Level; if {[muted]} { return 0 }; return $Level }

proc Music {} { variable Layers; if {![muted]} { Say "music $Layers" } }

proc Play {name volume} { if {![muted]} { Say "play $name $volume" } }

# The music of leg n: one layer more in each; quiet: none.
proc leg {n} { variable Layers; set Layers $n; Music }

proc quiet {} { leg 0 }

# Silence on or off, kept for the next time.
proc mute {on} {
    @GAME@::records::choose sound [expr {!$on}]
    Say "level [Loud]"
    Music
}

proc stop {} {
    variable State
    if {$State eq "on"} { Say quit }
    Close
    set State off
}
