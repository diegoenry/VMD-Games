# T0 · The replay's four seconds: where most happened, else the last ones; the whole of a
# shorter run. And a run played again from what was kept of it is the same run.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source -encoding utf-8 [file join $::plugintest::root tests player.tcl]
testkit begin replay
package require kinesinrun::track

proc of {steps events} { set t [::kinesinrun::track::new {s 0}]; dict set t steps $steps; dict set t events $events; return $t }
proc pickups {args} { lmap i $args { list $i pickup } }
testkit same "the longest streak" [::kinesinrun::track::moment [of 4800 [pickups 200 900 2000 2100 2200 2300 4000]]] {1880 2360}
testkit same "a smash counts for more" [::kinesinrun::track::moment [of 4800 [concat [pickups 200 260 900] {{3000 smash}} {{3010 smash}}]]] {2590 3070}
testkit same "the later of two alike" [::kinesinrun::track::moment [of 4800 [pickups 1000 3000]]] {2580 3060}
testkit same "nothing happened: the last 4 s" [::kinesinrun::track::moment [of 4800 {}]] {4320 4800}
testkit same "at the end it stops at the end" [::kinesinrun::track::moment [of 4800 [pickups 4790]]] {4320 4800}
testkit same "at the start it starts at the start" [::kinesinrun::track::moment [of 4800 [pickups 10 20]]] {0 480}
testkit same "a run of 2 s is shown whole" [::kinesinrun::track::moment [of 240 [pickups 100]]] {0 240}

set c [::kinesinrun::course::circuit 3]
set st [::kinesinrun::rules::new $c]
set t [::kinesinrun::track::new $st]
::player::reset
set h [expr {1 / 120.0}]
while {[dict get $st over] eq ""} {
    foreach k [::player::keys $st $c] {
        lassign [::kinesinrun::rules::press $st $c $k] st ev
        ::kinesinrun::track::key t $k $ev
    }
    lassign [::kinesinrun::rules::step $st $c $h] st ev
    ::kinesinrun::track::stepped t $st $ev
}
set end [dict get $t steps]
set again [::kinesinrun::track::at $t $c [expr {$end - 700}]]
for {set i [expr {$end - 700}]} {$i < $end} {incr i} { lassign [::kinesinrun::track::next $t $c $again $i] again ev }
testkit same "the same end, to the last figure" $again $st
testkit check "little is kept ([string length $t] letters)" {[string length $t] < 150000}
testkit done -min 9
