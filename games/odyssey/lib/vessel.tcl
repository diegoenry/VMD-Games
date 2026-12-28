# odyssey::vessel — the first world: a small blood vessel, lit all round and beating, with
# red cells going along. The tube is three equal pieces that follow each other for ever;
# they are built once and only moved.
#
# Molecules: vessel/0..2 the pieces, rbc/0..2 the cells in the way, rbc/3..8 those beside.

package require Tcl 8.6-
package require odyssey::rules 0.1
package require odyssey::stage 0.1

namespace eval ::odyssey::vessel {
    variable PIECE 24.0        ;# units a piece is long: the shape repeats after it
    variable ROUND 60          ;# corners of the tube
    variable RINGS 48          ;# rings in a piece
    variable SWELL 0.030       ;# how much a heartbeat widens it
}

# What there is to build, a command each.
proc ::odyssey::vessel::steps {} {
    variable RINGS
    set out {}
    for {set i 0} {$i < 3} {incr i} {
        for {set j 0} {$j < $RINGS} {incr j 4} { lappend out [list ::odyssey::vessel::Wall $i $j] }
        lappend out [list ::odyssey::vessel::Specks $i]
    }
    for {set i 0} {$i < 9} {incr i} { lappend out [list ::odyssey::vessel::Disc $i] }
    return $out
}

# How far the wall is from the middle, at angle a and z along a piece: folds that wind along
# the vessel, and the cells that line it.
proc ::odyssey::vessel::Far {a z} {
    variable PIECE
    set t [expr {2 * acos(-1) * $z / $PIECE}]
    expr {6.45 + 0.26 * sin(3 * $a + $t) + 0.12 * sin(5 * $a - 2 * $t + 1) - 0.34 * [Dome $a $z]}
}
# The cells of the lining: 12 round the vessel, each 4 long, in rows set off by a half. 0 at
# the edge of one, 1 in its middle.
proc ::odyssey::vessel::Dome {a z} {
    # (their long edges wind)
    set w [expr {6.283185307 * $z / 24.0}]
    set u [expr {fmod(12 * $a / 6.283185307 + 0.17 * sin(3 * $w + 2 * $a) + 0.08 * sin(7 * $w) + 24.0, 12.0)}]
    set k [expr {int($u)}]
    set v [expr {fmod(0.25 * $z + 0.5 * ($k % 2) + 0.17 * sin(5.0 * $k) + 12.0, 1.0)}]
    set u [expr {2 * ($u - $k) - 1}]
    set v [expr {2 * $v - 1}]
    expr {sqrt(max(0.0, (1 - $u * $u) * (1 - $v ** 4)))}
}

proc ::odyssey::vessel::Wall {i from} {
    variable PIECE
    variable ROUND
    variable RINGS
    set m [::odyssey::stage::made vessel/$i "Odyssey vessel [expr {$i + 1}]"]
    if {$from == 0} { mol off $m; ::odyssey::stage::empty $m $::odyssey::stage::TISSUE }
    set hues [lmap h {wall fold deep} { ::odyssey::stage::hue $h }]
    set step [expr {$PIECE / $RINGS}]
    for {set j $from} {$j <= $from + 4} {incr j} {
        set z [expr {$step * $j}]
        for {set k 0} {$k <= $ROUND} {incr k} {
            set a [expr {2 * acos(-1) * $k / $ROUND}]
            set r [Far $a $z]
            set c [expr {cos($a)}]
            set s [expr {sin($a)}]
            # (the normal, inwards, from how the distance changes)
            set da [expr {([Far [expr {$a + 0.01}] $z] - $r) / 0.01}]
            set dz [expr {([Far $a [expr {$z + 0.01}]] - $r) / 0.01}]
            set nx [expr {-$c * $r - $s * $da}]
            set ny [expr {-$s * $r + $c * $da}]
            set nz [expr {-$r * $dz}]
            set n [expr {sqrt($nx * $nx + $ny * $ny + $nz * $nz)}]
            set p($j,$k) [list [expr {$r * $c}] [expr {$r * $s}] [expr {-$z}]]
            set q($j,$k) [list [expr {$nx / $n}] [expr {$ny / $n}] [expr {$nz / $n}]]
            # dark between the cells, lighter on them
            set dome [Dome $a $z]
            set hue($j,$k) [lindex $hues [expr {2 * ($dome < 0.30) + ($dome > 0.90)}]]
        }
        if {$j == $from} continue
        set l [expr {$j - 1}]
        for {set k 1} {$k <= $ROUND} {incr k} {
            set b [expr {$k - 1}]
            foreach {u v w} [list $l,$b $l,$k $j,$k  $l,$b $j,$k $j,$b] {
                graphics $m tricolor $p($u) $p($v) $p($w) $q($u) $q($v) $q($w) $hue($u) $hue($v) $hue($w)
            }
        }
    }
}

# Small things in the blood, for the speed to be seen.
proc ::odyssey::vessel::Specks {i} {
    variable PIECE
    set m [::odyssey::stage::id vessel/$i]
    for {set j 0} {$j < 46} {incr j} {
        set a [expr {2.4 * $j + $i}]
        set r [expr {1.3 + 4.4 * abs(sin(3.7 * $j + 2 * $i))}]
        graphics $m color [::odyssey::stage::hue [lindex {pale gold fold} [expr {$j % 3}]]]
        graphics $m sphere [list [expr {$r * cos($a)}] [expr {$r * sin($a)}] [expr {-$PIECE * $j / 46.0}]] radius [lindex {0.030 0.045 0.07} [expr {$j % 3}]] resolution 6
    }
}

# A red cell, 1 across from middle to rim: a disc hollow on both faces.
proc ::odyssey::vessel::Disc {i} {
    set m [::odyssey::stage::made rbc/$i "Odyssey red cell [expr {$i + 1}]"]
    mol off $m
    ::odyssey::stage::empty $m $::odyssey::stage::SURFACE
    graphics $m color [::odyssey::stage::hue blood]
    # (radius, half the thickness, the normal outwards and up)
    set profile {{0 .12 0 1} {.32 .16 -.26 .96} {.62 .29 -.33 .94} {.80 .32 .12 .99} {.95 .21 .79 .61} {1 0 1 0}}
    foreach sign {1 -1} {
        set j 0
        foreach part $profile {
            foreach {r h a b} $part break
            for {set k 0} {$k <= 22} {incr k} {
                set t [expr {$k * acos(-1) / 11}]
                set c [expr {cos($t)}]
                set s [expr {sin($t)}]
                set p($j,$k) [list [expr {$r * $c}] [expr {$r * $s}] [expr {$sign * $h}]]
                set n($j,$k) [list [expr {$a * $c}] [expr {$a * $s}] [expr {$sign * $b}]]
                if {!$j || !$k} continue
                set l [expr {$j - 1}]
                set o [expr {$k - 1}]
                foreach tri [list [list $l,$o $j,$o $j,$k] [list $l,$o $j,$k $l,$k]] {
                    if {!$l && [lindex $tri 2] eq "$l,$k"} continue
                    if {$sign < 0} { set tri [lreverse $tri] }
                    foreach {u v w} $tri break
                    graphics $m trinorm $p($u) $p($v) $p($w) $n($u) $n($v) $n($w)
                }
            }
            incr j
        }
    }
}

# The vessel at a state of the rules: grown grow times about Finch's place (1 in flight);
# back: how far behind Finch it has to reach; none of it when grow is 0.
# The heart at t seconds, 0 to 1: quickly up, slowly back; still when calm.
proc ::odyssey::vessel::beat {t} {
    if {$::odyssey::camera::Calm} { return 0.0 }
    set part [expr {fmod($::odyssey::rules::BEAT * $t / 6.283185307, 1.0)}]
    expr {5.0 * $part * exp(1 - 5.0 * $part)}
}

proc ::odyssey::vessel::show {st grow {back 8.0}} {
    variable PIECE
    variable SWELL
    set on [expr {$grow > 0}]
    set s [dict get $st s]
    set t [dict get $st seconds]
    if {$on} {
        foreach {fx fy fz} [list [dict get $st x] [dict get $st y] [expr {-$s}]] break
        set wide [expr {1 + $SWELL * [beat $t]}]
        set swell [list [list $wide 0 0 0] [list 0 $wide 0 0] {0 0 1 0} {0 0 0 1}]
        set first [expr {int(floor(($s - $back) / $PIECE))}]
        for {set n $first} {$n < $first + 3} {incr n} {
            # (under the title it is still being built)
            if {![::odyssey::stage::has vessel/[expr {$n % 3}]]} continue
            set m [::odyssey::stage::id vessel/[expr {$n % 3}]]
            ::odyssey::stage::put $m [list [expr {$fx * (1 - $grow)}] [expr {$fy * (1 - $grow)}] [expr {$fz + $grow * (-$PIECE * $n - $fz)}]] \
                {{1 0 0} {0 1 0} {0 0 1}} $grow {0 0 0} $swell
        }
    }
    for {set i 0} {$i < 3} {incr i} { ::odyssey::stage::seen vessel/$i $on }
    Beside $st [expr {$on && $grow < 3}]
}

# The cells beside the way, near the wall, slower than Finch.
proc ::odyssey::vessel::Beside {st on} {
    set s [dict get $st s]
    set t [dict get $st seconds]
    for {set i 3} {$i < 9} {incr i} {
        if {![::odyssey::stage::has rbc/$i]} continue
        ::odyssey::stage::seen rbc/$i $on
        if {!$on} continue
        set a [expr {2.40 * $i + 0.08 * $t}]
        set d [expr {fmod(8 * $i + 480 - fmod(0.72 * $s, 48), 48) - 4}]
        ::odyssey::stage::put [::odyssey::stage::id rbc/$i] [list [expr {5.35 * cos($a)}] [expr {5.35 * sin($a)}] [expr {-$s - $d}]] \
            [::odyssey::stage::times [::odyssey::stage::turn z [expr {47 * $i}]] [::odyssey::stage::turn y [expr {54 * sin(4 * $a + 0.3 * $t)}]]] 0.62
    }
}

# A red cell in the way: the n-th in sight, at a place, half its width wide.
proc ::odyssey::vessel::obstacle {n i st place wide} {
    set t [dict get $st seconds]
    set m [::odyssey::stage::id rbc/$n]
    ::odyssey::stage::put $m $place [::odyssey::stage::times [::odyssey::stage::turn z [expr {47 * $i + 19 * $t}]] [::odyssey::stage::turn y [expr {52 * sin($t + $i)}]]] $wide
}

package provide odyssey::vessel 0.1.0
