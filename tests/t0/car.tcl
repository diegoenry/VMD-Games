# T0 · the car (lib/car.tcl): against the prototype's races, and by its own
# rules: throttle, corners, the inside line, grass, fence, loops, jumps, falls,
# pickups and boost, laps, whole ticks.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixture.tcl]
package require racetrack::car
testkit begin car
set R ::racetrack::car

# --- against the recordings -----------------------------------------------------------------------

# The two simplest drivers, as the prototype drives them.
proc simple_input {who car c} {
    set v [dict get $car v]
    set k 0.0
    if {[dict get $car loop] eq ""} { set k [lindex [dict get $c K] [expr {int([dict get $car s]) % [dict get $c n]}]] }
    if {$who eq "hands-off"} { return 0 }
    set asks [expr {$v * $v * $k}]
    set help [expr {0.45 * 17.0}]
    set u [expr {$asks - max(-$help, min($help, $asks)) + 6 * (-[dict get $car d] - 0.28 * [dict get $car w])}]
    if {$u > 3} { return 1 }
    if {$u < -3} { return -1 }
    return 0
}
foreach {id chain} $::rtest::FIXTURES {
    set x [rtest::fixture $id]
    set c [${R}::ready [dict filter $x key n K slope grip stands pickups]]
    foreach who {flat-out hands-off} {
        set want [dict get $x races $who]
        set car [${R}::new [dict get $x laps]]
        set queue {}
        set trace [dict get $want trace]
        set far 0.0; set fast 0.0
        set falls 0; set fences 0
        set limit [expr {60 * ([dict get $want t] + 10)}]
        for {set tick 0} {$tick < $limit && ![dict get $car finished]} {incr tick} {
            # (the recording's places: at each second, or the first tick after it on plain road)
            if {[llength $trace] && $tick / 60.0 > [lindex $trace 0 0] - 1e-6} {
                lassign [lindex $trace 0] t s d v
                set trace [lrange $trace 1 end]
                set far [expr {max($far, abs([dict get $car s] - $s), abs([dict get $car d] - $d))}]
                set fast [expr {max($fast, abs([dict get $car v] - $v))}]
            }
            set steer 0
            if {[dict get $car air] eq "" && [dict get $car down] == 0} {
                lappend queue [simple_input $who $car $c]
                if {[llength $queue] > 12} { set steer [lindex $queue 0]; set queue [lrange $queue 1 end] }
            }
            set car [${R}::tick $car [dict create throttle 1 brake 0 steer $steer boost 0] $c]
            foreach e [dict get $car events] {
                if {[lindex $e 0] eq "fell"} { incr falls; set queue {} }
                if {[lindex $e 0] eq "fence"} { incr fences }
            }
        }
        testkit near "car_matches_${id}_$who: its places, every second" $far 0 0.5
        testkit near "car_matches_${id}_$who: its speeds" $fast 0 0.1
        testkit near "car_matches_${id}_$who: its time" [lindex [dict get $car marks] end] [dict get $want t] 0.1
        testkit same "car_matches_${id}_$who: its falls and the fence" [list $falls $fences] [list [dict get $want fall] [dict get $want wall]]
    }
}

# --- by its own rules -----------------------------------------------------------------------------

# A level road n m long, curved by k, with stands and pickups.
proc plain {n k {stands {}} {pickups {}}} {
    ::racetrack::car::ready [dict create n $n K [lrepeat $n $k] slope [lrepeat $n 0.0] grip [lrepeat $n 1.0] stands $stands pickups $pickups]
}
proc input {args} { dict merge {throttle 0 brake 0 steer 0 boost 0} $args }
proc at {s v args} { dict merge [::racetrack::car::new 9] [list s [expr {double($s)}] v [expr {double($v)}]] $args }
proc drive {car in c ticks} {
    set events {}
    for {set i 0} {$i < $ticks} {incr i} { set car [::racetrack::car::tick $car $in $c]; lappend events {*}[dict get $car events] }
    dict set car events $events
}
proc heard {car what} { llength [lsearch -all -index 0 [dict get $car events] $what] }

set c [plain 5000 0.0]
set v 0.0
for {set i 0} {$i < 120} {incr i} { set v [expr {$v + (9 * (1 - ($v / 40) ** 2) - 1.5) / 60}] }
testkit near "car_throttle: 2 s from rest" [dict get [drive [at 0 0] [input throttle 1] $c 120] v] $v 1e-9
set fast [drive [at 0 0] [input throttle 1] $c 3600]
testkit check "car_throttle: never over 40 m/s" {[dict get $fast v] < 40 && [dict get $fast v] > 35}
set fast [drive [at 0 30 charge 1.0] [input throttle 1 boost 1] $c 170]
testkit check "car_boost: faster, and never over 60" {[dict get $fast v] > 45 && [dict get $fast v] < 60}
testkit near "car_boost: a full tank lasts 2.9 s" [dict get [drive [at 0 30 charge 1.0] [input throttle 1 boost 1] $c 172] charge] 0 1e-9
testkit same "car_boost: an empty tank does nothing" [dict get [drive [at 0 30] [input throttle 1 boost 1] $c 60] v] [dict get [drive [at 0 30] [input throttle 1] $c 60] v]
set slow [drive [at 0 30] [input brake 1] $c 60]
testkit near "car_brake: 21.5 m/s less in a second" [dict get $slow v] 8.5 1e-6

set bend [plain 5000 [expr {1 / 20.0}]]
set car [at 100 17]
set out 0.0
for {set i 0} {$i < 210} {incr i} {
    set car [${R}::tick $car [input throttle [expr {[dict get $car v] < 17}] steer [expr {[dict get $car d] < 0 ? 1 : 0}]] $bend]
    set out [expr {max($out, abs([dict get $car d]))}]
}
testkit check "car_corner: radius 20 at 17 m/s, steered: on the road" {$out < 3.6}
set car [drive [at 100 26] [input throttle 1 steer 1] $bend 140]
testkit check "car_corner: at 26 m/s, into the fence" {[heard $car fence] >= 1}
set left [plain 5000 [expr {1 / 25.0}]]
set times {}
foreach d {0.0 2.0} {
    set car [at 100 12]
    set i 0
    while {[dict get $car s] < 200} { dict set car d $d; dict set car w 0.0; dict set car v 12.0; set car [${R}::tick $car [input] $left]; incr i }
    lappend times $i
}
testkit near "car_inside: 2 m inside a bend of 25 m, 92% of the time" [expr {double([lindex $times 1]) / [lindex $times 0]}] 0.92 0.005

set car [drive [at 100 30 d 4.5] [input throttle 1] $c 300]
testkit near "car_grass: brought down to 7 m/s" [dict get $car v] 7.0 0.6
set car [at 100 20 d 6.45 w 8.0]
set car [${R}::tick $car [input] $c]
testkit near "car_fence: stopped at 6.5 m" [dict get $car d] 6.5 1e-9
testkit near "car_fence: 15% of the speed left" [dict get $car v] [expr {0.15 * (20 - (1.5 + 26) / 60)}] 1e-6
testkit check "car_fence: thrown back" {[dict get $car w] < 0}

# loops: the least speed that goes round, found by halving
proc round {r v args} {
    set c [plain 2000 0.0 [list [list loop 200.0 $r 100 300]]]
    set car [at 199.9 $v {*}$args]
    for {set i 0} {$i < 1200} {incr i} {
        set car [::racetrack::car::tick $car [input throttle 1 boost [expr {[dict get $car charge] > 0}]] $c]
        if {[heard $car fell]} { return 0 }
        if {[dict get $car loop] eq "" && [dict get $car s] > 201} { return 1 }
    }
    return 0
}
foreach {r want within} {6 18.7 0.5 9 22.9 0.6 12 26.5 0.6} {
    set lo 5.0; set hi 40.0
    for {set i 0} {$i < 12} {incr i} {
        set mid [expr {($lo + $hi) / 2}]
        if {[round $r $mid]} { set hi $mid } else { set lo $mid }
    }
    testkit near "car_loop_speed: a loop of $r m" $hi $want $within
    testkit same "car_loop_speed: round at 3% more, fallen at 3% less" [list [round $r [expr {1.03 * $hi}]] [round $r [expr {0.97 * $hi}]]] {1 0}
}
testkit same "car_loop_speed: boost gets round 12 m from 20 m/s" [list [round 12 20] [round 12 20 charge 1.0]] {0 1}

set jump [plain 2000 0.0 {{jump 200.0 10.0 150 300}}]
foreach {v landed} {20 1 18 0} {
    set car [drive [at 199.9 $v] [input throttle 1] $jump 60]
    testkit same "car_jump: a 10 m break at $v m/s" [list [heard $car landed] [heard $car fell]] [list $landed [expr {!$landed}]]
}
set air [drive [at 199.9 25] [input throttle 1] $jump 10]
testkit same "car_jump: in the air the pedals and the wheel change nothing" \
    [dict remove [drive $air [input throttle 1 steer 1] $jump 10] events] [dict remove [drive $air [input brake 1 steer -1] $jump 10] events]
testkit check "car_jump: above the road meanwhile" {[dict get [${R}::spot $air $jump] z] > 0.2}

set car [drive [at 199.9 10] [input throttle 1] $jump 1]
set t0 [dict get $car clock]
set i 0
while {[dict get $car down] == 0 && $i < 100} { set car [${R}::tick $car [input throttle 1] $jump]; incr i }
testkit same "car_fall: 2.5 s to wait" [dict get $car down] 150
set car [drive $car [input throttle 1] $jump 150]
testkit near "car_fall: then 60 m back" [dict get $car s] 140.0 1.0
testkit near "car_fall: rolling at 18 m/s" [dict get $car v] 18.0 0.2

set c [plain 300 0.0 {} {{50.5 2.0 7} {100.5 -2.0 8}}]
set car [drive [at 40 20 d 1.0] [input throttle 1] $c 60]
testkit same "car_pickup: taken within 1.2 m" [list [heard $car pickup] [dict get $car taken] [format %.2f [dict get $car charge]]] {1 0 0.20}
set car [drive $car [input throttle 1] $c 240]
testkit same "car_pickup: not from 3 m away" [dict get $car taken] 0
set car [dict replace $car s 45.0]
testkit same "car_pickup: not twice in a lap" [heard [drive $car [input throttle 1] $c 60] pickup] 0
set car [drive [dict replace $car s 340.0 lap 1 taken {}] [input throttle 1] $c 60]
testkit same "car_pickup: there again the next" [heard $car pickup] 1
testkit check "car_pickup: the tank holds no more than it holds" {[dict get [drive [at 40 20 charge 0.95 d 1.0] [input throttle 1] $c 60] charge] == 1.0}

set c [plain 5000 0.0]
set car [${R}::advance [at 0 20] [input throttle 1] $c 0.25]
testkit same "car_ticks: at most 6 at once, the rest dropped" [list [dict get $car clock] [dict get $car owed]] {6 0.0}
set a [at 0 20]; set b [at 0 20]
for {set i 0} {$i < 60} {incr i} { set a [${R}::advance $a [input throttle 1] $c [expr {1 / 60.0}]] }
for {set i 0} {$i < 30} {incr i} { set b [${R}::advance $b [input throttle 1] $c [expr {1 / 30.0}]] }
testkit same "car_ticks: the same by sixtieths and by thirtieths" [lmap k {s v clock} {dict get $a $k}] [lmap k {s v clock} {dict get $b $k}]

set c [plain 200 0.0]
set car [drive [dict merge [${R}::new 2] {s 0.0 v 30.0}] [input throttle 1] $c 1000]
testkit same "car_laps: two laps, then the finish once" [list [llength [dict get $car marks]] [dict get $car finished] [heard $car lap] [heard $car finish]] {2 1 2 1}
testkit near "car_laps: it stops by itself" [dict get $car v] 0 1e-9

testkit done -min 60
