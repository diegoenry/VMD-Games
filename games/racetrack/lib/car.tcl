# racetrack::car — the car on a circuit (pure Tcl).
#
# The player's car and the rivals' alike go forward a TICK at a time, a
# sixtieth of a second, so that a slow machine races by the same rules.
# (docs/superpowers/specs/2026-12-16-racetrack-circuit-design.md, "Driving";
# its prototype.py, race, is what this is tested against.)
#
# A car is a dict: s (m along the road since the start line of the first lap,
# not wrapped), d (m across, + left), v and w (its speeds along and across),
# steer (the wheel, −1 to 1), charge (the boost tank, 0 to 1), boosting; loop
# ("" or {phi foot radius}); air ("" or a flight, see Takeoff), down (ticks of
# a fall to go) and fell (where from); clock (ticks), lap, laps, marks (each
# lap's end, s), taken (the pickups of this lap), finished; owed (s of time
# not yet a tick); events, of the last call:
#   {pickup k} {grass} {fence} {loop} {jump} {landed} {fell loop|jump}
#   {lap k t} {finish t}

package require Tcl 8.6-

namespace eval ::racetrack::car {
    variable TICK [expr {1 / 60.0}]
    variable G 9.8
    # along the road, m/s² and m/s
    variable THROTTLE 9.0
    variable TOP 40.0
    variable BRAKE 20.0
    variable ROLL 1.5
    variable BOOST 14.0
    variable BOOST_TOP 60.0
    variable STOPPING 6.0      ;# after the finish
    # across it
    variable GRIP 17.0
    variable ASSIST 0.45       ;# the share of the grip the road gives by itself
    variable DAMP 2.2
    variable STEER 0.12        ;# s: the wheel's time
    # off it, m from the middle
    variable ROAD 3.6
    variable WALL 6.5
    variable WALL_KEEP 0.15
    variable GRASS_GRIP 0.6
    variable GRASS_V 7.0
    variable GRASS_DRAG 26.0
    variable RAIL 3.0          ;# round a loop
    # the boost
    variable DRAIN 0.35        ;# of a tank a second
    variable PICKUP 0.2
    variable REACH 1.2
    # falls
    variable FALL 150          ;# ticks
    variable BACK 60.0         ;# m
    variable BACK_V 18.0
    variable RAMP [expr {8 * acos(-1) / 180}]
}

# A circuit with the places of its pickups, loops and jumps looked up by the
# metre (spots), as tick reads them.
proc ::racetrack::car::ready {c} {
    set spots [dict create]
    foreach what {pickups stands} at {0 1} {
        set k 0
        foreach x [dict get $c $what] {
            dict lappend spots [expr {int([lindex $x $at])}] $what $k
            incr k
        }
    }
    dict set c spots $spots
}

# A car at the lights, 10 m before the line.
proc ::racetrack::car::new {{laps 1}} {
    dict create s -10.0 d 0.0 v 0.0 w 0.0 steer 0.0 charge 0.0 boosting 0 loop "" air "" down 0 fell "" grass 0 \
        clock 0 lap 0 laps $laps marks {} taken {} finished 0 owed 0.0 events {}
}

# The car dt s later, in whole ticks; what is left over waits for the next
# call, and more than 6 ticks' worth is dropped.
proc ::racetrack::car::advance {car input c dt} {
    variable TICK
    set owed [expr {[dict get $car owed] + $dt}]
    # (a hair more, so that sixtieths added up make their ticks)
    set ticks [expr {int($owed / $TICK + 1e-6)}]
    if {$ticks > 6} {
        set ticks 6
        set owed 0.0
    } else {
        set owed [expr {max(0.0, $owed - $ticks * $TICK)}]
    }
    set events {}
    for {set i 0} {$i < $ticks} {incr i} {
        set car [tick $car $input $c]
        lappend events {*}[dict get $car events]
    }
    dict set car owed $owed
    dict set car events $events
}

# The car a tick later, with input {throttle brake steer boost}, steer +1 left.
proc ::racetrack::car::tick {car input c} {
    variable TICK
    variable G
    variable THROTTLE
    variable TOP
    variable BRAKE
    variable ROLL
    variable BOOST
    variable BOOST_TOP
    variable STOPPING
    variable GRIP
    variable ASSIST
    variable DAMP
    variable STEER
    variable ROAD
    variable WALL
    variable WALL_KEEP
    variable GRASS_GRIP
    variable GRASS_V
    variable GRASS_DRAG
    variable RAIL
    variable DRAIN
    variable FALL
    dict set car events {}
    dict incr car clock
    if {[dict get $car down] > 0} { return [Waiting $car] }
    if {[dict get $car air] ne ""} { return [Flying $car $c] }
    set n [dict get $c n]
    set s [dict get $car s]; set d [dict get $car d]
    set v [dict get $car v]; set w [dict get $car w]
    set loop [dict get $car loop]
    set i [expr {int($s) % $n}]

    # what the driver asks
    set gas [expr {[dict get $input throttle] ? 1 : 0}]
    set brake [expr {[dict get $input brake] ? 1 : 0}]
    set boosting [expr {[dict get $input boost] && [dict get $car charge] > 0}]
    if {[dict get $car finished]} { set gas 0; set brake 0; set boosting 0 }
    dict set car boosting $boosting
    if {$boosting} { dict set car charge [expr {max(0.0, [dict get $car charge] - $DRAIN * $TICK)}] }
    set steer [dict get $car steer]
    set steer [expr {$steer + ([dict get $input steer] - $steer) * min(1.0, $TICK / $STEER)}]
    dict set car steer $steer

    # along the road: in a loop only the boost pulls
    set grass [expr {abs($d) > $ROAD && $loop eq ""}]
    if {$loop eq ""} { set pull $THROTTLE } else { set pull 0.0 }
    set top $TOP
    if {$boosting} { set pull [expr {$pull + $BOOST}]; set top $BOOST_TOP }
    set a [expr {$pull * $gas * (1 - ($v / $top) * ($v / $top)) - $BRAKE * $brake - $ROLL}]
    if {$grass && $v > $GRASS_V} { set a [expr {$a - $GRASS_DRAG}] }
    if {[dict get $car finished]} { set a [expr {$a - $STOPPING}] }
    if {$loop ne ""} {
        set a [expr {$a - $G * sin([lindex $loop 0])}]
    } else {
        set a [expr {$a - $G * [lindex [dict get $c slope] $i]}]
    }
    set v [expr {max(0.0, $v + $a * $TICK)}]

    # across it: what the bend asks, what the road and the wheel give
    set grip $GRIP
    set asks 0.0
    if {$loop eq ""} {
        set grip [expr {$grip * [lindex [dict get $c grip] $i]}]
        set k [lindex [dict get $c K] $i]
        set asks [expr {$v * $v * $k}]
    }
    if {$grass} { set grip [expr {$grip * $GRASS_GRIP}] }
    set help [expr {$ASSIST * $grip}]
    set given [expr {max(-$help, min($help, $asks)) + $steer * $grip * min(1.0, $v / 8)}]
    set given [expr {max(-$grip, min($grip, $given))}]
    set w [expr {($w + ($given - $asks) * $TICK) * exp(-$DAMP * $TICK)}]
    set d [expr {$d + $w * $TICK}]
    if {$grass && ![dict get $car grass]} { dict lappend car events {grass} }
    dict set car grass $grass

    if {$loop ne ""} {
        # round the loop: it must keep pressing on the road
        foreach {phi foot r} $loop break
        set phi [expr {$phi + $v * $TICK / $r}]
        if {abs($d) > $RAIL} {
            set d [expr {$RAIL * (($d > 0) - ($d < 0))}]
            set w 0.0
        }
        dict set car loop [list $phi $foot $r]
        if {$v * $v / $r + $G * cos($phi) < 0 || $v < 0.5} {
            dict set car down $FALL
            dict set car fell $foot
            dict lappend car events {fell loop}
        } elseif {$phi >= 2 * acos(-1)} {
            dict set car loop ""
            set s [expr {$foot + 1e-6}]
        }
    } else {
        set s0 $s
        set s [expr {$s0 + $v * $TICK / max(0.5, 1 - $k * $d)}]
        if {abs($d) > $WALL} {
            set d [expr {$WALL * (($d > 0) - ($d < 0))}]
            set w [expr {-0.3 * $w}]
            set v [expr {$WALL_KEEP * $v}]
            dict lappend car events {fence}
        }
        set car [dict replace $car s $s d $d v $v w $w]
        set car [Passed $car $c $s0 $s]
        set s [dict get $car s]; set d [dict get $car d]
    }
    set car [dict replace $car s $s d $d v $v w $w]
    Line $car $n
}

# What the car passes from s0 to s: pickups, a loop's foot, a jump's lip.
proc ::racetrack::car::Passed {car c s0 s} {
    variable PICKUP
    variable REACH
    set n [dict get $c n]
    set a [expr {$s0 - $n * floor($s0 / $n)}]
    set b [expr {$a + $s - $s0}]
    for {set m [expr {int($a)}]} {$m <= $b} {incr m} {
        if {![dict exists $c spots [expr {$m % $n}]]} { continue }
        foreach {what k} [dict get $c spots [expr {$m % $n}]] {
            set over [expr {$n * ($m >= $n)}]
            if {$what eq "pickups"} {
                foreach {at side} [lindex [dict get $c pickups] $k] break
                set at [expr {$at + $over}]
                if {$a <= $at && $at < $b && $k ni [dict get $car taken] && abs([dict get $car d] - $side) <= $REACH} {
                    dict lappend car taken $k
                    dict set car charge [expr {min(1.0, [dict get $car charge] + $PICKUP)}]
                    dict lappend car events [list pickup $k]
                }
                continue
            }
            foreach {kind at size} [lindex [dict get $c stands] $k] break
            set at [expr {$at + $over}]
            if {$s0 < 0 || $at <= $a || $at > $b || [dict get $car finished]} { continue }
            set here [expr {$s0 + $at - $a}]
            if {$kind eq "loop"} {
                dict set car loop [list 0.0 $here $size]
                dict lappend car events {loop}
            } else {
                set car [Takeoff $car $here $size]
            }
        }
    }
    return $car
}

# Into the air at a lip: a flight {left ticks from to d0 d1 rise fell}, over in
# ticks; nothing the driver does changes it.
proc ::racetrack::car::Takeoff {car lip size} {
    variable G
    variable RAMP
    variable TICK
    set v [dict get $car v]
    set time [expr {2 * $v * sin($RAMP) / $G}]
    set reach [expr {$v * cos($RAMP) * $time}]
    set ticks [expr {int(round($time / $TICK))}]
    set fell [expr {$reach < $size}]
    set d [dict get $car d]
    set to [expr {$d + [dict get $car w] * $time}]
    dict set car air [dict create left $ticks ticks $ticks from $lip to [expr {$lip + $reach}] d0 $d d1 $to \
        rise [expr {($v * sin($RAMP)) ** 2 / (2 * $G)}] fell $fell]
    dict set car s $lip
    dict lappend car events {jump}
    if {$ticks == 0} { return [Down $car] }
    return $car
}

# A tick in the air.
proc ::racetrack::car::Flying {car c} {
    dict with car air { incr left -1 }
    if {[dict get $car air left] > 0} { return $car }
    Line [Down $car] [dict get $c n]
}

# Down again: landed, or short of it.
proc ::racetrack::car::Down {car} {
    variable FALL
    set air [dict get $car air]
    dict set car air ""
    if {[dict get $air fell]} {
        dict set car down $FALL
        dict set car fell [dict get $air from]
        dict lappend car events {fell jump}
        return $car
    }
    dict set car s [dict get $air to]
    dict set car d [dict get $air d1]
    dict lappend car events {landed}
}

# A tick of a fall; at its end the car rolls again, 60 m before.
proc ::racetrack::car::Waiting {car} {
    variable BACK
    variable BACK_V
    dict incr car down -1
    if {[dict get $car down] > 0} { return $car }
    dict replace $car s [expr {[dict get $car fell] - $BACK}] d 0.0 v $BACK_V w 0.0 loop "" fell ""
}

# The line: a lap done, the race done.
proc ::racetrack::car::Line {car n} {
    variable TICK
    if {[dict get $car finished] || [dict get $car s] < ([dict get $car lap] + 1) * $n} { return $car }
    set t [expr {[dict get $car clock] * $TICK}]
    dict incr car lap
    dict lappend car marks $t
    dict set car taken {}
    dict lappend car events [list lap [dict get $car lap] $t]
    if {[dict get $car lap] >= [dict get $car laps]} {
        dict set car finished 1
        dict lappend car events [list finish $t]
    }
    return $car
}

# Where the car is drawn: {s phi d z}, phi "" off the loops, z m above the
# road along its up: in the air, falling.
proc ::racetrack::car::spot {car c} {
    variable FALL
    variable TICK
    variable G
    set s [dict get $car s]; set d [dict get $car d]
    set phi ""
    if {[dict get $car loop] ne ""} { foreach {phi s} [dict get $car loop] break }
    set z 0.0
    set air [dict get $car air]
    if {$air ne ""} {
        set u [expr {1 - [dict get $air left] / double([dict get $air ticks])}]
        set s [expr {[dict get $air from] + $u * ([dict get $air to] - [dict get $air from])}]
        set d [expr {[dict get $air d0] + $u * ([dict get $air d1] - [dict get $air d0])}]
        set z [expr {4 * [dict get $air rise] * $u * (1 - $u)}]
    } elseif {[dict get $car down] > 0} {
        # off the road: down into the break, or from a loop's top toward its foot
        set t [expr {($FALL - [dict get $car down]) * $TICK}]
        set drop [expr {min(12.0, $G * $t * $t / 2)}]
        if {$phi ne ""} {
            set z [expr {min($drop, 1.6 * [lindex [dict get $car loop] 2])}]
        } else {
            set z [expr {-$drop}]
        }
    }
    dict create s $s phi $phi d $d z $z
}

package provide racetrack::car 0.2.0
