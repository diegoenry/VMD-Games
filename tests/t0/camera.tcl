# T0 · the race's cameras (racetrack::drive::pose): behind the car along the
# road, round a loop without a jolt, level on a straight.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests residues.tcl]
package require racetrack
testkit begin camera
set D ::racetrack::drive
set residues [rtest::residues 1MBN.pdb]
set c [::racetrack::car::ready [::racetrack::circuit::build $residues [lrepeat [llength $residues] 0.0]]]
proc angle {a b} { expr {57.2958 * acos(max(-1.0, min(1.0, [::racetrack::fp::vec::dot [::racetrack::fp::vec::norm $a] [::racetrack::fp::vec::norm $b]])))} }
proc car_at {s v args} { dict merge [::racetrack::car::new 9] [list s [expr {double($s)}] v [expr {double($v)}]] $args }

# on the start straight
set p [${D}::pose chase $c [car_at 20 30]]
lassign [::racetrack::circuit::frame_at $c 20] pos fw up
set d [::racetrack::fp::vec::sub [dict get $p eye] $pos]
testkit near "camera_level: 7 m behind" [::racetrack::fp::vec::dot $d $fw] -7 0.1
testkit near "camera_level: 2.8 m up" [::racetrack::fp::vec::dot $d $up] 2.8 0.1
testkit near "camera_level: looking 6 m ahead" [::racetrack::fp::vec::dot [::racetrack::fp::vec::sub [dict get $p target] $pos] $fw] 6 0.1
testkit near "camera_level: upright" [angle [dict get $p up] {0 0 1}] 0 0.1
set p [${D}::pose cockpit $c [car_at 20 30 d 1.5]]
testkit near "camera_cockpit: at the driver's eye" [::racetrack::fp::vec::dist [dict get $p eye] [::racetrack::fp::vec::addscaled [::racetrack::circuit::on $c 20 1.5] {0 0 1} 1.15]] 0 1e-6

# round each loop at 30 m/s, the throttle held by the boost
foreach o [dict get $c stands] {
    lassign $o - at r
    set car [car_at [expr {$at - 40}] 30 charge 1.0]
    set was ""
    set far 0.0; set turn 0.0; set off 0.0
    set i 0
    while {$i < 400 && ([dict get $car s] < $at + 40)} {
        set car [::racetrack::car::tick $car {throttle 1 brake 0 steer 0 boost 0} $c]
        dict set car v 30.0
        set p [${D}::pose chase $c $car $was [expr {1 / 60.0}]]
        if {$was ne ""} {
            set far [expr {max($far, [::racetrack::fp::vec::dist [dict get $p eye] [dict get $was eye]])}]
            set turn [expr {max($turn, [angle [dict get $p up] [dict get $was up]])}]
        }
        set at_car [::racetrack::circuit::on $c [dict get [::racetrack::car::spot $car $c] s] 0.0 [dict get [::racetrack::car::spot $car $c] phi]]
        set off [expr {max($off, [angle [::racetrack::fp::vec::sub $at_car [dict get $p eye]] [::racetrack::fp::vec::sub [dict get $p target] [dict get $p eye]]])}]
        set was $p
        incr i
    }
    testkit check "camera_round: the loop at [format %.0f $at]: the eye moves [format %.2f $far] m a tick at most" {$far <= 1.5}
    testkit check "camera_round: its up turns [format %.1f $turn]° at most" {$turn <= 12}
    testkit check "camera_round: the car within [format %.0f $off]° of where it looks" {$off <= 25}
}
# put back after a fall: the camera goes with the car, it does not fly there
set was [${D}::pose chase $c [car_at 700 30]]
set p [${D}::pose chase $c [car_at 640 18] $was [expr {1 / 60.0}]]
testkit near "camera_fall: at once behind the car" [::racetrack::fp::vec::dist [dict get $p eye] [dict get [${D}::pose chase $c [car_at 640 18]] eye]] 0 1e-6
testkit done -min 20
