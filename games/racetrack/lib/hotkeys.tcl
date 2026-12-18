# racetrack::hotkeys — the keys of VMD's 3D window that a race takes, and what they
# did before it (taken and given back by vmdgames::hotkeys, in shared/). A key pressed
# there is handed to RaceTrack's window, which takes the keyboard and hears the rest.

package require Tcl 8.6-
package require vmdgames::hotkeys 0.1

namespace eval ::racetrack::hotkeys {
    variable KEYS [list Up Down Left Right w W s S a A d D p P c C m M r R Escape]
    # a window to hand the keys to: 1, 0, or "" to look for Tk
    variable Able ""
    # what the keys did: key → command; "" when they are the user's
    variable Kept ""
}

proc ::racetrack::hotkeys::able {} {
    variable Able
    if {$Able ne ""} { return $Able }
    ::vmdgames::hotkeys::able
}

# Each key of the game runs command with the key's keysym.
proc ::racetrack::hotkeys::take {command} {
    variable KEYS
    variable Kept
    if {$Kept ne ""} return
    set Kept [::vmdgames::hotkeys::take $KEYS $command]
    return ""
}

proc ::racetrack::hotkeys::put_back {} {
    variable Kept
    if {$Kept eq ""} return
    set was $Kept
    set Kept ""
    ::vmdgames::hotkeys::put_back $was
}

package provide racetrack::hotkeys 0.2.0
