# T0 · The records: the best run of each circuit kept in a file, a broken file set aside
# and never deleted, the choices of sound and calm kept too.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-records-[pid]-[clock clicks]"]
testkit begin records
package require kinesinrun::records
namespace eval ::r { namespace import ::kinesinrun::records::* }
::vmdgames::arcade::say_to [list apply {{level text} { lappend ::log $text }}]
set log {}

testkit same "none at first" [::r::best 0] ""
testkit same "the first is the best" [::r::add 0 {score 5000 count 20 medal bronze life 1}] 1
testkit same "and is read back" [::r::best 0] {score 5000 count 20 medal bronze life 1}
testkit same "a better medal wins, though with fewer points" [list [::r::add 0 {score 4000 count 30 medal silver life 1}] [dict get [::r::best 0] medal]] {1 silver}
testkit same "a worse medal does not, though with more points" [list [::r::add 0 {score 9000 count 20 medal bronze life 1}] [dict get [::r::best 0] score]] {0 4000}
testkit same "with the same medal the points decide" [list [::r::add 0 {score 4100 count 30 medal silver life 1}] [::r::add 0 {score 4100 count 30 medal silver life 1}]] {1 0}
testkit same "each circuit has its own" [::r::best 5] ""
::r::add 5 {score 1 count 40 medal gold life 3}
testkit same "both are kept" [list [dict get [::r::best 0] score] [dict get [::r::best 5] medal]] {4100 gold}

testkit same "a choice not made yet" [::r::choice sound 1] 1
::r::choose sound 0
testkit same "a choice is kept, and the records too" [list [::r::choice sound 1] [dict get [::r::best 0] score]] {0 4100}

set f [::r::path]
testkit check "the file is in the kit's folder" {[string match "$::env(VMDKIT_HOME)*" $f] && [file exists $f]}
foreach broken [list "\{ not json" "\[1,2\]" "{\"best\":{\"0\":{\"score\":\"many\"}}}" ""] {
    set ch [open $f w]; puts -nonewline $ch $broken; close $ch
    ::r::forget_cache
    set n [llength [glob -nocomplain $f.bad-*]]
    testkit same "a broken file ([string range $broken 0 11]) counts as none and is set aside" [list [::r::best 0] [file exists $f] [expr {[llength [glob -nocomplain $f.bad-*]] - $n}]] {{} 0 1}
}
testkit check "and that is said" {[llength $log] == 4 && [string match "*set aside*" [lindex $log 0]]}
::r::add 0 {score 5 count 16 medal bronze life 1}
testkit same "and it goes on" [dict get [::r::best 0] score] 5
# another VMD with the game open: neither forgets what the other keeps
set other [interp create]
$other eval [list set ::auto_path $::auto_path]
$other eval { package require kinesinrun::records; namespace eval ::r { namespace import ::kinesinrun::records::* }; ::r::best 3 }
$other eval { ::r::add 3 {score 9000 count 48 medal gold life 3} }
::r::choose calm 1
testkit same "a choice made here keeps the record made there" [$other eval { ::kinesinrun::records::forget_cache; dict get [::r::best 3] medal }] gold
$other eval { ::r::add 4 {score 8000 count 40 medal silver life 2} }
testkit same "a worse run here does not replace a better one from there" [list [::r::add 4 {score 9500 count 36 medal bronze life 1}] [dict get [::r::best 4] medal]] {0 silver}
::r::choose calm 0
interp delete $other
set log {}
set f [::r::path]
set ch [open $f w]; puts $ch {{"best":{"2":{"score":7,"count":32,"medal":"bronze","life":1}},"choices":{"sound":"loud","calm":"1","hat":"red"}}}; close $ch
::r::forget_cache
testkit same "a choice that is none is left out, the records stay" [list [::r::choice sound 1] [::r::choice calm 0] [::r::choice hat none] [dict get [::r::best 2] score]] {1 1 none 7}
::r::choose calm 0
::r::clear
testkit same "cleared" [::r::best 0] ""
testkit same "clearing leaves the choices" [::r::choice calm 0] 0

# a folder that cannot be written: the game goes on, the best is known while it runs
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-no-folder-[pid]-[clock clicks]"]
set ch [open $::env(VMDKIT_HOME) w]; close $ch
::r::forget_cache
testkit same "nowhere to write: no error" [list [catch { ::r::add 1 {score 7 count 24 medal bronze life 1} } n] [dict get [::r::best 1] score]] {0 7}
file delete $::env(VMDKIT_HOME)
testkit done -min 22
