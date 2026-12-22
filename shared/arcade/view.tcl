# arcade part view — directions and views (pure Tcl), placed in a game's camera. A pose is a
# dict: eye a place, right, up and back three unit vectors at right angles.

proc Unit {v} {
    lassign $v x y z
    set n [expr {sqrt($x * $x + $y * $y + $z * $z)}]
    list [expr {$x / $n}] [expr {$y / $n}] [expr {$z / $n}]
}

proc Cross {a b} {
    lassign $a x y z
    lassign $b u v w
    list [expr {$y * $w - $z * $v}] [expr {$z * $u - $x * $w}] [expr {$x * $v - $y * $u}]
}

proc Mix {a b t} { lmap i $a j $b { expr {$i + $t * ($j - $i)} } }

proc Dot {a b} {
    lassign $a x y z
    lassign $b u v w
    expr {$x * $u + $y * $v + $z * $w}
}

# The eye at a place, looking at another, with a third direction up.
proc Look {eye target up} {
    set back [Unit [lmap e $eye t $target { expr {$e - $t} }]]
    set right [Unit [Cross $up $back]]
    dict create eye $eye right $right up [Cross $back $right] back $back
}

proc Move {at args} {
    foreach {v by} $args { set at [lmap a $at i $v { expr {$a + $by * $i} }] }
    return $at
}

# A pose turned down by an angle, radians.
proc Tilted {pose a} {
    if {abs($a) < 1e-6} { return $pose }
    set c [expr {cos($a)}]
    set s [expr {sin($a)}]
    set up [dict get $pose up]
    set back [dict get $pose back]
    dict set pose up [lmap u $up b $back { expr {$c * $u - $s * $b} }]
    dict set pose back [lmap u $up b $back { expr {$c * $b + $s * $u} }]
}

# A pose as VMD's rotation, a 4x4 matrix.
proc rotation {pose} {
    list [concat [dict get $pose right] 0] [concat [dict get $pose up] 0] [concat [dict get $pose back] 0] {0 0 0 1}
}
