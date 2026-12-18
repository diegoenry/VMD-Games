# racetrack::hotkeys — the keys of VMD's 3D window, taken for a race and given
# back after it.
#
# VMD runs a command for a key pressed in its 3D window (user add key), and
# never says when the key is let go. So a key pressed there does one thing: it
# is handed to RaceTrack's window, which takes the keyboard and hears the rest.
# VMD has a command for each of these keys from the start, so what is taken can be
# given back. The description of a key is not touched (user add key's last
# argument writes it over the command). The space bar is not taken: VMD keeps its
# command under an empty name, where a press never finds it, and it could not be
# given back.

package require Tcl 8.6-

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
    expr {[info commands ::winfo] ne ""}
}

# Each key of a race runs command with the key's keysym.
proc ::racetrack::hotkeys::take {command} {
    variable KEYS
    variable Kept
    if {$Kept ne ""} return
    set was [dict create]
    foreach k [user list keys] { dict set was [lindex $k 0] [lindex $k 1] }
    set Kept [dict create]
    foreach key $KEYS {
        if {![dict exists $was $key]} continue
        dict set Kept $key [dict get $was $key]
        user add key $key "$command $key"
    }
    return ""
}

proc ::racetrack::hotkeys::put_back {} {
    variable Kept
    if {$Kept eq ""} return
    set was $Kept
    set Kept ""
    dict for {key command} $was { user add key $key $command }
    return ""
}

package provide racetrack::hotkeys 0.2.0
