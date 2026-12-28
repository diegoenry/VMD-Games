# T0 · the circuit (lib/circuit.tcl): a chain cut into straights, corners and
# gaps; the ring they make, closed and never near itself; its hills, grip and
# pickups; the road in three dimensions. Against the recordings of the
# design's prototype (tests/fixtures) and by its own rules.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests residues.tcl]
source [file join $::plugintest::root tests fixture.tcl]
package require racetrack::circuit
package require racetrack::features
testkit begin circuit
set C ::racetrack::circuit
set STRUCTURES {1UBQ A 1MBN {} 1EMA A 1CLL {} 1AOI A 1UBQ_CA {}}
foreach {id chain} $STRUCTURES { set res($id) [rtest::residues $id.pdb $chain] }

proc worst {a b} {
    set w 0.0
    foreach x $a y $b { set w [expr {max($w, abs($x - $y))}] }
    return $w
}
# A chain by its structure letters, its α carbons on a line but for the corners.
proc chain_of {letters} {
    set out {}
    set i 0
    foreach c [split $letters ""] {
        lappend out [dict create name ALA num [incr i] ins "" ss [string map {H HELIX E SHEET L LOOP} $c] b 0.0 \
            xyz [list [expr {3.8 * $i}] [expr {double($i % 2)}] [expr {sin($i)}]]]
    }
    return $out
}

# --- the segments ---------------------------------------------------------------------------------

foreach {id chain} $::rtest::FIXTURES {
    set x [rtest::fixture $id]
    set mine [${C}::segments $res($id)]
    set want [dict get $x wanted]
    testkit same "circuit_segments_$id: the same segments" [lmap s $mine {list [lindex $s 0] [lindex $s 3] [lindex $s 4]}] \
        [lmap s $want {list [lindex $s 0] [lindex $s 3] [lindex $s 4]}]
    testkit near "circuit_segments_$id: their lengths" [worst [lmap s $mine {lindex $s 1}] [lmap s $want {lindex $s 1}]] 0 1e-6
    testkit near "circuit_segments_$id: the turns wanted" [worst [lmap s $mine {lindex $s 2}] [lmap s $want {lindex $s 2}]] 0 1e-6
}
testkit same "circuit_elements: three residues of helix are loop" [${C}::elements [chain_of HHH]] {{L 0 2}}
testkit same "circuit_elements: a corner of no residues between two elements" [${C}::elements [chain_of HHHHEEE]] {{H 0 3} {L 4 3} {E 4 6}}
testkit same "circuit_elements: two residues of strand are loop" [${C}::elements [chain_of EE]] {{L 0 1}}
testkit same "circuit_step: m a residue" [lmap n {8 35 76 160 221 320 1768} {format %.3f [${C}::step_for $n]}] \
    {30.000 12.000 12.000 12.000 8.688 6.000 6.000}
foreach {n want} {8 1 14 2 20 3} {
    set s [${C}::segments [chain_of EEEE[string repeat L $n]EEEE]]
    testkit same "circuit_long_loop: a loop of $n residues is $want corner(s)" \
        [llength [lmap q $s { if {[lindex $q 0] ne "L" || [lindex $q 3] < 0} continue; set q }]] $want
}
proc without {residues a b} { lmap r $residues { if {[dict get $r num] >= $a && [dict get $r num] <= $b} continue; set r } }
foreach {a b brk} {10 12 9.0 10 40 14.0} {
    set g [lsearch -all -inline -index 0 [${C}::segments [without $res(1UBQ) $a $b]] G]
    testkit same "circuit_gap: residues $a to $b missing, one break of $brk m" [list [llength $g] [lindex $g 0 5]] [list 1 $brk]
}
set want [${C}::segments $res(1UBQ)]
set k 1000
testkit same "circuit_numbers: numbers running backward change nothing" [${C}::segments [lmap r $res(1UBQ) {dict replace $r num [incr k -1]}]] $want
set k -1
testkit same "circuit_numbers: nor do insertion codes" [${C}::segments [lmap r $res(1UBQ) {
    dict replace $r num [expr {1 + [incr k] / 2}] ins [lindex {"" A} [expr {$k % 2}]]
}]] $want
# turned about two axes
set turned [lmap r $res(1MBN) {
    lassign [dict get $r xyz] x y z
    set c [expr {cos(1.1)}]; set s [expr {sin(1.1)}]
    set x1 [expr {$c * $x - $s * $y + 7}]; set y1 [expr {$s * $x + $c * $y - 3}]
    set c [expr {cos(-2.3)}]; set s [expr {sin(-2.3)}]
    dict replace $r xyz [list $x1 [expr {$c * $y1 - $s * $z}] [expr {$s * $y1 + $c * $z}]]
}]
testkit near "circuit_axes_sign: a chain turned in space makes the same turns" \
    [worst [lmap s [${C}::segments $turned] {lindex $s 2}] [lmap s [${C}::segments $res(1MBN)] {lindex $s 2}]] 0 1e-6

# burial: the α carbons within 10 Å, as a brute force counts them
set xyz [lmap r $res(1EMA) {dict get $r xyz}]
set brute [lmap p $xyz {
    set c -1
    foreach q $xyz { if {[::foldpark::vec::dist2 $p $q] <= 100.0} { incr c } }
    set c
}]
testkit same "circuit_burial: as a brute force counts" [${C}::burial $res(1EMA)] $brute

# --- the ring -------------------------------------------------------------------------------------

proc ends {c} { lindex [dict get $c P] end }
# The sharpest corner's radius.
proc tightest {c} {
    set k 0.0
    foreach x [dict get $c K] { set k [expr {max($k, abs($x))}] }
    if {$k == 0} { return 1e9 }
    expr {1.0 / $k}
}
# The nearest two points of the road more than 45 m apart along it, every other metre.
proc nearest {c} {
    set P [::racetrack::circuit::drawn $c]
    set n [llength $P]
    set cells [dict create]
    set pts {}
    for {set i 0} {$i < $n} {incr i 2} {
        lassign [lindex $P $i] x y
        lappend pts $i $x $y
        dict lappend cells [expr {int(floor($x / 20.0))}],[expr {int(floor($y / 20.0))}] $i $x $y
    }
    set best 1e9
    foreach {i x y} $pts {
        set cx [expr {int(floor($x / 20.0))}]; set cy [expr {int(floor($y / 20.0))}]
        foreach dx {-1 0 1} {
            foreach dy {-1 0 1} {
                set key [expr {$cx + $dx}],[expr {$cy + $dy}]
                if {![dict exists $cells $key]} { continue }
                foreach {j u v} [dict get $cells $key] {
                    set along [expr {abs($i - $j)}]
                    if {min($along, $n - $along) < 46} { continue }
                    set d [expr {($x - $u) ** 2 + ($y - $v) ** 2}]
                    if {$d < $best} { set best $d }
                }
            }
        }
    }
    expr {sqrt($best)}
}
foreach {id chain} $STRUCTURES { set ring($id) [${C}::ring $res($id)] }

foreach {id chain} $::rtest::FIXTURES {
    set x [rtest::fixture $id]
    set c $ring($id)
    testkit near "ring_$id: the corners' turns" [worst [lmap s [dict get $c segs] {lindex $s 2}] [lmap s [dict get $x segs] {lindex $s 2}]] 0 0.0087
    testkit near "ring_$id: its length" [dict get $c n] [dict get $x n] 2
    set far 0.0
    set i 0
    foreach p [dict get $x P] {
        set far [expr {max($far, hypot([lindex $p 0] - [lindex [dict get $c P] $i 0], [lindex $p 1] - [lindex [dict get $c P] $i 1]))}]
        incr i 10
    }
    testkit near "ring_$id: where it goes, every ten metres" $far 0 1.5
    testkit near "ring_$id: the turning kept" [dict get $c keep] [dict get $x keep] 0.01
    testkit same "ring_$id: the same loops and jumps" [lmap o [dict get $c stands] {list [lindex $o 0] [format %.2f [lindex $o 2]]}] \
        [lmap o [dict get $x stands] {list [lindex $o 0] [format %.2f [lindex $o 2]]}]
    testkit near "ring_$id: in the same places" [worst [lmap o [dict get $c stands] {lindex $o 1}] [lmap o [dict get $x stands] {lindex $o 1}]] 0 2
}
foreach {id chain} $STRUCTURES {
    set c $ring($id)
    lassign [ends $c] x y
    lassign [lindex [dict get $c P] 0] x0 y0
    testkit check "ring_closed_$id: the end meets the start" {hypot($x - $x0, $y - $y0) < 1.5}
    lassign [lindex [dict get $c P] end-1] x1 y1
    lassign [lindex [dict get $c P] 1] x2 y2
    set turn [expr {atan2($y2 - $y0, $x2 - $x0) - atan2($y - $y1, $x - $x1)}]
    testkit near "ring_closed_$id: without a kink" [::foldpark::vec::wrappi $turn] 0 0.15
    testkit check "ring_closed_$id: 70% of the turning kept or more" {[dict get $c keep] >= 0.70}
    testkit check "ring_closed_$id: no corner tighter than 16 m" {[tightest $c] >= 15.9}
    testkit same "ring_closed_$id: an entry a metre" [lmap k {P K kind res} {llength [dict get $c $k]}] [lrepeat 4 [dict get $c n]]
    testkit check "ring_apart_$id: no two stretches within 14 m (every other metre: 13.9)" {[nearest $c] >= 13.9}
}
testkit check "ring_same_twice" {[${C}::ring $res(1UBQ)] eq $ring(1UBQ)}

# odd chains: each makes a lap
set thirds {}
set k 0
foreach r $res(1UBQ) { if {[incr k] % 3} { lappend thirds $r } }
set odd [list "8 residues of helix" [chain_of HHHHHHHH] "8 of loop" [chain_of LLLLLLLL] "a helix of 40" [chain_of [string repeat H 40]] \
    "20 of loop" [chain_of [string repeat L 20]] "1UBQ with every third residue missing" $thirds]
foreach {what chain} $odd {
    set c [${C}::ring $chain]
    lassign [ends $c] x y
    testkit check "circuit_odd_chains: $what ([dict get $c n] m)" {[dict get $c n] >= 400 && hypot($x, $y) < 1.5 && [tightest $c] >= 15.9}
}
set long {}
for {set k 0} {$k < 8} {incr k} {
    foreach r $res(1EMA) {
        lassign [dict get $r xyz] x y z
        lappend long [dict replace $r num [expr {[dict get $r num] + 300 * $k}] xyz [list [expr {$x + 60.0 * $k}] $y $z]]
    }
}
set t0 [clock milliseconds]; ${C}::ring $res(1EMA); set t1 [clock milliseconds]
set c [${C}::ring $long]
set t2 [clock milliseconds]
lassign [ends $c] x y
testkit check "circuit_odd_chains: 1768 residues ([dict get $c n] m)" {hypot($x, $y) < 1.5 && [tightest $c] >= 15.9}
testkit note [format "ring_time: 1EMA %.2f s, 1768 residues %.2f s" [expr {($t1 - $t0) / 1000.0}] [expr {($t2 - $t1) / 1000.0}]]
testkit check "ring_time: 1EMA in 2 s" {$t1 - $t0 <= 2000}
testkit check "ring_time: 1768 residues in 12 s" {$t2 - $t1 <= 12000}

# --- the road: hills, grip, pickups, frames -------------------------------------------------------

proc soft {residues} { ::racetrack::features::flex [lmap r $residues {dict get $r b}] bfactor }
foreach {id chain} $STRUCTURES { set road($id) [${C}::build $res($id) [soft $res($id)]] }
foreach {id chain} $::rtest::FIXTURES {
    set x [rtest::fixture $id]
    set c $road($id)
    testkit near "road_$id: the slope at every metre" [worst [dict get $c slope] [dict get $x slope]] 0 1e-3
    testkit near "road_$id: the grip at every metre" [worst [dict get $c grip] [dict get $x grip]] 0 1e-3
    testkit same "road_$id: the same pickups, on the same sides" [lmap p [dict get $c pickups] {expr {double([lindex $p 1])}}] \
        [lmap p [dict get $x pickups] {expr {double([lindex $p 1])}}]
    testkit near "road_$id: in the same places" [worst [lmap p [dict get $c pickups] {lindex $p 0}] [lmap p [dict get $x pickups] {lindex $p 0}]] 0 2
}
set wrong {}
foreach p [dict get $road(1EMA) pickups] {
    if {[dict get [lindex $res(1EMA) [lindex $p 2]] name] ni {VAL LEU ILE MET PHE TRP}} { lappend wrong $p }
}
testkit same "road_pickups: on the big hydrophobic residues" $wrong {}

proc near_unit {v} { expr {abs([::foldpark::vec::len $v] - 1) < 1e-6} }
foreach id {1UBQ 1MBN 1EMA} {
    set c $road($id)
    set bad 0
    set all [dict get $c frames]
    dict for {k round} [dict get $c rounds] { lappend all {*}$round }
    foreach f $all {
        lassign $f pos fw up left
        if {!([near_unit $fw] && [near_unit $up] && [near_unit $left])} { incr bad }
        if {abs([::foldpark::vec::dot $fw $up]) > 1e-6} { incr bad }
        if {[::foldpark::vec::dist $left [::foldpark::vec::cross $up $fw]] > 1e-6} { incr bad }
    }
    testkit same "frames_unit_$id: axes unit and perpendicular, left = up × forward" $bad 0
    # all along the road, round the loops, half a metre at a time
    set s 0.2; set phi ""
    set last [lindex [${C}::frame_at $c $s] 0]
    set far 0.0
    set turn 0.0
    set up0 [lindex [${C}::frame_at $c $s] 2]
    while {$s < [dict get $c n] + 5} {
        lassign [${C}::ahead $c $s $phi 0.5] s phi
        lassign [${C}::frame_at $c $s $phi] pos fw up
        set far [expr {max($far, [::foldpark::vec::dist $pos $last])}]
        set turn [expr {max($turn, acos(max(-1.0, min(1.0, [::foldpark::vec::dot $up $up0]))))}]
        set last $pos; set up0 $up
    }
    testkit check "frames_whole_$id: half a metre on is never over 0.75 m away (got [format %.2f $far])" {$far < 0.75}
    testkit check "frames_whole_$id: nor does the road's up jump (got [format %.1f [expr {$turn * 57.3}]]°)" {$turn < 0.16}
}
set c $road(1MBN)
foreach o [dict get $c stands] {
    lassign $o what at r
    set foot [lindex [${C}::frame_at $c $at 0.0] 0]
    lassign [${C}::frame_at $c $at [expr {acos(-1)}]] top - up
    testkit near "frames_loop: the top of the loop at $at, twice its radius up" [expr {[lindex $top 2] - [lindex $foot 2]}] [expr {2 * $r}] 0.1
    testkit check "frames_loop: upside down there" {[lindex $up 2] < -0.99}
}
set zs {}
foreach o [dict get $c stands] { for {set d -30} {$d <= 30} {incr d 5} { lappend zs [lindex [${C}::frame_at $c [expr {[lindex $o 1] + $d}]] 0 2] } }
for {set s 0} {$s < 50} {incr s 5} { lappend zs [lindex [${C}::frame_at $c $s] 0 2] }
testkit near "level: the start straight, and 30 m either side of a loop" [worst $zs [lrepeat [llength $zs] 0.0]] 0 1e-6
set c $road(1EMA)
lassign [lindex [dict get $c stands] 0] - lip size a b
testkit near "level: a jump's lip 1.41 m up its ramp" [lindex [${C}::frame_at $c $lip] 0 2] 1.405 0.02
testkit near "level: its landing as high" [lindex [${C}::frame_at $c [expr {$lip + $size}]] 0 2] 1.405 0.02
testkit near "level: down again at the end of its straight" [lindex [${C}::frame_at $c $b] 0 2] 0 0.15

# along the road
set c $road(1MBN)
lassign [lindex [dict get $c stands] 1] - at r
set end [expr {2 * acos(-1) * $r}]
lassign [${C}::ahead $c [expr {$at - 5}] "" 20] s phi
testkit near "ahead: 15 m up a loop from 5 m before it" $phi [expr {15.0 / $r}] 1e-9
testkit near "ahead: at its foot" $s $at 1e-9
lassign [${C}::ahead $c $at [expr {($end - 5) / $r}] 20] s phi
testkit same "ahead: 15 m past it from 5 m before its end" [list [format %.3f [expr {$s - $at}]] $phi] {15.000 {}}
lassign [${C}::ahead $c [expr {$at + 5}] "" -20] s phi
testkit near "ahead: backward into a loop" $phi [expr {($end - 15) / $r}] 1e-9
lassign [${C}::ahead $c $at [expr {5.0 / $r}] -20] s phi
testkit same "ahead: backward out of one" [list [format %.3f [expr {$s - $at}]] $phi] {-15.000 {}}
lassign [${C}::ahead $c [expr {[dict get $c n] - 5.0}] "" 20] s phi
testkit near "ahead: over the line" $s [expr {[dict get $c n] + 15}] 1e-9
testkit near "frame: the same a lap later" [::foldpark::vec::dist [lindex [${C}::frame_at $c 100.3] 0] [lindex [${C}::frame_at $c [expr {100.3 + [dict get $c n]}]] 0]] 0 1e-9
testkit near "on: 2 m to the left" [::foldpark::vec::dist [${C}::on $c 100.3 2.0] [lindex [${C}::frame_at $c 100.3] 0]] 2 1e-9

# --- the placement --------------------------------------------------------------------------------

foreach {id chain} $STRUCTURES {
    set c $road($id)
    set pl [${C}::placement $c $res($id)]
    lassign $pl origin ex ey ez
    set low 1e9
    set mid {0 0 0}
    foreach r $res($id) {
        set low [expr {min($low, [::foldpark::vec::dot [::foldpark::vec::sub [dict get $r xyz] $origin] $ez])}]
        set mid [::foldpark::vec::addscaled $mid [dict get $r xyz] [expr {1.0 / [llength $res($id)]}]]
    }
    testkit near "placement_under_$id: the lowest α carbon 6 Å above the plane" $low 6.0 1e-6
    # the protein's centre on the plan, and its distance to the road
    set d [::foldpark::vec::sub $mid $origin]
    set x [expr {1.65 * [::foldpark::vec::dot $d $ex]}]; set y [expr {1.65 * [::foldpark::vec::dot $d $ey]}]
    set pts {}
    set P [${C}::drawn $c]
    for {set i 0} {$i < [llength $P]} {incr i 5} { lappend pts {*}[lindex $P $i] }
    lassign [${C}::Clear $pts $x $y] inside free
    set most 0.0
    set xs [lsort -real [lmap {u v} $pts {set u}]]; set ys [lsort -real [lmap {u v} $pts {set v}]]
    for {set i 0} {$i < 40} {incr i} {
        for {set j 0} {$j < 40} {incr j} {
            set u [expr {[lindex $xs 0] + ([lindex $xs end] - [lindex $xs 0]) * ($i + 0.5) / 40}]
            set v [expr {[lindex $ys 0] + ([lindex $ys end] - [lindex $ys 0]) * ($j + 0.5) / 40}]
            lassign [${C}::Clear $pts $u $v] in f
            if {$in && $f > $most} { set most $f }
        }
    }
    testkit check "placement_under_$id: inside the circuit, [format %.0f $free] m from the road (a grid finds [format %.0f $most])" {$inside && $free > $most - 3}
}
# The placement found by asking Clear of every spot, as it was before the search
# asked less: the same spot, to the last digit.
proc placement_by_clear {c residues} {
    set C ::racetrack::circuit
    set P [${C}::drawn $c]
    set every [expr {max(4, [llength $P] / 600)}]
    set pts {}
    for {set i 0} {$i < [llength $P]} {incr i $every} { lappend pts {*}[lindex $P $i] }
    set xs [lsort -real [lmap {x y} $pts {set x}]]; set ys [lsort -real [lmap {x y} $pts {set y}]]
    set x0 [lindex $xs 0]; set y0 [lindex $ys 0]
    set w [expr {[lindex $xs end] - $x0}]; set h [expr {[lindex $ys end] - $y0}]
    set spots {}
    for {set i 0} {$i < 24} {incr i} {
        for {set j 0} {$j < 24} {incr j} {
            set x [expr {$x0 + $w * ($i + 0.5) / 24}]; set y [expr {$y0 + $h * ($j + 0.5) / 24}]
            lassign [${C}::Clear $pts $x $y] inside free
            if {$inside} { lappend spots [list $free $x $y] }
        }
    }
    set found [list -1 [expr {$x0 + $w / 2}] [expr {$y0 + $h / 2}]]
    foreach best [lrange [lsort -real -decreasing -index 0 $spots] 0 5] {
        set step [expr {max($w, $h) / 24}]
        for {set round 0} {$round < 5} {incr round} {
            lassign $best - bx by
            foreach dx {-1 -0.5 0 0.5 1} {
                foreach dy {-1 -0.5 0 0.5 1} {
                    set x [expr {$bx + $dx * $step}]; set y [expr {$by + $dy * $step}]
                    lassign [${C}::Clear $pts $x $y] inside free
                    if {$inside && $free > [lindex $best 0]} { set best [list $free $x $y] }
                }
            }
            set step [expr {$step / 2}]
        }
        if {[lindex $best 0] > [lindex $found 0]} { set found $best }
    }
    lassign $found - x y
    lassign [dict get $c axes] centre ex ey ez
    set low 1e300
    foreach r $residues {
        set low [expr {min($low, [::foldpark::vec::dot [::foldpark::vec::sub [dict get $r xyz] $centre] $ez])}]
    }
    set origin [::foldpark::vec::addscaled $centre $ez [expr {$low - $::racetrack::circuit::BELOW}]]
    set origin [::foldpark::vec::addscaled $origin $ex [expr {-$x / $::racetrack::circuit::SCALE}]]
    set origin [::foldpark::vec::addscaled $origin $ey [expr {-$y / $::racetrack::circuit::SCALE}]]
    list $origin $ex $ey $ez
}
foreach {id chain} $STRUCTURES {
    testkit same "placement_same_$id: the spot that asking every spot finds" [${C}::placement $road($id) $res($id)] [placement_by_clear $road($id) $res($id)]
}
set pl [${C}::placement $road(1UBQ) $res(1UBQ)]
testkit near "to_world: 1.65 m an Å" [::foldpark::vec::dist [${C}::to_world $pl {0 0 0}] [${C}::to_world $pl {3.0 4.0 12.0}]] [expr {13.0 / 1.65}] 1e-9
testkit near "to_world: right-handed" [::foldpark::vec::dot [::foldpark::vec::cross [${C}::direction $pl {1 0 0}] [${C}::direction $pl {0 1 0}]] [${C}::direction $pl {0 0 1}]] 1 1e-9

testkit done -min 151
