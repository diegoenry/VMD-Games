# odyssey::cell — the second world: inside a red cell, a way through a crowd of hemoglobin.
# The crowd is VMD's own copies (instances) of one molecule of 2HHB, a bead for each amino
# acid, at the distance they have in a red cell; 20 A are one unit.
#
# Molecules: crowd/0..2 the three pieces of the way, crowd/3..5 a second layer behind them;
# dark/0..2 hemoglobins without oxygen, in the way; oxy/0a 0b 1a 1b two with oxygen, by
# their halves, which turn against each other when the oxygen is given off.

package require Tcl 8.6-
package require odyssey::rules 0.1
package require odyssey::stage 0.1
package require odyssey::vessel 0.1

namespace eval ::odyssey::cell {
    variable HERE [file join [file dirname [file dirname [file normalize [info script]]]] structures]
    variable SCALE 0.05        ;# units to an A
    variable APART 3.35        ;# units between neighbours: 6.7 nm, as 350 g/l have it
    variable RINGS 8           ;# rings of molecules in a piece
    variable PIECE 26.8        ;# RINGS * APART
    variable LAYERS {{7.55 15 0.35} {10.6 21 0.5}}   ;# {distance from the middle, molecules in a ring, disorder}
    # From oxygen form to the form without: the movement of chains C and D against A and B,
    # {axis, a point on it, degrees, A along it} (tools/make_structures.py works it out)
    variable SCREW {{-0.5956 0.6260 0.5034} {36.2648 35.0883 -0.7295} 14.150 -1.325}
    variable TURNS 0.45        ;# s the turn takes
    variable LEAVES 1.2        ;# s until a taken molecule is gone
    variable Copies 1          ;# 0: this VMD has no instances
    variable Thin 0            ;# 1: without the second layer
    variable Middle            ;# of a structure, A: dark, oxy
    array set Middle {}
    variable O2 {}             ;# the oxygens of 2DN1, {x y z} each, A
    variable Gone {}           ;# taken molecules on their way out: {slot place way secs dark} each
}

proc ::odyssey::cell::middle {which} { variable Middle; return $Middle($which) }

# What there is to build, a command each.
proc ::odyssey::cell::steps {} {
    variable Gone {}
    variable Copies 1
    variable Thin 0
    variable RINGS
    set out {}
    for {set i 0} {$i < 6} {incr i} {
        lappend out [list ::odyssey::cell::Crowd $i]
        for {set j 0} {$j < $RINGS} {incr j 2} { lappend out [list ::odyssey::cell::Ring $i $j] }
    }
    for {set i 0} {$i < 3} {incr i} { lappend out [list ::odyssey::cell::Dark $i] }
    foreach i {0 1} { foreach half {a b} { lappend out [list ::odyssey::cell::Oxy $i $half] } }
    return $out
}

proc ::odyssey::cell::Centre {m which} {
    variable Middle
    set all [atomselect $m protein]
    set Middle($which) [measure center $all]
    $all delete
}

proc ::odyssey::cell::Crowd {i} {
    variable HERE
    variable Copies
    set title "Odyssey hemoglobin [expr {$i + 1}]"
    if {!$Copies} {
        if {$i > 2} return
        set m [::odyssey::stage::made crowd/$i $title]
        mol off $m
        ::odyssey::stage::empty $m $::odyssey::stage::CROWD
        return
    }
    set fine [expr {$i < 3 ? 8 : 6}]
    set m [::odyssey::stage::loaded crowd/$i $title [file join $HERE 2HHB.pdb] [list \
        [list "protein and chain A C" [list Beads 1.0 $fine] crowdA $::odyssey::stage::CROWD] \
        [list "protein and chain B D" [list Beads 1.0 $fine] crowdB $::odyssey::stage::CROWD]]]
    if {$i == 0} { Centre $m dark }
    if {[catch { foreach r {0 1} { mol showinstances $m $r noself }; mol addinstance $m {{1 0 0 1e6} {0 1 0 0} {0 0 1 0} {0 0 0 1}} }]} {
        # (this VMD has no copies: the game makes its own, coarser ones)
        set Copies 0
        variable Coarse [Beads $m]
        ::odyssey::stage::drop crowd/$i
        Crowd $i
    }
}
# One bead for twelve amino acids, from the middle, A: {x y z hue} each.
proc ::odyssey::cell::Beads {m} {
    variable Middle
    set out {}
    set sel [atomselect $m "name CA"]
    set n 0
    foreach p [$sel get {x y z}] chain [$sel get chain] {
        if {[incr n] % 12 == 6} { lappend out [list [vecsub $p $Middle(dark)] [lindex {crowdB crowdA} [expr {$chain in {A C}}]]] }
    }
    $sel delete
    return $out
}

# A number from 0 to 1, always the same for the same words.
proc ::odyssey::cell::Any {args} {
    set v 12.9898
    foreach a $args { set v [expr {fmod(43758.5453 * abs(sin($v + 78.233 * $a + 3.1)), 997.0)}] }
    expr {fmod($v, 1.0)}
}

# Two rings of molecules of a piece.
proc ::odyssey::cell::Ring {i from} {
    variable LAYERS
    variable APART
    variable SCALE
    variable Middle
    variable Copies
    if {!$Copies && $i > 2} return
    set m [::odyssey::stage::id crowd/$i]
    foreach {far count loose} [lindex $LAYERS [expr {$i / 3}]] break
    for {set j $from} {$j < $from + 2} {incr j} {
        for {set k 0} {$k < $count} {incr k} {
            set a [expr {2 * acos(-1) * ($k + 0.5 * ($j % 2) + 0.25 * [Any $i $j $k 1]) / $count}]
            set r [expr {$far + $loose * [Any $i $j $k 2]}]
            set at [list [expr {$r * cos($a)}] [expr {$r * sin($a)}] [expr {-$APART * ($j + 0.5 * ($k % 2) * 0.6 + 0.2 * [Any $i $j $k 3])}]]
            set turn [::odyssey::stage::times [::odyssey::stage::turn x [expr {360 * [Any $i $j $k 4]}]] \
                [::odyssey::stage::times [::odyssey::stage::turn y [expr {360 * [Any $i $j $k 5]}]] [::odyssey::stage::turn z [expr {360 * [Any $i $j $k 6]}]]]]
            if {$Copies} { mol addinstance $m [Copy $turn [lmap v $at { expr {$v / $SCALE} }] $Middle(dark)] } else { Lump $m $turn $at }
        }
    }
}
# The matrix that turns a molecule about its middle and brings its middle to a place, A.
proc ::odyssey::cell::Copy {turn at middle} {
    set out {}
    foreach row $turn a $at {
        lappend out [list {*}$row [expr {$a - ([lindex $row 0] * [lindex $middle 0] + [lindex $row 1] * [lindex $middle 1] + [lindex $row 2] * [lindex $middle 2])}]]
    }
    lappend out {0 0 0 1}
}
proc ::odyssey::cell::Lump {m turn at} {
    variable SCALE
    variable Coarse
    set was ""
    foreach b $Coarse {
        foreach {p hue} $b break
        if {$hue ne $was} { graphics $m color [::odyssey::stage::hue $hue]; set was $hue }
        foreach {x y z} $p break
        graphics $m sphere [lmap row $turn a $at { expr {$a + $SCALE * ([lindex $row 0] * $x + [lindex $row 1] * $y + [lindex $row 2] * $z)} }] radius 0.46 resolution 6
    }
}

proc ::odyssey::cell::Dark {i} {
    variable HERE
    set m [::odyssey::stage::loaded dark/$i "Odyssey hemoglobin without oxygen [expr {$i + 1}]" [file join $HERE 2HHB.pdb] [list \
        [list protein {Beads 1.0 12} dark $::odyssey::stage::SURFACE] [list "resname HEM" {Licorice 1.2 8 8} blood $::odyssey::stage::SURFACE]]]
    if {$i == 0} { Centre $m dark }
}
proc ::odyssey::cell::Oxy {i half} {
    variable HERE
    variable O2
    set chains [lindex {"chain C D" "chain A B"} [expr {$half eq "a"}]]
    set m [::odyssey::stage::loaded oxy/$i$half "Odyssey hemoglobin with oxygen [expr {$i + 1}]$half" [file join $HERE 2DN1.pdb] [list \
        [list "protein and $chains" {Beads 1.0 12} scarlet $::odyssey::stage::SURFACE] [list "resname HEM and $chains" {Licorice 1.2 8 8} heme $::odyssey::stage::GLOW]]]
    if {$i == 0 && $half eq "a"} {
        Centre $m oxy
        set sel [atomselect $m "resname OXY"]
        set O2 [$sel get {x y z}]
        $sel delete
    }
}

# --- where they are --------------------------------------------------------------------------------

# How many of its kind come before thing i: which molecule shows it.
proc ::odyssey::cell::Slot {st i of} {
    set kind [lindex [dict get $st events] $i 0]
    set n 0
    foreach e [lrange [dict get $st events] 0 [expr {$i - 1}]] { if {[lindex $e 0] eq $kind} { incr n } }
    expr {$n % $of}
}

# Where thing i is drawn: the rules' place, but a molecule with oxygen gives way when Finch
# is nearly there.
proc ::odyssey::cell::where {st i} {
    foreach {kind d x y - err} [::odyssey::rules::thing $st $i] break
    set z [expr {-[dict get $st s] - $d}]
    if {$kind ne "air" || $d >= 3} { return [list $x $y $z] }
    set part [expr {min(1.0, (3 - $d) / 3.0)}]
    set part [expr {$part * $part * (3 - 2 * $part)}]
    foreach {u v} [Away $st $x $y] break
    set by [expr {$part * max(0.0, 3.0 - $err)}]
    list [expr {$x + $by * $u}] [expr {$y + $by * $v}] $z
}
# The way from Finch past a place, along which there is most room.
proc ::odyssey::cell::Away {st x y} {
    set u [expr {$x - [dict get $st x]}]
    set v [expr {$y - [dict get $st y]}]
    set n [expr {hypot($u, $v)}]
    if {$n < 0.15} {
        set u [expr {-[dict get $st x]}]
        set v [expr {-[dict get $st y]}]
        set n [expr {hypot($u, $v)}]
        if {$n < 0.15} { return {0.0 1.0} }
    }
    list [expr {$u / $n}] [expr {$v / $n}]
}
proc ::odyssey::cell::Tumble {i t} {
    ::odyssey::stage::times [::odyssey::stage::turn z [expr {47 * $i + 19 * $t}]] [::odyssey::stage::turn y [expr {52 * sin(0.8 * $t + $i)}]]
}

# How far the halves are turned, degrees, secs after the oxygen was taken.
proc ::odyssey::cell::turned {secs} {
    variable TURNS
    variable SCREW
    turned_part [expr {min(1.0, max(0.0, double($secs) / $TURNS))}]
}
proc ::odyssey::cell::eased {t} { expr {$t * $t * (3 - 2 * $t)} }
proc ::odyssey::cell::turned_part {t} { variable SCREW; expr {[lindex $SCREW 2] * [eased $t]} }
# That movement, part of the way (0 to 1), as a matrix on 2DN1's own coordinates.
proc ::odyssey::cell::screw {part} {
    variable SCREW
    foreach {axis point degrees along} $SCREW break
    foreach {x y z} $axis break
    set a [expr {$part * $degrees * acos(-1) / 180.0}]
    set c [expr {cos($a)}]
    set s [expr {sin($a)}]
    set k [expr {1 - $c}]
    set rows [list [list [expr {$c + $x * $x * $k}] [expr {$x * $y * $k - $z * $s}] [expr {$x * $z * $k + $y * $s}]] \
        [list [expr {$y * $x * $k + $z * $s}] [expr {$c + $y * $y * $k}] [expr {$y * $z * $k - $x * $s}]] \
        [list [expr {$z * $x * $k - $y * $s}] [expr {$z * $y * $k + $x * $s}] [expr {$c + $z * $z * $k}]]]
    Copy $rows [lmap p $point u $axis { expr {$p + $part * $along * $u} }] $point
}

# --- shown ----------------------------------------------------------------------------------------

# The crowd at a state: grow times its size about Finch's place (1 in flight, 0: none).
proc ::odyssey::cell::show {st grow {back 9.0}} {
    variable PIECE
    variable SCALE
    variable Copies
    variable Thin
    set s [dict get $st s]
    set fx [dict get $st x]
    set fy [dict get $st y]
    set first [expr {int(floor(($s - $back) / $PIECE))}]
    if {$grow > 0} { ::odyssey::stage::lit [::odyssey::vessel::beat [dict get $st seconds]] }
    # (copies are in A, the game's own shapes in units)
    set size [lindex [list 1.0 $SCALE] $Copies]
    for {set i 0} {$i < 3 + 3 * $Copies} {incr i} {
        set on [expr {$grow > 0 && !($Thin && $i > 2)}]
        if {![::odyssey::stage::has crowd/$i]} continue
        ::odyssey::stage::seen crowd/$i $on
        if {!$on} continue
        set n [expr {$first + (($i - $first) % 3)}]
        ::odyssey::stage::put [::odyssey::stage::id crowd/$i] [list [expr {$fx * (1 - $grow)}] [expr {$fy * (1 - $grow)}] [expr {-$s + $grow * ($s - $PIECE * $n)}]] \
            {{1 0 0} {0 1 0} {0 0 1}} [expr {$grow * $size}]
    }
}

# An obstacle: thing i.
proc ::odyssey::cell::obstacle {i st} {
    variable SCALE
    variable Middle
    set key dark/[Slot $st $i 3]
    ::odyssey::stage::seen $key 1
    ::odyssey::stage::put [::odyssey::stage::id $key] [where $st $i] [Tumble $i [dict get $st seconds]] $SCALE $Middle(dark)
    return $key
}
# A molecule with oxygen: thing i. (The oxygens are the caller's to draw: oxygens.)
proc ::odyssey::cell::oxygen {i st} {
    set slot [Slot $st $i 2]
    Halves $slot [where $st $i] [Tumble $i [dict get $st seconds]] 0.0
    list oxy/${slot}a oxy/${slot}b
}
proc ::odyssey::cell::Halves {slot place turn degrees} {
    variable SCALE
    variable Middle
    variable SCREW
    foreach half {a b} {
        ::odyssey::stage::seen oxy/$slot$half 1
        set first ""
        if {$half eq "b" && $degrees > 0} { set first [screw [expr {$degrees / [lindex $SCREW 2]}]] }
        ::odyssey::stage::put [::odyssey::stage::id oxy/$slot$half] $place $turn $SCALE $Middle(oxy) $first
    }
}
# Where the oxygens of thing i are: {x y z} each, two atoms to a molecule of it.
proc ::odyssey::cell::oxygens {st i} {
    variable SCALE
    variable Middle
    variable O2
    set at [where $st $i]
    set turn [Tumble $i [dict get $st seconds]]
    lmap p $O2 {
        foreach {x y z} [lmap v $p m $Middle(oxy) { expr {$SCALE * ($v - $m)} }] break
        lmap row $turn a $at { expr {$a + [lindex $row 0] * $x + [lindex $row 1] * $y + [lindex $row 2] * $z} }
    }
}

# The oxygen of thing i is taken: the molecule turns, darkens and swings into the crowd.
proc ::odyssey::cell::taken {st i} {
    variable Gone
    foreach {x y z} [where $st $i] break
    foreach {u v} [Away $st $x $y] break
    lappend Gone [list [Slot $st $i 2] [list $x $y $z] [list $u $v] 0.0 0 [Tumble $i [dict get $st seconds]]]
}
# dt seconds on for those; the molecules that show them.
proc ::odyssey::cell::pass {dt} {
    variable Gone
    variable LEAVES
    set used {}
    set left {}
    foreach g $Gone {
        foreach {slot place way secs dark turn} $g break
        set secs [expr {$secs + $dt}]
        if {$secs >= $LEAVES} { Hue $slot scarlet; continue }
        if {!$dark && $secs > 0.22} { set dark 1; Hue $slot crowdA }
        # (out of the way within half a second)
        set part [expr {min(1.0, $secs / 0.5)}]
        set by [expr {6.0 * $part * $part * (3 - 2 * $part)}]
        foreach {x y z} $place break
        Halves $slot [list [expr {$x + $by * [lindex $way 0]}] [expr {$y + $by * [lindex $way 1]}] $z] $turn [turned $secs]
        lappend used oxy/${slot}a oxy/${slot}b
        lappend left [list $slot $place $way $secs $dark $turn]
    }
    set Gone $left
    return $used
}
proc ::odyssey::cell::Hue {slot name} {
    foreach half {a b} { mol modcolor 0 [::odyssey::stage::id oxy/$slot$half] ColorID [::odyssey::stage::hue $name] }
}
proc ::odyssey::cell::forget {} {
    variable Gone
    foreach g $Gone { Hue [lindex $g 0] scarlet }
    set Gone {}
}

package provide odyssey::cell 0.1.0
