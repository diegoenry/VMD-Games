# racetrack::circuit — a protein chain as a closed racing circuit (pure Tcl).
#
# Helices and strands are straights, loops are corners that turn by the real
# angle between the elements either side, a gap in the model is a ramp and a
# jump, and the start straight joins the chain's two ends. Each corner keeps
# its angle; its sense, left or right, is searched so that the road never
# comes back near itself, and the ring's own 360° is shared among the corners.
# (docs/superpowers/specs/2026-12-16-racetrack-circuit-design.md; its
# prototype.py is what this is tested against.)
#
# Metres, radians; curvature and distance across the road are + to the left.
# Residues are dicts {name num ins xyz ss b}, adjacency their order in the list.
#
# A circuit is a dict: n (metres a lap), segs ({type length turn first last
# ?break?}: grid, H, E, L a corner, G a gap), B (each segment's first metre);
# one entry a metre: P ({x y}), K (curvature), kind (the segment's type), res
# (the residue, -1 off the chain), slope, grip, frames ({pos forward up
# left}); keep (the share of the turning kept), axes ({centre ex ey ez}, Å),
# stands ({loop|jump s radius|break a b}, on the straight from a to b),
# pickups ({s d residue}), rounds (loop → its 64 frames).

package require Tcl 8.6-
package require racetrack::fp::vec 0.1

namespace eval ::racetrack::circuit {
    variable SCALE 1.65        ;# m of the race world a Å
    variable STEP 12.0         ;# m of road a residue, to 160 residues
    variable STEP_MIN 6.0      ;# the least, from 320
    variable RMIN 16.0         ;# m: no corner tighter
    variable GRID 110.0        ;# m: the start straight
    variable LINK 40.0         ;# m: the corner either side of it, at least
    variable GAP_DIST 4.2      ;# Å between α carbons: a gap beyond
    variable RUNUP 40.0        ;# m of straight before a jump's ramp
    variable RAMP 10.0         ;# m: the ramp
    variable LANDING 25.0      ;# m of straight after the break
    variable BREAK0 6.0        ;# m: a break, and 1 m a missing residue
    variable BREAK_MAX 14.0
}

# --- the chain's axes and burial ----------------------------------------------------------------

# The centre of residues and their principal axes: {centre ex ey ez}, ex the
# longest, ez (up) the shortest. An axis has no sign of its own: each points to
# the side where the chain reaches further from the centre.
proc ::racetrack::circuit::axes_of {residues} {
    set xyzs [lmap r $residues {dict get $r xyz}]
    set n [llength $xyzs]
    set c {0.0 0.0 0.0}
    foreach p $xyzs { set c [::racetrack::fp::vec::addscaled $c $p [expr {1.0 / $n}]] }
    set C [lrepeat 3 [lrepeat 3 0.0]]
    set away [lmap p $xyzs { ::racetrack::fp::vec::sub $p $c }]
    foreach d $away {
        foreach i {0 1 2} {
            foreach j {0 1 2} {
                lset C $i $j [expr {[lindex $C $i $j] + [lindex $d $i] * [lindex $d $j]}]
            }
        }
    }
    lassign [Jacobi $C] vals vecs
    set order [lsort -real -decreasing -indices $vals]
    foreach {k name} {0 ex 2 ez} {
        set e [::racetrack::fp::vec::norm [lindex $vecs [lindex $order $k]]]
        set lo 0.0; set hi 0.0
        foreach d $away {
            set x [::racetrack::fp::vec::dot $d $e]
            if {$x < $lo} { set lo $x }
            if {$x > $hi} { set hi $x }
        }
        if {$hi < -$lo} { set e [::racetrack::fp::vec::mul $e -1.0] }
        set $name $e
    }
    list $c $ex [::racetrack::fp::vec::cross $ez $ex] $ez
}

# Eigenvalues and eigenvectors (as rows) of a symmetric 3×3 matrix.
proc ::racetrack::circuit::Jacobi {A} {
    set V {{1.0 0.0 0.0} {0.0 1.0 0.0} {0.0 0.0 1.0}}
    for {set sweep 0} {$sweep < 50} {incr sweep} {
        set off [expr {abs([lindex $A 0 1]) + abs([lindex $A 0 2]) + abs([lindex $A 1 2])}]
        if {$off < 1e-12} { break }
        foreach {p q} {0 1 0 2 1 2} {
            set apq [lindex $A $p $q]
            if {abs($apq) < 1e-15} { continue }
            set app [lindex $A $p $p]; set aqq [lindex $A $q $q]
            set theta [expr {($aqq - $app) / (2.0 * $apq)}]
            if {$theta >= 0} {
                set t [expr {1.0 / ($theta + sqrt($theta * $theta + 1.0))}]
            } else {
                set t [expr {-1.0 / (-$theta + sqrt($theta * $theta + 1.0))}]
            }
            set cs [expr {1.0 / sqrt($t * $t + 1.0)}]
            set sn [expr {$t * $cs}]
            # A ← Jᵀ A J, V ← V J (columns of V the eigenvectors)
            foreach k {0 1 2} {
                set akp [lindex $A $k $p]; set akq [lindex $A $k $q]
                lset A $k $p [expr {$cs * $akp - $sn * $akq}]
                lset A $k $q [expr {$sn * $akp + $cs * $akq}]
            }
            foreach k {0 1 2} {
                set apk [lindex $A $p $k]; set aqk [lindex $A $q $k]
                lset A $p $k [expr {$cs * $apk - $sn * $aqk}]
                lset A $q $k [expr {$sn * $apk + $cs * $aqk}]
            }
            foreach k {0 1 2} {
                set vkp [lindex $V $k $p]; set vkq [lindex $V $k $q]
                lset V $k $p [expr {$cs * $vkp - $sn * $vkq}]
                lset V $k $q [expr {$sn * $vkp + $cs * $vkq}]
            }
        }
    }
    set vals [list [lindex $A 0 0] [lindex $A 1 1] [lindex $A 2 2]]
    set vecs [lmap j {0 1 2} { list [lindex $V 0 $j] [lindex $V 1 $j] [lindex $V 2 $j] }]
    list $vals $vecs
}

# Each residue's burial: the α carbons within 10 Å of its own.
proc ::racetrack::circuit::burial {residues} {
    # (a grid of 10 Å cells: a neighbour within 10 Å is in one of the 27
    # cells around; the same counts as comparing every pair)
    set xyzs [lmap r $residues {dict get $r xyz}]
    set cells [dict create]
    set keys {}
    foreach p $xyzs {
        lassign $p x y z
        set key [list [expr {int(floor($x / 10.0))}] [expr {int(floor($y / 10.0))}] [expr {int(floor($z / 10.0))}]]
        lappend keys $key
        dict lappend cells $key $p
    }
    set out {}
    foreach p $xyzs key $keys {
        lassign $p x y z
        lassign $key i j k
        set c -1
        foreach di {-1 0 1} {
            foreach dj {-1 0 1} {
                foreach dk {-1 0 1} {
                    set nk [list [expr {$i + $di}] [expr {$j + $dj}] [expr {$k + $dk}]]
                    if {![dict exists $cells $nk]} continue
                    foreach q [dict get $cells $nk] {
                        lassign $q u v w
                        if {($x - $u) ** 2 + ($y - $v) ** 2 + ($z - $w) ** 2 <= 100.0} { incr c }
                    }
                }
            }
        }
        lappend out $c
    }
    return $out
}

# --- the chain cut up ---------------------------------------------------------------------------

# The chain's elements {type first last}: H (4 residues or more), E (3 or more)
# and L, the rest. Between two elements side by side, a corner of no residues.
proc ::racetrack::circuit::elements {residues} {
    set ss [lmap r $residues { string map {HELIX H SHEET E LOOP L} [dict get $r ss] }]
    set runs {}
    foreach {t a b} [concat {*}[Runs $ss]] {
        set n [expr {$b - $a + 1}]
        if {($t eq "H" && $n < 4) || ($t eq "E" && $n < 3)} {
            set ss [lreplace $ss $a $b {*}[lrepeat $n L]]
        }
    }
    foreach run [Runs $ss] {
        lassign $run t a b
        if {$t ne "L" && [llength $runs] && [lindex $runs end 0] ne "L"} { lappend runs [list L $a [expr {$a - 1}]] }
        lappend runs $run
    }
    return $runs
}

proc ::racetrack::circuit::Runs {letters} {
    set out {}
    set a 0
    set i 0
    foreach t $letters {
        incr i
        if {[lindex $letters $i] eq $t} { continue }
        lappend out [list $t $a [expr {$i - 1}]]
        set a $i
    }
    return $out
}

# The gaps: a dict residue → how many are missing after it, from the numbers
# when they go up by more than one, else from the distance (3.8 Å a residue).
proc ::racetrack::circuit::gaps {residues} {
    variable GAP_DIST
    set out [dict create]
    for {set i 0} {$i < [llength $residues] - 1} {incr i} {
        set p [lindex $residues $i]; set q [lindex $residues $i+1]
        set d [::racetrack::fp::vec::dist [dict get $p xyz] [dict get $q xyz]]
        if {$d <= $GAP_DIST} { continue }
        set jump [expr {[dict get $q num] - [dict get $p num] - 1}]
        if {$jump <= 0} { set jump [expr {max(1, [Round [expr {$d / 3.8}]] - 1)}] }
        dict set out $i $jump
    }
    return $out
}

# To the nearest whole number, a half to the even one.
proc ::racetrack::circuit::Round {x} {
    set f [expr {floor($x)}]
    set r [expr {$x - $f}]
    if {$r > 0.5 || ($r == 0.5 && int($f) % 2)} { set f [expr {$f + 1}] }
    expr {int($f)}
}

# The direction of residues a to b, a unit vector.
proc ::racetrack::circuit::Axis {residues a b} {
    set at [lmap r [lrange $residues $a $b] {dict get $r xyz}]
    if {[llength $at] >= 6} {
        set v {0.0 0.0 0.0}
        foreach p [lrange $at end-2 end] { set v [::racetrack::fp::vec::add $v $p] }
        foreach p [lrange $at 0 2] { set v [::racetrack::fp::vec::sub $v $p] }
        set v [::racetrack::fp::vec::mul $v [expr {1.0 / 3}]]
    } else {
        set v [::racetrack::fp::vec::sub [lindex $at end] [lindex $at 0]]
    }
    if {[::racetrack::fp::vec::len $v] <= 1e-6} { return {1.0 0.0 0.0} }
    ::racetrack::fp::vec::norm $v
}

# m of road a residue, for a chain of so many: 12 to 160 residues, then less,
# down to 6; more for a peptide, so that it makes a lap.
proc ::racetrack::circuit::step_for {count} {
    variable STEP
    variable STEP_MIN
    set step $STEP
    if {$count > 160} { set step [expr {max($STEP_MIN, $STEP * 160.0 / $count)}] }
    expr {max($step, min(30.0, 420.0 / $count))}
}

# The circuit's segments, from the start line round to it: {type length turn
# first last ?break?}, each corner's turn the real angle between the elements
# either side, its sense as seen from above the chain.
proc ::racetrack::circuit::segments {residues} {
    variable GRID
    variable LINK
    variable RUNUP
    variable RAMP
    variable LANDING
    variable BREAK0
    variable BREAK_MAX
    set step [step_for [llength $residues]]
    lassign [axes_of $residues] - ex - ez
    set missing [gaps $residues]
    # elements cut at the gaps
    set E {}
    foreach el [elements $residues] {
        lassign $el t a b
        if {$a > $b} { lappend E $el; continue }
        set s $a
        for {set i $a} {$i <= $b} {incr i} {
            if {![dict exists $missing $i]} { continue }
            lappend E [list $t $s $i] [list G $i [expr {$i + 1}] [dict get $missing $i]]
            set s [expr {$i + 1}]
        }
        if {$s <= $b} { lappend E [list $t $s $b] }
    }
    set segs [list [list grid [expr {$GRID / 2}] 0.0 -1 -1] [list L $LINK 0.0 -1 -1]]
    set before ""
    set k 0
    foreach el $E {
        incr k
        lassign $el t a b
        if {$t eq "G"} {
            set brk [expr {min($BREAK_MAX, $BREAK0 + [lindex $el 3])}]
            lappend segs [list G [expr {$RUNUP + $RAMP + $brk + $LANDING}] 0.0 $a $b $brk]
            continue
        }
        set n [expr {$b - $a + 1}]
        if {$t ne "L"} {
            lappend segs [list $t [expr {$step * $n}] 0.0 $a $b]
            set before [Axis $residues $a $b]
            continue
        }
        # the element after it, over a gap
        set after ""
        foreach q [lrange $E $k end] {
            if {[lindex $q 0] in {H E}} { set after [Axis $residues [lindex $q 1] [lindex $q 2]] }
            if {[lindex $q 0] ne "G"} { break }
        }
        # a long loop: a corner every 6 residues or so
        set pieces [list [list $a $b]]
        if {$n >= 9} {
            set m [expr {max(2, [Round [expr {$n / 6.0}]])}]
            set cut [list $a]
            for {set i 1} {$i < $m} {incr i} { lappend cut [expr {int($a + $i * ($n / double($m)))}] }
            lappend cut [expr {$b + 1}]
            set pieces [lmap p [lrange $cut 0 end-1] q [lrange $cut 1 end] { list $p [expr {$q - 1}] }]
        }
        set here $before
        if {$here eq ""} { set here $ex }
        set at 0
        foreach piece $pieces {
            incr at
            lassign $piece pa pb
            if {$at < [llength $pieces]} {
                if {$pb > $pa} { set d [Axis $residues $pa $pb] } else { set d $here }
            } elseif {$after ne ""} {
                set d $after
            } elseif {$b > $a} {
                set d [Axis $residues [expr {max($a, $b - 4)}] $b]
            } else {
                set d $here
            }
            set turn 0.0
            if {$before ne ""} {
                set turn [expr {acos(max(-1.0, min(1.0, [::racetrack::fp::vec::dot $before $d])))}]
                if {[::racetrack::fp::vec::dot [::racetrack::fp::vec::cross $before $d] $ez] < 0} { set turn [expr {-$turn}] }
            }
            set before $d
            lappend segs [list L [expr {max($step * ($pb - $pa + 1), 0.1)}] $turn $pa $pb]
        }
    }
    lappend segs [list L $LINK 0.0 -1 -1] [list grid [expr {$GRID / 2}] 0.0 -1 -1]
}

package provide racetrack::circuit 0.1.0
