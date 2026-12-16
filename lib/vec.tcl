# virusassembler::vec — points, directions and rigid moves in space (pure Tcl).
# A move is 12 numbers, row by row: r11 r12 r13 t1 r21 …

package require Tcl 8.6-

namespace eval ::virusassembler::vec {
    variable SAME {1.0 0.0 0.0 0.0 0.0 1.0 0.0 0.0 0.0 0.0 1.0 0.0}
}

proc ::virusassembler::vec::add {a b} {
    lassign $a x y z; lassign $b u v w
    list [expr {$x + $u}] [expr {$y + $v}] [expr {$z + $w}]
}
proc ::virusassembler::vec::sub {a b} {
    lassign $a x y z; lassign $b u v w
    list [expr {$x - $u}] [expr {$y - $v}] [expr {$z - $w}]
}
proc ::virusassembler::vec::mul {a k} {
    lassign $a x y z
    list [expr {$x * $k}] [expr {$y * $k}] [expr {$z * $k}]
}
# a + k b
proc ::virusassembler::vec::along {a b k} {
    lassign $a x y z; lassign $b u v w
    list [expr {$x + $k * $u}] [expr {$y + $k * $v}] [expr {$z + $k * $w}]
}
proc ::virusassembler::vec::dot {a b} {
    lassign $a x y z; lassign $b u v w
    expr {$x * $u + $y * $v + $z * $w}
}
proc ::virusassembler::vec::cross {a b} {
    lassign $a x y z; lassign $b u v w
    list [expr {$y * $w - $z * $v}] [expr {$z * $u - $x * $w}] [expr {$x * $v - $y * $u}]
}
proc ::virusassembler::vec::len {a} { lassign $a x y z; expr {sqrt($x * $x + $y * $y + $z * $z)} }
proc ::virusassembler::vec::dist {a b} {
    lassign $a x y z; lassign $b u v w
    expr {sqrt(($x - $u) ** 2 + ($y - $v) ** 2 + ($z - $w) ** 2)}
}
proc ::virusassembler::vec::unit {a} {
    set l [len $a]
    if {$l < 1e-12} { return {0.0 0.0 1.0} }
    mul $a [expr {1.0 / $l}]
}
# What of a lies across the unit direction n.
proc ::virusassembler::vec::flat {a n} { along $a $n [expr {-[dot $a $n]}] }
proc ::virusassembler::vec::mean {points} {
    set sx 0.0; set sy 0.0; set sz 0.0
    foreach p $points {
        lassign $p x y z
        set sx [expr {$sx + $x}]; set sy [expr {$sy + $y}]; set sz [expr {$sz + $z}]
    }
    mul [list $sx $sy $sz] [expr {1.0 / max(1, [llength $points])}]
}

# Point p moved by m.
proc ::virusassembler::vec::moved {m p} {
    lassign $m a b c s d e f t g h i u
    lassign $p x y z
    list [expr {$a * $x + $b * $y + $c * $z + $s}] [expr {$d * $x + $e * $y + $f * $z + $t}] [expr {$g * $x + $h * $y + $i * $z + $u}]
}
# Move b, then a.
proc ::virusassembler::vec::compose {a b} {
    lassign $a a1 a2 a3 a4 a5 a6 a7 a8 a9 a10 a11 a12
    lassign $b b1 b2 b3 b4 b5 b6 b7 b8 b9 b10 b11 b12
    list [expr {$a1 * $b1 + $a2 * $b5 + $a3 * $b9}] [expr {$a1 * $b2 + $a2 * $b6 + $a3 * $b10}] \
        [expr {$a1 * $b3 + $a2 * $b7 + $a3 * $b11}] [expr {$a1 * $b4 + $a2 * $b8 + $a3 * $b12 + $a4}] \
        [expr {$a5 * $b1 + $a6 * $b5 + $a7 * $b9}] [expr {$a5 * $b2 + $a6 * $b6 + $a7 * $b10}] \
        [expr {$a5 * $b3 + $a6 * $b7 + $a7 * $b11}] [expr {$a5 * $b4 + $a6 * $b8 + $a7 * $b12 + $a8}] \
        [expr {$a9 * $b1 + $a10 * $b5 + $a11 * $b9}] [expr {$a9 * $b2 + $a10 * $b6 + $a11 * $b10}] \
        [expr {$a9 * $b3 + $a10 * $b7 + $a11 * $b11}] [expr {$a9 * $b4 + $a10 * $b8 + $a11 * $b12 + $a12}]
}
# The move back from m.
proc ::virusassembler::vec::back {m} {
    lassign $m a b c s d e f t g h i u
    list $a $d $g [expr {-($a * $s + $d * $t + $g * $u)}] $b $e $h [expr {-($b * $s + $e * $t + $h * $u)}] \
        $c $f $i [expr {-($c * $s + $f * $t + $i * $u)}]
}
# The turn by angle (radians) about a unit axis through the origin.
proc ::virusassembler::vec::turning {axis angle} {
    lassign $axis x y z
    set c [expr {cos($angle)}]; set s [expr {sin($angle)}]; set k [expr {1 - $c}]
    list [expr {$c + $x * $x * $k}] [expr {$x * $y * $k - $z * $s}] [expr {$x * $z * $k + $y * $s}] 0.0 \
        [expr {$y * $x * $k + $z * $s}] [expr {$c + $y * $y * $k}] [expr {$y * $z * $k - $x * $s}] 0.0 \
        [expr {$z * $x * $k - $y * $s}] [expr {$z * $y * $k + $x * $s}] [expr {$c + $z * $z * $k}] 0.0
}
# The axis and the angle (0 to π) of a move's turn.
proc ::virusassembler::vec::turn_of {m} {
    lassign $m a b c - d e f - g h i -
    set cosine [expr {max(-1.0, min(1.0, ($a + $e + $i - 1) / 2))}]
    set angle [expr {acos($cosine)}]
    if {$angle < 1e-9} { return [list {0.0 0.0 1.0} 0.0] }
    if {$angle < 3.1} { return [list [unit [list [expr {$h - $f}] [expr {$c - $g}] [expr {$d - $b}]]] $angle] }
    # (near half a turn the difference vanishes: the axis from the sum)
    set x [expr {sqrt(max(0.0, ($a + 1) / 2))}]; set y [expr {sqrt(max(0.0, ($e + 1) / 2))}]; set z [expr {sqrt(max(0.0, ($i + 1) / 2))}]
    if {$x >= $y && $x >= $z} {
        if {$b + $d < 0} { set y [expr {-$y}] }
        if {$c + $g < 0} { set z [expr {-$z}] }
    } elseif {$y >= $z} {
        if {$b + $d < 0} { set x [expr {-$x}] }
        if {$f + $h < 0} { set z [expr {-$z}] }
    } else {
        if {$c + $g < 0} { set x [expr {-$x}] }
        if {$f + $h < 0} { set y [expr {-$y}] }
    }
    set axis [unit [list $x $y $z]]
    if {[dot $axis [list [expr {$h - $f}] [expr {$c - $g}] [expr {$d - $b}]]] < 0} { set axis [mul $axis -1] }
    list $axis $angle
}

# --- flat ---------------------------------------------------------------------------------------

# A regular polygon of n sides, anticlockwise, its first side from x0 y0 to x1 y1.
proc ::virusassembler::vec::polygon {n x0 y0 x1 y1} {
    set out [list $x0 $y0 $x1 $y1]
    set dx [expr {$x1 - $x0}]; set dy [expr {$y1 - $y0}]
    set c [expr {cos(2 * acos(-1) / $n)}]; set s [expr {sin(2 * acos(-1) / $n)}]
    for {set k 2} {$k < $n} {incr k} {
        lassign [list [expr {$c * $dx - $s * $dy}] [expr {$s * $dx + $c * $dy}]] dx dy
        set x1 [expr {$x1 + $dx}]; set y1 [expr {$y1 + $dy}]
        lappend out $x1 $y1
    }
    return $out
}

package provide virusassembler::vec 0.1.0
