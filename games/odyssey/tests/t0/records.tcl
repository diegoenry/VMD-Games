# T0 · The records of the three difficulties. (How they are kept, set aside and shared is the
# arcade part's, tested with Kinesin Run; here is what this game keeps.)

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-records-[pid]-[clock clicks]"]
testkit begin records
package require odyssey::records
namespace eval ::r { namespace import ::odyssey::records::* }
set log {}
vmdkit logto [list apply {{level text} { lappend ::log $text }}]

testkit same "none at first" [::r::best 1] ""
testkit same "kept" [list [::r::add 1 {score 5000 medal silver route shelter retries 1}] [::r::best 1]] {1 {score 5000 medal silver route shelter retries 1}}
testkit same "gold with fewer points is better" [list [::r::add 1 {score 4000 medal gold route rapids retries 0}] [dict get [::r::best 1] route]] {1 rapids}
testkit same "each difficulty has its own" [::r::best 2] ""
testkit check "in Odyssey's folder" {[string match "$::env(VMDKIT_HOME)*Odyssey*records.json" [::r::path]]}
::r::forget_cache
testkit same "read back from the file" [dict get [::r::best 1] score] 4000
set f [::r::path]
set ch [open $f w]; puts $ch {{"best":{"1":{"score":7,"medal":"gold","route":"through the wall","retries":0}},"choices":{}}}; close $ch
::r::forget_cache
testkit same "a route that is none: the file is set aside, not deleted" [list [::r::best 1] [llength [glob -nocomplain $f.bad-*]] [llength $log]] {{} 1 1}
file delete -force $::env(VMDKIT_HOME)
testkit done -min 7
