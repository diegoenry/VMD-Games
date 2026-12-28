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
# (the residue, -1 off the chain), height, slope, grip, level (1 where there are
# no hills and the road never sways), frames ({pos forward up left}); keep (the share of the turning kept), axes ({centre ex ey ez}, Å),
# stands ({loop|jump s radius|break a b}, on the straight from a to b),
# pickups ({s d residue}), rounds (loop → its 64 frames).

package require Tcl 8.6-
package require vmdkit
package require foldpark::vec 0.1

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
    variable LIMIT [expr {105 * acos(-1) / 180}]   ;# the road's heading against the ring's
    variable CLEAR 14.0        ;# m between the centre lines of two stretches
    variable APART 45          ;# m along the road: nearer ones are one stretch
    variable WIDTH 8           ;# the search's states
    variable PACE 14.0         ;# m between its points
    variable Y_IN -90.0        ;# m: how far it lets the road wander from the ring
    variable Y_OUT 170.0
    variable LOOP_MIN 8        ;# residues of helix, at least, for a loop
    variable LOOP_ROOM 80.0    ;# m of straight, at least
    variable LOOP_SHIFT 8.0    ;# m a loop moves the road sideways
    variable ROUND 64          ;# frames a loop
    variable RAMP_ANGLE [expr {8 * acos(-1) / 180}]
    variable HILL 2.5          ;# m: the highest and lowest the chain makes the road
    variable STEEP 0.12        ;# its steepest, a metre
    variable LEVEL 30          ;# m either side of a loop's foot without hills
    variable GRIP_LOSS 0.4     ;# the share of the grip the most flexible road takes
    variable PICK {VAL LEU ILE MET MSE PHE TRP}   ;# the residues that are pickups
    variable SIDE 2.0          ;# m: where they stand from the middle
    variable BELOW 6.0         ;# Å from the lowest α carbon to the circuit's plane
}

# --- the chain's axes and burial ----------------------------------------------------------------

# The centre of residues and their principal axes: {centre ex ey ez}, ex the
# longest, ez (up) the shortest. An axis has no sign of its own: each points to
# the side where the chain reaches further from the centre.
proc ::racetrack::circuit::axes_of {residues} {
    set xyzs [lmap r $residues {dict get $r xyz}]
    set n [llength $xyzs]
    set c {0.0 0.0 0.0}
    foreach p $xyzs { set c [::foldpark::vec::addscaled $c $p [expr {1.0 / $n}]] }
    set C [lrepeat 3 [lrepeat 3 0.0]]
    set away [lmap p $xyzs { ::foldpark::vec::sub $p $c }]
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
        set e [::foldpark::vec::norm [lindex $vecs [lindex $order $k]]]
        set lo 0.0; set hi 0.0
        foreach d $away {
            set x [::foldpark::vec::dot $d $e]
            if {$x < $lo} { set lo $x }
            if {$x > $hi} { set hi $x }
        }
        if {$hi < -$lo} { set e [::foldpark::vec::mul $e -1.0] }
        set $name $e
    }
    list $c $ex [::foldpark::vec::cross $ez $ex] $ez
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
        foreach {x y z} $p break
        set key [list [expr {int(floor($x / 10.0))}] [expr {int(floor($y / 10.0))}] [expr {int(floor($z / 10.0))}]]
        lappend keys $key
        dict lappend cells $key $p
    }
    set out {}
    foreach p $xyzs key $keys {
        foreach {x y z} $p break
        foreach {i j k} $key break
        set c -1
        foreach di {-1 0 1} {
            foreach dj {-1 0 1} {
                foreach dk {-1 0 1} {
                    set nk [list [expr {$i + $di}] [expr {$j + $dj}] [expr {$k + $dk}]]
                    if {![dict exists $cells $nk]} continue
                    foreach q [dict get $cells $nk] {
                        foreach {u v w} $q break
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
        foreach {t a b} $run break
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
        set d [::foldpark::vec::dist [dict get $p xyz] [dict get $q xyz]]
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
        foreach p [lrange $at end-2 end] { set v [::foldpark::vec::add $v $p] }
        foreach p [lrange $at 0 2] { set v [::foldpark::vec::sub $v $p] }
        set v [::foldpark::vec::mul $v [expr {1.0 / 3}]]
    } else {
        set v [::foldpark::vec::sub [lindex $at end] [lindex $at 0]]
    }
    if {[::foldpark::vec::len $v] <= 1e-6} { return {1.0 0.0 0.0} }
    ::foldpark::vec::norm $v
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
        foreach {t a b} $el break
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
        foreach {t a b} $el break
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
            foreach {pa pb} $piece break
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
                set turn [expr {acos(max(-1.0, min(1.0, [::foldpark::vec::dot $before $d])))}]
                if {[::foldpark::vec::dot [::foldpark::vec::cross $before $d] $ez] < 0} { set turn [expr {-$turn}] }
            }
            set before $d
            lappend segs [list L [expr {max($step * ($pb - $pa + 1), 0.1)}] $turn $pa $pb]
        }
    }
    lappend segs [list L $LINK 0.0 -1 -1] [list grid [expr {$GRID / 2}] 0.0 -1 -1]
}

# --- the senses of the corners ------------------------------------------------------------------

# The segments that are corners, as indices.
proc ::racetrack::circuit::Corners {segs} {
    set out {}
    set i 0
    foreach s $segs {
        if {[lindex $s 0] eq "L"} { lappend out $i }
        incr i
    }
    return $out
}

# Each corner's sense, searched on the circuit unrolled into a strip: the
# best WIDTH answers, each a dict segment → turn. A state is {cost x y heading
# path turns}, path the points so far, x y s each. It keeps the true angles (a
# heading beyond LIMIT is cut, at a cost), likes the natural sense a little
# better, keeps the road near the ring and no two stretches near each other.
proc ::racetrack::circuit::search {segs} {
    variable LIMIT
    variable CLEAR
    variable RMIN
    variable WIDTH
    variable PACE
    variable Y_IN
    variable Y_OUT
    set idx [Corners $segs]
    set clear2 [expr {($CLEAR + 4.0 + 0.4 * $PACE) ** 2}]
    set states [list [list 0.0 0.0 0.0 0.0 {0.0 0.0 0.0} {}]]
    set j 0
    foreach i [lrange $idx 1 end-1] {
        incr j
        set straight 0.0
        foreach s [lrange $segs [expr {$i + 1}] [expr {[lindex $idx $j+1] - 1}]] { set straight [expr {$straight + [lindex $s 1]}] }
        foreach {- length want} [lindex $segs $i] break
        set new {}
        foreach state $states {
            foreach {cost x y de path turns} $state break
            set s0 [lindex $path end]
            # the two senses (one, when they come to the same)
            set opts [dict create]
            foreach sense {1 -1} extra {0.0 0.12} {
                set T [expr {$de + $sense * $want}]
                set loss 0.0
                if {abs($T) > $LIMIT} {
                    set loss [expr {abs($T) - $LIMIT}]
                    if {$T > 0} { set T $LIMIT } else { set T [expr {-$LIMIT}] }
                }
                set loss [expr {$loss + $extra}]
                set key [format %.3f $T]
                if {![dict exists $opts $key] || $loss < [dict get $opts $key]} { dict set opts $key $loss }
            }
            dict for {T loss} $opts {
                set dd [expr {$T - $de}]
                set l [expr {max($length, abs($dd) * $RMIN * 1.34)}]
                set k [expr {max(2, int($l / $PACE))}]
                set more {}
                set px $x; set py $y
                for {set q 1} {$q <= $k} {incr q} {
                    set th [expr {$de + $dd * $q / $k}]
                    set px [expr {$px + cos($th) * $l / $k}]
                    set py [expr {$py + sin($th) * $l / $k}]
                    lappend more $px $py [expr {$s0 + $l * $q / $k}]
                }
                if {$straight > 1} {
                    set k [expr {max(1, int($straight / $PACE))}]
                    set x1 $px; set y1 $py
                    for {set q 1} {$q <= $k} {incr q} {
                        set px [expr {$x1 + cos($T) * $straight * $q / $k}]
                        set py [expr {$y1 + sin($T) * $straight * $q / $k}]
                        lappend more $px $py [expr {$s0 + $l + $straight * $q / $k}]
                    }
                }
                set near 0
                set over 0.0
                foreach {u v w} $more {
                    if {$v > $Y_OUT} { set over [expr {max($over, $v - $Y_OUT)}] }
                    if {$v < $Y_IN} { set over [expr {max($over, $Y_IN - $v)}] }
                    set before [expr {$w - 50}]
                    foreach {a b c} $path {
                        if {$c >= $before} { break }
                        if {($a - $u) * ($a - $u) + ($b - $v) * ($b - $v) < $clear2} { incr near; break }
                    }
                }
                dict set turns $i $dd
                lappend new [list [expr {$cost + 2.0 * $loss + 1.5 * $near + 0.02 * $over}] $px $py $T [concat $path $more] $turns]
            }
        }
        set states [lrange [Ranked $new {{cost x y de} { expr {$cost + 0.004 * abs($y)} }}] 0 [expr {$WIDTH - 1}]]
    }
    lmap s [Ranked $states {{cost x y de} { expr {$cost + 0.01 * abs($y) + 0.3 * abs($de)} }}] { lindex $s 5 }
}

# States sorted by what a lambda of {cost x y heading} gives, ties as they came.
proc ::racetrack::circuit::Ranked {states lambda} {
    set keyed [lmap s $states { list [apply $lambda {*}[lrange $s 0 3]] $s }]
    lmap k [lsort -real -index 0 $keyed] { lindex $k 1 }
}

# --- closing the ring ---------------------------------------------------------------------------

# Each segment's turn and length in metres on the ring: {turn length count}.
# The ring's 360° go to the corners in proportion to their length (and eps of
# it to the straights), shifted by a and b, which close it.
proc ::racetrack::circuit::Shares {segs a b eps} {
    variable RMIN
    set tau [expr {2 * acos(-1)}]
    set total 0.0
    set weights {}
    foreach s $segs {
        switch -- [lindex $s 0] {
            L { set w [lindex $s 1] }
            grid - G { set w 0.0 }
            default { set w [expr {$eps * [lindex $s 1]}] }
        }
        lappend weights $w
        set total [expr {$total + $w}]
    }
    set acc 0.0
    set out {}
    foreach s $segs w $weights {
        set turn 0.0
        set l [lindex $s 1]
        if {$w > 0} {
            set f [expr {$tau * ($acc + $w) / $total}]
            set g [expr {$tau * $acc / $total}]
            set turn [expr {[lindex $s 2] + ($f + $a * (cos($f) - 1) + $b * sin($f)) - ($g + $a * (cos($g) - 1) + $b * sin($g))}]
            set acc [expr {$acc + $w}]
        }
        set l [expr {max($l, abs($turn) * $RMIN * 1.34)}]
        lappend out [list $turn $l [expr {max(2, [Round $l])}]]
    }
    return $out
}

# Where the road ends, {x y}: lay's last point, without its lists.
proc ::racetrack::circuit::EndOf {segs a b eps} {
    set x 0.0; set y 0.0; set th 0.0
    foreach share [Shares $segs $a $b $eps] {
        foreach {turn l n} $share break
        if {$turn == 0} {
            set x [expr {$x + $n * cos($th)}]
            set y [expr {$y + $n * sin($th)}]
            continue
        }
        set k0 [expr {$turn / $l / 0.75}]
        for {set i 0} {$i < $n} {incr i} {
            set q [expr {($i + 0.5) / $n}]
            set k $k0
            if {$q < 0.25} { set k [expr {$k0 * $q / 0.25}] } elseif {$q > 0.75} { set k [expr {$k0 * (1 - $q) / 0.25}] }
            set mid [expr {$th + $k / 2}]
            set x [expr {$x + cos($mid)}]
            set y [expr {$y + sin($mid)}]
            set th [expr {$th + $k}]
        }
    }
    list $x $y
}

# The road at every metre: {P K kind B}. A corner's curvature rises over its
# first quarter and falls over its last.
proc ::racetrack::circuit::lay {segs a b eps} {
    set x 0.0; set y 0.0; set th 0.0
    set P {}; set K {}; set kind {}; set B {}
    foreach share [Shares $segs $a $b $eps] s $segs {
        foreach {turn l n} $share break
        set k0 [expr {$turn / $l / 0.75}]
        lappend B [llength $K]
        for {set i 0} {$i < $n} {incr i} {
            set q [expr {($i + 0.5) / $n}]
            set k $k0
            if {$q < 0.25} { set k [expr {$k0 * $q / 0.25}] } elseif {$q > 0.75} { set k [expr {$k0 * (1 - $q) / 0.25}] }
            set mid [expr {$th + $k / 2}]
            set x [expr {$x + cos($mid)}]
            set y [expr {$y + sin($mid)}]
            set th [expr {$th + $k}]
            lappend P [list $x $y]
            lappend K $k
        }
        lappend kind {*}[lrepeat $n [lindex $s 0]]
    }
    dict create P $P K $K kind $kind B $B
}

# The ring closed by Newton's method on a and b, what is left (under half a
# metre) spread over the lap: lay's dict, or "" when it does not close.
proc ::racetrack::circuit::close_ring {segs eps} {
    set a 0.0; set b 0.0
    set e 1e-3
    set gaps {}
    for {set round 0} {$round < 40} {incr round} {
        foreach {gx gy} [EndOf $segs $a $b $eps] break
        set gap [expr {hypot($gx, $gy)}]
        if {$gap < 0.5} { break }
        # (it fails by going round and round: the same gap as two rounds before, twice)
        if {$round > 3 && abs($gap - [lindex $gaps end-1]) < 0.01 * $gap
            && abs([lindex $gaps end] - [lindex $gaps end-2]) < 0.01 * $gap} { return "" }
        lappend gaps $gap
        foreach {ax ay} [EndOf $segs [expr {$a + $e}] $b $eps] break
        foreach {bx by} [EndOf $segs $a [expr {$b + $e}] $eps] break
        set j00 [expr {($ax - $gx) / $e}]; set j10 [expr {($ay - $gy) / $e}]
        set j01 [expr {($bx - $gx) / $e}]; set j11 [expr {($by - $gy) / $e}]
        set det [expr {$j00 * $j11 - $j01 * $j10}]
        if {$det == 0} { return "" }
        set da [expr {(-$gx * $j11 + $gy * $j01) / $det}]
        set db [expr {(-$gy * $j00 + $gx * $j10) / $det}]
        set f [expr {min(1.0, 0.5 / max(1e-9, hypot($da, $db)))}]
        set a [expr {$a + $f * $da}]
        set b [expr {$b + $f * $db}]
        if {abs($a) > 6 || abs($b) > 6} { return "" }
    }
    set c [lay $segs $a $b $eps]
    lassign [lindex [dict get $c P] end] gx gy
    if {hypot($gx, $gy) > 1} { return "" }
    set n [llength [dict get $c P]]
    set i 0
    dict set c P [lmap p [dict get $c P] {
        incr i
        list [expr {[lindex $p 0] - $gx * $i / $n}] [expr {[lindex $p 1] - $gy * $i / $n}]
    }]
    return $c
}

# What stands on the straights: {loop s radius a b} on the middle of a helix of
# 8 residues or more with 80 m of road, {jump s break a b} at a gap's lip.
proc ::racetrack::circuit::obstacles {c} {
    variable LOOP_MIN
    variable LOOP_ROOM
    variable RUNUP
    variable RAMP
    set out {}
    set B [concat [dict get $c B] [llength [dict get $c K]]]
    set j 0
    foreach s [dict get $c segs] {
        set a [lindex $B $j]; set b [lindex $B [incr j]]
        set residues [expr {[lindex $s 4] - [lindex $s 3] + 1}]
        if {[lindex $s 0] eq "H" && $residues >= $LOOP_MIN && $b - $a >= $LOOP_ROOM} {
            lappend out [list loop [expr {($a + $b) / 2.0}] [expr {max(6.0, min(12.0, 6.0 + 0.4 * ($residues - 8)))}] $a $b]
        } elseif {[lindex $s 0] eq "G"} {
            lappend out [list jump [expr {$a + $RUNUP + $RAMP}] [lindex $s 5] $a $b]
        }
    }
    return $out
}

proc ::racetrack::circuit::Smooth {x} {
    set x [expr {max(0.0, min(1.0, $x))}]
    expr {$x * $x * (3 - 2 * $x)}
}

# The centre line as drawn, {x y} a metre: a loop's road goes round LOOP_SHIFT
# to the side, so it leaves the straight by half of that before the loop, and
# comes back after it. (The car does not feel this drift.)
proc ::racetrack::circuit::drawn {c} {
    variable LOOP_SHIFT
    set P [dict get $c P]
    set n [llength $P]
    set half [expr {$LOOP_SHIFT / 2}]
    foreach o [obstacles $c] {
        foreach {what at - a b} $o break
        if {$what ne "loop"} { continue }
        for {set i $a} {$i < $b} {incr i} {
            if {$i < $at} {
                set off [expr {-$half * [Smooth [expr {($i - $a) / double(max(1, $at - $a - 5))}]]}]
            } else {
                set off [expr {$half * (1 - [Smooth [expr {($i - $at - 5) / double(max(1, $b - $at - 5))}]])}]
            }
            # (P's own neighbours: a loop stands on a straight)
            foreach {x1 y1} [lindex [dict get $c P] [expr {($i + 1) % $n}]] break
            foreach {x0 y0} [lindex [dict get $c P] [expr {($i - 1 + $n) % $n}]] break
            set len [expr {max(1e-9, hypot($x1 - $x0, $y1 - $y0))}]
            foreach {x y} [lindex [dict get $c P] $i] break
            lset P $i [list [expr {$x - ($y1 - $y0) / $len * $off}] [expr {$y + ($x1 - $x0) / $len * $off}]]
        }
    }
    return $P
}

# The segments between two stretches that come within CLEAR, loops and all.
proc ::racetrack::circuit::too_close {c} {
    variable CLEAR
    variable APART
    set P [drawn $c]
    set n [llength $P]
    set clear2 [expr {$CLEAR * $CLEAR}]
    set cells [dict create]
    set pairs {}
    for {set i 0} {$i < $n} {incr i 4} {
        foreach {x y} [lindex $P $i] break
        set cx [expr {int(floor($x / $CLEAR))}]; set cy [expr {int(floor($y / $CLEAR))}]
        foreach dx {-1 0 1} {
            foreach dy {-1 0 1} {
                set key [expr {$cx + $dx}],[expr {$cy + $dy}]
                if {![dict exists $cells $key]} { continue }
                foreach {j u v} [dict get $cells $key] {
                    if {($x - $u) * ($x - $u) + ($y - $v) * ($y - $v) >= $clear2} { continue }
                    set along [expr {$i - $j}]
                    if {min($along, $n - $along) >= $APART} { lappend pairs $j $i }
                }
            }
        }
        dict lappend cells $cx,$cy $i $x $y
    }
    set B [dict get $c B]
    set count [llength $B]
    set hit [dict create]
    foreach {p q} $pairs {
        set sa [SegmentAt $B $p]; set sb [SegmentAt $B $q]
        if {$q - $p <= $n / 2.0} {
            for {set k $sa} {$k <= $sb} {incr k} { dict set hit $k 1 }
        } else {
            for {set k $sb} {$k < $count} {incr k} { dict set hit $k 1 }
            for {set k 0} {$k <= $sa} {incr k} { dict set hit $k 1 }
        }
    }
    dict keys $hit
}

# The segment metre i lies in.
proc ::racetrack::circuit::SegmentAt {B i} { lsearch -integer -sorted -bisect $B $i }

# The circuit that keeps the most of the chain's turning: n segs B P K kind
# res keep axes stands. Of the search's answers each is laid out and closed;
# the corners between stretches that come too close are eased by a fifth, and
# it is tried again.
proc ::racetrack::circuit::ring {residues {progress ""}} {
    variable LIMIT
    set base [segments $residues]
    set idx [Corners $base]
    set inner [lrange $idx 1 end-1]
    set true 0.0
    foreach i $inner { set true [expr {$true + abs([lindex $base $i 2])}] }
    set best ""
    set answers [search $base]
    set tried 0
    foreach turns $answers {
        vmdkit tick $progress $tried [llength $answers]
        incr tried
        set limit [dict create]
        foreach i $idx { dict set limit $i $LIMIT }
        for {set round 0} {$round < 60} {incr round} {
            set segs $base
            set want 0.0; set de 0.0
            foreach i $inner {
                set want [expr {$want + [dict get $turns $i]}]
                set T [expr {max(-[dict get $limit $i], min([dict get $limit $i], $want))}]
                lset segs $i 2 [expr {$T - $de}]
                set de $T
            }
            lset segs [lindex $idx end] 2 [expr {-$de}]
            set c ""
            foreach eps {0.0 0.15 1.0} {
                set c [close_ring $segs $eps]
                if {$c ne ""} { break }
            }
            set ease $idx
            if {$c ne ""} {
                dict set c segs $segs
                set ease [lmap k [too_close $c] { if {$k ni $idx} { continue }; set k }]
                if {![llength $ease]} {
                    set kept 0.0
                    foreach i $inner { set kept [expr {$kept + abs([lindex $segs $i 2])}] }
                    dict set c keep [expr {$kept / max($true, 1e-9)}]
                    if {$best eq "" || [dict get $c keep] > [dict get $best keep]} { set best $c }
                    break
                }
            }
            foreach i $ease { dict set limit $i [expr {0.8 * [dict get $limit $i]}] }
        }
        if {$best ne "" && [dict get $best keep] > 0.85} { break }
    }
    if {$best eq ""} {
        # (never seen: an oval, every corner its share of the ring and no more)
        set segs [lmap s $base { lreplace $s 2 2 0.0 }]
        set best [close_ring $segs 1.0]
        dict set best segs $segs
        dict set best keep 0.0
    }
    vmdkit tick $progress [llength $answers] [llength $answers]
    dict set best n [llength [dict get $best K]]
    dict set best res [ResidueAt $best]
    dict set best axes [axes_of $residues]
    dict set best stands [obstacles $best]
    return $best
}

# Each metre's residue, -1 off the chain.
proc ::racetrack::circuit::ResidueAt {c} {
    set out {}
    set B [concat [dict get $c B] [llength [dict get $c K]]]
    set j 0
    foreach s [dict get $c segs] {
        set m [expr {[lindex $B $j+1] - [lindex $B $j]}]
        incr j
        foreach {t - - a b} $s break
        if {$a < 0} { lappend out {*}[lrepeat $m -1]; continue }
        set count [expr {max(1, $b - $a + 1)}]
        for {set i 0} {$i < $m} {incr i} { lappend out [expr {$a + int($count * ($i + 0.5) / $m)}] }
    }
    return $out
}

# --- the road -----------------------------------------------------------------------------------

# The whole circuit of residues whose flexibility is f (0 to 1 each).
proc ::racetrack::circuit::build {residues f {progress ""}} {
    set c [ring $residues [vmdkit part $progress 0.0 0.7]]
    Hills c $residues $f
    dict set c pickups [PickupsOf $c $residues]
    vmdkit tick $progress 8 10
    Frames c
    vmdkit tick $progress 10 10
    return $c
}

# The nearest-rank percentile p (0..1) of numbers.
proc ::racetrack::circuit::Rank {values p} {
    lindex [lsort -real $values] [expr {max(0, int(ceil($p * [llength $values])) - 1)}]
}

# Each with its neighbours, averaged.
proc ::racetrack::circuit::Averaged {values} {
    set out {}
    set n [llength $values]
    for {set i 0} {$i < $n} {incr i} {
        set q [lrange $values [expr {max(0, $i - 1)}] [expr {$i + 1}]]
        lappend out [expr {[tcl::mathop::+ {*}$q] / double([llength $q])}]
    }
    return $out
}

# Values at places at (ascending), at every metre 0 to n−1, linear between.
proc ::racetrack::circuit::Spread {at values n} {
    set out {}
    set k 0
    set last [expr {[llength $at] - 1}]
    for {set i 0} {$i < $n} {incr i} {
        while {$k < $last - 1 && [lindex $at $k+1] <= $i} { incr k }
        set a [lindex $at $k]; set b [lindex $at $k+1]
        set u [lindex $values $k]
        if {$b > $a} { set u [expr {$u + ([lindex $values $k+1] - $u) * ($i - $a) / double($b - $a)}] }
        lappend out $u
    }
    return $out
}

# Sets a circuit's height, slope and grip at every metre. The road dips where
# the chain is buried and climbs where it is exposed, level on the start
# straight, on a gap's straight and round a loop's foot; up a jump's ramp and
# down after its landing.
proc ::racetrack::circuit::Hills {cVar residues f} {
    upvar 1 $cVar c
    variable HILL
    variable STEEP
    variable LEVEL
    variable GRIP_LOSS
    variable RAMP
    variable RAMP_ANGLE
    set n [dict get $c n]
    set deep [burial $residues]
    set lo [Rank $deep 0.1]; set hi [Rank $deep 0.9]
    if {$hi > $lo} {
        set up [Averaged [lmap b $deep { expr {max(-$HILL, min($HILL, $HILL - 2 * $HILL * ($b - $lo) / double($hi - $lo)))} }]]
    } else {
        set up [lrepeat [llength $residues] 0.0]
    }
    set at {0.0}; set hs {0.0}; set fs {0.0}
    set B [concat [dict get $c B] $n]
    set j 0
    foreach s [dict get $c segs] {
        set m0 [lindex $B $j]; set m1 [lindex $B [incr j]]
        foreach {t - - a b} $s break
        if {$t ni {H E L} || $a < 0} { continue }
        for {set i $a} {$i <= $b} {incr i} {
            lappend at [expr {$m0 + ($m1 - $m0) * ($i - $a + 0.5) / ($b - $a + 1)}]
            lappend hs [lindex $up $i]
            lappend fs [lindex $f $i]
        }
    }
    lappend at [expr {double($n)}]; lappend hs 0.0; lappend fs 0.0
    set h [Spread $at $hs $n]
    set soft [Spread $at $fs $n]
    set level [lmap k [dict get $c kind] { expr {$k in {grid G}} }]
    foreach o [dict get $c stands] {
        if {[lindex $o 0] ne "loop"} { continue }
        set foot [expr {int([lindex $o 1])}]
        for {set i [expr {$foot - $LEVEL}]} {$i <= $foot + $LEVEL} {incr i} { lset level $i 1 }
    }
    for {set i 0} {$i < $n} {incr i} {
        if {[lindex $level $i]} { lset h $i 0.0; lset soft $i 0.0 }
    }
    # no steeper than STEEP: forward round the lap, then back
    for {set k 0} {$k < 3 * $n} {incr k} {
        set i [expr {$k % $n}]
        if {[lindex $level $i]} { continue }
        set x [lindex $h [expr {($i - 1 + $n) % $n}]]
        lset h $i [expr {max($x - $STEEP, min($x + $STEEP, [lindex $h $i]))}]
    }
    for {set k [expr {3 * $n}]} {$k > 0} {incr k -1} {
        set i [expr {$k % $n}]
        if {[lindex $level $i]} { continue }
        set x [lindex $h [expr {($i + 1) % $n}]]
        lset h $i [expr {max($x - $STEEP, min($x + $STEEP, [lindex $h $i]))}]
    }
    set slope [lmap b [concat [lrange $h 1 end] [lindex $h 0]] a [concat [lindex $h end] [lrange $h 0 end-1]] { expr {($b - $a) / 2.0} }]
    set climb [expr {tan($RAMP_ANGLE)}]
    set rise [expr {$RAMP * $climb}]
    foreach o [dict get $c stands] {
        foreach {what lip size a b} $o break
        if {$what ne "jump"} { continue }
        set lip [expr {int($lip)}]
        set land [expr {int($lip + $size)}]
        set down [expr {-$rise / max(1, $b - $land - 5)}]
        for {set i [expr {$lip - int($RAMP)}]} {$i < $lip} {incr i} { lset slope $i $climb }
        for {set i [expr {$land + 5}]} {$i < $b} {incr i} { lset slope $i $down }
        for {set i [expr {$lip - int($RAMP)}]} {$i < $b} {incr i} {
            if {$i < $lip} {
                lset h $i [expr {$climb * ($i - $lip + $RAMP)}]
            } elseif {$i < $land + 5} {
                lset h $i $rise
            } else {
                lset h $i [expr {$rise + $down * ($i - $land - 5)}]
            }
        }
    }
    dict set c height $h
    dict set c level $level
    dict set c slope $slope
    dict set c grip [lmap x $soft { expr {1.0 - $GRIP_LOSS * $x} }]
}

# The pickups {s d residue}: the big hydrophobic residues, each on the side its
# side chain points to (away from its neighbours' α carbons): in a strand by
# turns, elsewhere as seen from above the chain.
proc ::racetrack::circuit::PickupsOf {c residues} {
    variable PICK
    variable SIDE
    set ez [lindex [dict get $c axes] 3]
    set xyz [lmap r $residues {dict get $r xyz}]
    set count [llength $xyz]
    set B [concat [dict get $c B] [dict get $c n]]
    set out {}
    set j 0
    foreach s [dict get $c segs] {
        set m0 [lindex $B $j]; set m1 [lindex $B [incr j]]
        foreach {t - - a b} $s break
        if {$t ni {H E L} || $a < 0} { continue }
        set ref ""
        for {set i [expr {max(1, $a)}]} {$i <= min($count - 2, $b)} {incr i} {
            set v [::foldpark::vec::sub [::foldpark::vec::mul [lindex $xyz $i] 2.0] \
                [::foldpark::vec::add [lindex $xyz $i-1] [lindex $xyz $i+1]]]
            set v [::foldpark::vec::mul $v [expr {1.0 / max(1e-9, [::foldpark::vec::len $v])}]]
            if {$t eq "E"} {
                if {$ref eq ""} { set ref $v }
                set side [::foldpark::vec::dot $v $ref]
            } else {
                set left [::foldpark::vec::cross $ez [::foldpark::vec::sub \
                    [lindex $xyz [expr {min($count - 1, $i + 3)}]] [lindex $xyz [expr {max(0, $i - 3)}]]]]
                set side [expr {[::foldpark::vec::dot $v $left] / max(1e-9, [::foldpark::vec::len $left])}]
            }
            if {[dict get [lindex $residues $i] name] ni $PICK} { continue }
            set d 0.0
            if {$side > 0.35} { set d $SIDE } elseif {$side < -0.35} { set d [expr {-$SIDE}] }
            lappend out [list [expr {$m0 + ($m1 - $m0) * ($i - $a + 0.5) / ($b - $a + 1)}] $d $i]
        }
    }
    return $out
}

# How far the road has drifted to the left, for a loop, at s.
proc ::racetrack::circuit::Drift {loop s} {
    variable LOOP_SHIFT
    foreach {- at - a b} $loop break
    if {$s < $at} { return [expr {-$LOOP_SHIFT / 2 * [Smooth [expr {($s - $a) / double(max(1, $at - $a - 5))}]]}] }
    expr {$LOOP_SHIFT / 2 * (1 - [Smooth [expr {($s - $at - 5) / double(max(1, $b - $at - 5))}]])}
}

# Sets a circuit's frames, one a metre, and its rounds.
proc ::racetrack::circuit::Frames {cVar} {
    upvar 1 $cVar c
    variable ROUND
    variable LOOP_SHIFT
    set n [dict get $c n]
    # the centre line at s = 0, 1, 2 …: P's entries are where each metre ends
    set P [concat [list [lindex [dict get $c P] end]] [lrange [dict get $c P] 0 end-1]]
    set h [dict get $c height]
    set spots {}
    for {set i 0} {$i < $n} {incr i} { lappend spots [list {*}[lindex $P $i] [lindex $h $i]] }
    # the loops, by the metre each foot ends or lies in: at in (metre, metre + 1]
    set feet [dict create]
    set k 0
    foreach o [dict get $c stands] {
        foreach {what at - a b} $o break
        if {$what eq "loop"} {
            dict set feet [expr {int(ceil($at)) - 1}] $k
            for {set i $a} {$i < $b} {incr i} {
                set off [Drift $o $i]
                if {$off == 0} { continue }
                foreach {x0 y0} [lindex $P [expr {$i - 1}]] break
                foreach {x1 y1} [lindex $P [expr {($i + 1) % $n}]] break
                set len [expr {max(1e-9, hypot($x1 - $x0, $y1 - $y0))}]
                foreach {x y z} [lindex $spots $i] break
                lset spots $i [list [expr {$x - ($y1 - $y0) / $len * $off}] [expr {$y + ($x1 - $x0) / $len * $off}] $z]
            }
        }
        incr k
    }
    set frames {}
    for {set i 0} {$i < $n} {incr i} {
        set a [expr {($i - 1 + $n) % $n}]; set b [expr {($i + 1) % $n}]
        # (across a loop's foot the road leaps sideways: one side only)
        if {[dict exists $feet $i]} { set b $i }
        if {[dict exists $feet [expr {$i - 1}]]} { set a $i }
        lappend frames [FrameOf [lindex $spots $i] [::foldpark::vec::sub [lindex $spots $b] [lindex $spots $a]]]
    }
    dict set c frames $frames
    dict set c feet $feet
    set rounds [dict create]
    dict for {metre k} $feet {
        foreach {- at r} [lindex [dict get $c stands] $k] break
        # the straight's own line at the foot, level
        set u [expr {$at - $metre}]
        foreach {x0 y0} [lindex $P $metre] break
        foreach {x1 y1} [lindex $P [expr {$metre + 1}]] break
        set base [list [expr {$x0 + $u * ($x1 - $x0)}] [expr {$y0 + $u * ($y1 - $y0)}] 0.0]
        set t [::foldpark::vec::norm [list [expr {$x1 - $x0}] [expr {$y1 - $y0}] 0.0]]
        set l [list [expr {-[lindex $t 1]}] [lindex $t 0] 0.0]
        set around {}
        for {set q 0} {$q <= $ROUND} {incr q} {
            set f [expr {$q / double($ROUND)}]
            set phi [expr {2 * acos(-1) * $f}]
            set off [expr {$LOOP_SHIFT * ($f * $f * (3 - 2 * $f) - 0.5)}]
            set pos [::foldpark::vec::addscaled [::foldpark::vec::addscaled $base $t [expr {$r * sin($phi)}]] $l $off]
            lset pos 2 [expr {$r * (1 - cos($phi))}]
            set drift [expr {$LOOP_SHIFT * 6 * $f * (1 - $f) / (2 * acos(-1) * $r)}]
            set fw [::foldpark::vec::addscaled [::foldpark::vec::mul $t [expr {cos($phi)}]] $l $drift]
            lset fw 2 [expr {sin($phi)}]
            set fw [::foldpark::vec::norm $fw]
            set up [::foldpark::vec::mul $t [expr {-sin($phi)}]]
            lset up 2 [expr {cos($phi)}]
            lappend around [list $pos $fw $up [::foldpark::vec::cross $up $fw]]
        }
        dict set rounds $k $around
    }
    dict set c rounds $rounds
}

# A frame {pos forward up left} on the level road at pos, going along v: its up
# is square to the slope and leans neither left nor right.
proc ::racetrack::circuit::FrameOf {pos v} {
    set fw [::foldpark::vec::norm $v]
    set left [::foldpark::vec::norm [list [expr {-[lindex $fw 1]}] [lindex $fw 0] 0.0]]
    list $pos $fw [::foldpark::vec::cross $fw $left] $left
}

# Between two frames, u of the way: its axes unit and square again.
proc ::racetrack::circuit::Between {f g u} {
    foreach {p0 w0 u0} $f break
    foreach {p1 w1 u1} $g break
    set fw [::foldpark::vec::norm [::foldpark::vec::lerp $w0 $w1 $u]]
    set up [::foldpark::vec::lerp $u0 $u1 $u]
    set up [::foldpark::vec::norm [::foldpark::vec::addscaled $up $fw [expr {-[::foldpark::vec::dot $up $fw]}]]]
    list [::foldpark::vec::lerp $p0 $p1 $u] $fw $up [::foldpark::vec::cross $up $fw]
}

# The road's frame {pos forward up left} at s (any lap), or at angle phi round
# the loop whose foot is at s; m, in the circuit's own space, z up.
proc ::racetrack::circuit::frame_at {c s {phi ""}} {
    set n [dict get $c n]
    set s [expr {$s - $n * floor($s / double($n))}]
    set i [expr {int(floor($s))}]
    if {$i >= $n} { set i 0; set s 0.0 }
    if {$phi ne ""} {
        # the loop whose foot this is
        set foot [dict get $c feet [expr {int(ceil($s - 1e-6)) - 1}]]
        set around [dict get $c rounds $foot]
        set q [expr {max(0.0, min(1.0, $phi / (2 * acos(-1)))) * ([llength $around] - 1)}]
        set k [expr {min(int($q), [llength $around] - 2)}]
        return [Between [lindex $around $k] [lindex $around $k+1] [expr {$q - $k}]]
    }
    set f [lindex [dict get $c frames] $i]
    set g [lindex [dict get $c frames] [expr {($i + 1) % $n}]]
    set u [expr {$s - $i}]
    if {[dict exists $c feet $i]} {
        # a loop's foot in this metre: before it, up to where the loop begins; after it, from where it ends
        set foot [dict get $c feet $i]
        set at [expr {[lindex [dict get $c stands] $foot 1] - $i}]
        if {$u < $at} { return [Between $f [lindex [dict get $c rounds $foot] 0] [expr {$u / $at}]] }
        return [Between [lindex [dict get $c rounds $foot] end] $g [expr {($u - $at) / (1 - $at)}]]
    }
    Between $f $g $u
}

# The point d m to the left of the middle of the road, on it.
proc ::racetrack::circuit::on {c s d {phi ""}} {
    foreach {pos - - left} [frame_at $c $s $phi] break
    ::foldpark::vec::addscaled $pos $left $d
}

# {s phi} m further along the road (or back, m < 0), round any loop on the way;
# phi "" off the loops.
proc ::racetrack::circuit::ahead {c s phi m} {
    set n [dict get $c n]
    set tau [expr {2 * acos(-1)}]
    set loops [lmap o [dict get $c stands] { if {[lindex $o 0] ne "loop"} { continue }; lrange $o 1 2 }]
    if {$phi ne ""} {
        # out of the loop it is in first
        set r ""
        set here [expr {$s - $n * floor($s / double($n))}]
        foreach o $loops { if {abs([lindex $o 0] - $here) < 1e-3} { set r [lindex $o 1] } }
        if {$r ne ""} {
            if {$m >= 0} {
                set rest [expr {$r * ($tau - $phi)}]
                if {$m < $rest} { return [list $s [expr {$phi + $m / $r}]] }
                set m [expr {$m - $rest}]
            } else {
                set rest [expr {$r * $phi}]
                if {-$m < $rest} { return [list $s [expr {$phi + $m / $r}]] }
                set m [expr {$m + $rest}]
            }
        }
    }
    if {$m >= 0} { set way 1 } else { set way -1; set m [expr {-$m}] }
    if {![llength $loops]} { return [list [expr {$s + $way * $m}] ""] }
    set passed 0
    while {1} {
        # the next foot that way, not the one it stands on
        set best ""
        foreach o $loops {
            foreach {at r} $o break
            set gap [expr {$way * ($at - $s)}]
            set gap [expr {$gap - $n * floor($gap / double($n))}]
            if {$gap < 1e-9 && ($passed || $phi ne "")} { set gap [expr {$gap + $n}] }
            if {$best eq "" || $gap < [lindex $best 0]} { set best [list $gap $r] }
        }
        foreach {gap r} $best break
        if {$m < $gap} { return [list [expr {$s + $way * $m}] ""] }
        set s [expr {$s + $way * $gap}]
        set m [expr {$m - $gap}]
        if {$m < $tau * $r} {
            if {$way > 0} { return [list $s [expr {$m / $r}]] }
            return [list $s [expr {$tau - $m / $r}]]
        }
        set m [expr {$m - $tau * $r}]
        set passed 1
    }
}

# --- the circuit in VMD's space -----------------------------------------------------------------

# Whether {x y} is inside the closed line pts (x y x y …), and how far from it.
proc ::racetrack::circuit::Clear {pts x y} {
    set inside 0
    set best 1e300
    set x0 [lindex $pts end-1]; set y0 [lindex $pts end]
    foreach {x1 y1} $pts {
        if {($y0 > $y) != ($y1 > $y) && $x < ($x1 - $x0) * ($y - $y0) / ($y1 - $y0) + $x0} { set inside [expr {!$inside}] }
        set d [expr {($x - $x1) * ($x - $x1) + ($y - $y1) * ($y - $y1)}]
        if {$d < $best} { set best $d }
        set x0 $x1; set y0 $y1
    }
    list $inside [expr {sqrt($best)}]
}

# Where the closed line pts crosses the height y: the x of each crossing.
proc ::racetrack::circuit::Crossings {pts y} {
    set out {}
    set x0 [lindex $pts end-1]; set y0 [lindex $pts end]
    foreach {x1 y1} $pts {
        if {($y0 > $y) != ($y1 > $y)} { lappend out [expr {($x1 - $x0) * ($y - $y0) / ($y1 - $y0) + $x0}] }
        set x0 $x1; set y0 $y1
    }
    return $out
}

# Whether x is inside the line, among the crossings of its height.
proc ::racetrack::circuit::Among {crossings x} {
    set inside 0
    foreach xc $crossings { if {$x < $xc} { set inside [expr {!$inside}] } }
    return $inside
}

# The square of how far {x y} is from the nearest point of pts; -1 as soon as a
# point is within limit (a square): no farther than that, then.
proc ::racetrack::circuit::Nearest2 {pts x y {limit -1.0}} {
    set best 1e300
    foreach {x1 y1} $pts {
        set d [expr {($x - $x1) * ($x - $x1) + ($y - $y1) * ($y - $y1)}]
        if {$d < $best} {
            if {$d <= $limit} { return -1 }
            set best $d
        }
    }
    return $best
}

# Where the circuit lies under its chain: {origin ex ey ez}, Å. Its plane is
# BELOW Å under the lowest α carbon, and the middle of the infield's widest
# free circle under the chain's centre.
# (The spots are those Clear would find, asked less: a row's crossings are worked
# out once for its 24 spots, how far only for a spot inside, and a spot looked at
# closer is left at the first point nearer than the best so far.)
proc ::racetrack::circuit::placement {c residues} {
    variable BELOW
    variable SCALE
    set P [drawn $c]
    set every [expr {max(4, [llength $P] / 600)}]
    set pts {}
    for {set i 0} {$i < [llength $P]} {incr i $every} { lappend pts {*}[lindex $P $i] }
    set xs [lsort -real [lmap {x y} $pts {set x}]]; set ys [lsort -real [lmap {x y} $pts {set y}]]
    set x0 [lindex $xs 0]; set y0 [lindex $ys 0]
    set w [expr {[lindex $xs end] - $x0}]; set h [expr {[lindex $ys end] - $y0}]
    # spots: {free x y free²}
    set rows {}
    for {set j 0} {$j < 24} {incr j} { lappend rows [Crossings $pts [expr {$y0 + $h * ($j + 0.5) / 24}]] }
    set spots {}
    for {set i 0} {$i < 24} {incr i} {
        set x [expr {$x0 + $w * ($i + 0.5) / 24}]
        for {set j 0} {$j < 24} {incr j} {
            if {![Among [lindex $rows $j] $x]} { continue }
            set y [expr {$y0 + $h * ($j + 0.5) / 24}]
            set d2 [Nearest2 $pts $x $y]
            lappend spots [list [expr {sqrt($d2)}] $x $y $d2]
        }
    }
    # the best few looked at closer
    set found [list -1 [expr {$x0 + $w / 2}] [expr {$y0 + $h / 2}]]
    foreach best [lrange [lsort -real -decreasing -index 0 $spots] 0 5] {
        set step [expr {max($w, $h) / 24}]
        for {set round 0} {$round < 5} {incr round} {
            set bx [lindex $best 1]; set by [lindex $best 2]
            foreach dx {-1 -0.5 0 0.5 1} {
                foreach dy {-1 -0.5 0 0.5 1} {
                    # (the spot itself is no farther than itself)
                    if {$dx == 0 && $dy == 0} { continue }
                    set x [expr {$bx + $dx * $step}]; set y [expr {$by + $dy * $step}]
                    set d2 [Nearest2 $pts $x $y [lindex $best 3]]
                    if {$d2 < 0} { continue }
                    set free [expr {sqrt($d2)}]
                    if {$free > [lindex $best 0] && [Among [Crossings $pts $y] $x]} { set best [list $free $x $y $d2] }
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
    set origin [::foldpark::vec::addscaled $centre $ez [expr {$low - $BELOW}]]
    set origin [::foldpark::vec::addscaled $origin $ex [expr {-$x / $SCALE}]]
    set origin [::foldpark::vec::addscaled $origin $ey [expr {-$y / $SCALE}]]
    list $origin $ex $ey $ez
}

# A point of the circuit's space (m) in VMD's (Å).
proc ::racetrack::circuit::to_world {placement p} {
    variable SCALE
    foreach {ox oy oz} [lindex $placement 0] {ax ay az} [lindex $placement 1] {bx by bz} [lindex $placement 2] \
        {cx cy cz} [lindex $placement 3] {x y z} $p break
    list [expr {$ox + ($ax * $x + $bx * $y + $cx * $z) / $SCALE}] \
        [expr {$oy + ($ay * $x + $by * $y + $cy * $z) / $SCALE}] \
        [expr {$oz + ($az * $x + $bz * $y + $cz * $z) / $SCALE}]
}

# A direction of the circuit's space, in VMD's.
proc ::racetrack::circuit::direction {placement v} {
    foreach {ax ay az} [lindex $placement 1] {bx by bz} [lindex $placement 2] {cx cy cz} [lindex $placement 3] {x y z} $v break
    list [expr {$ax * $x + $bx * $y + $cx * $z}] [expr {$ay * $x + $by * $y + $cy * $z}] [expr {$az * $x + $bz * $y + $cz * $z}]
}

package provide racetrack::circuit 0.2.0
