# odyssey::craft — what people built: Finch, the lost Kite and the cable between them, the
# loggers, kits, tanks and patrol drones, the openings and the exit. The ships are shapes
# made once and moved; the rest is drawn anew for each picture, in two molecules: solid
# (lit) and glow (gives light of its own).

package require Tcl 8.6-
package require odyssey::rules 0.1
package require odyssey::stage 0.1
package require odyssey::camera 0.1

namespace eval ::odyssey::craft {
    variable Pulled 1.0        ;# how far Kite has come from where it lay to the cable's end
    variable Lay {0 0 0}       ;# where it lay
    variable Circle {}         ;# {cos sin} round a circle, 33 of them
    for {set i 0} {$i <= 32} {incr i} { lappend Circle [list [expr {cos($i * acos(-1) / 16)}] [expr {sin($i * acos(-1) / 16)}]] }
    unset i
}

proc ::odyssey::craft::steps {} {
    list ::odyssey::craft::Layers {::odyssey::craft::Ship finch} {::odyssey::craft::Ship kite} ::odyssey::craft::Membrane
}
proc ::odyssey::craft::Layers {} {
    foreach {key title material} [list solid "Odyssey things" $::odyssey::stage::SURFACE glow "Odyssey lights" $::odyssey::stage::GLOW] {
        ::odyssey::stage::empty [::odyssey::stage::made $key $title] $material
    }
}
proc ::odyssey::craft::Tint {m name} { graphics $m color [::odyssey::stage::hue $name] }
proc ::odyssey::craft::Rod {m a b r {res 12}} { graphics $m cylinder $a $b radius $r resolution $res filled yes }
proc ::odyssey::craft::Ball {m p r {res 12}} { graphics $m sphere $p radius $r resolution $res }

# A ship, nose to -z, about 1.5 long: Finch white and blue, Kite gold.
proc ::odyssey::craft::Ship {key} {
    set m [::odyssey::stage::made $key "Odyssey [string totitle $key]"]
    mol off $m
    ::odyssey::stage::empty $m $::odyssey::stage::SURFACE
    foreach {body trim glass} [dict get {finch {pale hull cyan} kite {gold pale violet}} $key] break
    # the hull, turned: {z radius} from nose to stern
    set was ""
    foreach {z r} {-1.02 0.02 -0.94 0.10 -0.78 0.19 -0.52 0.28 -0.20 0.335 0.14 0.33 0.40 0.27 0.52 0.20} {
        if {$was ne ""} {
            foreach {z0 r0} $was break
            Tint $m [lindex [list $body $trim] [expr {$z0 < -0.6 || $z0 >= 0.14}]]
            graphics $m cone [list 0 0 $z] [list 0 0 $z0] radius $r radius2 $r0 resolution 22
        }
        set was [list $z $r]
    }
    Tint $m $trim
    Rod $m {0 0 0.50} {0 0 0.56} 0.21 20
    # the dome
    Tint $m $glass
    foreach {z r} {-0.44 0.13 -0.32 0.17 -0.18 0.185 -0.04 0.16} { Ball $m [list 0 [expr {0.17 + 0.3 * $r}] $z] $r 16 }
    # wings, pods, fins
    foreach side {-1 1} {
        Tint $m $body
        foreach {x0 z0 x1 z1 r} {0.24 -0.22 0.62 0.12 0.045 0.24 -0.08 0.62 0.20 0.045 0.24 0.06 0.62 0.28 0.045} {
            Rod $m [list [expr {$side * $x0}] -0.03 $z0] [list [expr {$side * $x1}] -0.08 $z1] $r 10
        }
        set x [expr {$side * 0.66}]
        Tint $m $trim
        Rod $m [list $x -0.09 -0.16] [list $x -0.09 0.48] 0.125 16
        Ball $m [list $x -0.09 -0.16] 0.125 14
        Tint $m $body
        Rod $m [list $x -0.09 0.02] [list $x -0.09 0.14] 0.137 16
        Rod $m [list [expr {$side * 0.12}] 0.24 0.30] [list [expr {$side * 0.22}] 0.42 0.52] 0.035 8
    }
}

# The exit from the cell: a wall of two layers of lipids with a hole in it.
proc ::odyssey::craft::Membrane {} {
    set m [::odyssey::stage::made membrane "Odyssey membrane"]
    mol off $m
    ::odyssey::stage::empty $m $::odyssey::stage::SURFACE
    for {set j 0} {$j < 15} {incr j} {
        set r [expr {2.62 + 0.5 * $j}]
        set n [expr {int(12.4 * $r)}]
        for {set k 0} {$k < $n} {incr k} {
            set a [expr {2 * acos(-1) * ($k + 0.5 * ($j % 2)) / $n}]
            set x [expr {$r * cos($a)}]
            set y [expr {$r * sin($a)}]
            Tint $m [lindex {gold fold gold} [expr {($j + $k) % 3}]]
            graphics $m sphere [list $x $y 0.42] radius 0.24 resolution 7
            if {$j < 2} { graphics $m sphere [list $x $y -0.42] radius 0.24 resolution 7; Tint $m pale; graphics $m cylinder [list $x $y 0.3] [list $x $y -0.3] radius 0.06 resolution 5 }
        }
    }
}

# --- drawn for each picture -----------------------------------------------------------------------

proc ::odyssey::craft::Ring {m x y z r hue {thick 0.05}} {
    variable Circle
    Tint $m $hue
    set was ""
    foreach q $Circle {
        set p [list [expr {$x + $r * [lindex $q 0]}] [expr {$y + $r * [lindex $q 1]}] $z]
        if {$was ne ""} { graphics $m cylinder $was $p radius $thick resolution 6 }
        set was $p
    }
}

# The two layers emptied, for a new picture.
proc ::odyssey::craft::clean {} {
    ::odyssey::stage::empty [::odyssey::stage::id solid] $::odyssey::stage::SURFACE
    ::odyssey::stage::empty [::odyssey::stage::id glow] $::odyssey::stage::GLOW
}

# Thing i, unless it is a cell or a molecule (the worlds' own); inside: in the red cell.
proc ::odyssey::craft::thing {st i inside} {
    set m [::odyssey::stage::id solid]
    set g [::odyssey::stage::id glow]
    foreach {kind d x y r err} [::odyssey::rules::thing $st $i] break
    set z [expr {-[dict get $st s] - $d}]
    set t [dict get $st seconds]
    set blink [expr {fmod($t, 0.8) < 0.4}]
    switch $kind {
        cell { Ring $g $x $y $z $r hazard 0.028 }
        log {
            set a [expr {0.9 * $t + $i}]
            set u [list [expr {0.42 * cos($a)}] [expr {0.42 * sin($a)}] 0.12]
            Tint $m hazard
            Rod $m [vecsub [list $x $y $z] $u] [vecadd [list $x $y $z] $u] 0.24 16
            Tint $m pale
            foreach s {-1 1} { Rod $m [vecadd [list $x $y $z] [vecscale [expr {0.55 * $s}] $u]] [vecadd [list $x $y $z] [vecscale [expr {0.72 * $s}] $u]] 0.255 16 }
            Tint $g [lindex {pale cyan} $blink]
            Ball $g [vecadd [list $x $y $z] [vecscale 1.25 $u]] 0.10 8
            Ring $g $x $y $z 0.95 cyan 0.045
        }
        kit {
            Tint $m pale
            set a [expr {0.7 * $t + $i}]
            set c [expr {0.34 * cos($a)}]
            set s [expr {0.34 * sin($a)}]
            foreach q {-0.22 0 0.22} { Rod $m [list [expr {$x - $c}] [expr {$y + $q}] [expr {$z - $s}]] [list [expr {$x + $c}] [expr {$y + $q}] [expr {$z + $s}]] 0.20 10 }
            Tint $g air
            Rod $g [list $x [expr {$y - 0.30}] [expr {$z + 0.42}]] [list $x [expr {$y + 0.30}] [expr {$z + 0.42}]] 0.07 6
            Rod $g [list [expr {$x - 0.30}] $y [expr {$z + 0.42}]] [list [expr {$x + 0.30}] $y [expr {$z + 0.42}]] 0.07 6
            Ring $g $x $y $z 0.95 cyan 0.045
        }
        air {
            if {!$inside} {
                Tint $m pale
                foreach q {-0.2 0.2} {
                    Rod $m [list [expr {$x + $q}] [expr {$y - 0.38}] $z] [list [expr {$x + $q}] [expr {$y + 0.34}] $z] 0.19 14
                    Ball $m [list [expr {$x + $q}] [expr {$y + 0.34}] $z] 0.19 12
                }
                Tint $g air
                foreach q {-0.2 0.2} { Rod $g [list [expr {$x + $q}] [expr {$y - 0.12}] $z] [list [expr {$x + $q}] [expr {$y + 0.08}] $z] 0.20 14 }
            }
            Ring $g $x $y $z $r air 0.05
        }
        drone {
            Drone $x $y $z $t $blink
            Ring $g $x $y $z $r violet 0.035
        }
        valve - exit { Opening $m $g $kind $x $y $z $r $inside }
        fork {
            Ring $g -2.5 0 $z 2.1 cyan 0.07
            Ring $g 2.5 0 $z 2.1 gold 0.07
            Tint $m fold
            for {set j -6} {$j <= 6} {incr j} { Ball $m [list 0 $j $z] 0.55 10 }
        }
    }
}

# A wall across the way with a round opening, ring and all.
proc ::odyssey::craft::Opening {m g kind x y z r inside} {
    variable Circle
    if {$kind eq "exit"} {
        ::odyssey::stage::seen membrane 1
        ::odyssey::stage::put [::odyssey::stage::id membrane] [list $x $y $z]
        Ring $g $x $y [expr {$z + 0.1}] $r cyan 0.10
        # the light of the vessel beyond
        Tint $g fold
        set was ""
        foreach q $Circle {
            set p [list [expr {$x + 2.6 * [lindex $q 0]}] [expr {$y + 2.6 * [lindex $q 1]}] [expr {$z - 0.9}]]
            if {$was ne ""} { graphics $g triangle [list $x $y [expr {$z - 0.9}]] $was $p }
            set was $p
        }
        return
    }
    set was ""
    set j 0
    foreach q $Circle {
        foreach {c s} $q break
        set in [list [expr {$x + $r * $c}] [expr {$y + $r * $s}] $z]
        # (the middle of a blade, bulging towards Finch, and its foot in the wall)
        set far [expr {0.5 * ($r + 6.6)}]
        set mid [list [expr {0.5 * $x + $far * $c}] [expr {0.5 * $y + $far * $s}] [expr {$z + 0.55}]]
        set out [list [expr {6.8 * $c}] [expr {6.8 * $s}] [expr {$z - 0.5}]]
        if {$was ne ""} {
            foreach {in0 mid0 out0} $was break
            Tint $m [lindex {{fold wall} {crowdA crowdB}} $inside [expr {$j % 2}]]
            graphics $m triangle $in0 $mid0 $mid
            graphics $m triangle $in0 $mid $in
            graphics $m triangle $mid0 $out0 $out
            graphics $m triangle $mid0 $out $mid
        }
        if {$j % 4 == 0} { Tint $m gold; Rod $m $in $mid 0.05 6 }
        set was [list $in $mid $out]
        incr j
    }
    Ring $g $x $y [expr {$z + 0.05}] $r gold 0.09
}

# Drones led away by a decoy: {place way secs} each.
namespace eval ::odyssey::craft { variable Leaving {} }
proc ::odyssey::craft::forget {} { variable Leaving {}; variable Pulled 1.0 }
proc ::odyssey::craft::leave {st i} {
    variable Leaving
    foreach {- d x y} [::odyssey::rules::thing $st $i] break
    set n [expr {max(0.3, hypot($x, $y))}]
    lappend Leaving [list [list $x $y [expr {-[dict get $st s] - $d}]] [list [expr {$x / $n}] [expr {$y / $n + 0.2}]] 0.0]
}
proc ::odyssey::craft::pass {dt} {
    variable Leaving
    variable Pulled
    set Pulled [expr {min(1.0, $Pulled + $dt / 1.8)}]
    set Leaving [lmap l $Leaving { lset l 2 [expr {[lindex $l 2] + $dt}]; if {[lindex $l 2] > 1.4} continue; set l }]
}
proc ::odyssey::craft::leaving {} {
    variable Leaving
    foreach l $Leaving {
        foreach {place way secs} $l break
        foreach {x y z} $place break
        set by [expr {5.5 * $secs * $secs}]
        Drone [expr {$x + $by * [lindex $way 0]}] [expr {$y + $by * [lindex $way 1]}] [expr {$z - 7 * $secs}] [expr {3 * $secs}] 1
        # the decoy it follows
        set g [::odyssey::stage::id glow]
        Tint $g cyan
        Ball $g [list [expr {$x + 1.9 * $by * [lindex $way 0]}] [expr {$y + 1.9 * $by * [lindex $way 1]}] [expr {$z - 9 * $secs}]] 0.16 8
    }
}
proc ::odyssey::craft::Drone {x y z t blink} {
    set m [::odyssey::stage::id solid]
    set g [::odyssey::stage::id glow]
    Tint $m violet
    Ball $m [list $x $y $z] 0.62 18
    Tint $m hull
    for {set j 0} {$j < 6} {incr j} {
        set a [expr {$j * 1.0472 + 1.6 * $t}]
        set p [list [expr {$x + 1.25 * cos($a)}] [expr {$y + 1.25 * sin($a)}] $z]
        Rod $m [list $x $y $z] $p 0.07 7
        Ball $m $p 0.17 9
    }
    Tint $g hazard
    Ball $g [list $x $y [expr {$z + 0.52}]] [expr {$blink ? 0.24 : 0.17}] 10
}

# Finch at a state; its flames as long as it is fast.
proc ::odyssey::craft::finch {st t} {
    set x [dict get $st x]
    set y [dict get $st y]
    set z [expr {-[dict get $st s]}]
    set vx [dict get $st vx]
    set vy [dict get $st vy]
    set turn [::odyssey::stage::times [::odyssey::stage::turn z [expr {-5.0 * $vx}]] \
        [::odyssey::stage::times [::odyssey::stage::turn y [expr {-2.5 * $vx}]] [::odyssey::stage::turn x [expr {2.5 * $vy}]]]]
    ::odyssey::stage::seen finch 1
    ::odyssey::stage::put [::odyssey::stage::id finch] [list $x $y $z] $turn
    set g [::odyssey::stage::id glow]
    set push [dict get $st throttle]
    foreach at {{0 0 0.57} {-0.66 -0.09 0.49} {0.66 -0.09 0.49}} wide {0.15 0.09 0.09} {
        set long [expr {$wide * (2.4 + 5.0 * ($push - 0.3)) * (1 + 0.12 * sin(41 * $t + 9 * [lindex $at 0]))}]
        foreach hue {cyan pale} part {1.0 0.55} {
            Tint $g $hue
            set from [lmap row $turn a [list $x $y $z] { expr {$a + [lindex $row 0] * [lindex $at 0] + [lindex $row 1] * [lindex $at 1] + [lindex $row 2] * [lindex $at 2]} }]
            set to [lmap row $turn a [list $x $y $z] { expr {$a + [lindex $row 0] * [lindex $at 0] + [lindex $row 1] * [lindex $at 1] + [lindex $row 2] * ([lindex $at 2] + $long * $part)} }]
            graphics $g cone $from $to radius [expr {$wide * (0.45 + 0.55 * $part)}] resolution 12
        }
    }
    # still safe after a hit: a thin shell of light about it, blinking less than three times
    # a second, and not at all when calm
    if {[dict get $st guard] > 0 && ($::odyssey::camera::Calm || fmod([dict get $st guard], 0.4) > 0.16)} { Ring $g $x $y $z 0.95 cyan 0.03 }
}

# Kite lay here when the cable was thrown; it comes to the cable's end in 1.8 s (pass).
proc ::odyssey::craft::lay {place} { variable Lay $place; variable Pulled 0.0 }

# Kite, towed or waiting where thing i is; the cable.
proc ::odyssey::craft::kite {st i t} {
    variable Pulled
    variable Lay
    set z [expr {-[dict get $st s]}]
    set g [::odyssey::stage::id glow]
    if {[dict get $st towing]} {
        set nose [list [dict get $st x] [expr {[dict get $st y] - 0.12}] [expr {$z + 0.55}]]
        set at [list [expr {[dict get $st x] - 0.21 * [dict get $st vx]}] [expr {[dict get $st y] - 1.12 - 0.06 * [dict get $st vy]}] [expr {$z + 1.55}]]
        if {$Pulled < 1} {
            set w [expr {$Pulled * $Pulled * (3 - 2 * $Pulled)}]
            set at [::odyssey::camera::Mix $Lay $at $w]
        }
        # the cable, hanging a little
        Tint $g gold
        set was $nose
        set to [vecadd $at {0 0.05 -0.62}]
        for {set k 1} {$k <= 8} {incr k} {
            set u [expr {$k / 8.0}]
            set p [vecsub [::odyssey::camera::Mix $nose $to $u] [list 0 [expr {0.5 * $u * (1 - $u)}] 0]]
            graphics $g cylinder $was $p radius 0.022 resolution 6
            set was $p
        }
        set turn [::odyssey::stage::times [::odyssey::stage::turn z [expr {-3.5 * [dict get $st vx] + 4 * sin(1.3 * $t)}]] [::odyssey::stage::turn y [expr {-5 * [dict get $st vx]}]]]
    } else {
        foreach {- d x y r} [::odyssey::rules::thing $st $i] break
        set at [list $x $y [expr {$z - $d}]]
        set turn [::odyssey::stage::times [::odyssey::stage::turn z [expr {24 * sin(0.7 * $t)}]] [::odyssey::stage::turn y [expr {30 * $t}]]]
        # its beacon
        Tint $g gold
        Ball $g [vecadd $at {0 0.75 0}] [expr {0.10 + 0.14 * max(0.0, sin(5 * $t))}] 10
        Ring $g $x $y [lindex $at 2] $r gold 0.05
    }
    ::odyssey::stage::seen kite 1
    ::odyssey::stage::put [::odyssey::stage::id kite] $at $turn 0.72
}

package provide odyssey::craft 0.1.0
