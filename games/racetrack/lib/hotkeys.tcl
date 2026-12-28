# racetrack::hotkeys — the keys of VMD's 3D window that a race takes, and what they
# did before it (taken and given back by vmdgames::hotkeys, in shared/). A key pressed
# there is handed to RaceTrack's window, which takes the keyboard and hears the rest.

package require Tcl 8.6-
package require vmdgames::hotkeys 0.1

namespace eval ::racetrack::hotkeys {
    variable KEYS [list Up Down Left Right w W s S a A d D p P c C m M r R Escape]
}
# (able, take command, put_back)
::vmdgames::hotkeys::keeper ::racetrack::hotkeys

package provide racetrack::hotkeys 0.2.0
