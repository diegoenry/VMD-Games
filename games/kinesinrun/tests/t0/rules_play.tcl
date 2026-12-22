# T0 · The rules: the same keys give the same run as in the first Kinesin Run 3D
# (tests/fixtures/play_<n>_<player>.txt), what happened is said once each, the medals.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source -encoding utf-8 [file join $::plugintest::root tests player.tcl]
testkit begin rules_play
package require kinesinrun::course
package require kinesinrun::rules
namespace import ::kinesinrun::rules::*

set KEY {Left left Right right space jump m mega Down land f boost}
proc lines {file} {
    set ch [open [file join $::plugintest::root tests fixtures $file]]
    set l [split [string trim [read $ch]] \n]
    close $ch
    return $l
}
for {set n 0} {$n < 6} {incr n} {
    set c [::kinesinrun::course::circuit $n]
    foreach player {winner idle hopper} {
        set st [new $c]
        set t -1
        set events {}
        set off ""
        set end ""
        foreach l [lines play_${n}_$player.txt] {
            if {[lindex $l 0] eq "end"} { set end [lindex $l 1]; break }
            lassign $l tick keys s x y life score count
            # (the ticks between two lines had no key)
            while {$t < $tick} {
                incr t
                if {$t == $tick} {
                    foreach k $keys { lassign [press $st $c [dict get $KEY $k]] st ev; lappend events {*}$ev }
                }
                lassign [step $st $c 0.05] st ev
                lappend events {*}$ev
            }
            set now [list [dict get $st life] [dict get $st score] [dict get $st count]]
            if {$off eq "" && ($now ne [list $life $score $count] || abs([dict get $st s] - $s) > 1e-4 ||
                abs([dict get $st x] - $x) > 1e-4 || abs([dict get $st y] - $y) > 1e-4)} {
                set off "tick $tick: $now at [dict get $st s] [dict get $st x] [dict get $st y], was $life $score $count at $s $x $y"
            }
        }
        if {$player eq "winner"} { set best [list $life $score $count] }
        testkit same "circuit $n, $player: the same run" $off ""
        testkit same "circuit $n, $player: the same end" [dict get $st over] $end
        set kinds [lmap e $events {lindex $e 0}]
        testkit same "circuit $n, $player: the end is said once" [llength [lsearch -all -regexp $kinds {^(won|lost)$}]] 1
        testkit same "circuit $n, $player: a life lost is a hit said" [llength [lsearch -all -exact $kinds hit]] [expr {3 - [dict get $st life]}]
        testkit same "circuit $n, $player: every pickup is said" [llength [lsearch -all -exact $kinds pickup]] [dict get $st count]
    }
    lassign [::player::whole $c] st log
    testkit same "circuit $n: the scripted player wins gold" [list [dict get $st over] [medal $st $c]] {won gold}
    # the game's own steps are shorter than the ones recorded: no less may come of it
    lassign [::player::whole $c 1 [expr {1 / 120.0}]] fine -
    testkit same "circuit $n: the same result in steps of 1/120 s" [lmap k {over life score count} { dict get $fine $k }] [list won {*}$best]
    testkit same "circuit $n: four legs, three of them announced" [lmap e $log { if {[lindex $e 1] ne "leg"} continue; lindex $e 2 }] {2 3 4}
}

# medals, on a circuit of 40 pickups
set c [dict replace [::kinesinrun::course::circuit 0] pickups 40]
foreach {name over count life want} {
    "95% and three lives" won 38 3 gold
    "95% and two lives" won 38 2 silver
    "under 95%, three lives" won 37 3 silver
    "80%" won 32 1 silver
    "under 80%" won 31 3 bronze
    "not delivered" lost 40 3 none
    "still running" "" 40 3 none
} { testkit same "medal: $name" [medal [dict replace [new $c] over $over count $count life $life] $c] $want }

# what happened, one at a time
proc course_of {events} { dict replace [::kinesinrun::course::circuit 0] events $events length 400.0 }
proc then_after {st c keys secs} {
    set all {}
    foreach k $keys { lassign [press $st $c $k] st ev; lappend all {*}$ev }
    lassign [step $st $c $secs] st ev
    list $st [concat $all $ev]
}
proc kinds {events} { lmap e $events { if {[lindex $e 0] eq "step"} continue; lindex $e 0 } }
set c [course_of {{3 block 0 0}}]
testkit same "a hit" [kinds [lindex [then_after [new $c] $c {} 1] 1]] hit
testkit same "a shield takes it" [kinds [lindex [then_after [dict replace [new $c] shield 1] $c {} 1] 1]] shielded
testkit same "a boost smashes it" [kinds [lindex [then_after [new $c] $c boost 1] 1]] {boost smash}
testkit same "stepping aside clears it" [kinds [lindex [then_after [new $c] $c right 1] 1]] clear
testkit same "a boost ends" [kinds [lindex [then_after [new [course_of {}]] [course_of {}] boost 3] 1]] {boost boostend}
testkit same "no charge, no boost" [kinds [lindex [then_after [dict replace [new $c] atp 0] $c boost 0.1] 1]] {}
testkit same "the last life is said" [kinds [lindex [then_after [dict replace [new $c] life 2] $c {} 1] 1]] {hit lastlife}
testkit same "the end is said after the hit" [kinds [lindex [then_after [dict replace [new $c] life 1] $c {} 1] 1]] {hit lost}
set c [course_of {{3 gold 0 0} {5 gold 4 0}}]
lassign [then_after [new $c] $c {} 1] st ev
testkit same "a pickup and a miss" [kinds $ev] {pickup miss}
testkit same "what the pickup was" [lindex [lsearch -inline -index 0 $ev pickup] 1] gold
lassign [then_after [new [course_of {}]] [course_of {}] jump 1.5] st ev
testkit same "a jump lands once" [kinds $ev] {jump land}
testkit check "and says how hard" {[lindex [lsearch -inline -index 0 $ev land] 1] > 5}
lassign [then_after [new [course_of {}]] [course_of {}] {} 1.2] st ev
testkit check "the feet are heard, one after the other" {[lmap e $ev {lindex $e 1}] in {{0 1 0 1} {1 0 1 0}}}
testkit same "after the end nothing moves" [lindex [step [dict replace [new $c] over won] $c 1] 1] {}

# what comes next, for the HUD
set c [course_of {{12 gold 2 0}}]
set u [next_up [new $c] $c]
testkit same "the next object, and the way to it" [list [dict get $u kind] [dict get $u turn]] {gold 2}
testkit near "and when" [dict get $u eta] 2.0 1e-6
testkit same "at the end there is none" [next_up [dict replace [new $c] next 1] $c] ""
foreach {name ev set want} {
    "a wall ahead" {6 wall 0 0} {} {jump or dodge}
    "a wall, now" {3 wall 0 0} {} {jump now}
    "a wall to the side" {6 wall 5 0} {} {path clear}
    "a wall with a boost" {6 wall 0 0} {boost 2.4} {smash it}
    "a gap" {6 gap 0 0} {} {jump the gap}
    "a break" {9 breach 0 0} {} {mega jump ahead}
    "a break, now" {5 breach 0 0} {} {mega jump now}
    "a break with boots" {9 breach 0 0} {boots 1} {boots will jump}
    "a break, in the air" {5 breach 0 0} {mega 1 y 3.0} {stay up}
    "an arch" {6 arch 0 0} {} {stay low}
    "an arch, in the air" {6 arch 0 0} {y 1.5} {land now}
    "a mine" {6 mine 0 0} {} {sidestep}
    "a sweeper" {6 sweep 0 0} {} {step aside}
    "a raised pickup" {6 gold 0 1} {} {jump for cargo}
    "a pickup" {6 shield 0 0} {} {shield}
} {
    set c [course_of [list $ev]]
    testkit same "words: $name" [dict get [next_up [dict replace [new $c] {*}$set] $c] words] $want
}
# the arrow says where to go, never into what is to be avoided
foreach {name ev lane want} {
    "a pickup to the left" {6 gold 10 0} 0 -3        "a spike cleared" {6 block 0 0} 1 0
    "a spike ahead" {6 block 0 0} 0 1                "a wall, its left lane" {6 wall 1 0} 0 -1
    "a wall, its right lane" {6 wall 12 0} 0 1       "a wall ahead" {6 wall 0 0} 0 2
    "beside a sweeper" {6 sweep 1 0} 0 -1            "a sweeper cleared" {6 sweep 2 0} 0 0
    "a mine ahead" {6 mine 0 0} 0 1                  "a gap" {6 gap 3 0} 0 0
} {
    set c [course_of [list $ev]]
    testkit same "the arrow: $name" [dict get [next_up [dict replace [new $c] lane $lane x $lane] $c] turn] $want
}
set into {}
foreach n {0 1 2 3 4 5} {
    set c [::kinesinrun::course::circuit $n]
    foreach e [dict get $c events] {
        lassign $e at kind where
        if {$kind ni {block wall mine sweep}} continue
        for {set lane 0} {$lane < 13} {incr lane} {
            set one [dict replace $c events [list $e]]
            set st [dict replace [new $c] s [expr {$at - 8}] lane $lane x $lane]
            set to [expr {$lane + [dict get [next_up $st $one] turn]}]
            set there [step [dict replace $st lane $to x $to] $one 2.5]
            if {[lsearch -index 0 [lindex $there 1] hit] >= 0} { lappend into "$n $kind $where from $lane" }
        }
    }
}
testkit same "followed, it is always safe" $into {}
testkit done -min 141
