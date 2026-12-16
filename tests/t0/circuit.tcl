# T0 · the circuit (lib/circuit.tcl): a chain cut into straights, corners and
# gaps; the ring they make, closed and never near itself; its hills, grip and
# pickups; the road in three dimensions. Against the recordings of the
# design's prototype (tests/fixtures) and by its own rules.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests residues.tcl]
source [file join $::plugintest::root tests fixture.tcl]
package require racetrack::circuit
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
    foreach q $xyz { if {[::racetrack::fp::vec::dist2 $p $q] <= 100.0} { incr c } }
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
    testkit near "ring_closed_$id: without a kink" [::racetrack::fp::vec::wrappi $turn] 0 0.15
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

testkit done -min 80
