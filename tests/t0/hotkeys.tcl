# T0 · The 3D window's keys (shared/hotkeys.tcl): taken for a game and given back, but only
# those that are still the game's.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin hotkeys
package require vmdgames::hotkeys

# VMD's list of keys, by a stand-in
set keys {a {mol list} b {display resetview} c {rock off}}
proc user {what args} {
    if {$what eq "list"} { return [lmap {k c} $::keys { list $k $c "" }] }
    lassign $args - key command
    dict set ::keys $key $command
}
set was $keys
set kept [::vmdgames::hotkeys::take {a b z} ::game]
testkit same "taken; a key VMD has no command for is left alone" $keys {a {::game a} b {::game b} c {rock off}}
::vmdgames::hotkeys::put_back $kept
testkit same "given back" $keys $was

set kept [::vmdgames::hotkeys::take {a b} ::game]
user add key a {puts mine}
::vmdgames::hotkeys::put_back $kept
testkit same "a key given another command meanwhile keeps it" $keys {a {puts mine} b {display resetview} c {rock off}}
::vmdgames::hotkeys::put_back {}
testkit same "nothing taken, nothing done" [dict get $keys a] {puts mine}
rename user {}
testkit done -min 4
