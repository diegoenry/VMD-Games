# T0 · where the eye, the cursor and the piece are (lib/view.tcl).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixture.tcl]
package require virusassembler::view
package require virusassembler::game
package require virusassembler::players
package require virusassembler::level
package require vmdkit::json
testkit begin view
set W ::virusassembler::view
set V ::virusassembler::vec
set G ::virusassembler::game
set P ::virusassembler::players
foreach e $vatest::ENTRIES { set level($e) [vatest::level $e] }
set same $::virusassembler::vec::SAME
proc deg {a} { expr {$a * 180 / acos(-1)} }

# the site's axis 60° off the line of sight, to the right, level
foreach e $vatest::ENTRIES {
    set l $level($e); set worst 0.0; set R $same; set most 0.0
    for {set c 0} {$c < [dict get $l n]} {incr c} {
        set R [${W}::turned $R $l $c]
        lassign [${V}::moved $R [lindex [dict get $l normal] $c]] x y z
        set worst [expr {max($worst, abs([deg [expr {acos($z)}]] - 60), abs([deg $y]))}]
        if {$x <= 0} { set worst 99 }
    }
    testkit check "view_angle: $e: every site seen from 60° off, on the right (within [format %.3f $worst]°)" {$worst < 0.1}
    testkit near "view_level: $e: from a site to itself nothing moves" [lindex [${V}::turn_of [${V}::compose [${W}::turned $R $l 3] [${V}::back [${W}::turned [${W}::turned $R $l 3] $l 3]]]] 1] 0 1e-6
}
# what is built already never stands between the eye and the site
set l $level(3J3Y); set before 0; set middle [${V}::mean [lmap c [dict get $l body] {lindex [dict get $l centre] $c}]]
foreach R [list $same [${V}::turning {0.0 0.6 0.8} 2.0]] {
    foreach c [dict get $l open] {
        set to [${V}::moved [${W}::turned $R $l $c] [${V}::unit [${V}::sub $middle [lindex [dict get $l centre] $c]]]]
        if {[lindex $to 2] > -0.35} { incr before }
    }
}
testkit same "view_body: the cone's body lies away from the eye" $before 0
set l $level(1QGT)
set A [${W}::turned $same $l 0]; set B [${W}::turned $A $l 20]
testkit same "view_between: from the one to the other" [list [expr {[lindex [${V}::turn_of [${V}::compose [${W}::between $A $B 0] [${V}::back $A]]] 1] < 1e-6}] [expr {[lindex [${V}::turn_of [${V}::compose [${W}::between $A $B 1] [${V}::back $B]]] 1] < 1e-6}]] {1 1}
set half [${W}::between $A $B 0.5]
testkit near "view_between: halfway is halfway" [lindex [${V}::turn_of [${V}::compose $half [${V}::back $A]]] 1] [expr {[lindex [${V}::turn_of [${V}::compose $B [${V}::back $A]]] 1] / 2}] 1e-6
testkit check "view_pivot: a sphere turns about its middle" {[${V}::len [${W}::pivot $l 5]] < 0.08 * [dict get $l depth]}

# a piece carried to where it fits lies on the sites it covers, nearly (on the cone's
# narrow end it cannot: the scene draws the place's own capsomers where it fits)
foreach e $vatest::ENTRIES {
    set l $level($e); set first 0.0; set rest 0.0; set places 0
    for {set s 1} {$s <= 4} {incr s} {
        set g [${G}::start $l calm $s]
        for {set k 0} {$k < 5 && [dict get $g over] eq ""} {incr k} {
            set piece [dict get $g piece]
            dict for {sites x} [${G}::places_of $g] {
                lassign [lindex [dict get $x at] 0] site spin
                set m [${W}::carry $l $piece $site $spin]
                set i 0
                foreach from [dict get $piece from] to [dict get [${G}::here $g $site $spin] sites] {
                    set d [expr {[${V}::dist [${V}::moved $m [lindex [dict get $l centre] $from]] [lindex [dict get $l centre] $to]] / [dict get $l spacing]}]
                    if {$i == 0} { set first [expr {max($first, $d)}] } else { set rest [expr {max($rest, $d)}] }
                    incr i
                }
                incr places
            }
            set g [${G}::dock $g {*}[${P}::choose $g glance]]
        }
    }
    testkit check "view_carry: $e: $places places: the first capsomer on its site, the others within [format %.2f $rest] of the spacing" {$first < 1e-3 && $rest < [lindex {0.35 1.0} [expr {$e eq "3J3Y"}]]}
}
set g [${G}::start $l calm 1]; lassign [${P}::choose $g best] site spin
set d [${V}::sub [${V}::moved [${W}::carry $l [dict get $g piece] $site $spin 50.0] {1.0 2.0 3.0}] [${V}::moved [${W}::carry $l [dict get $g piece] $site $spin] {1.0 2.0 3.0}]]
testkit near "view_carry: held off along the axis" [${V}::dot $d [lindex [dict get $l normal] $site]] 50 0.01

# the cursor's keys
set KEYS {left right up down}
foreach e $vatest::ENTRIES {
    set l $level($e); set lost 0; set wrong 0; set moves 0; set positions 0; set spins 0
    for {set s 1} {$s <= 10} {incr s} {
        set g [${G}::start $l calm $s]
        for {set k 0} {$k < 5 && [dict get $g over] eq ""} {incr k} {
            incr positions
            set stands [${G}::stands $g]
            set ring [lindex [dict get $g piece joins] 0 0]
            # everywhere by the keys alone
            set seen [dict create [lindex $stands 0] 1]; set todo [list [lindex $stands 0]]
            while {[llength $todo]} {
                set todo [lassign $todo c]
                set R [${W}::turned $same $l $c]
                foreach key $KEYS {
                    set to [${W}::step $l $stands $c $R $key]
                    incr moves
                    if {$to ni $stands} { incr wrong }
                    lassign [${V}::moved $R [${V}::sub [lindex [dict get $l centre] $to] [lindex [dict get $l centre] $c]]] x y z
                    set sp [${W}::kept_spin $l $c 1 $to $ring]
                    if {[${W}::kept_spin $l $to $sp $c $ring] != 1} { incr spins }
                    if {![dict exists $seen $to]} { dict set seen $to 1; lappend todo $to }
                }
            }
            if {[dict size $seen] != [llength $stands]} { incr lost }
            set g [${G}::dock $g {*}[${P}::choose $g glance]]
        }
    }
    testkit same "view_step: $e: the four keys reach every site, in $positions positions" [list $lost $wrong] {0 0}
    testkit check "view_spin: $e: there and back, the piece as it was ($spins of $moves not)" {$spins <= 0.02 * $moves}
}
# on an empty shell the nearest site that way is a neighbour
set l $level(1QGT); set all [dict get $l open]
set R [${W}::turned $same $l 12]; set bad 0
foreach key $KEYS axis {0 0 1 1} sign {-1 1 1 -1} {
    set to [${W}::step $l $all 12 $R $key]
    set d [${V}::moved $R [${V}::sub [lindex [dict get $l centre] $to] [lindex [dict get $l centre] 12]]]
    if {$to ni [lindex [dict get $l nb] 12] || $sign * [lindex $d $axis] <= 0} { incr bad }
}
testkit same "view_step: to the neighbour that way on the screen" $bad 0
testkit same "view_matrices: VMD's four" [${W}::matrices $same {1.0 2.0 3.0} 0.01 {0.1 0.0 -0.5}] \
    {{{1 0 0 -1.0} {0 1 0 -2.0} {0 0 1 -3.0} {0 0 0 1}} {{1.0 0.0 0.0 0} {0.0 1.0 0.0 0} {0.0 0.0 1.0 0} {0 0 0 1}} {{0.01 0 0 0} {0 0.01 0 0} {0 0 0.01 0} {0 0 0 1}} {{1 0 0 0.1} {0 1 0 0.0} {0 0 1 -0.5} {0 0 0 1}}}
testkit done -min 32
