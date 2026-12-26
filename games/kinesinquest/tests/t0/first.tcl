# T0 · Level 1, played: by the pilot to the end with its cargo, not by holding right; each hidden
# cargo can be had and left again.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin first
package require kinesinquest::rules
source [file join $::plugintest::root tests pilot.tcl]
set LEVEL ::kinesinquest::level
proc key {args} { dict merge {mx 0 jump 0 hop 0 shoot 0 put 0 duck 0 boost 0} $args }
proc go {n args} { for {set i 0} {$i < $n} {incr i} { ::kinesinquest::rules::step ::st [key {*}$args]; dict set args hop 0; dict set args put 0 } }
proc walk {tile {left 600}} { while {abs([dict get $::st x] - $tile * 48) > 6 && [incr left -1]} { go 1 mx [expr {$tile * 48 > [dict get $::st x] ? 0.6 : -0.6}] }; go 12 }
proc leap {{n 34}} { go 1 jump 1 hop 1; go $n jump 1 }
proc found {} { llength [dict get $::st secrets] }
proc put_at {tile row big} { set ::st [::kinesinquest::rules::fresh 0]; foreach {k v} [list x [expr {$tile * 48.0}] y [expr {$row * 48.0}] big $big foes {}] { dict set ::st $k $v }; go 2 }

set end [::pilot::fly 0]
set r [::kinesinquest::rules::result $end]
testkit same "the pilot delivers the cargo" [list [dict get $end mode] [dict get $r delivered] [dict get $end lives]] {won 1 4}
testkit check "in under two minutes ([dict get $r seconds] s)" {[dict get $r seconds] < 120}
set st [::kinesinquest::rules::fresh 0]; go 3600 mx 1
testkit check "holding right is not enough" {[dict get $st mode] ne "won"}
set st [::kinesinquest::rules::fresh 0]; set i 0; while {[incr i] < 7200 && [dict get $st mode] in {play dead}} { go 1 mx 1 jump [expr {$i % 50 < 30}] hop [expr {$i % 50 == 0}] }
testkit check "nor is hopping blindly" {[dict get $st mode] ne "won"}

::kinesinquest::level::use 0
set hidden {}; set checks 0; set signs {}
foreach {p k} [array get ${LEVEL}::Tile] { if {$k eq "*"} { lappend hidden [lindex [split $p ,] 0] }; lappend signs $k }
testkit same "three are hidden" [llength $hidden] 3
testkit same "every kind of thing is met" [lmap k {B ? o T s C - = #} { if {$k in $signs} continue; set k }] {}

# 1: behind crust, from the actin below it
lassign [lsort -integer $hidden] one two three
put_at [expr {$one + 0.5}] 9 1
leap 60; go 40; leap 60
testkit same "the first: break the crust, jump in" [found] 1
put_at [expr {$one + 0.5}] 9 0; leap 60; go 40; leap 60
testkit same "not without a cargo" [found] 0
# 2: in the tunnel, for the small only
put_at [expr {$two - 9.5}] 12 0; go 60
walk [expr {$two - 10.5}]
testkit same "at the station: big" [dict get $st big] 1
walk [expr {$two - 8.5}]; go 60 mx 1
testkit same "too big for the tunnel" [found] 0
walk [expr {$two - 8}]; go 1 put 1; walk [expr {$two + 0.5}]
testkit same "the second: the cargo put down first" [list [found] [dict get $st big]] {1 0}
walk [expr {$two - 8.5}]
testkit same "and taken up again on the way out" [dict get $st big] 1
# 3: the spring, then on the great dynein's back
put_at [expr {$three + 16.5}] 12 1; go 20
for {set i 0} {$i < 200 && !([dict get $st ground] && [dict get $st y] == 288)} {incr i} { go 1 }
testkit same "the spring throws it onto the actin" [list [dict get $st y] [dict get $st ground]] {288.0 1}
walk [expr {$three + 13.3}]
for {set i 0} {$i < 1500} {incr i} { foreach {id m} [dict get $st movers] { if {[dict get $m kind] eq "R"} break }; if {[dict get $m v] < 0 && [dict get $m x] > ($three + 11) * 48} break; go 1 }
while {[dict get $st x] > [dict get $st movers $id x] && [dict get $st lives] == 4} { go 1 mx -0.6 }; go 10
testkit same "on its back" [dict get $st on] $id
for {set i 0} {$i < 900 && [dict get $st x] > ($three + 3.2) * 48} {incr i} { go 1 }
go 1 jump 1 hop 1; for {set i 0} {$i < 60} {incr i} { go 1 jump [expr {$i < 6}] mx [expr {-0.6 * ([dict get $st x] > ($three + 0.6) * 48)}] }
testkit same "the third, at the end of the ride" [found] 1
# the long legs, and what they are good for
proc over {legs} { put_at 63 12 0; dict set ::st legs $legs; go 10; leap 70; go 30; dict get $::st y }
testkit same "the actin after them is for long legs only" [list [over 1] [over 0]] {336.0 576.0}
# each loop, with the ATP that lies before it
proc rounds {from to} { put_at $from 12 0; set n 0; set i 0; while {[dict get $::st x] < $to * 48 && [incr i] < 1500} { foreach e [::kinesinquest::rules::step ::st [key mx 1 boost 1]] { if {[lindex $e 0] eq "looped"} { incr n } } }; return $n }
testkit same "the loops are run round with what lies before them: one, then two" [list [rounds 138.5 165] [rounds 312.5 344]] {1 2}
testkit done -min 17
