# T0 - The rules of a run: buttons, hits and misses, the row, the blast, hearts, the end.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin rules_play
package require druginvaders::rules
namespace import ::druginvaders::rules::*
set IDLE {mx 0 my 0 fire {} dodge 0 blast 0}
proc with {args} { dict merge $::IDLE $args }
# steps with the same keys; what happened
proc run {n {in ""}} { global st; if {$in eq ""} { set in $::IDLE }; set ev {}; for {set i 0} {$i < $n} {incr i} { lappend ev {*}[step st $in] }; set ev }
proc said {ev what} { lsearch -all -inline -index 0 $ev $what }
# a field with one protein held right over the ship, and nothing that attacks
proc one {kind {level 1}} {
    global st
    set st [fresh $level 1]
    go st
    dict set st coming {}
    dict set st gap 1e9
    set id [::druginvaders::rules::AddEnemy st $kind 2 0 0 hold]
    dict set st coming [list [list 1e9 abl 9 0]]
    step st $::IDLE
    dict set st x [dict get $st enemies $id x]
    return $id
}

set st [fresh 1 5]
testkit same "a run begins before its first stage" [list [dict get $st mode] [dict get $st hearts] [dict get $st score]] {brief 4 0}
testkit same "pairs met for the first time are on the buttons" [dict get $st slots] {X imatinib Y indinavir A caffeine B {}}
testkit err "a drug not known yet" { put st X donepezil } "no drug*"
testkit err "no such button" { put st Q imatinib } "no button*"
put st B imatinib
testkit same "a drug is on one button: they change places" [dict get $st slots] {X {} Y indinavir A caffeine B imatinib}
testkit same "nothing moves before the stage is begun" [list [step st $IDLE] [dict get $st t]] {{} 0.0}
go st
testkit err "begun once" { go st } "*on already"
testkit err "and loaded only before" { put st X imatinib } "*before a stage"

set id [one abl]
set ev [run 60 [with fire X]]
testkit same "the right drug: gone, a hundred points" [list [lindex [said $ev right] 0 1] [lindex [said $ev right] 0 5] [dict get $st score] [dict get $st right]] [list $id 100 100 1]
set id [one abl]
dict set st row 9
dict set st mult 3
set ev [run 32 [with fire Y]]
testkit same "the wrong drug bounces: it stays, the row ends, no points lost" [list [dict exists $st enemies $id] [lindex [said $ev wrong] 0 1] [dict get $st row] [dict get $st mult] [dict get $st score] [dict get $st hearts]] [list 1 $id 0 1 0 4]
set id [one abl]
set ev {}
::druginvaders::rules::Struck st ev $id indinavir 0 0
testkit same "and nothing fires for half a second" [list [said [run 28 [with fire X]] fire] [llength [said [run 6 [with fire X]] fire]]] {{} 1}
testkit same "a button without a drug fires nothing" [said [run 30 [with fire B]] fire] {}
one abl
dict set st x 60
testkit same "held, a button goes on firing, six a second" [llength [said [run 60 [with fire X]] fire]] 6
testkit same "of two held, the one pressed last" [lindex [said [run 12 [with fire {X Y}]] fire] end] {fire Y}

one abl
for {set i 0} {$i < 4} {incr i} { ::druginvaders::rules::Row st ev }
testkit same "four in a row: twice the points" [dict get $st mult] 2
for {set i 0} {$i < 60} {incr i} { ::druginvaders::rules::Row st ev }
testkit same "eight times at most" [dict get $st mult] 8

one abl
dict set st bullets {}
set id2 [::druginvaders::rules::AddEnemy st er 7 0 0 hold]
run 2
testkit same "no blast before it is full" [said [run 1 [with blast 1]] blast] {}
dict set st blast 14.0
::druginvaders::rules::AddBullet st phosphate 300 300 0 0 9
set ev [run 1 [with blast 1]]
testkit same "the blast: every protein in sight, what they fired too, and it is empty" [list [llength [said $ev right]] [dict get $st bullets] [dict get $st blast] [dict size [dict get $st enemies]]] {2 {} 0.0 0}

one abl
proc shot_at_ship {} { global st; ::druginvaders::rules::AddBullet st phosphate [dict get $st x] [expr {[dict get $st y] - 6}] 0 60 9 }
shot_at_ship
dict set st row 5
set ev [run 1]
testkit same "hit: a heart less, the row ends, a moment safe" [list [llength [said $ev hit]] [dict get $st hearts] [dict get $st row] [dict get $st safe]] {1 3 0 2.0}
shot_at_ship
testkit same "safe: not hit again" [list [said [run 5] hit] [dict get $st hearts]] {{} 3}
dict set st safe 0.0
dict set st bullets {}
run 1 [with dodge 1 mx 1]
shot_at_ship
testkit same "nothing hits in a dash" [list [said [run 4] hit] [dict get $st hearts]] {{} 3}
testkit same "nor is there a second dash at once" [said [run 5 [with dodge 1 mx 1]] dash] {}
one abl
::druginvaders::rules::AddBullet st phosphate [expr {[dict get $st x] + 40}] [expr {[dict get $st y] - 60}] 0 300 9
set ev [run 30]
testkit same "a near miss scores once" [list [llength [said $ev graze]] [said $ev hit] [dict get $st score]] {1 {} 25}

one abl
dict set st hearts 1
shot_at_ship
set ev [run 1]
testkit same "the last heart: lost" [list [lindex $ev end] [dict get $st mode] [dict get [result $st] medal]] {lost over none}
dict set st score 5001
again st
testkit same "gone on with: the same stage, all hearts, half the points" [list [dict get $st mode] [dict get $st stage] [dict get $st hearts] [dict get $st score] [dict get $st retries]] {brief 0 4 2500 1}

one abl
dict set st coming {}
set ev [run 60 [with fire X]]
testkit same "the last one gone: the stage is cleared, more for one without a hit" [list [lindex [said $ev clear] 0] [dict get $st mode]] {{clear 1000} clear}
go st
testkit same "then the next" [list [dict get $st mode] [dict get $st stage]] {brief 1}

# medals
proc medal {right wrong lost retries} { global st; foreach k {right wrong lost retries} { dict set st $k [set $k] }; dict set st mode won; dict get [result $st] medal }
testkit same "medals" [list [medal 50 50 0 0] [medal 80 20 9 0] [medal 90 10 3 0] [medal 90 10 2 0] [medal 100 0 0 1]] {bronze silver silver gold bronze}

# a drug that is not aboard comes
set id [one abl]
dict set st slots {X indinavir Y caffeine A {} B {}}
dict set st coming {}
set ev [run 380]
testkit same "a drug that is missing comes in a capsule" [lindex [said $ev capsule] 0 1] imatinib
set c [lindex [dict get $st capsules] 0]
dict set st x [dict get $c x]
dict set st y 500
dict set st capsules [list [dict merge $c {y 470.0}]]
set ev [run 1]
testkit same "taken, it is on a button that was free" [list [lindex $ev 0] [dict get $st slots B]] {{took imatinib B} imatinib}
testkit done -min 30
