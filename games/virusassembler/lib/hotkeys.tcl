# virusassembler::hotkeys — what each key does, and the keys of VMD's 3D window taken
# for a game and given back after it.
#
# VMD runs a command for a key pressed in its 3D window (user add key) and has one
# for each of these keys from the start, so that what is taken can be given back. Its
# description is not touched (user add key's last argument writes it over the
# command). The space bar is not taken: VMD keeps its command under an empty name,
# where a press never finds it. F docks instead.

package require Tcl 8.6-

namespace eval ::virusassembler::hotkeys {
    variable ACTIONS {
        Left {move left} Right {move right} Up {move up} Down {move down}
        a {move left} d {move right} w {move up} s {move down}
        q {turn -1} e {turn 1} f dock t calm z undo h hint p pause r again Escape stop
    }
    variable KEYS {}
    foreach {::virusassembler::hotkeys::_k -} $ACTIONS {
        lappend KEYS $::virusassembler::hotkeys::_k
        if {[string length $::virusassembler::hotkeys::_k] == 1} { lappend KEYS [string toupper $::virusassembler::hotkeys::_k] }
    }
    unset ::virusassembler::hotkeys::_k
    # a window that may hand its keys over: 1, 0, or "" to look for Tk
    variable Able ""
    variable Kept ""
}

# What a key does: an action and its word, or "".
proc ::virusassembler::hotkeys::action {keysym} {
    variable ACTIONS
    if {$keysym eq "space"} { return dock }
    if {[string length $keysym] == 1} { set keysym [string tolower $keysym] }
    if {[dict exists $ACTIONS $keysym]} { return [dict get $ACTIONS $keysym] }
    return ""
}

proc ::virusassembler::hotkeys::able {} {
    variable Able
    if {$Able ne ""} { return $Able }
    expr {[info commands ::winfo] ne ""}
}

proc ::virusassembler::hotkeys::take {command} {
    variable KEYS
    variable Kept
    if {$Kept ne ""} { return }
    set was [dict create]
    foreach k [user list keys] { dict set was [lindex $k 0] [lindex $k 1] }
    set Kept [dict create]
    foreach key $KEYS {
        if {![dict exists $was $key]} { continue }
        dict set Kept $key [dict get $was $key]
        user add key $key "$command $key"
    }
    return ""
}

proc ::virusassembler::hotkeys::put_back {} {
    variable Kept
    if {$Kept eq ""} { return }
    set was $Kept
    set Kept ""
    dict for {key command} $was { user add key $key $command }
    return ""
}

package provide virusassembler::hotkeys 0.1.0
