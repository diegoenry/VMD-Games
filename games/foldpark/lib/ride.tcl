# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::ride — the ride along a track: the rider's seat frames
# (rideCamera.js), the cart's physics (stepCoasterPhysics in coasterMath.js)
# and the cameras of coasterScene.js's updateCartAndCamera, without touch
# or motion look. Poses are in the structure's Ångström space:
#   {eye {x y z} right {…} up {…} back {…}}
# (a chase pose also keeps its world-space damping state in keys that begin
# with _).

package require Tcl 8.6-
package require foldpark::vec 0.1
package require foldpark::track 0.1

namespace eval ::foldpark::ride {
    namespace import ::foldpark::vec::*
    variable SEAT_OFFSET {0 1.12 -0.10}
    variable COCKPIT_PITCH -0.10
    variable CHASE_OFFSET {0 3.1 5.8}
    variable CHASE_PITCH -0.32
    variable CHASE_TIME 0.12
    variable TRAIL 2.85
}

# The seat's orientation at every sample, filtered along the track so that
# it does not depend on speed (buildSeatFrames). progress: a kit progress command.
proc ::foldpark::ride::seat_frames {track {progress ""}} {
    set M [dict get $track M]
    set closed [dict get $track closeLoop]
    set ds [dict get $track ds]
    set frames {}
    foreach t [dict get $track tangents] b [dict get $track binormals] n [dict get $track normals] {
        lappend frames [q_norm [q_from_basis $b $n [mul $t -1]]]
    }
    # (a chromosome's seat turns more slowly)
    set span 1
    if {[dict get $track chain isChromosome]} { set span [expr {1.35 + 0.9 * [dict get $track smoothing]}] }
    foreach radius {0.4 0.85 1.45 2.2 2.7} {
        set step [clamp [jsround [expr {$radius * $span / $ds}]] 1 [expr {max(1, $M / 8)}]]
        set step [expr {entier($step)}]
        set next {}
        for {set i 0} {$i < $M} {incr i} {
            if {$i % 512 == 0} { vmdkit tick $progress 10 10 }
            if {$closed} {
                set a [expr {($i - $step + $M) % $M}]
                set b [expr {($i + $step) % $M}]
            } else {
                set a [expr {max(0, $i - $step)}]
                set b [expr {min($M - 1, $i + $step)}]
            }
            set q [lindex $frames $i]
            set left [q_slerp $q [lindex $frames $a] 0.5]
            set right [q_slerp $q [lindex $frames $b] 0.5]
            lappend next [q_slerp $left $right 0.5]
        }
        set frames $next
    }
    return $frames
}

# The seat's orientation a little ahead of progress u (sampleSeatFrame):
# lookAhead m, "" for the website's 0.55, or 1.0 on a chromosome.
proc ::foldpark::ride::seat_at {track frames progress {lookAhead ""}} {
    set chromosome [dict get $track chain isChromosome]
    if {$lookAhead eq ""} { set lookAhead [expr {$chromosome ? 1.0 : 0.55}] }
    set M [dict get $track M]
    set closed [dict get $track closeLoop]
    set ahead [expr {$progress + $lookAhead / [dict get $track totalLength]}]
    if {$closed} {
        set u [emod $ahead 1]
        set f [expr {$u * $M}]
    } else {
        set u [clamp $ahead 0 1]
        set f [expr {$u * ($M - 1)}]
    }
    set i [expr {entier(floor($f))}]
    if {$closed} { set next [expr {($i + 1) % $M}] } else { set next [expr {min($i + 1, $M - 1)}] }
    set t [expr {$f - $i}]
    if {!$chromosome} { return [q_slerp [lindex $frames $i] [lindex $frames $next] $t] }
    # a cubic through four samples, each quaternion on its neighbour's side
    if {$closed} {
        set prev [expr {($i - 1 + $M) % $M}]
        set after [expr {($next + 1) % $M}]
    } else {
        set prev [expr {max(0, $i - 1)}]
        set after [expr {min($M - 1, $next + 1)}]
    }
    set a [lindex $frames $prev]
    set b [lindex $frames $i]
    set c [lindex $frames $next]
    set d [lindex $frames $after]
    set signC [expr {[q_dot $b $c] < 0 ? -1 : 1}]
    set t2 [expr {$t * $t}]
    set t3 [expr {$t2 * $t}]
    set wa [expr {-0.5 * $t * (1 - $t) ** 2 * ([q_dot $a $b] < 0 ? -1 : 1)}]
    set wb [expr {1 + 0.5 * (3 * $t3 - 5 * $t2)}]
    set wc [expr {0.5 * ($t + 4 * $t2 - 3 * $t3) * $signC}]
    set wd [expr {-0.5 * $t2 * (1 - $t) * $signC * ([q_dot $c $d] < 0 ? -1 : 1)}]
    q_norm [lmap qa $a qb $b qc $c qd $d { expr {$wa * $qa + $wb * $qb + $wc * $qc + $wd * $qd} }]
}

# One step of the cart (stepCoasterPhysics): state is
# {u … v … appliedMultiplier … gForce … isOnLift …}, a new one {u 0};
# speed is the rider's multiplier; mode is "physics" (gravity, lifts, drag
# and the bends' limits) or "constant" (the website's Cruise: the cruise
# speed throughout). Returns {state S reachedEnd 0|1}. sample: the track's
# sample at the state's u (track::sample), from a caller that has it.
proc ::foldpark::ride::step {track state dt speed {mode physics} {sample ""}} {
    if {$mode ni {physics constant}} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "ride mode \"$mode\": must be physics or constant"
    }
    set target [expr {double($speed)}]
    if {[dict exists $state appliedMultiplier]} {
        set previousMultiplier [dict get $state appliedMultiplier]
    } else {
        set previousMultiplier $target
    }
    if {abs($target - $previousMultiplier) < 0.001} {
        set mult $target
    } else {
        set mult [damp $previousMultiplier $target 9 $dt]
    }
    dict set state appliedMultiplier $mult
    set base [expr {17.5 * $mult}]
    if {![dict size $sample]} { set sample [::foldpark::track::sample $track [dict get $state u]] }
    set meta [dict get $sample meta]
    set tangentY [lindex [dict get $sample tangent] 1]
    if {[dict exists $state v] && [dict get $state v] != 0} {
        set previousSpeed [expr {[dict get $state v] * ($mult / $previousMultiplier)}]
    } else {
        set previousSpeed $base
    }
    set speed $previousSpeed
    set inLoop [expr {[dict get $meta loopWeight] > 0.25}]
    set isLift [dict get $meta isLift]
    set closed [dict get $track closeLoop]
    if {$mode eq "constant"} {
        set speed $base
    } else {
        set speed [PhysicsSpeed $track $sample $speed $previousSpeed $base $mult $dt]
    }

    set nextU [expr {[dict get $state u] + ($speed * $dt) / max(1, [dict get $track totalLength])}]
    set reachedEnd 0
    if {$closed} {
        set nextU [expr {fmod(fmod($nextU, 1) + 1, 1)}]
    } elseif {$nextU >= 1} {
        set nextU 1.0
        set reachedEnd 1
    }
    set up [addscaled [mul [dict get $sample curvature] [expr {$speed * $speed}]] {0 1 0} 9.81]
    set gForce [clamp [expr {[dot $up [dict get $sample normal]] / 9.81}] -1.5 5.5]
    if {[dict exists $state gForce]} { set gPrev [dict get $state gForce] } else { set gPrev 1.0 }
    dict set state u $nextU
    dict set state v $speed
    dict set state gForce [flerp $gPrev $gForce [expr {min(1, $dt * 10)}]]
    dict set state isOnLift [expr {$isLift || ($mode eq "physics" && !$inLoop && $tangentY > 0.25 && $speed <= $base * 0.72)}]
    dict create state $state reachedEnd $reachedEnd
}

# The physics mode's new speed (stepCoasterPhysics's gravity, lift, drag,
# limits and bends): speed is the speed carried over, base the cruise speed.
proc ::foldpark::ride::PhysicsSpeed {track sample speed previousSpeed base mult dt} {
    set meta [dict get $sample meta]
    set tangentY [lindex [dict get $sample tangent] 1]
    set g [expr {9.81 * 1.35}]
    set inLoop [expr {[dict get $meta loopWeight] > 0.25}]
    set isLift [dict get $meta isLift]
    if {$inLoop} { set climb 0.92 } else { set climb 0.68 }
    if {$isLift || ($tangentY > 0.18 && $speed < $base * $climb)} {
        if {$inLoop} {
            set f 0.96
        } elseif {$isLift} {
            set f 0.92
        } else {
            set f 0.70
        }
        set liftSpeed [expr {$base * $f}]
        set speed [flerp $speed [expr {max($speed, $liftSpeed)}] [expr {min(1, $dt * 4.5)}]]
    } else {
        set slope [expr {-$g * $tangentY * $mult}]
        set drag [expr {0.22 * ($speed - $base * 1.15)}]
        set speed [expr {$speed + ($slope - $drag) * $dt}]
    }
    if {$inLoop} { set floor 11.5 } else { set floor 5.5 }
    set minSpeed [expr {max(3.5, $floor * $mult)}]
    set maxSpeed [expr {52.0 * max(0.6, $mult)}]
    set speed [clamp $speed $minSpeed $maxSpeed]
    set M [dict get $track M]
    set closed [dict get $track closeLoop]
    if {$closed} { set span $M } else { set span [expr {$M - 1}] }
    set distance [expr {[dict get $sample u] * $span}]
    set i [expr {entier(floor($distance))}]
    if {$closed} { set next [expr {($i + 1) % $M}] } else { set next [expr {min($i + 1, $M - 1)}] }
    set bends [dict get $track bendSpeeds]
    set bendSpeed [expr {[flerp [lindex $bends $i] [lindex $bends $next] [expr {$distance - $i}]] * $mult}]
    set stepScale [expr {$dt * $mult * $mult}]
    expr {min($speed, max($bendSpeed, $previousSpeed - 6 * $stepScale), $previousSpeed + 9 * $stepScale)}
}

proc ::foldpark::ride::Pose {track pos quat} {
    foreach {right up back} [q_basis $quat] break
    dict create eye [::foldpark::track::to_angstrom $track $pos] right $right up $up back $back
}

# The front seat at u: the seat's frame, the eye 1.12 m above it, looking a
# little down. lead: the track's sample at u, from a caller that has it.
proc ::foldpark::ride::cockpit_pose {track frames u {lead ""}} {
    variable SEAT_OFFSET
    variable COCKPIT_PITCH
    if {![dict size $lead]} { set lead [::foldpark::track::sample $track $u] }
    set seat [seat_at $track $frames $u]
    set eye [add [dict get $lead position] [q_rotate $seat $SEAT_OFFSET]]
    Pose $track $eye [q_mul $seat [q_axis_x $COCKPIT_PITCH]]
}

# -expm1(-x), accurate for small x (Tcl has no expm1).
proc ::foldpark::ride::OneMinusExp {x} {
    if {abs($x) < 1e-5} { return [expr {$x - $x * $x / 2 + $x * $x * $x / 6}] }
    expr {1 - exp(-$x)}
}

# Behind and above the cart at u, aimed from the second car's heading. With
# the pose before (prev) and the time since (dt), the camera follows with the
# website's exponential damping; without, it is placed at once. lead: the
# track's sample at u, from a caller that has it.
proc ::foldpark::ride::chase_pose {track frames u {prev ""} {dt 0} {lead ""}} {
    variable CHASE_OFFSET
    variable CHASE_PITCH
    variable CHASE_TIME
    variable TRAIL
    if {![dict size $lead]} { set lead [::foldpark::track::sample $track $u] }
    set uTrail [expr {$u - $TRAIL / max(10, [dict get $track totalLength])}]
    if {![dict get $track closeLoop]} { set uTrail [expr {max(0, $uTrail)}] }
    set seat [seat_at $track $frames $uTrail 0]
    set targetPos [add [q_rotate $seat $CHASE_OFFSET] [dict get $lead position]]
    set targetQuat [q_mul $seat [q_axis_x $CHASE_PITCH]]
    if {$prev eq "" || ![dict exists $prev _pos]} {
        set pos $targetPos
        set quat $targetQuat
    } elseif {$dt > 0} {
        set elapsed [expr {$dt / $CHASE_TIME}]
        set gain [OneMinusExp $elapsed]
        if {$elapsed < 1e-4} { set fraction 0.5 } else { set fraction [expr {1 / $gain - 1 / $elapsed}] }
        set stepPos [lerp [dict get $prev _stepPos] $targetPos $fraction]
        set stepQuat [q_slerp [dict get $prev _stepQuat] $targetQuat $fraction]
        set pos [lerp [dict get $prev _pos] $stepPos $gain]
        set quat [q_slerp [dict get $prev _quat] $stepQuat $gain]
    } else {
        set pos [dict get $prev _pos]
        set quat [dict get $prev _quat]
    }
    set pose [Pose $track $pos $quat]
    dict set pose _pos $pos
    dict set pose _quat $quat
    dict set pose _stepPos $targetPos
    dict set pose _stepQuat $targetQuat
    return $pose
}

# Where the cart is at u, for drawing it: {position right up forward} in Å.
# s: the track's sample at u, from a caller that has it.
proc ::foldpark::ride::cart_frame {track u {s ""}} {
    if {![dict size $s]} { set s [::foldpark::track::sample $track $u] }
    dict create position [::foldpark::track::to_angstrom $track [dict get $s position]] \
        right [dict get $s binormal] up [dict get $s normal] forward [dict get $s tangent]
}

package provide foldpark::ride 0.1.0
