# racetrack::stage — a protein chain unfolded into a race stage (pure Tcl).
#
# Each residue is 12 m of road. Strands are straights; helices weave (a
# chicane, one weave a helix turn); loops bend the way the chain bends, half
# its bend, at most 45° a residue, signed by the chain's dihedral. The
# stage's heading is kept within ±45° (a turn that would leave it is
# mirrored), the weave adds at most 24°, so the road advances along +x at
# every metre and never comes back near itself (docs/superpowers/specs,
# "The stage").
#
# A stage is a dict: length; xs ys ths ks bths res kind, one entry a metre
# from s = 0 at the grid's start (x, y, heading, signed curvature with +
# turning left, the stage's heading before the weave, the residue index or
# -1, grid|road|ramp|break|runoff), hs the road's height (m, + up); rs,
# each residue's centre s; start, finish; turns, each residue's; gaps, each
# {after r missing n ramp s0 lip s1 land s2 len L}; notes {mirrored N
# mirrored_at {r …}}.
#
# Heights: the road dips where the chain is buried (many α carbons within
# 10 Å) and climbs where it is exposed, ±2.5 m, no slope over 12%. A gap
# (α carbons more than 4.2 Å apart) is a straight 12 m ramp at 6° and a
# break of 8 m and 2.5 m a missing residue, at most 24 m.

package require Tcl 8.6-
package require racetrack::fp::vec 0.1
package require racetrack::fp::chain 0.1

namespace eval ::racetrack::stage {
    variable SCALE 1.65        ;# m of the race world a Å
    variable STEP 12.0         ;# m of road a residue
    variable GRID 40.0         ;# the starting grid before the start line
    variable RUNOFF 80.0       ;# the run-off after the finish line
    variable TURN_MAX [expr {45 * acos(-1) / 180}]
    variable BASE_MAX [expr {45 * acos(-1) / 180}]
    variable WEAVE_A 3.0       ;# m: half the weave's width
    variable WEAVE_L 43.2      ;# m: one weave a helix turn (3.6 residues)
    variable RADIUS_MIN 14.0
    variable HALF 3.3          ;# half the road's width
    variable DENSE 0.25        ;# m between the points the road is built from
    variable BUMP 2.5          ;# m: the highest and lowest bump
    variable SLOPE 0.12        ;# the steepest slope, a metre
    variable GAP_DIST 4.2      ;# Å between α carbons: a gap beyond
    variable BREAK0 8.0        ;# m: the shortest break
    variable BREAK_PER 2.5     ;# m more a missing residue
    variable BREAK_MAX 24.0    ;# m: the longest
    variable RAMP 12.0         ;# m: the ramp before a break
    variable RAMP_DEG 6.0      ;# its angle (10° let a car at 10 m/s clear 8 m)
}

# --- placement: the stage's plane under the protein ---------------------------------------------

# The principal axes of points: {centroid {ex ey ez}}, ex the largest, ez
# the smallest, right-handed (ey = ez × ex).
proc ::racetrack::stage::Axes {xyzs} {
    set n [llength $xyzs]
    set c {0.0 0.0 0.0}
    foreach p $xyzs { set c [::racetrack::fp::vec::addscaled $c $p [expr {1.0 / $n}]] }
    set C [lrepeat 3 [lrepeat 3 0.0]]
    foreach p $xyzs {
        set d [::racetrack::fp::vec::sub $p $c]
        foreach i {0 1 2} {
            foreach j {0 1 2} {
                lset C $i $j [expr {[lindex $C $i $j] + [lindex $d $i] * [lindex $d $j]}]
            }
        }
    }
    lassign [Jacobi $C] vals vecs
    set order [lsort -real -decreasing -indices $vals]
    set ex [::racetrack::fp::vec::norm [lindex $vecs [lindex $order 0]]]
    set ez [::racetrack::fp::vec::norm [lindex $vecs [lindex $order 2]]]
    set ey [::racetrack::fp::vec::norm [::racetrack::fp::vec::cross $ez $ex]]
    list $c [list $ex $ey $ez]
}

# Eigenvalues and eigenvectors (as rows) of a symmetric 3×3 matrix.
proc ::racetrack::stage::Jacobi {A} {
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

# Where the stage lies, from the guide atoms (Å): {origin ex ey ez}. ez is
# up (the protein's smallest axis), ex the stage's direction (its largest);
# the start line is under the protein's centre, 10 Å below its lowest atom.
proc ::racetrack::stage::placement {xyzs} {
    variable SCALE
    variable GRID
    lassign [Axes $xyzs] c axes
    lassign $axes ex ey ez
    set low 1e300
    foreach p $xyzs { set low [expr {min($low, [::racetrack::fp::vec::dot [::racetrack::fp::vec::sub $p $c] $ez])}] }
    set origin [::racetrack::fp::vec::addscaled $c $ez [expr {$low - 10.0}]]
    set origin [::racetrack::fp::vec::addscaled $origin $ex [expr {-$GRID / $SCALE}]]
    list $origin $ex $ey $ez
}

# A point (Å) in the stage's frame: {u v w} m.
proc ::racetrack::stage::plane {placement xyz} {
    variable SCALE
    lassign $placement origin ex ey ez
    set d [::racetrack::fp::vec::sub $xyz $origin]
    lmap e [list $ex $ey $ez] { expr {[::racetrack::fp::vec::dot $d $e] * $SCALE} }
}

# A point of the stage's frame (m) in VMD's space (Å).
proc ::racetrack::stage::to_world {placement uvw} {
    variable SCALE
    lassign $placement origin ex ey ez
    lassign $uvw u v w
    set p $origin
    foreach e [list $ex $ey $ez] k [list $u $v $w] { set p [::racetrack::fp::vec::addscaled $p $e [expr {$k / $SCALE}]] }
    return $p
}

# --- the layout ---------------------------------------------------------------------------------

proc ::racetrack::stage::Angle {a b c} {
    set u [::racetrack::fp::vec::sub $a $b]
    set v [::racetrack::fp::vec::sub $c $b]
    set l [expr {[::racetrack::fp::vec::len $u] * [::racetrack::fp::vec::len $v]}]
    if {$l == 0} { return [expr {acos(-1)}] }
    expr {acos(max(-1.0, min(1.0, [::racetrack::fp::vec::dot $u $v] / $l)))}
}

proc ::racetrack::stage::Xyzd {r} {
    lassign [dict get $r xyz] x y z
    dict create x $x y $y z $z
}

# Each residue's turn (radians, + left), before mirroring. straight: the
# indices that do not turn (the ends, residues beside a gap).
proc ::racetrack::stage::Turns {residues straight} {
    variable TURN_MAX
    set n [llength $residues]
    set turns [lrepeat $n 0.0]
    set sign 1.0
    for {set r 1} {$r < $n - 1} {incr r} {
        if {$r + 2 < $n} {
            set q [lmap p [lrange $residues [expr {$r - 1}] [expr {$r + 2}]] { Xyzd $p }]
            set dih [::racetrack::fp::chain::Dihedral {*}$q]
            if {$dih > 0} { set sign 1.0 } elseif {$dih < 0} { set sign -1.0 }
        }
        if {$r in $straight} { continue }
        if {[dict get [lindex $residues $r] ss] ne "LOOP"} { continue }
        set bend [expr {acos(-1) - [Angle {*}[lmap p [lrange $residues [expr {$r - 1}] [expr {$r + 1}]] {dict get $p xyz}]]}]
        lset turns $r [expr {$sign * min($bend / 2.0, $TURN_MAX)}]
    }
    return $turns
}

# The helix runs, not across a gap: {first count} each.
proc ::racetrack::stage::HelixRuns {residues gaps} {
    set runs {}
    set first -1
    set i 0
    foreach r [concat $residues [list {ss END}]] {
        set h [expr {[dict get $r ss] eq "HELIX"}]
        if {!$h && $first >= 0} { lappend runs [list $first [expr {$i - $first}]]; set first -1 }
        if {$h && $first < 0} { set first $i }
        if {$h && $i in $gaps} { lappend runs [list $first [expr {$i - $first + 1}]]; set first -1 }
        incr i
    }
    return $runs
}

# --- burial, gaps -------------------------------------------------------------------------------

# Each residue's burial: the α carbons within 10 Å of its own.
proc ::racetrack::stage::burial {residues} {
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

# The residues r after which the chain breaks: α carbons more than 4.2 Å apart.
proc ::racetrack::stage::gap_after {residues} {
    variable GAP_DIST
    set out {}
    for {set r 0} {$r < [llength $residues] - 1} {incr r} {
        if {[::racetrack::fp::vec::dist [dict get [lindex $residues $r] xyz] [dict get [lindex $residues $r+1] xyz]] > $GAP_DIST} { lappend out $r }
    }
    return $out
}

# How many residues are missing after r: the jump in numbers when they go
# up by more than one, else from the distance (3.8 Å a residue).
proc ::racetrack::stage::Missing {residues r} {
    set a [lindex $residues $r]; set b [lindex $residues $r+1]
    set jump [expr {[dict get $b num] - [dict get $a num]}]
    if {$jump > 1} { return [expr {$jump - 1}] }
    set d [::racetrack::fp::vec::dist [dict get $a xyz] [dict get $b xyz]]
    expr {max(0, int(round($d / 3.8)) - 1)}
}

# The nearest-rank percentile p (0..1) of numbers.
proc ::racetrack::stage::Percentile {values p} {
    set v [lsort -real $values]
    lindex $v [expr {max(0, int(ceil($p * [llength $v])) - 1)}]
}

# Each residue's height (m): buried low, exposed high, smoothed over 3.
proc ::racetrack::stage::ResidueHeights {residues} {
    variable BUMP
    set b [burial $residues]
    set p10 [Percentile $b 0.1]; set p90 [Percentile $b 0.9]
    set n [llength $b]
    if {$p90 == $p10} { return [lrepeat $n 0.0] }
    set raw [lmap x $b { expr {max(-$BUMP, min($BUMP, $BUMP - 2 * $BUMP * ($x - $p10) / double($p90 - $p10)))} }]
    set out {}
    for {set r 0} {$r < $n} {incr r} {
        set q [lrange $raw [expr {max(0, $r - 1)}] [expr {min($n - 1, $r + 1)}]]
        lappend out [expr {[tcl::mathop::+ {*}$q] / double([llength $q])}]
    }
    return $out
}

# --- the layout ---------------------------------------------------------------------------------

# The road laid out from the residues (dicts {name num ins xyz ss b}).
proc ::racetrack::stage::layout {residues} {
    variable STEP
    variable GRID
    variable RUNOFF
    variable BASE_MAX
    variable WEAVE_A
    variable WEAVE_L
    variable DENSE
    variable BREAK0
    variable BREAK_PER
    variable BREAK_MAX
    variable RAMP
    variable RAMP_DEG
    variable SLOPE
    set n [llength $residues]
    set PI [expr {acos(-1)}]
    set gapat [gap_after $residues]

    # the turns, mirrored to keep the stage's heading within ±45°
    set straight [list 0 [expr {$n - 1}]]
    foreach r $gapat { lappend straight $r [expr {$r + 1}] }
    set turns [Turns $residues $straight]
    set hstart {}
    set h 0.0
    set mirrored {}
    for {set r 0} {$r < $n} {incr r} {
        set t [lindex $turns $r]
        if {abs($h + $t) > $BASE_MAX + 1e-12} { set t [expr {-$t}]; lappend mirrored $r; lset turns $r $t }
        lappend hstart $h
        set h [expr {$h + $t}]
    }
    set hend $h

    # the segments of the base line: {kind T0 length residue heading0 turn}
    set segs [list [list grid 0.0 $GRID -1 0.0 0.0]]
    set T $GRID
    set rT0 {}
    set gapsegs {}
    for {set r 0} {$r < $n} {incr r} {
        lappend rT0 $T
        lappend segs [list road $T $STEP $r [lindex $hstart $r] [lindex $turns $r]]
        set T [expr {$T + $STEP}]
        if {$r in $gapat} {
            set miss [Missing $residues $r]
            set L [expr {min($BREAK_MAX, $BREAK0 + $BREAK_PER * $miss)}]
            set hh [expr {[lindex $hstart $r] + [lindex $turns $r]}]
            lappend gapsegs [list $r $miss $T [expr {$T + $RAMP}] [expr {$T + $RAMP + $L}] $L]
            lappend segs [list ramp $T $RAMP -1 $hh 0.0] [list break [expr {$T + $RAMP}] $L -1 $hh 0.0]
            set T [expr {$T + $RAMP + $L}]
        }
    }
    set roadend $T
    lappend segs [list runoff $T $RUNOFF -1 $hend 0.0]
    set Ttot [expr {$T + $RUNOFF}]

    # the weave of each helix run: {T0 T1 lambda a}
    set weaves {}
    foreach run [HelixRuns $residues $gapat] {
        lassign $run first count
        set L [expr {$STEP * $count}]
        set nw [expr {max(1, round($L / $WEAVE_L))}]
        set lambda [expr {$L / $nw}]
        set T0 [lindex $rT0 $first]
        lappend weaves [list $T0 [expr {$T0 + $L}] $lambda [expr {min($WEAVE_A, $lambda ** 2 / (4 * $PI ** 2 * 15.0))}]]
    }

    # the road built at every DENSE m of the base line, then measured
    set m [expr {int(round($Ttot / $DENSE))}]
    set bx 0.0; set by 0.0
    set Px {}; set Py {}; set Bh {}; set Seg {}
    set si 0
    set wi 0
    for {set k 0} {$k <= $m} {incr k} {
        set T [expr {$k * $DENSE}]
        while {$si < [llength $segs] - 1 && $T >= [lindex $segs $si+1 1] - 1e-9} { incr si }
        set bth [SegHeading [lindex $segs $si] $T]
        if {$k > 0} {
            set mid [SegHeading [lindex $segs $si] [expr {$T - $DENSE / 2}]]
            set bx [expr {$bx + $DENSE * cos($mid)}]
            set by [expr {$by + $DENSE * sin($mid)}]
        }
        # (the weaves run in order along the base line: one pointer)
        set w 0.0
        while {$wi < [llength $weaves] && $T > [lindex $weaves $wi 1]} { incr wi }
        if {$wi < [llength $weaves]} {
            lassign [lindex $weaves $wi] T0 T1 lambda a
            if {$T >= $T0} { set w [expr {$a * (1 - cos(2 * $PI * ($T - $T0) / $lambda))}] }
        }
        lappend Px [expr {$bx - sin($bth) * $w}]
        lappend Py [expr {$by + cos($bth) * $w}]
        lappend Bh $bth
        lappend Seg $si
    }
    set cum {0.0}
    for {set k 1} {$k <= $m} {incr k} {
        lappend cum [expr {[lindex $cum end] + hypot([lindex $Px $k] - [lindex $Px $k-1], [lindex $Py $k] - [lindex $Py $k-1])}]
    }
    set finish [ArcAt $cum [expr {$roadend / $DENSE}]]
    set length [expr {$finish + $RUNOFF}]
    set rs [lmap T0 $rT0 { ArcAt $cum [expr {($T0 + $STEP / 2) / $DENSE}] }]
    set gaps [lmap g $gapsegs {
        lassign $g r miss T0 T1 T2 L
        dict create after $r missing $miss ramp [ArcAt $cum [expr {$T0 / $DENSE}]] \
            lip [ArcAt $cum [expr {$T1 / $DENSE}]] land [ArcAt $cum [expr {$T2 / $DENSE}]] len $L
    }]

    # one sample a metre of road
    set xs {}; set ys {}; set bths {}; set res {}; set kind {}
    set k 0
    set ns [expr {int(floor($length))}]
    for {set i 0} {$i <= $ns} {incr i} {
        while {$k < $m - 1 && [lindex $cum $k+1] < $i} { incr k }
        set c0 [lindex $cum $k]; set c1 [lindex $cum $k+1]
        set f 0.0
        if {$c1 > $c0} { set f [expr {($i - $c0) / ($c1 - $c0)}] }
        set f [expr {max(0.0, min(1.0, $f))}]
        lappend xs [expr {[lindex $Px $k] + $f * ([lindex $Px $k+1] - [lindex $Px $k])}]
        lappend ys [expr {[lindex $Py $k] + $f * ([lindex $Py $k+1] - [lindex $Py $k])}]
        lappend bths [expr {[lindex $Bh $k] + $f * ([lindex $Bh $k+1] - [lindex $Bh $k])}]
        set kk $k
        if {$f >= 1.0} { incr kk }
        set seg [lindex $segs [lindex $Seg $kk]]
        lappend kind [lindex $seg 0]
        lappend res [lindex $seg 3]
    }
    lassign [Headings $xs $ys] ths ks

    # heights: the residues' between their centres, slopes kept within 12%,
    # then the ramps and breaks
    set H [ResidueHeights $residues]
    set hs {}
    set r 0
    foreach i [lsearch -all [lrepeat [llength $xs] 0] 0] {
        while {$r < $n - 1 && [lindex $rs $r+1] <= $i} { incr r }
        if {$i <= [lindex $rs 0]} {
            lappend hs [lindex $H 0]
        } elseif {$r >= $n - 1} {
            lappend hs [lindex $H end]
        } else {
            set a [lindex $rs $r]; set b [lindex $rs $r+1]
            lappend hs [expr {[lindex $H $r] + ($i - $a) / ($b - $a) * ([lindex $H $r+1] - [lindex $H $r])}]
        }
    }
    set last [expr {[llength $hs] - 1}]
    for {set i 1} {$i <= $last} {incr i} {
        set p [lindex $hs $i-1]
        lset hs $i [expr {max($p - $SLOPE, min($p + $SLOPE, [lindex $hs $i]))}]
    }
    for {set i [expr {$last - 1}]} {$i >= 0} {incr i -1} {
        set p [lindex $hs $i+1]
        lset hs $i [expr {max($p - $SLOPE, min($p + $SLOPE, [lindex $hs $i]))}]
    }
    set tn [expr {tan($RAMP_DEG * $PI / 180)}]
    set base $hs
    foreach g $gaps {
        set h0 [Interp $base [dict get $g ramp]]
        set h1 [expr {$h0 + $tn * [dict get $g lip] - $tn * [dict get $g ramp]}]
        set h2 [Interp $base [dict get $g land]]
        for {set i [expr {int(ceil([dict get $g ramp]))}]} {$i <= $last && $i < [dict get $g land]} {incr i} {
            if {$i < [dict get $g lip]} {
                lset hs $i [expr {$h0 + $tn * ($i - [dict get $g ramp])}]
            } else {
                lset hs $i [expr {$h1 + ($i - [dict get $g lip]) / [dict get $g len] * ($h2 - $h1)}]
            }
        }
    }

    dict create length $length xs $xs ys $ys hs $hs ths $ths ks $ks bths $bths res $res kind $kind rs $rs \
        start [expr {double($GRID)}] finish $finish gaps $gaps turns $turns \
        notes [dict create mirrored [llength $mirrored] mirrored_at $mirrored]
}

# The stage's heading at T m of the base line, in its segment.
proc ::racetrack::stage::SegHeading {seg T} {
    lassign $seg kind T0 len r h0 turn
    if {$kind ne "road"} { return $h0 }
    expr {$h0 + $turn * max(0.0, min(1.0, ($T - $T0) / $len))}
}

# A list of values a metre apart, at s.
proc ::racetrack::stage::Interp {values s} {
    set last [expr {[llength $values] - 1}]
    set s [expr {max(0.0, min(double($last), double($s)))}]
    set i [expr {min($last, int(floor($s)))}]
    set j [expr {min($last, $i + 1)}]
    expr {[lindex $values $i] + ($s - $i) * ([lindex $values $j] - [lindex $values $i])}
}

# The road's height at s (without sway).
proc ::racetrack::stage::height {stage s} { Interp [dict get $stage hs] $s }

# The arc length at a fractional index of the dense points.
proc ::racetrack::stage::ArcAt {cum x} {
    set k [expr {int(floor($x))}]
    if {$k >= [llength $cum] - 1} { return [lindex $cum end] }
    set f [expr {$x - $k}]
    expr {[lindex $cum $k] + $f * ([lindex $cum $k+1] - [lindex $cum $k])}
}

# Headings and signed curvatures from points a metre apart.
proc ::racetrack::stage::Headings {xs ys} {
    set n [llength $xs]
    set ths {}
    for {set i 0} {$i < $n} {incr i} {
        set a [expr {max(0, $i - 1)}]; set b [expr {min($n - 1, $i + 1)}]
        lappend ths [expr {atan2([lindex $ys $b] - [lindex $ys $a], [lindex $xs $b] - [lindex $xs $a])}]
    }
    set ks {}
    for {set i 0} {$i < $n} {incr i} {
        set a [expr {max(0, $i - 1)}]; set b [expr {min($n - 1, $i + 1)}]
        if {$b == $a} { lappend ks 0.0; continue }
        set d [expr {[lindex $ths $b] - [lindex $ths $a]}]
        set d [expr {atan2(sin($d), cos($d))}]
        lappend ks [expr {$d / ($b - $a)}]
    }
    list $ths $ks
}

# --- lookup -------------------------------------------------------------------------------------

# The sample index nearest s.
proc ::racetrack::stage::Sample {stage s} {
    set last [expr {[llength [dict get $stage xs]] - 1}]
    expr {max(0, min($last, int(round($s))))}
}

# The road at s m: {x y th k kind res}, interpolated; s clamped to the stage.
proc ::racetrack::stage::at {stage s} {
    set last [expr {[llength [dict get $stage xs]] - 1}]
    set s [expr {max(0.0, min(double($last), double($s)))}]
    set i [expr {min($last, int(floor($s)))}]
    set j [expr {min($last, $i + 1)}]
    set f [expr {$s - $i}]
    set out [dict create]
    foreach key {xs ys ks} name {x y k} {
        set a [lindex [dict get $stage $key] $i]; set b [lindex [dict get $stage $key] $j]
        dict set out $name [expr {$a + $f * ($b - $a)}]
    }
    set a [lindex [dict get $stage ths] $i]; set b [lindex [dict get $stage ths] $j]
    set d [expr {atan2(sin($b - $a), cos($b - $a))}]
    dict set out th [expr {$a + $f * $d}]
    dict set out kind [lindex [dict get $stage kind] $i]
    dict set out res [lindex [dict get $stage res] $i]
    return $out
}

package provide racetrack::stage 0.1.0
