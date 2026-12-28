# odyssey::camera — where the eye is (pure Tcl): behind Finch in flight, ahead of it in the
# replay, round both ships when Kite is found. The kick of a hit, the lean into a turn and
# the pull of a boost are added here and die out by themselves; calm leaves them out.

package require Tcl 8.6-
package require vmdgames::arcade 0.1

::vmdgames::arcade::use view ::odyssey::camera {}

namespace eval ::odyssey::camera {
    variable HALF 0.65         ;# half the picture's height at 1 from the eye
    variable BEHIND 5.2        ;# units behind Finch
    variable OVER 1.4          ;# and over it
    variable FOLLOW 0.72       ;# how much of Finch's way to the side it goes along
    variable DOWN 0.16         ;# radians it looks down
    variable Calm 0
    variable S
    array set S {x "" y 0 lean 0 kick 0 age 9 fast 0 drawn 0}
}

proc ::odyssey::camera::reset {} { variable S; array set S {x "" y 0 lean 0 kick 0 age 9 fast 0 drawn 0} }
proc ::odyssey::camera::calm {on} { variable Calm; set Calm $on }
# A blow of that size (1: a hit).
proc ::odyssey::camera::kick {size} { variable S; set S(kick) $size; set S(age) 0.0 }
# The view drawn back, while on (a boost).
proc ::odyssey::camera::fast {on} { variable S; set S(fast) $on }

# Behind Finch, dt seconds after the last call.
proc ::odyssey::camera::chase {st dt} {
    variable S
    variable Calm
    foreach v {BEHIND OVER FOLLOW DOWN} { variable $v }
    set x [dict get $st x]
    set y [dict get $st y]
    set lean [expr {$Calm ? 0.0 : 0.026 * [dict get $st vx]}]
    if {$S(x) eq ""} { set S(x) $x; set S(y) $y; set S(lean) $lean }
    set part [expr {1 - exp(-12.0 * $dt)}]
    set S(x) [expr {$S(x) + $part * ($x - $S(x))}]
    set S(y) [expr {$S(y) + $part * ($y - $S(y))}]
    set S(lean) [expr {$S(lean) + (1 - exp(-7.0 * $dt)) * ($lean - $S(lean))}]
    set S(drawn) [expr {$S(drawn) + (1 - exp(-5.0 * $dt)) * ((!$Calm && $S(fast)) - $S(drawn))}]
    set S(age) [expr {$S(age) + $dt}]
    set z [expr {-[dict get $st s]}]
    set ex [expr {$FOLLOW * $S(x)}]
    set ey [expr {$FOLLOW * $S(y) + $OVER}]
    if {!$Calm && $S(age) < 1} {
        set k [expr {$S(kick) * exp(-$S(age) / 0.055)}]
        set ex [expr {$ex + 0.28 * $k * cos(75 * $S(age))}]
        set ey [expr {$ey + 0.18 * $k * sin(95 * $S(age))}]
    }
    set target [list [expr {0.5 * $S(x)}] [expr {0.5 * $S(y) + $OVER}] [expr {$z - 18}]]
    Tilted [Look [list $ex $ey [expr {$z + $BEHIND + 1.5 * $S(drawn)}]] $target [list [expr {sin($S(lean))}] [expr {cos($S(lean))}] 0]] $DOWN
}

# The replay: ahead of Finch looking back, drifting nearer over its t from 0 to 1.
proc ::odyssey::camera::ahead {st t} {
    set x [dict get $st x]
    set y [dict get $st y]
    set z [expr {-[dict get $st s]}]
    set side [expr {1.9 - 0.8 * $t}]
    if {$x > 0} { set side [expr {-$side}] }
    Look [Inside [list [expr {0.6 * $x + $side}] [expr {0.6 * $y + 0.9}] [expr {$z - 6.8 + 1.4 * $t}]]] [list $x [expr {$y - 0.1}] [expr {$z + 1.0}]] {0 1 0}
}

# Once round Finch and what is beside it, from ahead to the flight's own place, t from 0 to 1.
proc ::odyssey::camera::round {st t} {
    variable S
    set was [array get S]
    reset
    set end [chase $st 0]
    array set S $was
    set t [expr {max(0.0, min(1.0, double($t)))}]
    if {$t >= 1} { return $end }
    set w [expr {$t * $t * (3 - 2 * $t)}]
    set mid [list [dict get $st x] [expr {[dict get $st y] - 0.3}] [expr {0.4 - [dict get $st s]}]]
    foreach {x y z} $mid break
    set a [expr {2.5 * (1 - $w)}]
    set eye [Inside [list [expr {$x + 4.4 * sin($a)}] [expr {$y + 1.3}] [expr {$z + 4.8 * cos($a)}]]]
    set near [expr {max(0.0, ($t - 0.35) / 0.65)}]
    set near [expr {$near * $near * (3 - 2 * $near)}]
    Look [Mix $eye [dict get $end eye] $near] [Mix $mid [Move [dict get $end eye] [dict get $end back] -14.0] [expr {$near ** 2}]] [Unit [Mix {0 1 0} [dict get $end up] $near]]
}

# An eye kept off the walls.
proc ::odyssey::camera::Inside {eye} {
    foreach {x y z} $eye break
    set r [expr {hypot($x, $y)}]
    if {$r <= 4.4} { return $eye }
    list [expr {4.4 * $x / $r}] [expr {4.4 * $y / $r}] $z
}

package provide odyssey::camera 0.1.0
