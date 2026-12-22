# T1 · A whole rescue through all its states in VMD: legs, cards, Kite's scene, the replay,
# the medal, and again.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source -encoding utf-8 [file join $::plugintest::root tests drive.tcl]
testkit begin states
set before [vmdkit sandbox state]
set heard {}
::d::on [list apply {{what args} { if {$what ne "tick"} { lappend ::heard [list $what {*}$args] } }}]

::d::start 0 5
begin_run
testkit same "leg 1 cleared: its card" [list [fly] [st at] [st index]] {card card 0}
testkit check "with what it was worth" {[dict get [st last] points] > 0 && [dict get [st last] gold]}
press act
testkit same "a D too soon does not pass the card" [st state] card
set c0 $::odyssey::drive::S(coast)
go 0.5
testkit check "Finch flies on behind the card" {$::odyssey::drive::S(coast) > $c0}
press act
go 0.02
testkit same "D: leg 2" [list [st state] [st index]] {flight 1}
fly; go 0.6; press go
testkit same "Enter does too" [list [st state] [st index]] {flight 2}
testkit same "leg 3, by the shelter" [list [fly] [st branch]] {card shelter}
testkit same "its card is in the cell" [molinfo [::odyssey::stage::id crowd/0] get drawn] 1
go 0.6; press act; fly; go 0.6; press act
testkit same "in leg 5 Kite is found: the scene" [list [fly] [st index] [st towing]] {scene 4 1}
set s0 [st s]
set air [st air]
press act act
testkit same "D pressed on as Kite is taken does not skip it" [st state] scene
go 2.0
testkit same "the rules' clock stands" [list [st s] [st air]] [list $s0 $air]
testkit check "at most 4 s" {[until flight 4] eq "flight"}
testkit same "and nothing was fired" [st air] $air
fly; go 0.6; press act
testkit same "home: the vessel again, both ships" [list [fly] [st at] [st index] [molinfo [::odyssey::stage::id vessel/0] get drawn] [molinfo [::odyssey::stage::id kite] get drawn]] {replay home 5 1 1}
testkit same "six gold legs, none flown twice" [list [st medal] [st golds] [st retries] [st new_best]] {gold 6 0 1}
press act
testkit same "a D at the exit does not skip the replay" [st state] replay
go 3
testkit same "it is shown" [st state] replay
testkit same "then the result" [until result 8] result
testkit check "with a fact and its source" {[string length [st fact]] > 20 && [string match "*(*)*" [st fact]]}
testkit same "a record is kept" [list [dict get [st best] score] [dict get [st best] route]] [list [st bank] shelter]
go 0.6; press act
testkit same "D: the title again" [list [st state] [st level]] {title 0}

# the other side, the scene skipped, the replay skipped
press 3
begin_run
fly rapids; go 0.6; press act; fly rapids; go 0.6; press act; fly rapids; go 0.6; press act
testkit same "the rapids: Silent Running" [list [st course] [st branch] [st level]] {4 rapids 2}
fly rapids; go 0.6; press act
testkit same "the scene" [fly rapids] scene
go 0.7
press left
testkit same "any key skips it" [st state] flight
testkit same "once" [llength [lsearch -all $heard {state scene}]] 2
leap 5 s 118.0 made 1 towing 1
until replay 5
go 0.7
press go
testkit same "Enter skips the replay" [st state] result
press 2
go 0.7; press 2
testkit same "2 at the end: the title as Pilot" [list [st state] [st level]] {title 1}

# shot down, and the leg again
begin_run
leap 0 lives 1
for {set i 0} {$i < 900 && [st state] eq "flight"} {incr i} {
    lassign [::odyssey::rules::thing [dict get $::odyssey::drive::S(run) st] [st next]] - - x y
    foreach k {x y} v [list $x $y] { if {$v ne ""} { dict set ::odyssey::drive::S(run) st $k $v } }
    go 0.02
}
testkit same "the last shield gone" [list [st state] [dict get [st last] why]] {card shields}
go 0.6; press act
go 0.9
testkit check "flying again within a second" {[st state] eq "flight" && [st s] > 2 && [st retries] == 1}

::d::stop
testkit same "VMD is as it was" [vmdkit sandbox diff $before [vmdkit sandbox state]] {}
testkit done -min 27
