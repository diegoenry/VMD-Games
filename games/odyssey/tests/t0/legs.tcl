# T0 · The seven legs: what is in each, how a layout is turned, and that a layout has a clean
# line.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin legs
package require odyssey::rescue
source -encoding utf-8 [file join $::plugintest::root tests pilot.tcl]
namespace import ::odyssey::legs::*

testkit same "the lengths" [lmap c {0 1 2 3 4 5 6} { dict get [leg $c] length }] {92 105 92 104 108 98 120}
testkit same "what each asks for" [lmap c {0 1 2 3 4 5 6} { list [dict get [leg $c] quota] [dict get [leg $c] wants] }] {{2 log} {2 valve} {1 air} {2 kit} {3 drone} {1 kite} {1 exit}}
testkit same "a layout as it is written" [lrange [lmap e [plan 0 0] { list [lindex $e 0] [lindex $e 1] [format %.3f [lindex $e 2]] [format %.3f [lindex $e 3]] }] 0 1] {{cell 12 -3.000 1.000} {log 24 2.000 1.000}}
testkit same "a quarter turn" [lmap v [lrange [lindex [plan 0 90] 0] 2 3] { format %.3f $v }] {-1.000 -3.000}
testkit same "a whole turn is none" [plan 3 7] [plan 3 367]
testkit same "the fork stands in the middle" [lindex [plan 2 33] end] {fork 75 0.0 0.0}
testkit same "the way by both routes" [list [route shelter] [route rapids]] {{0 1 2 3 5 6} {0 1 2 4 5 6}}

# A pilot who looks ahead comes through each of these unhit and with what the leg asks for,
# with no air saved. (tools/clean.tcl flies all 360 turns at each level: every one is clean.)
set bad {}
foreach level {0 1 2} {
    foreach turn {3 48 91 137 182 229 274 318} {
        foreach course {0 1 2 3 4 5 6} {
            set how [::pilot::leg $course $level [expr {$turn - [lindex {0 1 2 3 3 4 5} $course]}]]
            if {$how ne "clean"} { lappend bad [list $level $turn $course $how] }
        }
    }
}
testkit same "a clean line in the layouts tried" $bad {}
testkit check "a new rescue is seldom the one before" {[llength [lsort -unique [lmap i [lrepeat 300 0] { ::odyssey::rescue::deal }]]] > 200}
testkit done -min 9
