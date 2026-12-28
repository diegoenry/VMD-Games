# FoldPark for VMD. Ported from three.js 0.187 (https://threejs.org): MIT
# License, Copyright (c) 2010-2026 three.js authors (LICENSE-three.js).
#
# foldpark::vec — vectors {x y z} and quaternions {x y z w} (three.js's
# order), ported from three.js 0.187 (math/Vector3.js, Quaternion.js,
# Matrix4.makeBasis, MathUtils.js) operation for operation, so that the
# track comes out as the website's to the last bits that matter.
# (A vector is taken apart with foreach {x y z} $v break, not lassign: VMD
# makes lassign a script procedure, some ten times slower, and these run for
# every sample of a track and every tick of a ride. A vector is never empty.)

package require Tcl 8.6-
package require vmdgames::vec 0.1

# (add sub mul addscaled dot cross len dist2 dist are everybody's, in shared/vec.tcl: the same
# arithmetic, and here under the same names)
namespace eval ::foldpark::vec {
    namespace import ::vmdgames::vec::*
    namespace export {[a-z]*}
}

# three's normalize: multiplied by 1/length; a zero vector stays zero.
proc ::foldpark::vec::norm {a} {
    foreach {x y z} $a break
    set l [expr {sqrt($x * $x + $y * $y + $z * $z)}]
    if {$l == 0} { set l 1.0 }
    set s [expr {1.0 / $l}]
    list [expr {$x * $s}] [expr {$y * $s}] [expr {$z * $s}]
}

# a + (b − a)·t (three's lerpVectors).
proc ::foldpark::vec::lerp {a b t} {
    foreach {ax ay az} $a break; foreach {bx by bz} $b break
    list [expr {$ax + ($bx - $ax) * $t}] [expr {$ay + ($by - $ay) * $t}] [expr {$az + ($bz - $az) * $t}]
}

# three's clampLength: the vector scaled so that its length is within [lo, hi].
proc ::foldpark::vec::clamplen {a lo hi} {
    set l [len $a]
    set d $l
    if {$d == 0} { set d 1.0 }
    set s [expr {1.0 / $d}]
    mul [mul $a $s] [clamp $l $lo $hi]
}

# three's applyAxisAngle: v rotated by angle about the unit vector axis.
proc ::foldpark::vec::axis_angle {v axis angle} {
    q_rotate [q_axis $axis $angle] $v
}

proc ::foldpark::vec::clamp {x lo hi} { expr {max($lo, min($hi, $x))} }

# three's MathUtils.lerp: (1 − t)·x + t·y.
proc ::foldpark::vec::flerp {x y t} { expr {(1 - $t) * $x + $t * $y} }

proc ::foldpark::vec::smoothstep {x lo hi} {
    if {$x <= $lo} { return 0 }
    if {$x >= $hi} { return 1 }
    set x [expr {($x - $lo) / double($hi - $lo)}]
    expr {$x * $x * (3 - 2 * $x)}
}

proc ::foldpark::vec::damp {x y lambda dt} { flerp $x $y [expr {1 - exp(-$lambda * $dt)}] }

proc ::foldpark::vec::wrappi {a} { expr {atan2(sin($a), cos($a))} }

# three's euclideanModulo, with JavaScript's % (the dividend's sign: fmod).
proc ::foldpark::vec::emod {n m} { expr {fmod(fmod($n, $m) + $m, $m)} }

# JavaScript's Math.round: halves go up, also below zero (Tcl's round does not).
proc ::foldpark::vec::jsround {x} { expr {floor($x + 0.5)} }

# --- quaternions ---------------------------------------------------------------------

proc ::foldpark::vec::q_axis {axis angle} {
    foreach {ax ay az} $axis break
    set h [expr {$angle / 2.0}]
    set s [expr {sin($h)}]
    list [expr {$ax * $s}] [expr {$ay * $s}] [expr {$az * $s}] [expr {cos($h)}]
}

proc ::foldpark::vec::q_axis_x {angle} { q_axis {1 0 0} $angle }

# three's makeBasis(x, y, z) then setFromRotationMatrix.
proc ::foldpark::vec::q_from_basis {x y z} {
    foreach {m11 m21 m31} $x break
    foreach {m12 m22 m32} $y break
    foreach {m13 m23 m33} $z break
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

proc ::foldpark::vec::q_mul {a b} {
    foreach {ax ay az aw} $a break; foreach {bx by bz bw} $b break
    list [expr {$ax * $bw + $aw * $bx + $ay * $bz - $az * $by}] \
         [expr {$ay * $bw + $aw * $by + $az * $bx - $ax * $bz}] \
         [expr {$az * $bw + $aw * $bz + $ax * $by - $ay * $bx}] \
         [expr {$aw * $bw - $ax * $bx - $ay * $by - $az * $bz}]
}

# three's applyQuaternion.
proc ::foldpark::vec::q_rotate {q v} {
    foreach {vx vy vz} $v break; foreach {qx qy qz qw} $q break
    set tx [expr {2 * ($qy * $vz - $qz * $vy)}]
    set ty [expr {2 * ($qz * $vx - $qx * $vz)}]
    set tz [expr {2 * ($qx * $vy - $qy * $vx)}]
    list [expr {$vx + $qw * $tx + $qy * $tz - $qz * $ty}] \
         [expr {$vy + $qw * $ty + $qz * $tx - $qx * $tz}] \
         [expr {$vz + $qw * $tz + $qx * $ty - $qy * $tx}]
}

proc ::foldpark::vec::q_dot {a b} {
    foreach {ax ay az aw} $a break; foreach {bx by bz bw} $b break
    expr {$ax * $bx + $ay * $by + $az * $bz + $aw * $bw}
}

proc ::foldpark::vec::q_norm {q} {
    foreach {x y z w} $q break
    set l [expr {sqrt($x * $x + $y * $y + $z * $z + $w * $w)}]
    if {$l == 0} { return {0.0 0.0 0.0 1.0} }
    set l [expr {1.0 / $l}]
    list [expr {$x * $l}] [expr {$y * $l}] [expr {$z * $l}] [expr {$w * $l}]
}

# three's Quaternion.slerp (0.187: nlerp above a dot of 0.9995).
proc ::foldpark::vec::q_slerp {a b t} {
    foreach {ax ay az aw} $a break; foreach {x y z w} $b break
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
proc ::foldpark::vec::q_basis {q} {
    list [q_rotate $q {1 0 0}] [q_rotate $q {0 1 0}] [q_rotate $q {0 0 1}]
}

package provide foldpark::vec 0.1.0
