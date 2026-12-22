# kinesinrun::camera — where the eye is (pure Tcl). A pose is a dict: eye a place in the
# course's space, right, up and back three unit vectors at right angles. The kicks, dips
# and pulls of the game's events are added here and die out by themselves; calm leaves
# them out.

package require Tcl 8.6-
package require kinesinrun::course 0.1

namespace eval ::kinesinrun::camera {
    variable HEIGHT 5.6        ;# m over the surface
    variable BEHIND 9.6        ;# m behind the runner
    variable AHEAD 14.0        ;# m ahead of the runner, looked at
    variable LAG 11.0          ;# 1/s: how fast it follows a change of lane
    variable BEND 6.5          ;# m higher where the track falls away steeply, to see over the edge
    variable TILT 0.24         ;# radians down at the title: the runner stands over what is written
    variable Calm 0
    variable S
    array set S {x "" y 0 kick 0 kickage 0 dip 0 dipage 0 pull 0 pulled 0 tilt 0}
}

proc ::kinesinrun::camera::reset {} {
    variable S
    array set S {x "" y 0 kick 0 kickage 0 dip 0 dipage 0 pull 0 pulled 0 tilt 0}
}
proc ::kinesinrun::camera::calm {on} { variable Calm; set Calm $on }
# A blow of that size (1: a hit); the view gives way by its knees (1: a hard landing).
proc ::kinesinrun::camera::kick {size} { variable S; set S(kick) $size; set S(kickage) 0.0 }
proc ::kinesinrun::camera::dip {size} { variable S; set S(dip) $size; set S(dipage) 0.0 }
# The view starts tilted down, as the title leaves it, and comes up by itself.
proc ::kinesinrun::camera::tilted {} { variable S; variable TILT; set S(tilt) $TILT }
# The view pulled back, while on (a boost, a mega jump).
proc ::kinesinrun::camera::pull {on} { variable S; set S(pull) $on }

proc ::kinesinrun::camera::Unit {v} {
    lassign $v x y z
    set n [expr {sqrt($x * $x + $y * $y + $z * $z)}]
    list [expr {$x / $n}] [expr {$y / $n}] [expr {$z / $n}]
}
proc ::kinesinrun::camera::Cross {a b} {
    lassign $a x y z
    lassign $b u v w
    list [expr {$y * $w - $z * $v}] [expr {$z * $u - $x * $w}] [expr {$x * $v - $y * $u}]
}
proc ::kinesinrun::camera::Mix {a b t} { lmap i $a j $b { expr {$i + $t * ($j - $i)} } }

# The eye at a place, looking at another, with a third direction up.
proc ::kinesinrun::camera::Look {eye target up} {
    set back [Unit [lmap e $eye t $target { expr {$e - $t} }]]
    set right [Unit [Cross $up $back]]
    dict create eye $eye right $right up [Cross $back $right] back $back
}

# At metre d and lane x: {feet out side fwd}, out away from the tube, side to the right.
proc ::kinesinrun::camera::Stand {p d x} {
    lassign [::kinesinrun::course::at $p $d] mid r u f
    set a [expr {2 * acos(-1) * $x / $::kinesinrun::course::LANES}]
    set sa [expr {sin($a)}]
    set ca [expr {cos($a)}]
    set out [lmap i $r j $u { expr {$sa * $i + $ca * $j} }]
    set side [lmap i $r j $u { expr {$ca * $i - $sa * $j} }]
    set R $::kinesinrun::course::RADIUS
    list [lmap m $mid o $out { expr {$m + $R * $o} }] $out $side $f
}
proc ::kinesinrun::camera::Move {at args} {
    foreach {v by} $args { set at [lmap a $at i $v { expr {$a + $by * $i} }] }
    return $at
}

# Behind the runner, dt seconds after the last call.
proc ::kinesinrun::camera::chase {p st dt} {
    variable S
    variable Calm
    foreach v {HEIGHT BEHIND AHEAD LAG BEND} { variable $v }
    set x [dict get $st x]
    set y [dict get $st y]
    if {$S(x) eq ""} { set S(x) $x; set S(y) $y }
    set S(x) [expr {$S(x) + ($x - $S(x)) * (1 - exp(-$LAG * $dt))}]
    set S(y) [expr {$S(y) + ($y - $S(y)) * (1 - exp(-9.0 * $dt))}]
    set S(pulled) [expr {$S(pulled) + ((!$Calm && $S(pull)) - $S(pulled)) * (1 - exp(-6.0 * $dt))}]
    set S(kickage) [expr {$S(kickage) + $dt}]
    set S(dipage) [expr {$S(dipage) + $dt}]
    lassign [Stand $p [dict get $st s] $S(x)] feet out side fwd
    lassign [Stand $p [expr {[dict get $st s] + $AHEAD}] $S(x)] there tout - tfwd
    set falls [expr {max(0.0, min(0.7, -[Dot $tfwd $out]))}]
    set up [expr {$HEIGHT + 0.55 * $S(y) + 0.3 * $S(pulled) + $BEND * $falls}]
    set behind [expr {$BEHIND + 0.35 * $S(y) + 2.4 * $S(pulled)}]
    set sway 0.0
    if {!$Calm} {
        set k [expr {$S(kick) * exp(-$S(kickage) / 0.055)}]
        set sway [expr {0.55 * $k * cos(75 * $S(kickage))}]
        set up [expr {$up + 0.3 * $k * sin(95 * $S(kickage))}]
        set t [expr {$S(dipage) / 0.05}]
        set up [expr {$up - 0.6 * $S(dip) * $t * exp(1 - $t)}]
    }
    set eye [Move $feet $out $up $fwd -$behind $side $sway]
    set S(tilt) [expr {$S(tilt) * exp(-3.5 * $dt)}]
    Tilted [Look $eye [Move $there $tout [expr {1.2 + 0.45 * $S(y)}]] $out] $S(tilt)
}

# A pose turned down by an angle, radians.
proc ::kinesinrun::camera::Tilted {pose a} {
    if {abs($a) < 1e-6} { return $pose }
    set c [expr {cos($a)}]
    set s [expr {sin($a)}]
    set up [dict get $pose up]
    set back [dict get $pose back]
    dict set pose up [lmap u $up b $back { expr {$c * $u - $s * $b} }]
    dict set pose back [lmap u $up b $back { expr {$c * $b + $s * $u} }]
}

# Behind the runner at the start line.
proc ::kinesinrun::camera::rest {p} {
    variable S
    set was [array get S]
    reset
    tilted
    set pose [chase $p {s 0.0 x 0.0 y 0.0} 0]
    array set S $was
    return $pose
}

# The title: once round the runner at the start, from far ahead to the place behind it,
# t of T seconds.
proc ::kinesinrun::camera::flight {p t T} {
    set end [rest $p]
    set u [expr {max(0.0, min(1.0, double($t) / $T))}]
    if {$u >= 1} { return $end }
    set w [expr {$u * $u * (3 - 2 * $u)}]
    lassign [Stand $p 0 0] feet out side fwd
    set dir [lmap e [dict get $end eye] f $feet { expr {$e - $f} }]
    set e0 [expr {[Dot $dir $out]}]
    set b0 [expr {-[Dot $dir $fwd]}]
    set far [expr {21 + $w * ($b0 - 21)}]
    set high [expr {8 + $w * ($e0 - 8)}]
    set a [expr {acos(-1) * (0.24 + 0.76 * $w)}]
    set eye [Move $feet $fwd [expr {$far * cos($a)}] $side [expr {$far * sin($a)}] $out $high]
    set target [Mix [Move $feet $out -2.2] [Move [dict get $end eye] [dict get $end back] -17.0] [expr {$w ** 3}]]
    Look $eye $target [Unit [Mix $out [dict get $end up] $w]]
}
proc ::kinesinrun::camera::Dot {a b} {
    lassign $a x y z
    lassign $b u v w
    expr {$x * $u + $y * $v + $z * $w}
}

# The replay: from the side and a little ahead, drifting back over its t from 0 to 1.
proc ::kinesinrun::camera::side {p st t} {
    lassign [Stand $p [dict get $st s] [dict get $st x]] feet out side fwd
    set y [dict get $st y]
    Look [Move $feet $side 7.6 $out [expr {2.7 + 0.3 * $y}] $fwd [expr {3.6 - 4.4 * $t}]] [Move $feet $out [expr {1.5 + 0.7 * $y}]] $out
}

# The flyover, t of T seconds: the whole course, then along it from one side without
# turning with it, then the whole again. box is what bounds gives.
proc ::kinesinrun::camera::tour {p length box t T} {
    lassign $box mid wide
    set on [expr {max(0.0, min(1.0, ($t - 1.6) / ($T - 3.0)))}]
    set near [expr {max(0.0, min(1.0, ($t - 0.5) / 1.6, ($T - $t) / 1.6))}]
    set near [expr {$near * $near * (3 - 2 * $near)}]
    set target [Mix $mid [lindex [::kinesinrun::course::at $p [expr {$on * $length}]] 0] $near]
    set a [expr {-0.9 + $near * (-0.4 + 0.2 * sin(6.283 * $on))}]
    set far [expr {exp(log($wide) + $near * (log(46.0) - log($wide)))}]
    set back [list [expr {cos(0.32) * sin($a)}] [expr {sin(0.32)}] [expr {cos(0.32) * cos($a)}]]
    dict set pose metre [expr {$on * $length}]
    dict merge [Look [Move $target $back $far] $target {0 1 0}] $pose
}

# {middle distance}: the middle of a course and how far off all of it is seen, for a
# picture aspect times as wide as high.
proc ::kinesinrun::camera::bounds {p length aspect} {
    set lo {1e9 1e9 1e9}
    set hi {-1e9 -1e9 -1e9}
    for {set d 0} {$d <= $length} {incr d 4} {
        set q [lindex [::kinesinrun::course::at $p $d] 0]
        set lo [lmap a $lo b $q { expr {min($a, $b)} }]
        set hi [lmap a $hi b $q { expr {max($a, $b)} }]
    }
    set r 0.0
    foreach a $lo b $hi { set r [expr {$r + ($b - $a) ** 2 / 4.0}] }
    list [Mix $lo $hi 0.5] [expr {(sqrt($r) + 8) / 0.55 / min(1.0, $aspect / 1.4)}]
}

# A pose as VMD's rotation, a 4x4 matrix.
proc ::kinesinrun::camera::rotation {pose} {
    list [concat [dict get $pose right] 0] [concat [dict get $pose up] 0] [concat [dict get $pose back] 0] {0 0 0 1}
}

package provide kinesinrun::camera 0.1.0
