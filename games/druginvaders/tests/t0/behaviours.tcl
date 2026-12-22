# T0 - What each protein does, and what a boss does.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin behaviours
package require druginvaders::rules
namespace import ::druginvaders::rules::*
set IDLE {mx 0 my 0 fire {} dodge 0 blast 0}
proc run {n {in ""}} { global st; if {$in eq ""} { set in $::IDLE }; set ev {}; for {set i 0} {$i < $n} {incr i} { lappend ev {*}[step st $in] }; set ev }
proc said {ev what} { lsearch -all -inline -index 0 $ev $what }
# one protein, the ship far off to the side; it acts at once
proc acts {kind} {
    global st
    set st [fresh 1 3]
    go st
    dict set st coming [list [list 1e9 abl 9 0]]
    dict set st gap 0.05
    set id [::druginvaders::rules::AddEnemy st $kind 2 0 0 hold]
    dict set st x 900
    return $id
}
proc bullets {} { global st; lmap b [dict get $st bullets] { dict get $b kind } }

acts abl; run 5
testkit same "Abl: a phosphate" [bullets] phosphate
acts egfr; run 5
testkit same "EGFR: three" [bullets] {phosphate phosphate phosphate}
acts hivpr; run 5; dict set st gap 1e9
set was [bullets]; run 45
testkit same "HIV protease: a chain that is cut in two on its way" [list $was [bullets]] {peptide {half half}}
acts a2a; run 5
testkit same "A2A: adenosine" [bullets] adenosine
dict set st bullets [list [dict merge [lindex [dict get $st bullets] 0] [list x [dict get $st x] y [dict get $st y]]]]
set ev [run 1]
testkit same "which slows the ship and takes no heart" [list [said $ev slow] [dict get $st hearts] [expr {[dict get $st slow] > 1.9}]] {slow 4 1}
acts na; run 5; dict set st gap 1e9
testkit same "Neuraminidase: small viruses" [bullets] {virion virion}
set v [lindex [dict get $st bullets] 0]
dict set st bullets [list [dict merge $v {x 900 y 480 vx 0}]]
set ev [run 12 [dict merge $IDLE {fire A}]]
testkit same "which any drug stops" [list [llength [said $ev virion]] [bullets]] {1 {}}
set id [acts er]; run 5
testkit same "the estrogen receptor dives" [dict get $st enemies $id mode] dive
dict set st gap 1e9; set low 0; for {set i 0} {$i < 240} {incr i} { step st $IDLE; set low [expr {max($low, [dict get $st enemies $id y])}] }
testkit same "past the ship, and comes back to its place" [list [expr {$low > 700}] [dict get $st enemies $id mode]] {1 hold}
set id [acts pde5]; run 5; dict set st gap 1e9
testkit same "PDE5: a beam, said beforehand" [list [dict get $st enemies $id mode] [dict get $st hearts]] {beam 4}
set ev [run 54]; set before [said $ev beam]; set ev [run 20]
testkit same "a second later it is there, where the ship was" [list $before [llength [said $ev beam]] [llength [said $ev hit]]] {{} 1 1}
set id [acts ache]; run 5; dict set st gap 1e9; run 45
testkit same "AChE: four quick ones" [bullets] {dart dart dart dart}
acts dhfr; dict set st gap 1e9; set ev [run 460]
testkit same "DHFR doubles when it is left alone" [list [llength [said $ev twin]] [dict size [dict get $st enemies]]] {1 2}
run 3600
testkit check "but not for ever" {[dict get $st twins] == 5 && [dict size [dict get $st enemies]] == 6}

# --- the bosses: the first drug, the mutation, the second drug
foreach stage {2 5 8} kind {abl na egfr} then {ponatinib zanamivir osimertinib} {
    set st [fresh 1 4]
    dict set st stage $stage
    ::druginvaders::rules::Prepare st
    set first [::druginvaders::targets::of $kind drug]
    testkit same "$kind: its first drug is aboard" [expr {$first in [dict values [dict get $st slots]]}] 1
    go st
    run 200
    dict set st safe 1e9
    set b [dict get $st boss]
    set ev {}
    ::druginvaders::rules::BossStruck st ev caffeine 0 0
    testkit same "$kind: another drug bounces" [list [lindex $ev 0 0] [dict get $st boss hp]] [list bosswrong [dict get $b hp]]
    set n 0
    while {![dict get $st boss mutated] && [incr n] < 200} { ::druginvaders::rules::BossStruck st ev $first 0 0 }
    testkit same "$kind: near half its strength it mutates" [said $ev mutate] [list [list mutate $kind]]
    run 150
    set ev {}
    ::druginvaders::rules::BossStruck st ev $first 0 0
    testkit same "$kind: the first drug bounces from then on" [lindex $ev 0 0] bosswrong
    set seen [said [run 90] capsule]
    if {[llength [dict get $st capsules]]} { set seen [list [list capsule [dict get [lindex [dict get $st capsules] 0] drug]]] }
    testkit same "$kind: a capsule brings $then" [lindex $seen 0 1] $then
    set slot ""
    dict for {k d} [dict get $st slots] { if {$d eq $first} { set slot $k } }
    set c [lindex [dict get $st capsules] 0]
    dict set st capsules [list [dict merge $c [list x [dict get $st x] y [dict get $st y]]]]
    set ev [run 1]
    testkit same "$kind: on the first one's button" [said $ev took] [list [list took $then $slot]]
    set ev {}
    set n 0
    while {[dict get $st boss] ne "" && [incr n] < 200} { ::druginvaders::rules::BossStruck st ev $then 0 0 }
    testkit same "$kind: and that ends it" [list [llength [said $ev rage]] [llength [said $ev bossdown]] [dict size [dict get $st enemies]]] {1 1 0}
    run 1
    testkit same "$kind: the stage is over" [dict get $st mode] [lindex {clear won} [expr {$stage == 8}]]
}
# every attack there is can be flown out: it ends, and fires something
foreach a {volley ring sweep virions fan spiral} {
    set st [fresh 1 4]; go st
    set n 0; set over 0
    for {set i 0} {$i < 400 && !$over} {incr i} { set over [::druginvaders::rules::Pattern st ev $a [expr {$i / 60.0}] [expr {($i + 1) / 60.0}] 640 200] }
    testkit check "$a ends, and has fired" {$over && [llength [dict get $st bullets]] >= 6}
}
testkit done -min 40
