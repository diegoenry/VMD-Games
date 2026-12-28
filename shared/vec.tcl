# vmdgames::vec — the arithmetic of points and directions in space, {x y z}, that every
# game does (pure Tcl): once here. What a game does besides (quaternions, rigid moves, poses)
# is its own, built on these.
#
# (A vector is taken apart with foreach {x y z} $v break, not lassign: VMD makes lassign a
# script procedure, some ten times slower, and these run for every picture. A vector is
# never empty.)

package require Tcl 8.6-

namespace eval ::vmdgames::vec { namespace export add sub mul addscaled dot cross len dist2 dist }

proc ::vmdgames::vec::add {a b} {
    foreach {x y z} $a break; foreach {u v w} $b break
    list [expr {$x + $u}] [expr {$y + $v}] [expr {$z + $w}]
}
proc ::vmdgames::vec::sub {a b} {
    foreach {x y z} $a break; foreach {u v w} $b break
    list [expr {$x - $u}] [expr {$y - $v}] [expr {$z - $w}]
}
proc ::vmdgames::vec::mul {a k} {
    foreach {x y z} $a break
    list [expr {$x * $k}] [expr {$y * $k}] [expr {$z * $k}]
}
# a + k b
proc ::vmdgames::vec::addscaled {a b k} {
    foreach {x y z} $a break; foreach {u v w} $b break
    list [expr {$x + $u * $k}] [expr {$y + $v * $k}] [expr {$z + $w * $k}]
}
proc ::vmdgames::vec::dot {a b} {
    foreach {x y z} $a break; foreach {u v w} $b break
    expr {$x * $u + $y * $v + $z * $w}
}
proc ::vmdgames::vec::cross {a b} {
    foreach {x y z} $a break; foreach {u v w} $b break
    list [expr {$y * $w - $z * $v}] [expr {$z * $u - $x * $w}] [expr {$x * $v - $y * $u}]
}
proc ::vmdgames::vec::len {a} {
    foreach {x y z} $a break
    expr {sqrt($x * $x + $y * $y + $z * $z)}
}
# The distance between two points, and its square.
proc ::vmdgames::vec::dist2 {a b} {
    foreach {x y z} $a break; foreach {u v w} $b break
    set dx [expr {$x - $u}]; set dy [expr {$y - $v}]; set dz [expr {$z - $w}]
    expr {$dx * $dx + $dy * $dy + $dz * $dz}
}
proc ::vmdgames::vec::dist {a b} { expr {sqrt([dist2 $a $b])} }

package provide vmdgames::vec 0.1.0
