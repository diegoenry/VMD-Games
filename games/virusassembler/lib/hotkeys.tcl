# virusassembler::hotkeys — what each key does, and the keys of VMD's 3D window that a
# game takes, with what they did before it (taken and given back by vmdgames::hotkeys,
# in shared/). The space bar cannot be taken there: F docks instead.

package require Tcl 8.6-
package require vmdgames::hotkeys 0.1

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
}
# (able, take command, put_back)
::vmdgames::hotkeys::keeper ::virusassembler::hotkeys

# What a key does: an action and its word, or "".
proc ::virusassembler::hotkeys::action {keysym} {
    variable ACTIONS
    if {$keysym eq "space"} { return dock }
    if {[string length $keysym] == 1} { set keysym [string tolower $keysym] }
    if {[dict exists $ACTIONS $keysym]} { return [dict get $ACTIONS $keysym] }
    return ""
}

package provide virusassembler::hotkeys 0.1.0
