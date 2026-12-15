# FoldPark for VMD. Ported from three.js 0.187 (https://threejs.org): MIT
# License, Copyright (c) 2010-2026 three.js authors (LICENSE-three.js).
#
# racetrack::fp::vec — vectors {x y z} and quaternions {x y z w} (three.js's
# order), ported from three.js 0.187 (math/Vector3.js, Quaternion.js,
# Matrix4.makeBasis, MathUtils.js) operation for operation, so that the
# track comes out as the website's to the last bits that matter.

package require Tcl 8.6-

namespace eval ::racetrack::fp::vec { namespace export {[a-z]*} }

proc ::racetrack::fp::vec::add {a b} {
    lassign $a ax ay az; lassign $b bx by bz
    list [expr {$ax + $bx}] [expr {$ay + $by}] [expr {$az + $bz}]
}

proc ::racetrack::fp::vec::sub {a b} {
    lassign $a ax ay az; lassign $b bx by bz
    list [expr {$ax - $bx}] [expr {$ay - $by}] [expr {$az - $bz}]
}

proc ::racetrack::fp::vec::mul {a s} {
    lassign $a ax ay az
    list [expr {$ax * $s}] [expr {$ay * $s}] [expr {$az * $s}]
}

# a + b·s (three's addScaledVector).
proc ::racetrack::fp::vec::addscaled {a b s} {
    lassign $a ax ay az; lassign $b bx by bz
    list [expr {$ax + $bx * $s}] [expr {$ay + $by * $s}] [expr {$az + $bz * $s}]
}

proc ::racetrack::fp::vec::dot {a b} {
    lassign $a ax ay az; lassign $b bx by bz
    expr {$ax * $bx + $ay * $by + $az * $bz}
}

proc ::racetrack::fp::vec::cross {a b} {
    lassign $a ax ay az; lassign $b bx by bz
    list [expr {$ay * $bz - $az * $by}] [expr {$az * $bx - $ax * $bz}] [expr {$ax * $by - $ay * $bx}]
}

proc ::racetrack::fp::vec::len {a} {
    lassign $a x y z
    expr {sqrt($x * $x + $y * $y + $z * $z)}
}

# three's normalize: multiplied by 1/length; a zero vector stays zero.
proc ::racetrack::fp::vec::norm {a} {
    lassign $a x y z
    set l [expr {sqrt($x * $x + $y * $y + $z * $z)}]
    if {$l == 0} { set l 1.0 }
    set s [expr {1.0 / $l}]
    list [expr {$x * $s}] [expr {$y * $s}] [expr {$z * $s}]
}

# a + (b − a)·t (three's lerpVectors).
proc ::racetrack::fp::vec::lerp {a b t} {
    lassign $a ax ay az; lassign $b bx by bz
    list [expr {$ax + ($bx - $ax) * $t}] [expr {$ay + ($by - $ay) * $t}] [expr {$az + ($bz - $az) * $t}]
}

proc ::racetrack::fp::vec::dist2 {a b} {
    lassign $a ax ay az; lassign $b bx by bz
    set dx [expr {$ax - $bx}]; set dy [expr {$ay - $by}]; set dz [expr {$az - $bz}]
    expr {$dx * $dx + $dy * $dy + $dz * $dz}
}

proc ::racetrack::fp::vec::dist {a b} { expr {sqrt([dist2 $a $b])} }

# three's clampLength: the vector scaled so that its length is within [lo, hi].
proc ::racetrack::fp::vec::clamplen {a lo hi} {
    set l [len $a]
    set d $l
    if {$d == 0} { set d 1.0 }
    set s [expr {1.0 / $d}]
    mul [mul $a $s] [clamp $l $lo $hi]
}

# three's applyAxisAngle: v rotated by angle about the unit vector axis.
proc ::racetrack::fp::vec::axis_angle {v axis angle} {
    q_rotate [q_axis $axis $angle] $v
}

proc ::racetrack::fp::vec::clamp {x lo hi} { expr {max($lo, min($hi, $x))} }

# three's MathUtils.lerp: (1 − t)·x + t·y.
proc ::racetrack::fp::vec::flerp {x y t} { expr {(1 - $t) * $x + $t * $y} }

proc ::racetrack::fp::vec::smoothstep {x lo hi} {
    if {$x <= $lo} { return 0 }
    if {$x >= $hi} { return 1 }
    set x [expr {($x - $lo) / double($hi - $lo)}]
    expr {$x * $x * (3 - 2 * $x)}
}

proc ::racetrack::fp::vec::damp {x y lambda dt} { flerp $x $y [expr {1 - exp(-$lambda * $dt)}] }

proc ::racetrack::fp::vec::wrappi {a} { expr {atan2(sin($a), cos($a))} }

# three's euclideanModulo, with JavaScript's % (the dividend's sign: fmod).
proc ::racetrack::fp::vec::emod {n m} { expr {fmod(fmod($n, $m) + $m, $m)} }

# JavaScript's Math.round: halves go up, also below zero (Tcl's round does not).
proc ::racetrack::fp::vec::jsround {x} { expr {floor($x + 0.5)} }

# --- quaternions ---------------------------------------------------------------------

proc ::racetrack::fp::vec::q_axis {axis angle} {
    lassign $axis ax ay az
    set h [expr {$angle / 2.0}]
    set s [expr {sin($h)}]
    list [expr {$ax * $s}] [expr {$ay * $s}] [expr {$az * $s}] [expr {cos($h)}]
}

proc ::racetrack::fp::vec::q_axis_x {angle} { q_axis {1 0 0} $angle }

# three's makeBasis(x, y, z) then setFromRotationMatrix.
proc ::racetrack::fp::vec::q_from_basis {x y z} {
    lassign $x m11 m21 m31
    lassign $y m12 m22 m32
    lassign $z m13 m23 m33
    set trace [expr {$m11 + $m22 + $m33}]
    if {$trace > 0} {
        set s [expr {0.5 / sqrt($trace + 1.0)}]
        return [list [expr {($m32 - $m23) * $s}] [expr {($m13 - $m31) * $s}] [expr {($m21 - $m12) * $s}] [expr {0.25 / $s}]]
    } elseif {$m11 > $m22 && $m11 > $m33} {
        set s [expr {2.0 * sqrt(1.0 + $m11 - $m22 - $m33)}]
        return [list [expr {0.25 * $s}] [expr {($m12 + $m21) / $s}] [expr {($m13 + $m31) / $s}] [expr {($m32 - $m23) / $s}]]
    } elseif {$m22 > $m33} {
        set s [expr {2.0 * sqrt(1.0 + $m22 - $m11 - $m33)}]
        return [list [expr {($m12 + $m21) / $s}] [expr {0.25 * $s}] [expr {($m23 + $m32) / $s}] [expr {($m13 - $m31) / $s}]]
    }
    set s [expr {2.0 * sqrt(1.0 + $m33 - $m11 - $m22)}]
    list [expr {($m13 + $m31) / $s}] [expr {($m23 + $m32) / $s}] [expr {0.25 * $s}] [expr {($m21 - $m12) / $s}]
}

proc ::racetrack::fp::vec::q_mul {a b} {
    lassign $a ax ay az aw; lassign $b bx by bz bw
    list [expr {$ax * $bw + $aw * $bx + $ay * $bz - $az * $by}] \
         [expr {$ay * $bw + $aw * $by + $az * $bx - $ax * $bz}] \
         [expr {$az * $bw + $aw * $bz + $ax * $by - $ay * $bx}] \
         [expr {$aw * $bw - $ax * $bx - $ay * $by - $az * $bz}]
}

# three's applyQuaternion.
proc ::racetrack::fp::vec::q_rotate {q v} {
    lassign $v vx vy vz; lassign $q qx qy qz qw
    set tx [expr {2 * ($qy * $vz - $qz * $vy)}]
    set ty [expr {2 * ($qz * $vx - $qx * $vz)}]
    set tz [expr {2 * ($qx * $vy - $qy * $vx)}]
    list [expr {$vx + $qw * $tx + $qy * $tz - $qz * $ty}] \
         [expr {$vy + $qw * $ty + $qz * $tx - $qx * $tz}] \
         [expr {$vz + $qw * $tz + $qx * $ty - $qy * $tx}]
}

proc ::racetrack::fp::vec::q_dot {a b} {
    lassign $a ax ay az aw; lassign $b bx by bz bw
    expr {$ax * $bx + $ay * $by + $az * $bz + $aw * $bw}
}

proc ::racetrack::fp::vec::q_norm {q} {
    lassign $q x y z w
    set l [expr {sqrt($x * $x + $y * $y + $z * $z + $w * $w)}]
    if {$l == 0} { return {0.0 0.0 0.0 1.0} }
    set l [expr {1.0 / $l}]
    list [expr {$x * $l}] [expr {$y * $l}] [expr {$z * $l}] [expr {$w * $l}]
}

# three's Quaternion.slerp (0.187: nlerp above a dot of 0.9995).
proc ::racetrack::fp::vec::q_slerp {a b t} {
    lassign $a ax ay az aw; lassign $b x y z w
    set dot [expr {$ax * $x + $ay * $y + $az * $z + $aw * $w}]
    if {$dot < 0} {
        set x [expr {-$x}]; set y [expr {-$y}]; set z [expr {-$z}]; set w [expr {-$w}]
        set dot [expr {-$dot}]
    }
    set s [expr {1 - $t}]
    if {$dot < 0.9995} {
        set theta [expr {acos($dot)}]
        set sin [expr {sin($theta)}]
        set s [expr {sin($s * $theta) / $sin}]
        set t [expr {sin($t * $theta) / $sin}]
        return [list [expr {$ax * $s + $x * $t}] [expr {$ay * $s + $y * $t}] [expr {$az * $s + $z * $t}] [expr {$aw * $s + $w * $t}]]
    }
    q_norm [list [expr {$ax * $s + $x * $t}] [expr {$ay * $s + $y * $t}] [expr {$az * $s + $z * $t}] [expr {$aw * $s + $w * $t}]]
}

# The rotation's axes: x (right), y (up), z (back).
proc ::racetrack::fp::vec::q_basis {q} {
    list [q_rotate $q {1 0 0}] [q_rotate $q {0 1 0}] [q_rotate $q {0 0 1}]
}

package provide racetrack::fp::vec 0.1.0
