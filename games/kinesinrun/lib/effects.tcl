# kinesinrun::effects — the answers to what happens: sparks, dust, pieces, trails and the
# light at the edge of the picture; the blows to the view go to the camera. It listens to
# the events of the rules and changes nothing in the game. Only paint speaks to VMD.
# The sparks themselves are the arcade part bits.

package require Tcl 8.6-
package require vmdgames::arcade 0.1
package require kinesinrun::course 0.1
package require kinesinrun::camera 0.1
package require kinesinrun::stage 0.1

::vmdgames::arcade::use bits ::kinesinrun::effects {TITLE "Kinesin Run"}

# An event of the rules, at a state, on a path.
proc ::kinesinrun::effects::heard {event st p} {
    variable S
    set s [dict get $st s]
    set y [dict get $st y]
    set stand [::kinesinrun::camera::Stand $p $s [dict get $st x]]
    foreach {feet out side fwd} $stand break
    set S(out) $out
    set body [::kinesinrun::camera::Move $feet $out [expr {$y + 1.6}]]
    switch [lindex $event 0] {
        step {
            set d [expr {[lindex $event 1] ? 0.18 : -0.18}]
            Bit [::kinesinrun::camera::Move $feet $out 0.12 $side $d $fwd 0.8] {0 0 0} 0.22 0.17 atp 1
        }
        jump { Burst 10 $feet $stand 3.4 1.5 0.5 0.15 pale }
        mega {
            Burst 18 $feet $stand 4.0 2.0 0.7 0.18 leg1 1
            ::kinesinrun::camera::pull 1
        }
        land {
            set hard [expr {min(1.0, [lindex $event 1] / 13.0)}]
            ::kinesinrun::camera::dip [expr {0.2 + 0.8 * $hard}]
            Burst [expr {4 + int(12 * $hard)}] $feet $stand [expr {2.4 + 3.2 * $hard}] 3 0.45 0.15 pale
            if {[dict get $st boost] <= 0} { ::kinesinrun::camera::pull 0 }
        }
        pickup {
            foreach {- kind lane high} $event break
            set hue [dict get {gold gold atp atp shield shield magnet magnet spring spring boots pale} $kind]
            foreach {place o} [::kinesinrun::camera::Stand $p $s $lane] break
            set place [::kinesinrun::camera::Move $place $o [expr {1.05 + 1.65 * $high}]]
            for {set i 0} {$i < 9} {incr i} {
                Bit $place [::kinesinrun::camera::Move {0 0 0} $side [expr {1.2 * [Any]}] $out [expr {1.2 * [Any]}] $fwd [Any]] [expr {0.42 + 0.03 * $i}] 0.15 $hue 1 0 1
            }
            Burst 6 $place $stand 3.2 4 0.35 0.09 $hue 1 0
        }
        hit {
            ::kinesinrun::camera::kick 1.0
            Flash hazard
            Burst 16 $body $stand 9.0 3 0.7 0.20 hazard
        }
        shielded {
            ::kinesinrun::camera::kick 0.5
            Burst 24 $body $stand 9.0 4 0.6 0.12 shield 1
        }
        smash {
            ::kinesinrun::camera::kick 0.3
            Burst 20 $body $stand 11.0 9 0.8 0.24 hazard
            Burst 12 $body $stand 9.0 9 0.6 0.11 breach 1
        }
        boost {
            ::kinesinrun::camera::pull 1
            Burst 12 $feet $stand 3.0 -4 0.5 0.13 atp 1
        }
        boostend { if {![dict get $st mega]} { ::kinesinrun::camera::pull 0 } }
        leg {
            set at [::kinesinrun::course::at $p $s]
            for {set i 0} {$i < 26} {incr i} {
                set from [::kinesinrun::course::on $at [expr {0.5 * $i}] 6.0]
                set to [::kinesinrun::course::on $at [expr {0.5 * $i}] 9.0]
                Bit $from [::kinesinrun::camera::Move [lmap a $to b $from { expr {1.6 * ($a - $b)} }] $fwd 14] 0.8 0.2 leg[lindex $event 1] 1
            }
        }
        lastlife { Flash hazard }
        won {
            Burst 40 $body $stand 7.0 5 1.5 0.17 gold 1 6
            Burst 24 $body $stand 6.0 5 1.3 0.14 leg1 1 6
        }
    }
    return ""
}

# dt seconds on.
proc ::kinesinrun::effects::step {dt st p} {
    variable S
    set S(t) [expr {$S(t) + $dt}]
    set S(flash) [expr {$S(flash) * exp(-$dt / 0.16)}]
    if {$S(flash) < 0.02} { set S(flash) 0.0 }
    set S(bits) [lmap b $S(bits) { if {$S(t) - [lindex $b 0] >= [lindex $b 1]} continue; set b }]
    if {[dict get $st boost] > 0 && [dict get $st over] eq ""} {
        set S(trail) [expr {$S(trail) + $dt}]
        while {$S(trail) > 0.014} {
            set S(trail) [expr {$S(trail) - 0.014}]
            foreach {feet out side fwd} [::kinesinrun::camera::Stand $p [dict get $st s] [dict get $st x]] break
            set S(out) $out
            Bit [::kinesinrun::camera::Move $feet $out [expr {[dict get $st y] + 0.4 + 0.5 * [Any]}] $side [expr {0.75 * [Any]}] $fwd -0.4] {0 0 0} 0.42 0.10 atp 1
        }
    }
}

package provide kinesinrun::effects 0.1.0
