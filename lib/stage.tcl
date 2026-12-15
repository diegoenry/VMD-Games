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
# -1, grid|road|runoff); rs, each residue's centre s; start, finish; gaps;
# notes {mirrored N mirrored_at {r …}}.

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

# The helix runs: {first count} each.
proc ::racetrack::stage::HelixRuns {residues} {
    set runs {}
    set first -1
    set i 0
    foreach r [concat $residues [list {ss END}]] {
        set h [expr {[dict get $r ss] eq "HELIX"}]
        if {$h && $first < 0} { set first $i }
        if {!$h && $first >= 0} { lappend runs [list $first [expr {$i - $first}]]; set first -1 }
        incr i
    }
    return $runs
}

# The road laid out from the residues (dicts {name num ins xyz ss b}).
proc ::racetrack::stage::layout {residues} {
    variable STEP
    variable GRID
    variable RUNOFF
    variable BASE_MAX
    variable WEAVE_A
    variable WEAVE_L
    variable DENSE
    set n [llength $residues]
    set PI [expr {acos(-1)}]

    # the turns, mirrored to keep the stage's heading within ±45°
    set turns [Turns $residues [list 0 [expr {$n - 1}]]]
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

    # the weave of each helix run: {T0 T1 lambda a}
    set weaves {}
    foreach run [HelixRuns $residues] {
        lassign $run first count
        set L [expr {$STEP * $count}]
        set nw [expr {max(1, round($L / $WEAVE_L))}]
        set lambda [expr {$L / $nw}]
        lappend weaves [list [expr {$GRID + $STEP * $first}] [expr {$GRID + $STEP * ($first + $count)}] $lambda \
            [expr {min($WEAVE_A, $lambda ** 2 / (4 * $PI ** 2 * 15.0))}]]
    }

    # the road built at every DENSE m of the base line (T), then measured
    set roadend [expr {$GRID + $STEP * $n}]
    set Ttot [expr {$roadend + $RUNOFF}]
    set m [expr {int(round($Ttot / $DENSE))}]
    set bx 0.0; set by 0.0
    set Px {}; set Py {}; set Bh {}
    set wi 0
    for {set k 0} {$k <= $m} {incr k} {
        set T [expr {$k * $DENSE}]
        set bth [BaseHeading $T $hstart $turns $hend]
        if {$k > 0} {
            set mid [BaseHeading [expr {$T - $DENSE / 2}] $hstart $turns $hend]
            set bx [expr {$bx + $DENSE * cos($mid)}]
            set by [expr {$by + $DENSE * sin($mid)}]
        }
        set w 0.0
        foreach wv $weaves {
            lassign $wv T0 T1 lambda a
            if {$T >= $T0 && $T <= $T1} { set w [expr {$a * (1 - cos(2 * $PI * ($T - $T0) / $lambda))}] }
        }
        lappend Px [expr {$bx - sin($bth) * $w}]
        lappend Py [expr {$by + cos($bth) * $w}]
        lappend Bh $bth
    }
    # arc length along the built road
    set cum {0.0}
    for {set k 1} {$k <= $m} {incr k} {
        lappend cum [expr {[lindex $cum end] + hypot([lindex $Px $k] - [lindex $Px $k-1], [lindex $Py $k] - [lindex $Py $k-1])}]
    }
    set finish [ArcAt $cum [expr {$roadend / $DENSE}]]
    set length [expr {$finish + $RUNOFF}]
    set rs {}
    for {set r 0} {$r < $n} {incr r} { lappend rs [ArcAt $cum [expr {($GRID + $STEP * $r + $STEP / 2) / $DENSE}]] }

    # one sample a metre of road
    set xs {}; set ys {}; set bths {}; set res {}; set kind {}
    set k 0
    set ns [expr {int(floor($length))}]
    for {set i 0} {$i <= $ns} {incr i} {
        while {$k < $m - 1 && [lindex $cum $k+1] < $i} { incr k }
        set c0 [lindex $cum $k]; set c1 [lindex $cum $k+1]
        set f [expr {$c1 > $c0 ? ($i - $c0) / ($c1 - $c0) : 0.0}]
        set f [expr {max(0.0, min(1.0, $f))}]
        lappend xs [expr {[lindex $Px $k] + $f * ([lindex $Px $k+1] - [lindex $Px $k])}]
        lappend ys [expr {[lindex $Py $k] + $f * ([lindex $Py $k+1] - [lindex $Py $k])}]
        set T [expr {($k + $f) * $DENSE}]
        lappend bths [BaseHeading $T $hstart $turns $hend]
        if {$T < $GRID - 1e-9} {
            lappend res -1; lappend kind grid
        } elseif {$T >= $roadend - 1e-9 || $i > $finish} {
            lappend res -1; lappend kind runoff
        } else {
            lappend res [expr {min($n - 1, int(floor(($T - $GRID) / $STEP)))}]; lappend kind road
        }
    }
    lassign [Headings $xs $ys] ths ks
    dict create length $length xs $xs ys $ys ths $ths ks $ks bths $bths res $res kind $kind rs $rs \
        start [expr {double($GRID)}] finish $finish gaps {} turns $turns \
        notes [dict create mirrored [llength $mirrored] mirrored_at $mirrored]
}

# The stage's heading at T m of the base line.
proc ::racetrack::stage::BaseHeading {T hstart turns hend} {
    variable GRID
    variable STEP
    if {$T < $GRID} { return 0.0 }
    set r [expr {int(floor(($T - $GRID) / $STEP))}]
    if {$r >= [llength $turns]} { return $hend }
    set f [expr {($T - $GRID - $STEP * $r) / $STEP}]
    expr {[lindex $hstart $r] + [lindex $turns $r] * $f}
}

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
