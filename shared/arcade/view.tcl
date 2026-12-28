# arcade part view — directions and views (pure Tcl), placed in a game's camera. A pose is a
# dict: eye a place, right, up and back three unit vectors at right angles.
# (No lassign here: VMD's is a procedure, ten times slower than Tcl's own.)

package require vmdgames::vec 0.1
# (cross and dot are everybody's)
namespace import -force ::vmdgames::vec::cross ::vmdgames::vec::dot

proc Unit {v} {
    foreach {x y z} $v break
    set n [expr {sqrt($x * $x + $y * $y + $z * $z)}]
    list [expr {$x / $n}] [expr {$y / $n}] [expr {$z / $n}]
}

proc Mix {a b t} { lmap i $a j $b { expr {$i + $t * ($j - $i)} } }

# The eye at a place, looking at another, with a third direction up.
proc Look {eye target up} {
    set back [Unit [lmap e $eye t $target { expr {$e - $t} }]]
    set right [Unit [cross $up $back]]
    dict create eye $eye right $right up [cross $back $right] back $back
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
