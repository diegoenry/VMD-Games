# T0 · One step of the rules, one key: what each says happened. (That the numbers are
# today's is tested in today.tcl.)

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin rules_play
package require odyssey::rules
namespace import ::odyssey::rules::*

# a state with one thing just ahead, Finch at a place
proc with {kind x y args} {
    set st [new 0 0 0 3 0]
    dict set st events [list [list $kind 10 $x $y]]
    dict set st s 9.99
    foreach {k v} $args { dict set st $k $v }
    return $st
}
proc said {kind x y args} { lassign [step [with $kind $x $y {*}$args] 0.05] st ev; return $ev }

testkit same "it begins" [lmap k {s x y lives air made points over next} { dict get [new 0 1 5 3 2] $k }] {0.0 0.0 0.0 3 31 0 0 {} 0}
testkit same "steering" [lindex [press [new 0 0 0 3 0] left] 1] {{thrust -1 0}}
testkit near "it pushes" [dict get [lindex [press [new 0 0 0 3 0] left] 0] vx] -3.6 1e-9
testkit same "towing, it pushes less" [dict get [lindex [press [new 6 0 0 3 0] up] 0] vy] 2.1
testkit same "faster, slower" [list [lindex [press [new 0 0 0 3 0] faster] 1] [lindex [press [new 0 0 0 3 0] slower] 1]] {faster slower}
testkit same "at an obstacle" [said cell 0 0] {{hit cell 0}}
testkit same "past it" [lrange [lindex [said cell 4 0] 0] 0 2] {passed cell 0}
testkit check "with the room there was" {abs([lindex [said cell 4 0] 0 3] - 2.35) < 0.75}
testkit same "through an opening" [lrange [lindex [said valve 0 0 seconds 0.7] 0] 0 2] {through valve 0}
testkit same "its rim" [said valve 4 0] {{hit valve 0}}
testkit same "a tank left behind" [said air 0 0] {{missed air 0}}
testkit same "the fork" [list [said fork 0 0 x 1.0] [said fork 0 0 x -1.0]] {{{fork rapids}} {{fork shelter}}}
testkit same "the wall" [said "" 0 0 x 4.9] {{hit wall -1}}
testkit same "the last shield" [said cell 0 0 lives 2] {{hit cell 0} lastshield}
testkit same "none left" [said cell 0 0 lives 1] {{hit cell 0} {lost shields}}
testkit same "just hit, not again" [said cell 0 0 guard 1.0] {}
testkit same "out of air" [said cell 4 0 air 0.01] {{lost air}}
testkit same "air running low, once" [list [said log 0 0 s 0 air 8.01] [said log 0 0 s 0 air 7.9]] {airlow {}}
testkit same "missed the exit" [said exit 4 0] {{lost exit}}
testkit same "over, nothing more" [step [with cell 0 0 over lost] 0.05] [list [with cell 0 0 over lost] {}]

proc act {kind x y args} { lassign [press [with $kind $x $y s 5.0 {*}$args] act] st ev; list $ev [dict get $st next] }
testkit same "a logger taken" [act log 0.5 0] {{{took log 0}} 1}
testkit same "a tank taken" [dict get [lindex [press [with air 0 0 s 5.0] act] 0] air] 37
testkit same "Kite taken" [dict get [lindex [press [with kite 0 0 s 5.0] act] 0] towing] 1
testkit same "too far off" [act log 0 0 s -3.0] {{{nope closer}} 0}
testkit same "not aligned" [act log 3 0] {{{nope aim}} 0}
testkit same "a decoy needs no aim" [act drone 4 0] {{{decoy 0}} 1}
testkit same "recharging" [act drone 0 0 cool 2.0] {{{nope recharging}} 0}
testkit same "nothing to take" [act cell 0 0] {{{nope steer}} 0}
testkit same "at an opening it brakes" [act valve 0 0] {slower 0}
testkit same "nothing ahead" [lindex [press [with cell 0 0 next 1] act] 1] {{nope steer}}
testkit same "the leg is flown" [lindex [step [with cell 0 0 next 1 s 91.99] 0.05] 1] {done}
testkit same "the heart beats every 1.8 s" [apply {{} {
    set st [with cell 0 0 next 1 s 0.0]; set n 0
    for {set i 0} {$i < 1080} {incr i} { lassign [step $st [expr {1 / 120.0}]] st ev; if {"beat" in $ev} { incr n } }
    return $n
}}] 5
testkit done -min 32
