# T0 · What is shown again: the best four seconds of the last two legs, and a leg played
# again from what was kept of it is the same leg.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source -encoding utf-8 [file join $::plugintest::root tests pilot.tcl]
testkit begin replay
package require odyssey::track

testkit same "what counts" [::odyssey::track::told {{took kite 4} {took air 2} {took log 1} beat {passed cell 1 0.3} {passed cell 1 1.4} {through exit 7 0.5} {through valve 2 0.4} {decoy 1} {hit cell 1}}] {kite oxygen item near exit gate decoy}
proc of {steps events} { set t [::odyssey::track::new {s 0}]; dict set t steps $steps; dict set t events $events; return $t }
testkit same "Kite found outdoes three near passes" [::odyssey::track::best [list [of 4800 {{600 near} {700 near} {800 near} {3000 kite}}]]] {0 2580 3060}
testkit same "the better of two legs" [::odyssey::track::best [list [of 4800 {{3000 kite}}] [of 4800 {{3000 oxygen}}]]] {0 2580 3060}
testkit same "the later of two alike" [::odyssey::track::best [list [of 4800 {{3000 near}}] [of 4800 {{4000 near}}]]] {1 3580 4060}
testkit same "nothing happened: the end of the last" [::odyssey::track::best [list [of 4800 {}] [of 2400 {}]]] {1 1920 2400}

# a whole leg, with a Focus in it
set run [::odyssey::rescue::new 1 5]
dict set run index 4
lassign [::odyssey::rescue::Begin $run] run
set t [::odyssey::track::new $run]
set n 0
while {[dict get $run at] eq "flight"} {
    if {$n % 12 == 0} {
        set keys [::pilot::keys [dict get $run st] shelter]
        if {$n == 600} { lappend keys focus }
        foreach k $keys {
            lassign [::odyssey::rescue::press $run $k] run ev
            ::odyssey::track::key t $k [::odyssey::track::told $ev]
        }
    }
    lassign [::odyssey::rescue::step $run $::odyssey::track::STEP] run ev
    ::odyssey::track::stepped t $run [::odyssey::track::told $ev]
    incr n
}
testkit same "Kite is found in it" [list [dict get $run at] [expr {[lsearch -index 1 [dict get $t events] kite] >= 0}]] {card 1}
set end [dict get $t steps]
set from [expr {$end - 1300}]
set again [::odyssey::track::at $t {} $from]
for {set i $from} {$i < $end} {incr i} { lassign [::odyssey::track::next $t {} $again $i] again }
testkit same "the same end, to the last figure" $again $run
testkit check "little is kept ([string length $t] letters)" {[string length $t] < 120000}
testkit done -min 8
