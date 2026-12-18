# T0 · the HUD's arithmetic (lib/hud.tcl): where the screen's edges are, the two
# maps fitted into their boxes, the words.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests residues.tcl]
package require racetrack
testkit begin hud
set H ::racetrack::hud

proc near_all {name got want within} {
    foreach g $got w $want { testkit near $name $g $w $within }
}
near_all "hud_layout: VMD's defaults, 1100 × 700" [lrange [dict values [${H}::layout 1100 700 6.0 -2.0]] 0 1] [list [expr {0.04 * 3 / 4 * 1100 / 700.0}] 0.03] 1e-6
near_all "hud_layout: upright" [lrange [dict values [${H}::layout 700 1100 6.0 -2.0]] 0 1] [list [expr {0.04 * 3 / 4 * 700 / 1100.0}] 0.03] 1e-6
near_all "hud_layout: the user's own height and distance (as a picture shows them)" [lrange [dict values [${H}::layout 1200 750 4.0 -1.0]] 0 1] [list [expr {0.04 * 2 / 3 * 1200 / 750.0}] [expr {0.04 * 2 / 3}]] 1e-6

foreach {id chain} {1UBQ A 1MBN {} 1EMA A 1CLL {} 1AOI A 1UBQ_CA {}} {
    set residues [rtest::residues $id.pdb $chain]
    set c [::racetrack::circuit::build $residues [lrepeat [llength $residues] 0.0]]
    set box {0.2 0.1 0.5 0.3}
    set map [${H}::map_points $c $box]
    set out 0
    foreach p [dict get $map points] {
        lassign $p x y
        if {$x < 0.2 - 1e-9 || $x > 0.5 + 1e-9 || $y < 0.1 - 1e-9 || $y > 0.3 + 1e-9} { incr out }
    }
    testkit same "hud_map_fits_$id: the circuit inside its box" $out 0
    # proportions: two points far apart, on the plan and on the map
    set n [dict get $c n]
    set a [lindex [dict get $c P] 10]; set b [lindex [dict get $c P] [expr {$n / 2}]]; set e [lindex [dict get $c P] [expr {$n / 3}]]
    foreach {p q} [list $a $b $b $e] {
        lassign [${H}::onto $map $p] x0 y0; lassign [${H}::onto $map $q] x1 y1
        lappend ratios($id) [expr {hypot($x1 - $x0, $y1 - $y0) / hypot([lindex $p 0] - [lindex $q 0], [lindex $p 1] - [lindex $q 1])}]
    }
    testkit near "hud_map_fits_$id: its proportions kept" [expr {[lindex $ratios($id) 0] / [lindex $ratios($id) 1]}] 1 0.01
    set fold [${H}::fold_points $residues [dict get $c axes] $box]
    set out 0
    foreach p $fold { lassign $p x y; if {$x < 0.2 - 1e-9 || $x > 0.5 + 1e-9 || $y < 0.1 - 1e-9 || $y > 0.3 + 1e-9} { incr out } }
    testkit same "hud_map_fits_$id: the fold inside its box, a point a residue" [list $out [llength $fold]] [list 0 [llength $residues]]
}
testkit same "hud_words: the race's time" [lmap t {0 9.876 65.4 754.321} {${H}::clock_words $t}] {0:00.00 0:09.88 1:05.40 12:34.32}
testkit same "hud_words: the gap" [lmap t {0.424 -1.5 {}} {${H}::gap_words $t}] {+0.42 -1.50 {}}
testkit check "hud_in_front: no more than a fifth behind the near clipping plane" {
    2 - $::racetrack::hud::Z > $::racetrack::drive::NEARCLIP && 2 - $::racetrack::hud::Z < 1.2 * $::racetrack::drive::NEARCLIP
}
testkit done -min 27
