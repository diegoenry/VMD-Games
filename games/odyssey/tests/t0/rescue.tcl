# T0 · A whole rescue: six legs, what is carried from one to the next, a leg flown again,
# Focus, and the medal at the end.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin rescue
package require odyssey::rescue
source -encoding utf-8 [file join $::plugintest::root tests pilot.tcl]
namespace import ::odyssey::rescue::*

proc events {run key} { lindex [press $run $key] 1 }
# the leg as good as flown, with these in its state
proc flown {run args} {
    foreach {k v} [concat {s 200.0 next 99} $args] { dict set run st $k $v }
    step $run 0.01
}
set run [new 1 45]
testkit same "it begins" [lmap k {at index course shields charges bank golds retries} { dict get $run $k }] {flight 0 0 3 1 0 0 0}
testkit same "keys are the rules'" [events $run left] {{thrust -1 0}}

lassign [flown $run made 2 air 20.55] run ev
testkit same "a gold leg" [lrange $ev end-2 end] {done charge {leg gold}}
testkit same "what is carried" [lmap k {at golds airbank shields charges} { dict get $run $k }] {card 1 6 3 2}
testkit same "the points: ten a second of air, twice at Pilot, and 300 for gold" [dict get $run bank] 710
testkit same "steering on a card does nothing" [press $run left] [list $run {}]
testkit same "nor does time" [step $run 0.1] [list $run {}]
lassign [press $run act] run ev
testkit same "D goes on" [list $ev [dict get $run at] [dict get $run index] [dict get $run st air]] {{{begins 1}} flight 1 35}

lassign [flown $run made 1] low ev
testkit same "without what the leg asks for" [list [dict get $low at] [lindex $ev end]] {retry {again objective}}
testkit same "nothing is earned by it" [dict get $low bank] 710
lassign [press $low go] again ev
testkit same "the same leg again" [list $ev [dict get $again index] [dict get $again retries] [dict get $again st]] [list {{begins 1}} 1 1 [dict get $run st]]
lassign [flown $run made 2 lives 2 crashes 1] run2
testkit same "met, but hit: no gold, and the shield stays lost" [lmap k {golds shields} { dict get $run2 $k }] {1 2}
lassign [flown $run made 2 lives 1 crashes 0] run2
testkit same "gold gives a shield back" [lmap k {golds shields} { dict get $run2 $k }] {2 2}

# the fork
set at3 [lindex [press $run2 go] 0]
testkit same "the third leg" [dict get $at3 course] 2
foreach {side course} {shelter 3 rapids 4} {
    set r [lindex [flown $at3 made 1 route $side] 0]
    testkit same "$side" [dict get [lindex [press $r go] 0] course] $course
}

# Focus
lassign [press $run focus] slow ev
testkit same "Focus" [list $ev [dict get $slow charges] [dict get $slow focus]] {focus 1 3.0}
testkit same "not twice at once, not without a charge" [list [events $slow focus] [events [dict replace $run charges 0] focus]] {{{nope focus}} {{nope focus}}}
testkit near "time goes at 40%" [dict get [lindex [step $slow 0.05] 0] st seconds] 0.02 1e-9
testkit near "for three seconds" [dict get [lindex [step $slow 0.05] 0] focus] 2.95 1e-9
set two [dict replace $run st [dict replace [dict get $run st] made 2]]
testkit same "two things done charge it" [list [lindex [step $two 0.01] 1] [dict get [lindex [step $two 0.01] 0] charges]] {charge 3}

# medals
proc medal_of {golds retries} { medal [dict replace [new 0 1] at home golds $golds retries $retries] }
testkit same "the medals" [list [medal_of 3 0] [medal_of 4 0] [medal_of 5 3] [medal_of 6 0] [medal_of 6 1]] {bronze silver silver gold silver}
testkit same "not home, none" [medal [new 0 1]] none

# a pilot flies home, in the steps of the game
foreach {level branch} {0 shelter 2 rapids} {
    set run [::pilot::fly [new $level 1] $branch [expr {1 / 120.0}]]
    testkit same "home, $level by the $branch" [list [dict get $run at] [dict get $run branch] [medal $run]] [list home $branch gold]
}
testkit done -min 24
