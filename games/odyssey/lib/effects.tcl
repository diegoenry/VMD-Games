# odyssey::effects — the answers to what happens: jets, sparks, the oxygen on its way, and
# the light at the edge of the picture; the blows to the view go to the camera. It listens
# and changes nothing in the game. The sparks themselves are the arcade part bits.

package require Tcl 8.6-
package require vmdgames::arcade 0.1
package require odyssey::rules 0.1
package require odyssey::camera 0.1
package require odyssey::stage 0.1
package require odyssey::cell 0.1

::vmdgames::arcade::use bits ::odyssey::effects {TITLE Odyssey}

# (a place, up, to the right, ahead: how Burst wants it)
proc ::odyssey::effects::Stand {at} { list $at {0 1 0} {1 0 0} {0 0 -1} }

# Sparks round a ring that is as wide as r, going outwards.
proc ::odyssey::effects::Halo {n at r hue {out 2.5}} {
    foreach {x y z} $at break
    for {set i 0} {$i < $n} {incr i} {
        set a [expr {6.2831853 * $i / $n}]
        set c [expr {cos($a)}]
        set s [expr {sin($a)}]
        Bit [list [expr {$x + $r * $c}] [expr {$y + $r * $s}] $z] [list [expr {$out * $c}] [expr {$out * $s}] -1.5] 0.5 0.085 $hue 1
    }
}

# An event, at a state of the rules; inside: in the red cell.
proc ::odyssey::effects::heard {event st {inside 0}} {
    variable S
    set at [list [dict get $st x] [dict get $st y] [expr {-[dict get $st s]}]]
    foreach {x y z} $at break
    set v [expr {[dict get $st speed] * [dict get $st throttle]}]
    foreach {what kind i} $event break
    switch $what {
        thrust {
            foreach {- dx dy} $event break
            for {set k 0} {$k < 5} {incr k} {
                Bit [list [expr {$x - 0.3 * $dx}] [expr {$y - 0.2 * $dy}] [expr {$z + 0.2}]] \
                    [list [expr {-4.5 * $dx + 0.8 * [Any]}] [expr {-4.5 * $dy + 0.8 * [Any]}] [expr {-$v}]] 0.25 0.055 pale 1
            }
        }
        faster { Burst 10 [list $x $y [expr {$z + 0.6}]] [Stand $at] 1.6 [expr {$v - 6}] 0.4 0.07 cyan 1 0 }
        slower { foreach side {-0.5 0.5} { Burst 4 [list [expr {$x + $side}] $y [expr {$z - 0.5}]] [Stand $at] 0.9 [expr {$v + 5}] 0.3 0.06 pale 1 0 } }
        took {
            set place $at
            if {[::odyssey::rules::thing $st $i] ne ""} { foreach {- d tx ty} [::odyssey::rules::thing $st $i] break; set place [list $tx $ty [expr {$z - $d}]] }
            set hue [dict get {log cyan kit cyan air air kite gold} $kind]
            if {$kind eq "air" && $inside} {
                # the four O2 fly to Finch, and are there in 0.55 s
                foreach p [::odyssey::cell::oxygens $st $i] {
                    foreach {a b c} $p break
                    Bit $p [list [expr {($x - $a) / 0.55}] [expr {($y - $b) / 0.55}] [expr {($z - $c) / 0.55 - $v}]] 0.55 0.15 pale 1
                }
            }
            # a beam: a row of sparks from the thing to Finch
            for {set k 0} {$k < 10} {incr k} { Bit [::odyssey::camera::Mix $at $place [expr {$k / 9.0}]] [list 0 0 [expr {-$v}]] [expr {0.18 + 0.02 * $k}] 0.06 $hue 1 }
            for {set k 0} {$k < 9} {incr k} {
                Bit $place [list [expr {1.4 * [Any]}] [expr {1.4 * [Any]}] [expr {-$v}]] [expr {0.45 + 0.035 * $k}] 0.10 $hue 1 0 1
            }
        }
        passed {
            foreach {- - - room} $event break
            # (all "" when the thing is no longer there: the {} at the end is for that)
            foreach {- d tx ty r} [list {*}[::odyssey::rules::thing $st $i] {}] break
            if {$tx ne "" && $room < 0.6} { Halo 16 [list $tx $ty [expr {$z - $d}]] $r pale 1.2 } else { Burst 3 $at [Stand $at] 1.5 [expr {$v}] 0.3 0.05 pale 1 0 }
        }
        through {
            foreach {- d tx ty r} [::odyssey::rules::thing $st $i] break
            Halo 22 [list $tx $ty [expr {$z - $d}]] $r [dict get {valve gold exit cyan} $kind]
        }
        hit {
            ::odyssey::camera::kick 1.0
            Flash hazard
            Burst 18 $at [Stand $at] 5.0 $v 0.6 0.11 hazard 1 0
        }
        decoy { Burst 14 [list $x $y [expr {$z - 0.8}]] [Stand $at] 2.0 [expr {$v + 7}] 0.6 0.08 cyan 1 0 }
        focus { Halo 26 [list $x $y [expr {$z - 1}]] 1.0 cyan 5.0 }
        charge { Halo 12 $at 0.9 gold 0.8 }
        lastshield { Flash hazard }
        leg { if {$kind eq "gold"} { Burst 26 [list $x $y [expr {$z - 1.5}]] [Stand $at] 3.0 $v 0.9 0.09 gold 1 0 } }
        home { Burst 40 [list $x $y [expr {$z - 2.0}]] [Stand $at] 4.0 $v 1.4 0.10 gold 1 0 }
    }
    return ""
}

# dt seconds on; st the state shown, swift: 0 to 1, how much rushes by (a boost, the shrink).
proc ::odyssey::effects::step {dt st {swift 0} {focus 0}} {
    variable S
    set S(t) [expr {$S(t) + $dt}]
    set S(flash) [expr {$S(flash) * exp(-$dt / 0.16)}]
    if {$S(flash) < 0.02} { set S(flash) 0.0 }
    set S(bits) [lmap b $S(bits) { if {$S(t) - [lindex $b 0] >= [lindex $b 1]} continue; set b }]
    # (in a Focus they are long and cool)
    set long 3
    set hue pale
    if {$focus} { set swift [expr {max($swift, 0.4)}]; set long 8; set hue cyan }
    if {$S(calm)} { set swift 0 }
    set S(trail) [expr {$S(trail) + $dt * $swift}]
    while {$S(trail) > 0.014} {
        set S(trail) [expr {$S(trail) - 0.014}]
        set a [expr {3.1415927 * [Any]}]
        set r [expr {3.0 + 1.2 * [Any]}]
        # (some in a row make a streak)
        for {set k 0} {$k < $long} {incr k} {
            Bit [list [expr {$r * cos($a)}] [expr {$r * sin($a)}] [expr {-[dict get $st s] - 14 - 0.35 * $k}]] {0 0 26} 0.7 [expr {0.05 - 0.03 * $k / $long}] $hue 1
        }
    }
}

package provide odyssey::effects 0.1.0
