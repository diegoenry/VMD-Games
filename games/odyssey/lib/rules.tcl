# odyssey::rules — one leg of the rescue, a step at a time (pure Tcl). press and step take a
# state and give {state events}; the events say what happened, for whoever shows it. The
# numbers are those of the game's first version, held to it by recorded runs
# (tests/t0/today.tcl).
#
# A state: course level, s x y (Finch's place), vx vy throttle, seconds points made crashes
# lives (shields) guard (s still safe after a hit) cool (s until the next decoy) air, events
# (the layout), next (the thing to come), route, towing, over ("" done lost), reason, speed
# length quota wants.
#
# Events: {thrust x y} faster slower {took kind i} {decoy i} {nope steer|aim|closer|recharging}
# {passed kind i room} {through kind i room} {missed kind i} {hit cell|drone|valve|wall i}
# lastshield {fork side} airlow beat {lost air|shields|exit} done

package require Tcl 8.6-
package require odyssey::legs 0.1

namespace eval ::odyssey::rules {
    namespace export new press step thing
    variable LOW 8.0           ;# s of air: running low
    variable BEAT 3.5          ;# radians/s of the heart
}

# Leg course at a level (0 1 2), with shields left and air saved from the last one.
proc ::odyssey::rules::new {course level seed shields reserve} {
    set leg [::odyssey::legs::leg $course]
    dict create course $course level $level s 0.0 x 0.0 y 0.0 vx 0.0 vy 0.0 throttle 1.0 seconds 0.0 \
        points 0 made 0 crashes 0 lives $shields guard 0 cool 0 \
        air [expr {($course == 6 ? 21 : 31) - 2 * $level + $reserve}] \
        events [::odyssey::legs::plan $course $seed] next 0 route "" towing [expr {$course == 6}] over "" reason "" \
        speed [expr {3.9 + 0.55 * $level + ($course == 4 ? 0.55 : 0)}] \
        length [dict get $leg length] quota [dict get $leg quota] wants [dict get $leg wants]
}

# Thing i where it is now: {kind d x y radius err}, d how far ahead, err how far Finch is
# from its middle; "" when there is none.
proc ::odyssey::rules::thing {st i} {
    set event [lindex [dict get $st events] $i]
    if {[lindex $event 0] eq ""} { return "" }
    foreach {kind at x y} $event break
    set d [expr {$at - [dict get $st s]}]
    set t [expr {[dict get $st seconds] + $i * 1.71}]
    set level [dict get $st level]
    switch $kind {
        cell {
            set x [expr {$x + 0.72 * sin($t)}]
            set y [expr {$y + 0.56 * cos(0.7 * $t)}]
            set r 1.65
        }
        drone {
            set x [expr {$x + 1.45 * sin(1.4 * $t)}]
            set y [expr {$y + 0.95 * cos($t)}]
            set r 2.05
        }
        valve { set r [expr {1.75 + 1.10 * sin(2.1 * $t) - 0.1 * $level}] }
        exit { set r 2.25 }
        fork { set r 0 }
        default { set r [expr {1.85 - 0.18 * $level}] }
    }
    list $kind $d $x $y $r [expr {hypot($x - [dict get $st x], $y - [dict get $st y])}]
}

# A key: left right up down act faster slower.
proc ::odyssey::rules::press {st key} {
    if {[dict get $st over] ne ""} { return [list $st {}] }
    switch $key {
        left { Thrust $st -1 0 }
        right { Thrust $st 1 0 }
        up { Thrust $st 0 1 }
        down { Thrust $st 0 -1 }
        faster { Throttle $st 1.4 faster }
        slower { Throttle $st 0.7 slower }
        act { Act $st }
        default { list $st {} }
    }
}
proc ::odyssey::rules::Thrust {st x y} {
    set kick [expr {[dict get $st towing] ? 2.1 : 3.6}]
    foreach k {vx vy} d [list $x $y] { dict set st $k [expr {max(-7, min(7, [dict get $st $k] + $kick * $d))}] }
    list $st [list [list thrust $x $y]]
}
proc ::odyssey::rules::Throttle {st by event} {
    dict set st throttle [expr {min(1.85, max(0.32, [dict get $st throttle] * $by))}]
    list $st [list $event]
}
proc ::odyssey::rules::Act {st} {
    set i [dict get $st next]
    # (all "" when there is no thing: the {} at the end is for that)
    foreach {kind d x y r err} [list {*}[thing $st $i] {}] break
    if {$kind eq "valve"} { return [Throttle $st 0.7 slower] }
    set no ""
    if {$kind ni {log kit air drone kite}} { set no steer } \
        elseif {$kind eq "drone" && [dict get $st cool] > 0} { set no recharging } \
        elseif {$d > 10} { set no closer } \
        elseif {$kind ne "drone" && $err > $r} { set no aim }
    if {$no ne ""} { return [list $st [list [list nope $no]]] }
    switch $kind {
        drone { dict set st cool [expr {[dict get $st course] == 4 ? 10.0 : 3.0}] }
        air { dict set st air [expr {[dict get $st air] + 6}] }
        kite { dict set st towing 1 }
    }
    if {$kind eq [dict get $st wants]} { dict incr st made }
    dict incr st points 125
    dict incr st next
    if {$kind eq "drone"} { return [list $st [list [list decoy $i]]] }
    list $st [list [list took $kind $i]]
}

# A hit, in a step's own variables; what it says.
proc ::odyssey::rules::Hit {what i} {
    foreach v {guard crashes lives over reason} { upvar 1 $v $v }
    if {$guard > 0} { return {} }
    incr crashes
    incr lives -1
    set guard 1.5
    set said [list [list hit $what $i]]
    if {$lives == 1} { lappend said lastshield }
    if {$lives < 1} { set over lost; set reason shields; lappend said {lost shields} }
    return $said
}

# dt seconds on (at most 0.05).
proc ::odyssey::rules::step {st dt} {
    variable LOW
    variable BEAT
    if {[dict get $st over] ne ""} { return [list $st {}] }
    set said {}
    dict with st {
        set cool [expr {max(0, $cool - $dt)}]
        set guard [expr {max(0, $guard - $dt)}]
        set was [expr {int($BEAT * $seconds / 6.283185307)}]
        set seconds [expr {$seconds + $dt}]
        if {int($BEAT * $seconds / 6.283185307) > $was} { lappend said beat }
        set throttle [expr {1 + ($throttle - 1) * exp(-$dt / 2.1)}]
        set had $air
        set air [expr {$air - $dt * (1 + 0.25 * max(0, $throttle - 1))}]
        if {$had >= $LOW && $air < $LOW} { lappend said airlow }
        if {$air <= 0} {
            set over lost
            set reason air
            lappend said {lost air}
        }
    }
    unset was had
    if {[dict get $st over] ne ""} { return [list $st $said] }
    dict with st {
        set s [expr {$s + $dt * $speed * $throttle * (1 + 0.15 * sin($BEAT * $seconds))}]
        set x [expr {$x + $dt * $vx}]
        set y [expr {$y + $dt * $vy}]
        set slows [expr {exp(-$dt * ($towing ? 1.8 : 3.2))}]
        set vx [expr {$vx * $slows}]
        set vy [expr {$vy * $slows}]
        # (in Silent Running a current to the side, that turns every 13 units)
        if {$course == 4} { set x [expr {$x + 0.85 * $dt * sin(acos(-1) * $s / 13.0)}] }
        set rho [expr {hypot($x, $y)}]
        if {$rho > 4.75} {
            set x [expr {4.45 * $x / $rho}]
            set y [expr {4.45 * $y / $rho}]
            set vx [expr {-0.45 * $vx}]
            set vy [expr {-0.45 * $vy}]
            lappend said {*}[Hit wall -1]
        }
    }
    foreach {kind d - - r err} [list {*}[thing $st [dict get $st next]] {}] break
    if {$kind ne "" && $d <= 0 && [dict get $st over] eq ""} {
        set i [dict get $st next]
        set room [expr {$err - $r}]
        dict with st {
            incr next
            switch $kind {
                cell - drone {
                    if {$room < 0} { lappend said {*}[Hit $kind $i] } else {
                        if {$kind eq "drone" && $course == 4} { incr made }
                        incr points 60
                        lappend said [list passed $kind $i $room]
                    }
                }
                fork {
                    set route [expr {$x > 0 ? "rapids" : "shelter"}]
                    lappend said [list fork $route]
                }
                valve - exit {
                    if {$room <= 0} {
                        if {$kind eq "exit" || $course == 1} { incr made }
                        incr points 150
                        lappend said [list through $kind $i [expr {-$room}]]
                    } elseif {$kind eq "exit"} {
                        set over lost
                        set reason exit
                        lappend said {lost exit}
                    } else { lappend said {*}[Hit valve $i] }
                }
                default { lappend said [list missed $kind $i] }
            }
        }
    }
    if {[dict get $st s] >= [dict get $st length] && [dict get $st over] eq ""} {
        dict with st {
            set over done
            incr points [expr {int(10 * $air) + ($course == 4 ? 400 : 0)}]
            set points [expr {$points * ($level + 1)}]
        }
        lappend said done
    }
    list $st $said
}

package provide odyssey::rules 0.1.0
