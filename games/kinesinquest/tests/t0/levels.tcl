# T0 · Every level after the first, played by the pilot to its end with its cargo; and each
# hidden cargo in it can be reached: a way is looked for by the rules.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin levels
package require kinesinquest::rules
source [file join $::plugintest::root tests pilot.tcl]
set LEVEL ::kinesinquest::level
testkit same "a name for each map" [llength [::kinesinquest::level::names]] [array size ${LEVEL}::MAPS]
for {set n 1} {$n < [llength [::kinesinquest::level::names]]} {incr n} {
    set end [::pilot::fly $n]
    set r [::kinesinquest::rules::result $end]
    testkit same "level [expr {$n + 1}]: the pilot delivers its cargo ([dict get $r seconds] s, [dict get $r lost] lost)" [list [dict get $end mode] [dict get $r delivered]] {won 1}
    set st [::kinesinquest::rules::fresh $n]
    set hidden {}
    foreach {p k} [array get ${LEVEL}::Tile] { if {$k eq "*"} { lappend hidden $p } }
    testkit same "three are hidden in it" [llength $hidden] 3
    foreach p [lsort -dictionary $hidden] {
        lassign [split $p ,] c r
        # from the floor a little before it: with a cargo, or else without
        set ways 0
        foreach {back big} {5 1 6 1 8 1 14 1 5 0} {
            if {![::kinesinquest::rules::Solid $st [expr {$c - $back}] 12]} continue
            set from $st
            foreach {k v} [list x [expr {($c - $back) * 48 + 24.0}] y 576.0 big $big safe 1.0] { dict set from $k $v }
            if {[set ways [::pilot::reach $from [list [expr {$c * 48 + 24}] [expr {$r * 48 + 48}]] {[dict exists $st taken $::p]} 1200]]} break
        }
        testkit check "the one at $p can be had" {$ways > 0}
    }
}
# the second collapse of level 4 cannot be waited out: whenever one comes to it, the ride is in time
set late {}
for {set k 0} {$k < 8} {incr k} {
    set st [::kinesinquest::rules::fresh 3]
    foreach {a v} [list x [expr {([lindex [dict get $st chases] 2] - 2) * 48.0}] y 576.0 big 1] { dict set st $a $v }
    for {set i 0} {$i < $k * 60} {incr i} { ::kinesinquest::rules::step st [::pilot::keys {0 0} 0] }
    set end [::pilot::fly 3 "" 240 $st]
    if {[dict get $end mode] ne "won" || [dict get $end lives] < 4} { lappend late $k }
}
testkit same "level 4: the second collapse is outrun at eight different moments" $late {}
testkit done -min 17
