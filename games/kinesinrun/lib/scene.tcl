# kinesinrun::scene — what is seen: the track and the cell around it, built once in
# pieces of 20 m (hidden while they are built, shown while they are near), the runner and
# the objects ahead, drawn anew for each picture. Everything stands in the course's own
# space and all molecules are given one view (look), so that nothing can drift apart.
#
# Molecules: track/<n> the pieces; solid what is lit; glow what gives light of its own;
# runner the motor and its cargo.

package require Tcl 8.6-
package require kinesinrun::course 0.1
package require kinesinrun::stage 0.1
package require kinesinrun::camera 0.1

namespace eval ::kinesinrun::scene {
    variable PIECE 20.0        ;# m of track in one molecule
    variable SIGHT 54.0        ;# m ahead objects are drawn
    variable BEHIND 14.0
    variable FARTRACK 100.0    ;# m ahead the track is shown
    variable GATE 7.0          ;# m over the surface: the rings between legs
    variable S
    array set S {todo {} pieces 0 circuit {} path {} gates {} from -1 to -1}
    variable Kept              ;# an object's shapes that do not move: index → {lit light}, two lists
    array set Kept {}
}

# --- shapes --------------------------------------------------------------------------------------

proc ::kinesinrun::scene::Ball {m p r {res 10}} { graphics $m sphere $p radius $r resolution $res }
proc ::kinesinrun::scene::Rod {m a b r} { graphics $m cylinder $a $b radius $r resolution 9 filled yes }
# A molecule of shapes emptied. (delete all forgets its material too.)
proc ::kinesinrun::scene::Empty {m material} {
    graphics $m delete all
    graphics $m materials on
    graphics $m material [set ::kinesinrun::stage::$material]
}
proc ::kinesinrun::scene::Tint {m name} { graphics $m color [::kinesinrun::stage::hue $name] }

# Local axes at metre d and lane x: {place out side fwd}, the place on the surface.
proc ::kinesinrun::scene::Stand {d x} { variable S; ::kinesinrun::camera::Stand $S(path) $d $x }
proc ::kinesinrun::scene::Add {p args} {
    foreach {v by} $args { set p [lmap a $p i $v { expr {$a + $by * $i} }] }
    return $p
}

# --- built once -----------------------------------------------------------------------------------

# A circuit taken; work builds it.
proc ::kinesinrun::scene::begin {c p} {
    variable S
    variable PIECE
    variable Kept
    clear
    array unset Kept
    set S(circuit) $c
    set S(path) $p
    set length [dict get $c length]
    set S(pieces) [expr {int(ceil(($length + 24) / $PIECE))}]
    set S(todo) {}
    for {set i 0} {$i < $S(pieces)} {incr i} { lappend S(todo) $i }
    set S(from) -1
    set S(to) -1
    # where the track is open: from, to
    set S(open) {}
    foreach e [dict get $c events] {
        foreach {d kind} $e break
        if {$kind eq "gap"} { lappend S(open) [expr {$d - 1.0}] [expr {$d + 1.0}] }
        if {$kind eq "breach"} { set h [expr {0.48 * [dict get $c speed]}]; lappend S(open) [expr {$d - $h}] [expr {$d + $h}] }
    }
    set S(gates) {}
    foreach k {1 2 3 4} { lappend S(gates) [expr {$k * [dict get $c span]}] $k }
    foreach {key title material} {solid "Kinesin Run objects" SURFACE glow "Kinesin Run lights" GLOW runner "Kinesin Run runner" SURFACE} {
        Empty [::kinesinrun::stage::made $key $title] $material
    }
    return ""
}

# About ms milliseconds of building; 1 when all of it stands.
proc ::kinesinrun::scene::work {ms} {
    variable S
    set end [expr {[clock microseconds] + 1000 * $ms}]
    while {[llength $S(todo)]} {
        set i [lindex $S(todo) 0]
        set S(todo) [lrange $S(todo) 1 end]
        Piece $i
        # (which are shown is looked at again, this one too)
        set S(from) ""
        if {[clock microseconds] >= $end} break
    }
    expr {![llength $S(todo)]}
}
proc ::kinesinrun::scene::built {} { variable S; expr {1.0 - double([llength $S(todo)]) / max(1, $S(pieces))} }

proc ::kinesinrun::scene::Open {d} {
    variable S
    foreach {a b} $S(open) { if {$d > $a && $d < $b} { return 1 } }
    return 0
}

proc ::kinesinrun::scene::Piece {i} {
    variable S
    variable PIECE
    set m [::kinesinrun::stage::made track/$i "Kinesin Run track $i"]
    mol off $m
    Empty $m SURFACE
    set from [expr {$i * $PIECE - ($i == 0 ? 8 : 0)}]
    set to [expr {($i + 1) * $PIECE}]
    set span [dict get $S(circuit) span]
    set last [expr {[dict get $S(circuit) length] + 6}]
    # the microtubule: 13 rows of beads, the lane at the top at the start in the leg's colour.
    # A planted foot rests on a bead at 0.8 + 1.6 j.
    set first [expr {int(ceil(($from - 0.8) / 1.6))}]
    for {set j $first} {0.8 + 1.6 * $j < $to} {incr j} {
        set d [expr {0.8 + 1.6 * $j}]
        if {$d > $last || [Open $d]} continue
        set at [::kinesinrun::course::at $S(path) $d]
        set leg [expr {max(1, min(4, 1 + int($d / $span)))}]
        Tint $m [lindex {bead bead2} [expr {$j % 2}]]
        for {set k 1} {$k < 13} {incr k} { Ball $m [::kinesinrun::course::on $at $k -0.88] 0.88 9 }
        if {$j % 4 == 0} { Tint $m leg$leg }
        Ball $m [::kinesinrun::course::on $at 0 -0.88] 0.88 9
    }
    # specks of the cell, for the speed to be seen, and two strands of a membrane beside
    for {set j [expr {int($from * 2)}]} {$j < $to * 2} {incr j} {
        set d [expr {0.5 * $j}]
        foreach {mid r u} [::kinesinrun::course::at $S(path) $d] break
        set x [expr {($j % 2 ? -1 : 1) * (9 + 8 * abs(sin(3.1 * $j)))}]
        set y [expr {3 + 9 * cos(1.7 * $j)}]
        Tint $m [lindex {bead leg1 bead2 leg2} [expr {$j % 4}]]
        Ball $m [Add $mid $r $x $u $y] [expr {$j % 13 ? 0.055 : 0.32}] 6
        if {$j % 2} continue
        foreach sign {-1 1} {
            set x [expr {$sign * (13.2 + 1.6 * sin(0.075 * $j + 2 * $sign))}]
            set y [expr {-1.4 + 1.65 * cos($j * 0.086 + $sign)}]
            Tint $m [expr {$sign < 0 ? "leg2" : "bead2"}]
            Ball $m [Add $mid $r $x $u [expr {$y - 0.72}]] 0.33 7
            Ball $m [Add $mid $r $x $u [expr {$y + 0.72}]] 0.33 7
            graphics $m line [Add $mid $r $x $u [expr {$y - 0.72}]] [Add $mid $r $x $u [expr {$y + 0.72}]] width 2
        }
    }
    for {set j [expr {int(ceil(($from - 6) / 15.0))}]} {15 * $j + 6 < $to} {incr j} { if {$j >= 0} { Organelle $m $j [expr {15 * $j + 6}] } }
}

# A body of the cell beside the track: a coated vesicle, a stack of cisternae or a
# mitochondrion, clear of the runner, its highest jump and the camera.
proc ::kinesinrun::scene::Organelle {m i d} {
    variable S
    set n [dict get $S(circuit) n]
    foreach {feet out side fwd} [Stand $d [expr {(137 * $i + 50 * $n) * 13 / 360.0}]] break
    set at [Add $feet $out 14.5]
    switch [expr {($i + $n) % 3}] {
        0 {
            Tint $m bead2
            Ball $m $at 1.78 12
            Tint $m leg1
            for {set j 0} {$j < 21} {incr j} {
                set z [expr {($j - 10) / 10.5}]
                set r [expr {1.8 * sqrt(1 - $z * $z)}]
                Ball $m [Add $at $out [expr {$r * cos(2.4 * $j)}] $side [expr {$r * sin(2.4 * $j)}] $fwd [expr {1.8 * $z}]] 0.28 6
            }
        }
        1 {
            for {set j -1} {$j <= 1} {incr j} {
                Tint $m [lindex {leg2 magnet leg2} [expr {$j + 1}]]
                for {set k -4} {$k <= 4} {incr k} {
                    Ball $m [Add $at $side [expr {$k * 0.82}] $out [expr {1.22 * $j + 0.7 * sin(0.75 * $k)}]] 0.67 9
                }
            }
        }
        2 {
            for {set k -5} {$k <= 5} {incr k} {
                set q [Add $at $side [expr {0.63 * $k}] $out [expr {0.043 * $k * $k}]]
                Tint $m breach
                Ball $m $q [expr {1.52 - 0.025 * $k * $k}] 11
                if {abs($k) == 5} continue
                Tint $m gold
                Rod $m [Add $q $side -0.18 $out -1.29 $fwd -0.62] [Add $q $side 0.18 $out -1.29 $fwd 0.62] 0.115
            }
        }
    }
}

proc ::kinesinrun::scene::tracks {} {
    variable S
    set out {}
    for {set i 0} {$i < $S(pieces)} {incr i} { if {[::kinesinrun::stage::has track/$i]} { lappend out [::kinesinrun::stage::id track/$i] } }
    return $out
}

# The pieces near metre d shown, the others not; d "" shows them all (the flyover).
proc ::kinesinrun::scene::show {d} {
    variable S
    variable PIECE
    variable BEHIND
    variable FARTRACK
    if {$d eq ""} { set a 0; set b [expr {$S(pieces) - 1}] } else {
        set a [expr {max(0, int(($d - $BEHIND) / $PIECE))}]
        set b [expr {min($S(pieces) - 1, int(($d + $FARTRACK) / $PIECE))}]
    }
    if {$a == $S(from) && $b == $S(to) && ![llength $S(todo)]} return
    set S(from) $a
    set S(to) $b
    set i -1
    foreach m [tracks] {
        incr i
        if {$i in $S(todo)} continue
        set on [expr {$i >= $a && $i <= $b}]
        if {[molinfo $m get drawn] != $on} { if {$on} { mol on $m } else { mol off $m } }
    }
}

proc ::kinesinrun::scene::clear {} {
    variable S
    foreach k {track/* solid glow runner} { ::kinesinrun::stage::drop $k }
    set S(todo) {}
    set S(pieces) 0
}

# --- drawn for each picture -----------------------------------------------------------------------

# The camera's pose given to all that is shown, and to the panorama.
proc ::kinesinrun::scene::look {pose {more {}}} {
    set I {{1 0 0 0} {0 1 0 0} {0 0 1 0} {0 0 0 1}}
    foreach {x y z} [dict get $pose eye] break
    set center [list [list 1 0 0 [expr {-$x}]] [list 0 1 0 [expr {-$y}]] [list 0 0 1 [expr {-$z}]] {0 0 0 1}]
    set turn [::kinesinrun::camera::rotation $pose]
    # (VMD's eye is at z 2)
    set view [list $center $turn $I {{1 0 0 0} {0 1 0 0} {0 0 1 2} {0 0 0 1}}]
    foreach m [concat [tracks] [lmap k {solid glow runner} { ::kinesinrun::stage::id $k }] $more] {
        if {[molinfo $m get drawn]} { molinfo $m set {center_matrix rotate_matrix scale_matrix global_matrix} $view }
    }
    if {[::kinesinrun::stage::can panorama]} { display backgroundrotation $turn }
}

# Where a foot is, metres before the hip and over the surface: one is planted while the
# other swings.
proc ::kinesinrun::scene::Foot {s side} {
    set t [expr {fmod($s / 1.6 + $side, 2.0)}]
    if {$t < 1} { return [list [expr {0.8 - 1.6 * $t}] 0] }
    set t [expr {$t - 1}]
    list [expr {-0.8 - 1.6 * $t + 3.2 * $t * $t * (3 - 2 * $t)}] [expr {0.58 * sin(acos(-1) * $t)}]
}

# The motor and its cargo; t a clock for what turns, squash 0..1 the give of a landing.
# It draws in runner, and its lights in glow, which objects has emptied before.
proc ::kinesinrun::scene::runner {st c t {squash 0.0}} {
    variable S
    set m [::kinesinrun::stage::id runner]
    set g [::kinesinrun::stage::id glow]
    Empty $m SURFACE
    set y [dict get $st y]
    foreach {feet out side fwd} [Stand [dict get $st s] [dict get $st x]] break
    set lean [expr {0.32 * max(-1, min(1, [dict get $st lane] - [dict get $st x]))}]
    set tall [expr {1.0 - 0.42 * $squash}]
    set hip [Add $feet $out [expr {$y + 1.02 * $tall}] $side [expr {0.4 * $lean}]]
    set sway [expr {0.13 * sin([dict get $st s] * 3.927) + $lean}]
    foreach foot {0 1} {
        if {$y > 0} { set ahead [expr {0.45 - 0.9 * $foot}]; set lift 0.18 } else { foreach {ahead lift} [Foot [dict get $st s] $foot] break }
        set q [Add $feet $out [expr {$y + 0.32 + $lift}] $fwd $ahead $side [expr {($foot - 0.5) * 0.36}]]
        Tint $m [lindex {headA headB} $foot]
        Rod $m $q $hip 0.12
        Ball $m $q 0.36 14
        Ball $m [Add $q $out -0.1 $fwd 0.22] 0.26 12
        if {$lift == 0} {
            # the planted head holds ATP
            Tint $g atp
            Ball $g [Add $q $out 0.12 $fwd 0.36] 0.10 8
        }
        set prev $hip
        for {set j 1} {$j <= 12} {incr j} {
            set a [expr {0.9 * $j + acos(-1) * $foot}]
            set next [Add $hip $out [expr {0.104 * $j * $tall}] $side [expr {$j * $sway / 12 + 0.09 * cos($a)}] $fwd [expr {0.09 * sin($a)}]]
            # (in the head's colour, said above)
            Rod $m $prev $next 0.075
            set prev $next
        }
    }
    Tint $m headB
    Ball $m $hip 0.23
    set cargo [Add $hip $out [expr {1.5 * $tall}] $side $sway]
    switch [expr {[dict get $c n] % 3}] {
        0 {
            Tint $m magnet
            Ball $m $cargo 0.66 18
            Tint $m gold
            for {set j 0} {$j < 9} {incr j} {
                set a [expr {$j * 6.283 / 9 + $t}]
                Ball $m [Add $cargo $side [expr {0.6 * cos($a)}] $out [expr {0.6 * sin($a)}] $fwd -0.24] 0.13 8
            }
        }
        1 {
            Tint $m shield
            Ball $m $cargo 0.64 18
            foreach dx {-0.32 0 0.32} {
                set base [Add $cargo $side $dx $out 0.2 $fwd -0.36]
                Tint $m leg1
                Rod $m $base [Add $base $out 0.6] 0.09
                Tint $m gold
                Ball $m [Add $base $out 0.6] 0.16 8
            }
        }
        2 {
            for {set j -3} {$j <= 3} {incr j} {
                set q [Add $cargo $side [expr {0.25 * $j}] $out [expr {0.034 * $j * $j}]]
                Tint $m breach
                Ball $m $q [expr {0.5 - 0.016 * $j * $j}] 14
                Tint $m gold
                Rod $m [Add $q $side -0.05 $out -0.18 $fwd -0.42] [Add $q $side 0.05 $out 0.18 $fwd -0.42] 0.05
            }
        }
    }
    if {[dict get $st shield]} {
        Tint $g shield
        for {set j 0} {$j < 14} {incr j} {
            set a [expr {$j * 6.283 / 14 + 0.8 * $t}]
            foreach tilt {0.5 -0.5} {
                Ball $g [Add $cargo $side [expr {1.05 * cos($a)}] $out [expr {1.05 * sin($a) * 0.86}] $fwd [expr {$tilt * sin($a + $tilt)}]] 0.055 6
            }
        }
    }
    if {[dict get $st boots]} {
        Tint $g pale
        foreach dx {-0.24 0.24} { Ball $g [Add $feet $out [expr {$y + 0.16}] $side $dx] 0.15 8 }
    }
    if {[dict get $st magnet] > 0} {
        Tint $g magnet
        for {set j 0} {$j < 10} {incr j} {
            set a [expr {$j * 0.6283 - 2.4 * $t}]
            Ball $g [Add $hip $side [expr {1.5 * cos($a)}] $fwd [expr {1.5 * sin($a)}]] 0.07 6
        }
    }
    # a soft shadow's place on the track, so that a height can be read
    if {$y > 0.4 && ![Open [dict get $st s]]} {
        Tint $g leg1
        for {set j 0} {$j < 8} {incr j} {
            set a [expr {$j * 0.7854}]
            Ball $g [Add $feet $out 0.1 $side [expr {0.5 * cos($a)}] $fwd [expr {0.5 * sin($a)}]] 0.06 6
        }
    }
    return $cargo
}

# What stands ahead of the runner, and the gates. It empties solid and glow first.
proc ::kinesinrun::scene::objects {st c p t} {
    variable S
    variable SIGHT
    set m [::kinesinrun::stage::id solid]
    set g [::kinesinrun::stage::id glow]
    Empty $m SURFACE
    Empty $g GLOW
    set s [dict get $st s]
    foreach {d k} $S(gates) { if {$d > $s - 2 && $d < $s + $SIGHT + 30} { Gate $g $d $k $t } }
    set events [dict get $c events]
    for {set i [dict get $st next]} {$i < [llength $events]} {incr i} {
        set e [lindex $events $i]
        if {[lindex $e 0] - $s > $SIGHT} break
        Object $m $g $i $e $t [dict get $st s]
    }
}

# A ring of light round the track where leg k ends; the last is the delivery.
proc ::kinesinrun::scene::Gate {g d k t} {
    variable S
    variable GATE
    set at [::kinesinrun::course::at $S(path) $d]
    Tint $g [expr {$k == 4 ? "gold" : "leg[expr {$k + 1}]"}]
    set rings $GATE
        if {$k == 4} { set rings {7.0 8.1} }
        foreach r $rings {
        for {set i 0} {$i < 26} {incr i} {
            set a [expr {0.5 * $i + ($r > 7.5 ? -0.4 : 0.4) * $t}]
            Ball $g [::kinesinrun::course::on $at $a $r] [expr {$i % 2 ? 0.12 : 0.2}] 7
        }
    }
}

# The shapes of an object: those that keep still are reckoned once.
proc ::kinesinrun::scene::Object {m g i e t s} {
    variable S
    variable Kept
    foreach {d kind lane high} $e break
    if {![info exists Kept($i)]} {
        # (sorted by molecule once, not for each picture; and the places written as VMD
        # is to read them, to a hundredth of a millimetre: it reads 17 digits slowly)
        set lit {}
        set light {}
        foreach cmd [Still $d $kind $lane $high] {
            set shape [lmap w [lrange $cmd 1 end] { if {[llength $w] == 3} { format "%.5f %.5f %.5f" {*}$w } else { set w } }]
            if {[lindex $cmd 0] eq "g"} { lappend light $shape } else { lappend lit $shape }
        }
        set Kept($i) [list $lit $light]
    }
    foreach cmd [lindex $Kept($i) 0] { graphics $m {*}$cmd }
    foreach cmd [lindex $Kept($i) 1] { graphics $g {*}$cmd }
    switch $kind {
        sweep {
            # it swings as the runner comes, by the metres left and not by the clock: so it
            # stands in the middle of its lanes, where the rules look, when it is met
            set mid [expr {$lane + 1.6 * sin(0.48 * ($s - $d))}]
            set at [::kinesinrun::course::at $S(path) $d]
            Tint $g hazard
            for {set k 0} {$k < 7} {incr k} { Ball $g [::kinesinrun::course::on $at [expr {$mid + 0.5 * ($k - 3)}] 1.8] 0.30 9 }
            Tint $m bead2
            for {set k 0} {$k < 6} {incr k} {
                set a [expr {$mid + 0.5 * ($k - 3)}]
                Rod $m [::kinesinrun::course::on $at $a 1.8] [::kinesinrun::course::on $at [expr {$a + 0.5}] 1.8] 0.19
            }
        }
        mine {
            foreach {feet out side fwd} [Stand $d $lane] break
            set q [Add $feet $out [expr {2.3 + 0.28 * sin(4 * $t + $d)}]]
            Tint $m hazard
            Ball $m $q 0.68 12
            Tint $m breach
            for {set k 0} {$k < 8} {incr k} {
                set a [expr {0.7854 * $k + 1.6 * $t}]
                graphics $m cone $q [Add $q $side [expr {1.14 * cos($a)}] $out [expr {1.14 * sin($a)}]] radius 0.3 resolution 8
            }
            Tint $g hazard
            Ball $g [Add $q $fwd -0.56] [expr {0.24 + 0.05 * sin(9 * $t)}] 9
        }
        block - wall - gap - breach - arch {}
        default {
            # a pickup turns and floats
            foreach {feet out side fwd} [Stand $d $lane] break
            set q [Add $feet $out [expr {1.05 + 1.65 * $high + 0.12 * sin(3 * $t + $d)}]]
            Tint $g [dict get {gold gold atp atp shield shield magnet magnet spring spring boots pale} $kind]
            Pickup $g $m $kind $q $out $side $fwd $t
        }
    }
}

# What does not move of an object, as commands of graphics after "m" (lit) or "g" (light).
proc ::kinesinrun::scene::Still {d kind lane high} {
    variable S
    set at [::kinesinrun::course::at $S(path) $d]
    set out {}
    set red [::kinesinrun::stage::hue hazard]
    switch $kind {
        block - wall - gap {
            set width [dict get {gap 13 wall 3 block 1} $kind]
            set from [expr {$lane - 0.5 * $width}]
            lappend out [list g color $red]
            for {set k 0} {$k < 2 * $width} {incr k} {
                set a [expr {$from + 0.5 * $k + 0.25}]
                lappend out [list g sphere [::kinesinrun::course::on $at $a 0.12] radius [expr {$kind eq "gap" ? 0.15 : 0.13}] resolution 6]
            }
            if {$kind eq "gap"} {
                # both rims of the hole
                foreach side {-1.15 1.15} {
                    set rim [::kinesinrun::course::at $S(path) [expr {$d + $side}]]
                    for {set k 0} {$k < 26} {incr k} { lappend out [list g sphere [::kinesinrun::course::on $rim [expr {0.5 * $k}] 0.05] radius 0.12 resolution 6] }
                }
            } else {
                lappend out [list m color $red]
                for {set k 0} {$k < 3 * $width} {incr k} {
                    set a [expr {$from + ($k + 0.5) / 3}]
                    lappend out [list m cone [::kinesinrun::course::on $at $a -0.28] [::kinesinrun::course::on $at $a 1.05] radius 0.34 resolution 9]
                }
            }
        }
        breach {
            lappend out [list g color [::kinesinrun::stage::hue breach]]
            foreach edge {-1 1} {
                set rim [::kinesinrun::course::at $S(path) [expr {$d + $edge * 0.48 * [dict get $S(circuit) speed]}]]
                for {set k 0} {$k < 26} {incr k} { lappend out [list g sphere [::kinesinrun::course::on $rim [expr {0.5 * $k}] 0.1] radius [expr {$k % 2 ? 0.14 : 0.22}] resolution 7] }
            }
        }
        arch {
            set violet [::kinesinrun::stage::hue leg2]
            lappend out [list g color $violet]
            for {set k 0} {$k < 26} {incr k} { lappend out [list g sphere [::kinesinrun::course::on $at [expr {0.5 * $k}] 3.7] radius [expr {$k % 2 ? 0.16 : 0.26}] resolution 7] }
            lappend out [list m color $violet]
            for {set k 0} {$k < 13} {incr k} {
                set a [::kinesinrun::course::on $at $k 3.85]
                lappend out [list m cylinder $a [::kinesinrun::course::on $at [expr {$k + 1}] 3.85] radius 0.22 resolution 8 filled yes]
                lappend out [list m cylinder $a [::kinesinrun::course::on $at $k 6.4] radius 0.15 resolution 8 filled yes]
            }
        }
    }
    return $out
}

# Each pickup has a form of its own, so that colour is not all that tells them apart.
proc ::kinesinrun::scene::Pickup {g m kind q out side fwd t} {
    set c [expr {cos(2.2 * $t)}]
    set s [expr {sin(2.2 * $t)}]
    set turn [lmap i $side j $fwd { expr {$c * $i + $s * $j} }]
    switch $kind {
        gold {
            Ball $g $q 0.46 14
            for {set j 0} {$j < 8} {incr j} {
                set a [expr {0.7854 * $j}]
                Ball $g [Add $q $turn [expr {0.76 * cos($a)}] $out [expr {0.76 * sin($a)}]] 0.075 6
            }
        }
        atp {
            # the nucleoside and its three phosphates
            Ball $g [Add $q $turn -0.55] 0.42 12
            foreach dx {0.05 0.42 0.79} { Ball $g [Add $q $turn $dx] 0.20 9 }
        }
        shield {
            for {set j 0} {$j < 12} {incr j} {
                set a [expr {0.5236 * $j}]
                Ball $g [Add $q $turn [expr {0.72 * cos($a)}] $out [expr {0.72 * sin($a)}]] 0.13 7
            }
            Ball $g $q 0.26 10
        }
        magnet {
            for {set j 0} {$j < 9} {incr j} {
                set a [expr {acos(-1) * $j / 8.0}]
                Ball $g [Add $q $turn [expr {0.55 * cos($a)}] $out [expr {-0.6 * sin($a) + 0.1}]] 0.17 8
            }
            foreach dx {-0.55 0.55} { Rod $g [Add $q $turn $dx $out 0.1] [Add $q $turn $dx $out 0.62] 0.17 }
        }
        spring {
            set prev ""
            for {set j 0} {$j <= 18} {incr j} {
                set a [expr {0.7 * $j}]
                set n [Add $q $side [expr {0.42 * cos($a)}] $fwd [expr {0.42 * sin($a)}] $out [expr {0.07 * ($j - 9)}]]
                if {$prev ne ""} { Rod $g $prev $n 0.08 }
                set prev $n
            }
        }
        boots {
            foreach dx {-0.36 0.36} {
                set heel [Add $q $side $dx $out -0.25]
                Rod $g $heel [Add $heel $out 0.66] 0.21
                Rod $g $heel [Add $heel $fwd 0.42] 0.21
                Ball $g [Add $heel $fwd 0.44] 0.22 9
            }
        }
    }
}

package provide kinesinrun::scene 0.1.0
