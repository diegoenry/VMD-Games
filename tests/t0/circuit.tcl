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

testkit done -min 22
