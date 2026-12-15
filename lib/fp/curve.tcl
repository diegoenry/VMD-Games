# FoldPark for VMD. Ported from three.js 0.187 (https://threejs.org): MIT
# License, Copyright (c) 2010-2026 three.js authors (LICENSE-three.js).
#
# racetrack::fp::curve — three.js 0.187's curves, as the website uses them:
# CatmullRomCurve3 (centripetal) and CubicBezierCurve3, with Curve's
# arc-length table, u → t mapping, equally spaced points and tangents
# (extras/core/Curve.js, extras/curves/*.js, extras/core/Interpolations.js),
# operation for operation. A curve is a dict:
#   {kind catmull|bezier points {{x y z} …} closed 0|1 divisions N lengths {…}}
# its arc-length table made when the curve is (three makes it on first use).

package require Tcl 8.6-
package require racetrack::fp::vec 0.1

namespace eval ::racetrack::fp::curve {}

# A centripetal Catmull–Rom curve through points (three's tension 0.5 is
# unused by the centripetal kind).
proc ::racetrack::fp::curve::catmull {points closed {divisions 200} {progress ""}} {
    set P [lmap p $points { lmap x $p {expr {double($x)}} }]
    set c [dict create kind catmull points $P closed [expr {$closed ? 1 : 0}] divisions $divisions]
    dict set c lengths [Lengths $c $progress]
    return $c
}

proc ::racetrack::fp::curve::bezier {p0 p1 p2 p3 {divisions 200}} {
    set P [lmap p [list $p0 $p1 $p2 $p3] { lmap x $p {expr {double($x)}} }]
    set c [dict create kind bezier points $P closed 0 divisions $divisions]
    dict set c lengths [Lengths $c]
    return $c
}

# three's Curve.getLengths: the cumulative chord lengths at divisions + 1 places.
proc ::racetrack::fp::curve::Lengths {c {progress ""}} {
    set n [dict get $c divisions]
    set last [point $c 0.0]
    lassign $last lx ly lz
    set sum 0.0
    set cache [list 0]
    for {set p 1} {$p <= $n} {incr p} {
        lassign [point $c [expr {double($p) / $n}]] x y z
        set dx [expr {$x - $lx}]; set dy [expr {$y - $ly}]; set dz [expr {$z - $lz}]
        set sum [expr {$sum + sqrt($dx * $dx + $dy * $dy + $dz * $dz)}]
        lappend cache $sum
        set lx $x; set ly $y; set lz $z
        if {$progress ne "" && $p % 256 == 0} { {*}$progress $p $n }
    }
    return $cache
}

proc ::racetrack::fp::curve::length {c} { lindex [dict get $c lengths] end }

# The point at parameter t in [0, 1] (three's getPoint).
proc ::racetrack::fp::curve::point {c t} {
    set P [dict get $c points]
    if {[dict get $c kind] eq "bezier"} {
        lassign $P p0 p1 p2 p3
        set k [expr {1 - $t}]
        set out {}
        foreach a $p0 b $p1 d $p2 e $p3 {
            lappend out [expr {$k * $k * $k * $a + 3 * $k * $k * $t * $b + 3 * (1 - $t) * $t * $t * $d + $t * $t * $t * $e}]
        }
        return $out
    }
    set l [llength $P]
    set closed [dict get $c closed]
    if {$closed} { set span $l } else { set span [expr {$l - 1}] }
    set p [expr {$span * $t}]
    set intPoint [expr {entier(floor($p))}]
    set weight [expr {$p - $intPoint}]
    if {$closed} {
        if {$intPoint <= 0} {
            incr intPoint [expr {(entier(floor(abs($intPoint) / double($l))) + 1) * $l}]
        }
    } elseif {$weight == 0 && $intPoint == $l - 1} {
        set intPoint [expr {$l - 2}]
        set weight 1.0
    }
    if {$closed || $intPoint > 0} {
        set p0 [lindex $P [expr {($intPoint - 1) % $l}]]
    } else {
        lassign [lindex $P 0] ax ay az
        lassign [lindex $P 1] bx by bz
        set p0 [list [expr {$ax - $bx + $ax}] [expr {$ay - $by + $ay}] [expr {$az - $bz + $az}]]
    }
    set p1 [lindex $P [expr {$intPoint % $l}]]
    set p2 [lindex $P [expr {($intPoint + 1) % $l}]]
    if {$closed || $intPoint + 2 < $l} {
        set p3 [lindex $P [expr {($intPoint + 2) % $l}]]
    } else {
        lassign [lindex $P end] ax ay az
        lassign [lindex $P end-1] bx by bz
        set p3 [list [expr {$ax - $bx + $ax}] [expr {$ay - $by + $ay}] [expr {$az - $bz + $az}]]
    }
    set dt0 [expr {pow([::racetrack::fp::vec::dist2 $p0 $p1], 0.25)}]
    set dt1 [expr {pow([::racetrack::fp::vec::dist2 $p1 $p2], 0.25)}]
    set dt2 [expr {pow([::racetrack::fp::vec::dist2 $p2 $p3], 0.25)}]
    if {$dt1 < 1e-4} { set dt1 1.0 }
    if {$dt0 < 1e-4} { set dt0 $dt1 }
    if {$dt2 < 1e-4} { set dt2 $dt1 }
    set w2 [expr {$weight * $weight}]
    set w3 [expr {$w2 * $weight}]
    set out {}
    foreach x0 $p0 x1 $p1 x2 $p2 x3 $p3 {
        set t1 [expr {(($x1 - $x0) / $dt0 - ($x2 - $x0) / ($dt0 + $dt1) + ($x2 - $x1) / $dt1) * $dt1}]
        set t2 [expr {(($x2 - $x1) / $dt1 - ($x3 - $x1) / ($dt1 + $dt2) + ($x3 - $x2) / $dt2) * $dt1}]
        set c2 [expr {-3 * $x1 + 3 * $x2 - 2 * $t1 - $t2}]
        set c3 [expr {2 * $x1 - 2 * $x2 + $t1 + $t2}]
        lappend out [expr {$x1 + $t1 * $weight + $c2 * $w2 + $c3 * $w3}]
    }
    return $out
}

# three's getUtoTmapping: the parameter t at the share u of the arc length.
proc ::racetrack::fp::curve::u_to_t {c u} {
    set L [dict get $c lengths]
    set il [llength $L]
    set target [expr {$u * [lindex $L end]}]
    set low 0
    set high [expr {$il - 1}]
    while {$low <= $high} {
        set i [expr {$low + ($high - $low) / 2}]
        set comparison [expr {[lindex $L $i] - $target}]
        if {$comparison < 0} {
            set low [expr {$i + 1}]
        } elseif {$comparison > 0} {
            set high [expr {$i - 1}]
        } else {
            set high $i
            break
        }
    }
    set i $high
    set before [lindex $L $i]
    if {$before == $target} { return [expr {double($i) / ($il - 1)}] }
    set after [lindex $L [expr {$i + 1}]]
    expr {($i + ($target - $before) / ($after - $before)) / ($il - 1)}
}

proc ::racetrack::fp::curve::point_at {c u} { point $c [u_to_t $c $u] }

# n + 1 points equally spaced along the curve (three's getSpacedPoints).
proc ::racetrack::fp::curve::spaced {c n} {
    set out {}
    for {set d 0} {$d <= $n} {incr d} {
        lappend out [point_at $c [expr {double($d) / $n}]]
    }
    return $out
}

# three's Curve.getTangent: a central difference of 0.0001 in t, normalised.
proc ::racetrack::fp::curve::tangent {c t} {
    set t1 [expr {$t - 0.0001}]
    set t2 [expr {$t + 0.0001}]
    if {$t1 < 0} { set t1 0.0 }
    if {$t2 > 1} { set t2 1.0 }
    ::racetrack::fp::vec::norm [::racetrack::fp::vec::sub [point $c $t2] [point $c $t1]]
}

package provide racetrack::fp::curve 0.1.0
