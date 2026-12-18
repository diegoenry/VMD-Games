# vmdgames::hotkeys — the keys of VMD's 3D window, taken for a game and given back
# after it. What was taken is returned to the game, which keeps it: nothing is kept
# here, so that one game never holds another's keys.
#
# VMD runs a command for a key pressed in its 3D window (user add key), and
# never says when the key is let go. So a key pressed there does one thing: it
# is handed to the game. VMD has a command for each letter, arrow and Escape from
# the start, so what is taken can be given back. The description of a key is not
# touched (user add key's last argument writes it over the command). The space bar
# cannot be taken: VMD keeps its command under an empty name, where a press never
# finds it, and it could not be given back.

package require Tcl 8.6-

namespace eval ::vmdgames::hotkeys {}

# Is there a window to hand the keys to?
proc ::vmdgames::hotkeys::able {} { expr {[info commands ::winfo] ne ""} }

# Each of the keys runs command with the key's keysym. Returns what they did, key →
# command, for put_back; a key VMD has no command for is left alone.
proc ::vmdgames::hotkeys::take {keys command} {
    set was [dict create]
    foreach k [user list keys] { dict set was [lindex $k 0] [lindex $k 1] }
    set kept [dict create]
    foreach key $keys {
        if {![dict exists $was $key]} continue
        dict set kept $key [dict get $was $key]
        user add key $key "$command $key"
    }
    return $kept
}

proc ::vmdgames::hotkeys::put_back {kept} {
    dict for {key command} $kept { user add key $key $command }
    return ""
}

package provide vmdgames::hotkeys 0.1.0
