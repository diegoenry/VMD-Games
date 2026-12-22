# T0 · The story: a word for everything that can come, hints that are true, facts that say
# where they come from and are the ones of docs/facts.md.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin story
package require odyssey::story
proc st {course args} { dict replace [::odyssey::rules::new $course 1 0 3 0] {*}$args }
proc hint {st {inside 0}} { set n [::odyssey::story::next_up $st $inside]; if {$n eq ""} { return "" }; dict get $n hint }

set log [lindex [dict get [st 0] events] 1]
lassign $log - s x y
set near [st 0 s [expr {$s - 6}] next 1 x $x y $y]
testkit same "in reach and in the ring: D" [hint $near] "D: RECOVER"
testkit same "and it works" [lindex [::odyssey::rules::press $near act] 1] {{took log 1}}
testkit same "off the ring: steer" [hint [dict replace $near x -3]] "steer to it"
testkit check "which way" {[dict get [::odyssey::story::next_up [dict replace $near x -3] 0] dx] > 0}
testkit same "too far yet" [hint [dict replace $near s [expr {$s - 20}]]] "on course"
testkit same "nothing when it is far off" [hint [dict replace $near s [expr {$s - 40}]]] ""
lassign [lindex [dict get [st 0] events] 0] - s
set hits [st 0 s [expr {$s - 5}]]
lassign [::odyssey::rules::thing $hits 0] - - x y
testkit same "on course for a cell: steer clear" [hint [dict replace $hits x $x y $y]] "steer clear"
testkit same "past it" [hint [dict replace $hits x [expr {$x - 3}] y $y]] "clear of it"
testkit check "in the cell it is a hemoglobin" {[string match "HEMOGLOBIN*" [dict get [::odyssey::story::next_up $hits 1] name]]}

foreach course {0 1 2 3 4 5 6} {
    testkit check "leg $course: a goal and a word after it" {[::odyssey::story::goal [st $course]] ne "" && [::odyssey::story::onward $course] ne ""}
    testkit same "leg $course: every reason has words" [lmap why {air shields objective} { expr {[::odyssey::story::why [dict create why $why made 0 quota 2] $course] ne ""} }] {1 1 1}
}
foreach why {steer aim closer recharging focus} { testkit check "a D for nothing ($why) is answered" {[::odyssey::story::nope $why] ne ""} }

testkit same "six facts" [::odyssey::story::facts] 6
set ch [open [file join $::plugintest::root docs facts.md]]; fconfigure $ch -encoding utf-8; set page [read $ch]; close $ch
for {set i 0} {$i < 6} {incr i} {
    lassign [::odyssey::story::fact $i] fact source
    testkit check "fact [expr {$i + 1}] is in docs/facts.md, with a source" {[string first $fact $page] >= 0 && $source ne ""}
}
testkit same "they go round" [::odyssey::story::fact 6] [::odyssey::story::fact 0]
testkit done -min 35
