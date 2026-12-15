# racetrack::physics — the car on the stage (pure Tcl).
#
# The car is a dict: s (m along the road's centre line), d (m across, +
# right), v (m/s along), u (m/s across: a slide), air, z and vz (a jump),
# clock, started, finished, penalty, bonus (s), gates (each {label s d
# state}), events (this step's: {off} {fall} {jump} {land} {gate label
# through|missed} {finish time}).
#
# Throttle 7 m/s² up to 32 m/s, brake 14, rolling 1.2 whenever the throttle
# is off. A bend asks v²κ of the road's grip (9 m/s², less where the road is
# flexible); what grip cannot give pushes the car outward, a slide that dies
# away at 0.5 a second. Off the road (3.6 m from the centre), short of a
# jump's landing: back on the road, stopped, 2 s added. A gate driven
# through takes 1 s off; one passed outside its posts adds 2 s.

package require Tcl 8.6-
package require racetrack::stage 0.1

namespace eval ::racetrack::physics {
    variable DT_MAX 0.05
    variable VMAX 32.0
    variable THROTTLE 7.0
    variable BRAKE 14.0
    variable ROLL 1.2
    variable STEER 5.0
    variable STEER_FULL 12.0
    variable GRIP 9.0
    variable SLIDE_DECAY 0.5
    variable OFF 3.6
    variable G 9.8
    variable PENALTY 2.0
    variable GATE_BONUS 1.0
    variable GATE_MISS 2.0
    variable GATE_HALF 1.3
    variable RESTART 60.0
    variable START_BACK 10.0
}

# A car on the stage's grid, stopped, 10 m before the start line.
proc ::racetrack::physics::new {stage {gates {}}} {
    variable START_BACK
    set s [expr {[dict get $stage start] - $START_BACK}]
    dict create s $s d 0.0 v 0.0 u 0.0 air 0 z [::racetrack::stage::height $stage $s] vz 0.0 gap -1 \
        clock 0.0 started 0 finished 0 penalty 0.0 bonus 0.0 gates $gates events {}
}

# The run's time: the clock, the penalties, less the bonuses.
proc ::racetrack::physics::run_time {car} {
    expr {[dict get $car clock] + [dict get $car penalty] - [dict get $car bonus]}
}

# Where a car that fell at s starts again: 60 m before that gap's ramp.
proc ::racetrack::physics::restart_s {stage s} {
    variable RESTART
    set ramp ""
    foreach g [dict get $stage gaps] {
        if {[dict get $g ramp] <= $s} { set ramp [dict get $g ramp] }
    }
    if {$ramp eq ""} { return [expr {max(0.0, $s - $RESTART)}] }
    expr {max(0.0, $ramp - $RESTART)}
}

proc ::racetrack::physics::Ramp {} {
    expr {$::racetrack::stage::RAMP_DEG * acos(-1) / 180}
}

# Back on the road at s, stopped, with the penalty.
proc ::racetrack::physics::Reset {car stage s event} {
    variable PENALTY
    dict set car s $s
    dict set car d 0.0
    dict set car v 0.0
    dict set car u 0.0
    dict set car air 0
    dict set car vz 0.0
    dict set car gap -1
    dict set car z [::racetrack::stage::height $stage $s]
    dict set car penalty [expr {[dict get $car penalty] + $PENALTY}]
    dict lappend car events [list $event]
    return $car
}

# The car after dt s (at most 0.05) with input {throttle brake steer}
# (steer −1 left, 1 right); gripcmd, a command prefix given s, says the
# grip left there (1 when empty).
proc ::racetrack::physics::step {car input stage dt gripcmd} {
    variable DT_MAX
    variable VMAX
    variable THROTTLE
    variable BRAKE
    variable ROLL
    variable STEER
    variable STEER_FULL
    variable GRIP
    variable SLIDE_DECAY
    variable OFF
    variable G
    variable GATE_BONUS
    variable GATE_MISS
    variable GATE_HALF
    set dt [expr {min(double($dt), $DT_MAX)}]
    if {$dt <= 0} { dict set car events {}; return $car }
    set th 0; set br 0; set steer 0
    if {[dict exists $input throttle] && [string is true -strict [dict get $input throttle]]} { set th 1 }
    if {[dict exists $input brake] && [string is true -strict [dict get $input brake]]} { set br 1 }
    if {[dict exists $input steer]} { set steer [expr {max(-1, min(1, [dict get $input steer]))}] }
    dict set car events {}
    if {[dict get $car finished]} { set th 0 }
    if {$th && ![dict get $car started]} { dict set car started 1 }
    if {[dict get $car started] && ![dict get $car finished]} {
        dict set car clock [expr {[dict get $car clock] + $dt}]
    }
    set s0 [dict get $car s]
    set len [dict get $stage length]

    if {[dict get $car air]} {
        set g [lindex [dict get $stage gaps] [dict get $car gap]]
        set s [expr {$s0 + [dict get $car v] * cos([Ramp]) * $dt}]
        set z [expr {[dict get $car z] + [dict get $car vz] * $dt}]
        dict set car vz [expr {[dict get $car vz] - $G * $dt}]
        dict set car s $s
        dict set car z $z
        set land [dict get $g land]
        if {$s >= $land} {
            set h [::racetrack::stage::height $stage $s]
            if {$z <= $h} {
                dict set car air 0
                dict set car z $h
                dict set car vz 0.0
                dict set car gap -1
                dict lappend car events {land}
            }
        } elseif {$z < [::racetrack::stage::height $stage $land] - 0.5} {
            return [Reset $car $stage [restart_s $stage $s] fall]
        }
    } else {
        set v [dict get $car v]
        set a [expr {$THROTTLE * $th - $BRAKE * $br - $ROLL * (1 - $th)}]
        set v [expr {max(0.0, min($VMAX, $v + $a * $dt))}]
        set k [dict get [::racetrack::stage::at $stage $s0] k]
        set grip 1.0
        if {[llength $gripcmd]} { set grip [{*}$gripcmd $s0] }
        set q [expr {$v * $v * $k}]
        set u [dict get $car u]
        set over [expr {abs($q) - $GRIP * $grip}]
        if {$over > 0} {
            if {$k > 0} { set u [expr {$u + $over * $dt}] } else { set u [expr {$u - $over * $dt}] }
        }
        set u [expr {$u * exp(-$SLIDE_DECAY * $dt)}]
        set d [expr {[dict get $car d] + ($steer * $STEER * min($v, $STEER_FULL) / $STEER_FULL + $u) * $dt}]
        set s [expr {$s0 + $v * $dt}]
        dict set car v $v
        dict set car u $u
        dict set car d $d
        dict set car s $s
        dict set car z [::racetrack::stage::height $stage $s]
        set i 0
        foreach g [dict get $stage gaps] {
            set lip [dict get $g lip]
            if {$s0 < $lip && $lip <= $s} {
                dict set car air 1
                dict set car gap $i
                dict set car vz [expr {$v * sin([Ramp])}]
                dict set car z [::racetrack::stage::height $stage $lip]
                dict lappend car events {jump}
                break
            }
            incr i
        }
        if {abs($d) > $OFF} { return [Reset $car $stage $s off] }
    }

    # gates crossed
    set s [dict get $car s]
    set gates [dict get $car gates]
    set i 0
    foreach g $gates {
        if {[dict get $g state] eq "open" && $s0 < [dict get $g s] && [dict get $g s] <= $s} {
            if {abs([dict get $car d] - [dict get $g d]) <= $GATE_HALF} {
                dict set g state through
                dict set car bonus [expr {[dict get $car bonus] + $GATE_BONUS}]
            } else {
                dict set g state missed
                dict set car penalty [expr {[dict get $car penalty] + $GATE_MISS}]
            }
            lset gates $i $g
            dict lappend car events [list gate [dict get $g label] [dict get $g state]]
        }
        incr i
    }
    dict set car gates $gates

    # the finish, the end of the run-off
    set fin [dict get $stage finish]
    if {![dict get $car finished] && $s0 < $fin && $fin <= $s} {
        dict set car finished 1
        dict lappend car events [list finish [run_time $car]]
    }
    if {$s >= $len} {
        dict set car s $len
        dict set car v 0.0
    }
    return $car
}

package provide racetrack::physics 0.1.0
