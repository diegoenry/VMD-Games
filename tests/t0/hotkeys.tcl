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

# Two or three games at once (each ends when it likes): VMD's commands come back in any order
set keys {a {mol list} b {display resetview}}
set vmd $keys
foreach order {{A B A B} {A B B A} {A B C B A C} {A B C B C A} {A B C A B C} {A B C C B A}} {
    set keys $vmd
    set k [dict create]
    foreach g $order {
        if {![dict exists $k $g]} {
            dict set k $g [::vmdgames::hotkeys::take {a b} ::$g]
        } else {
            ::vmdgames::hotkeys::put_back [dict get $k $g]
            dict unset k $g
            # (the keys are the last opened of those still open, or VMD's)
            set want $vmd
            foreach h [dict keys $k] { set want [dict create a "::$h a" b "::$h b"] }
            testkit same "$order: after $g ends" $keys $want
        }
    }
}
# taken by A then B, rebound by the user, then both end: the user's stays
set keys $vmd
set ka [::vmdgames::hotkeys::take {a} ::A]
set kb [::vmdgames::hotkeys::take {a} ::B]
user add key a {puts mine}
::vmdgames::hotkeys::put_back $ka
::vmdgames::hotkeys::put_back $kb
testkit same "two games, the user's command kept" [dict get $keys a] {puts mine}
# taken by A, rebound by the user, taken by B; A ends, then B: the user's comes back
set keys $vmd
set ka [::vmdgames::hotkeys::take {a} ::A]
user add key a {puts mine}
set kb [::vmdgames::hotkeys::take {a} ::B]
::vmdgames::hotkeys::put_back $ka
testkit same "a rebound key, taken again: the second game keeps it" [dict get $keys a] {::B a}
::vmdgames::hotkeys::put_back $kb
testkit same "a rebound key, taken again: the user's comes back" [dict get $keys a] {puts mine}
# A game's keeper of its keys: taken once, given back once
namespace eval ::mine { variable KEYS {a b} }
::vmdgames::hotkeys::keeper ::mine
set keys {a {mol list} b {display resetview} c {rock off}}
set was $keys
set ::mine::Able 1
testkit same "able, as it is said" [list [::mine::able] [set ::mine::Able 0; ::mine::able]] {1 0}
::mine::take ::game
::mine::take ::other
testkit same "taken once: the second time changes nothing" $keys {a {::game a} b {::game b} c {rock off}}
::mine::put_back
::mine::put_back
testkit same "given back, and again nothing" [list $keys $::mine::Kept] [list $was ""]
set ::mine::Able ""
testkit same "able, not said: is there a window?" [::mine::able] [expr {[info commands ::winfo] ne ""}]

rename user {}
testkit done -min 25
