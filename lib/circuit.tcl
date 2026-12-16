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
package require vmdkit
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
        lassign [lindex $segs $i] - length want
        set new {}
        foreach state $states {
            lassign $state cost x y de path turns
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
        lassign $share turn l n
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
        lassign $share turn l n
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
        lassign [EndOf $segs $a $b $eps] gx gy
        set gap [expr {hypot($gx, $gy)}]
        if {$gap < 0.5} { break }
        # (it fails by going round and round: the same gap as two rounds before, twice)
        if {$round > 3 && abs($gap - [lindex $gaps end-1]) < 0.01 * $gap
            && abs([lindex $gaps end] - [lindex $gaps end-2]) < 0.01 * $gap} { return "" }
        lappend gaps $gap
        lassign [EndOf $segs [expr {$a + $e}] $b $eps] ax ay
        lassign [EndOf $segs $a [expr {$b + $e}] $eps] bx by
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
        lassign $o what at - a b
        if {$what ne "loop"} { continue }
        for {set i $a} {$i < $b} {incr i} {
            if {$i < $at} {
                set off [expr {-$half * [Smooth [expr {($i - $a) / double(max(1, $at - $a - 5))}]]}]
            } else {
                set off [expr {$half * (1 - [Smooth [expr {($i - $at - 5) / double(max(1, $b - $at - 5))}]])}]
            }
            # (P's own neighbours: a loop stands on a straight)
            lassign [lindex [dict get $c P] [expr {($i + 1) % $n}]] x1 y1
            lassign [lindex [dict get $c P] [expr {($i - 1 + $n) % $n}]] x0 y0
            set len [expr {max(1e-9, hypot($x1 - $x0, $y1 - $y0))}]
            lassign [lindex [dict get $c P] $i] x y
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
        lassign [lindex $P $i] x y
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
        lassign $s t - - a b
        if {$a < 0} { lappend out {*}[lrepeat $m -1]; continue }
        set count [expr {max(1, $b - $a + 1)}]
        for {set i 0} {$i < $m} {incr i} { lappend out [expr {$a + int($count * ($i + 0.5) / $m)}] }
    }
    return $out
}

package provide racetrack::circuit 0.1.0
