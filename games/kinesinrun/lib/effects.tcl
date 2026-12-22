# kinesinrun::effects — the answers to what happens: sparks, dust, pieces, trails and the
# light at the edge of the picture; the blows to the view go to the camera. It listens to
# the events of the rules and changes nothing in the game. Only paint speaks to VMD.
#
# A bit is {born life place speed fall radius hue glow home}: it flies from its place,
# falls (m/s2, towards the track), shrinks to nothing over its life; home 1 flies to the
# counter of pickups at the upper left instead.

package require Tcl 8.6-
package require kinesinrun::course 0.1
package require kinesinrun::camera 0.1
package require kinesinrun::stage 0.1

namespace eval ::kinesinrun::effects {
    variable MOST 150          ;# shapes at once
    variable FLASHES 3         ;# in any second
    variable S
    array set S {t 0.0 bits {} flash 0.0 flashhue hazard flashes {} seed 1 trail 0.0 out {0 1 0} calm 0}
}

proc ::kinesinrun::effects::reset {} {
    variable S
    array set S {t 0.0 bits {} flash 0.0 flashes {} seed 1 trail 0.0}
}
proc ::kinesinrun::effects::calm {on} { variable S; set S(calm) $on; ::kinesinrun::camera::calm $on }

# A number from -1 to 1, the same ones after each reset, so that a replay looks alike.
proc ::kinesinrun::effects::Any {} {
    variable S
    set S(seed) [expr {($S(seed) * 16807) % 2147483647}]
    expr {$S(seed) / 1073741823.5 - 1}
}

proc ::kinesinrun::effects::Bit {place speed life radius hue {glow 0} {fall 0} {home 0}} {
    variable S
    variable MOST
    lappend S(bits) [list $S(t) $life $place $speed $fall $radius [::kinesinrun::stage::hue $hue] $glow $home]
    if {[llength $S(bits)] > $MOST} { set S(bits) [lrange $S(bits) end-[expr {$MOST - 1}] end] }
}

# n bits from a place, thrown away from the track at up to v m/s, and along at f m/s.
proc ::kinesinrun::effects::Burst {n place stand v along life radius hue {glow 0} {fall 9}} {
    lassign $stand - out side fwd
    for {set i 0} {$i < $n} {incr i} {
        set speed [::kinesinrun::camera::Move {0 0 0} $side [expr {$v * [Any]}] $out [expr {$v * (0.55 + 0.45 * [Any])}] $fwd [expr {$along + 0.6 * $v * [Any]}]]
        Bit $place $speed [expr {$life * (0.8 + 0.2 * [Any])}] [expr {$radius * (0.75 + 0.25 * [Any])}] $hue $glow $fall
    }
}

# The edge of the picture lights up, if it has not done so too often.
proc ::kinesinrun::effects::Flash {hue} {
    variable S
    variable FLASHES
    if {$S(calm)} return
    set S(flashes) [lmap t $S(flashes) { if {$t <= $S(t) - 1.0} continue; set t }]
    if {[llength $S(flashes)] >= $FLASHES} return
    lappend S(flashes) $S(t)
    set S(flash) 1.0
    set S(flashhue) $hue
}
proc ::kinesinrun::effects::flash {} { variable S; return $S(flash) }
proc ::kinesinrun::effects::flash_hue {} { variable S; return $S(flashhue) }

# An event of the rules, at a state, on a path.
proc ::kinesinrun::effects::heard {event st p} {
    variable S
    set s [dict get $st s]
    set y [dict get $st y]
    set stand [::kinesinrun::camera::Stand $p $s [dict get $st x]]
    lassign $stand feet out side fwd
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
            lassign $event - kind lane high
            set hue [dict get {gold gold atp atp shield shield magnet magnet spring spring boots pale} $kind]
            lassign [::kinesinrun::camera::Stand $p $s $lane] place o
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
            lassign [::kinesinrun::camera::Stand $p [dict get $st s] [dict get $st x]] feet out side fwd
            set S(out) $out
            Bit [::kinesinrun::camera::Move $feet $out [expr {[dict get $st y] + 0.4 + 0.5 * [Any]}] $side [expr {0.75 * [Any]}] $fwd -0.4] {0 0 0} 0.42 0.10 atp 1
        }
    }
}

# What is to be drawn, for a pose of the camera: {radius hue place glow} each.
proc ::kinesinrun::effects::shapes {pose} {
    variable S
    lassign $S(out) ox oy oz
    set goal [::kinesinrun::camera::Move [dict get $pose eye] [dict get $pose back] -7.0 [dict get $pose right] -5.4 [dict get $pose up] 3.2]
    set shapes {}
    foreach b $S(bits) {
        lassign $b born life place speed fall radius hue glow home
        set t [expr {$S(t) - $born}]
        if {$t >= $life} continue
        lassign $place x y z
        lassign $speed u v w
        set g [expr {0.5 * $fall * $t * $t}]
        set at [list [expr {$x + $u * $t - $ox * $g}] [expr {$y + $v * $t - $oy * $g}] [expr {$z + $w * $t - $oz * $g}]]
        set k [expr {double($t) / $life}]
        if {$home} {
            set at [::kinesinrun::camera::Mix $at $goal [expr {$k * $k * (3 - 2 * $k)}]]
            set r [expr {$radius * (1 - 0.55 * $k)}]
        } else { set r [expr {$radius * (1 - $k * $k)}] }
        lappend shapes [list $r $hue $at $glow]
    }
    return $shapes
}

# The two molecules they are drawn in: lit ones, and those that give light.
proc ::kinesinrun::effects::mols {} {
    list [::kinesinrun::stage::made bits "Kinesin Run dust"] [::kinesinrun::stage::made sparks "Kinesin Run sparks"]
}
proc ::kinesinrun::effects::paint {pose} {
    lassign [mols] m g
    foreach {x material} [list $m $::kinesinrun::stage::SURFACE $g $::kinesinrun::stage::GLOW] {
        graphics $x delete all
        graphics $x materials on
        graphics $x material $material
    }
    foreach shape [shapes $pose] {
        lassign $shape r hue at glow
        set x [lindex [list $m $g] $glow]
        graphics $x color $hue
        graphics $x sphere $at radius $r resolution 7
    }
}

package provide kinesinrun::effects 0.1.0
