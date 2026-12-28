# racetrack::hud — what a race shows on the screen: the circuit's map and the
# fold's, the lap and the times, the speed and the boost, and short messages.
#
# VMD has no overlay, but each molecule has a view of its own. The HUD is two
# molecules close in front of the eye whose view nothing else touches: hud (the
# panels and the maps, drawn once, and again when the window changes shape) and
# hudlive (the dots, drawn when they move, and the words, ten times a second at
# most and when they change). They are fixed (mol fix), so that the mouse does not
# turn them, and the race's camera leaves them out.
#
# Its units are VMD's at the HUD's depth: the middle of the screen is 0 0, its
# edges ±hw and ±hh (layout). VMD draws text as tall as the window is, about
# 0.03 hh wide a letter at size 1. What is in front of what: Layer.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require racetrack::circuit 0.2
package require racetrack::race 0.2
package require racetrack::road 0.2

namespace eval ::racetrack::hud {
    variable HOST RaceTrack
    variable Z 1.96            ;# the HUD's depth: the eye is at 2. Just behind the near
                               ;# clipping plane (racetrack::drive's NEARCLIP, 0.035),
                               ;# so that the road never comes between it and the eye
    variable LETTER 0.030      ;# of hh, a letter at size 1
    variable WORDS 0.1         ;# s between two changes of the words
    variable Maps 1
    # what is drawn: {c residues layout map fold marks dots}, "" when there is no
    # HUD (dots: the dots and the tank as they are on the screen)
    variable Drawn ""
    variable Window ""         ;# the window's size, for tests without one
    variable Said ""           ;# the words on the screen, and when they were put there
    variable SaidAt -1
    variable Message ""        ;# {text until}
    variable Now 0.0
}

# --- arithmetic -----------------------------------------------------------------------------------

# The screen's half width and half height at the HUD's depth, for a window
# width × height and VMD's display height and distance.
proc ::racetrack::hud::layout {width height dheight distance} {
    variable Z
    set hh [expr {(2 - $Z) * ($dheight / 2.0) / (2 - $distance)}]
    dict create hw [expr {$hh * $width / double($height)}] hh $hh
}

# Points {x y} fitted into box {x0 y0 x1 y1}, their proportions kept: {k cx cy
# mx my}, as Onto uses it.
proc ::racetrack::hud::Fit {points box} {
    set xs [lsort -real [lmap p $points {lindex $p 0}]]; set ys [lsort -real [lmap p $points {lindex $p 1}]]
    lassign $box x0 y0 x1 y1
    set w [expr {max(1e-6, [lindex $xs end] - [lindex $xs 0])}]; set h [expr {max(1e-6, [lindex $ys end] - [lindex $ys 0])}]
    list [expr {min(($x1 - $x0) / $w, ($y1 - $y0) / $h)}] \
        [expr {([lindex $xs 0] + [lindex $xs end]) / 2.0}] [expr {([lindex $ys 0] + [lindex $ys end]) / 2.0}] \
        [expr {($x0 + $x1) / 2.0}] [expr {($y0 + $y1) / 2.0}]
}

proc ::racetrack::hud::Onto {fit x y} {
    foreach {k cx cy mx my} $fit break
    list [expr {$mx + $k * ($x - $cx)}] [expr {$my + $k * ($y - $cy)}]
}

# The circuit's outline fitted into box: {fit points}, points {x y metre}, about
# 200 of them.
proc ::racetrack::hud::map_points {c box} {
    set n [dict get $c n]
    set P [dict get $c P]
    set fit [Fit $P $box]
    set every [expr {max(1, $n / 200)}]
    set points {}
    for {set i 0} {$i < $n} {incr i $every} { lappend points [concat [Onto $fit {*}[lindex $P $i]] $i] }
    dict create fit $fit points $points
}

# A point of the circuit's plan on a map of map_points.
proc ::racetrack::hud::onto {map p} { Onto [dict get $map fit] {*}[lrange $p 0 1] }

# The α carbons from above, as the circuit lies, fitted into box: {x y} each.
proc ::racetrack::hud::fold_points {residues axes box} {
    lassign $axes - ex ey
    set flat [lmap r $residues {
        list [::foldpark::vec::dot [dict get $r xyz] $ex] [::foldpark::vec::dot [dict get $r xyz] $ey]
    }]
    set fit [Fit $flat $box]
    lmap p $flat { Onto $fit {*}$p }
}

# 65.4 as 1:05.40.
proc ::racetrack::hud::clock_words {t} {
    set c [expr {int(round($t * 100))}]
    format "%d:%02d.%02d" [expr {$c / 6000}] [expr {$c / 100 % 60}] [expr {$c % 100}]
}

proc ::racetrack::hud::gap_words {gap} {
    if {$gap eq ""} { return "" }
    format "%+.2f" $gap
}

# --- the screen -----------------------------------------------------------------------------------

proc ::racetrack::hud::Layout {} {
    variable Window
    set size $Window
    if {$size eq ""} { set size [display get size] }
    set w [lindex $size 0]; set h [lindex $size 1]
    if {$w < 1 || $h < 1} { set w 600; set h 500 }
    layout $w $h [display get height] [display get distance]
}

# The HUD for a circuit and its residues.
proc ::racetrack::hud::show {c residues} {
    variable Drawn
    variable Said
    variable Message
    foreach what {hud hudlive} title {"RaceTrack HUD" "RaceTrack HUD, moving"} {
        set m [::racetrack::road::Molecule racetrack/$what $title]
        Still $m
        mol fix $m
    }
    set Said ""
    set Message ""
    set Drawn [dict create c $c residues $residues dots ""]
    Panels [Layout]
}

# The HUD's own view: nothing turned, nothing scaled, close to the eye.
proc ::racetrack::hud::Still {m} {
    variable Z
    set one {{1 0 0 0} {0 1 0 0} {0 0 1 0} {0 0 0 1}}
    vmdkit vmd set_views [dict create $m [list $one $one $one [list {1 0 0 0} {0 1 0 0} [list 0 0 1 $Z] {0 0 0 1}]]]
}

proc ::racetrack::hud::hide {} {
    variable HOST
    variable Drawn
    foreach what {hud hudlive} {
        if {[::racetrack::road::mol_of $what] ne ""} { vmdkit vmd remove_owned -key racetrack/$what -exact 1 -host $HOST }
    }
    set Drawn ""
}

# The HUD's molecules, {} when there is none.
proc ::racetrack::hud::mols {} {
    lmap what {hud hudlive} {
        set m [::racetrack::road::mol_of $what]
        if {$m eq ""} { continue }
        set m
    }
}

# The maps shown or not: on or off; with none, which.
proc ::racetrack::hud::maps {{on ""}} {
    variable Maps
    variable Drawn
    variable Said
    if {$on ne ""} {
        if {![string is boolean -strict $on]} {
            return -code error -errorcode {RACETRACK VALUE} "racetrack map \"$on\": on or off"
        }
        set Maps [string is true $on]
        if {$Drawn ne ""} { Panels [dict get $Drawn layout]; set Said "" }
    }
    lindex {off on} $Maps
}

# How far in front of the panels a layer is: 0 the panels, 1 their frames, 2
# the lines, 3 the marks, 4 the dots, 5 the words.
proc ::racetrack::hud::Layer {n} {
    variable Z
    expr {$n * 0.002 * (2 - $Z)}
}

# A rectangle from x0 y0 to x1 y1, in a layer.
proc ::racetrack::hud::Box {x0 y0 x1 y1 layer} {
    set z [Layer $layer]
    list [list triangle "$x0 $y0 $z" "$x1 $y0 $z" "$x1 $y1 $z"] [list triangle "$x0 $y0 $z" "$x1 $y1 $z" "$x0 $y1 $z"]
}
proc ::racetrack::hud::Line {p q layer {width 1}} {
    set z [Layer $layer]
    list line "[lrange $p 0 1] $z" "[lrange $q 0 1] $z" width $width
}
proc ::racetrack::hud::Frame {x0 y0 x1 y1 layer} {
    set out {}
    foreach {a b c d} [list $x0 $y0 $x1 $y0 $x1 $y0 $x1 $y1 $x1 $y1 $x0 $y1 $x0 $y1 $x0 $y0] { lappend out [Line [list $a $b] [list $c $d] $layer] }
    return $out
}

# Words at x y: left, middle or right of x.
proc ::racetrack::hud::Words {text x y size {side left}} {
    variable Drawn
    variable LETTER
    set hh [dict get $Drawn layout hh]
    # (as large as the screen's smaller side allows)
    set size [expr {$size * [dict get $Drawn k] / $hh}]
    set w [expr {[string length $text] * $LETTER * $hh * $size}]
    switch -- $side { middle { set x [expr {$x - $w / 2}] } right { set x [expr {$x - $w}] } }
    list text "$x $y [Layer 5]" $text size [format %.2f $size] thickness [expr {max(1, int(round($size * 1.6)))}]
}

# Where the panels are, {x0 y0 x1 y1} each: the times, the speed, the circuit's map,
# the fold's.
proc ::racetrack::hud::Places {} {
    variable Drawn
    set hw [dict get $Drawn layout hw]; set hh [dict get $Drawn layout hh]; set k [dict get $Drawn k]
    set m [expr {0.02 * $k}]
    set x0 [expr {-$hw + $m}]; set x1 [expr {$hw - $m}]; set y0 [expr {-$hh + $m}]; set y1 [expr {$hh - $m}]
    set far [expr {$x1 - 0.37 * $k}]
    dict create times [list $x0 [expr {$y1 - 0.235 * $k}] [expr {$x0 + 0.36 * $k}] $y1] \
        speed [list $x0 $y0 [expr {$x0 + 0.28 * $k}] [expr {$y0 + 0.075 * $k}]] \
        map [list $far [expr {$y1 - 0.25 * $k}] $x1 $y1] \
        fold [list $far [expr {$y1 - 0.495 * $k}] $x1 [expr {$y1 - 0.265 * $k}]]
}

# The panels and the maps, for a screen.
proc ::racetrack::hud::Panels {L} {
    variable HOST
    variable Drawn
    variable Maps
    set m [::racetrack::road::mol_of hud]
    dict set Drawn layout $L
    set hw [dict get $L hw]; set hh [dict get $L hh]
    set k [expr {min($hw, $hh)}]
    dict set Drawn k $k
    set c [dict get $Drawn c]; set residues [dict get $Drawn residues]
    set places [Places]
    lassign [dict get $places map] x0 y0 x1 y1
    lassign [dict get $places fold] - v0 - v1
    set pad [expr {0.03 * $k}]
    set map [map_points $c [list [expr {$x0 + $pad}] [expr {$y0 + $pad}] [expr {$x1 - $pad}] [expr {$y1 - $pad}]]]
    set fold [fold_points $residues [dict get $c axes] \
        [list [expr {$x0 + $pad}] [expr {$v0 + 2 * $pad}] [expr {$x1 - $pad}] [expr {$v1 - $pad}]]]
    dict set Drawn map $map
    dict set Drawn fold $fold
    dict set Drawn label [list [expr {($x0 + $x1) / 2}] [expr {$v0 + 0.6 * $pad}]]
    set marks [dict create loop 0 jump 0]
    # (all the boxes before the first line: VMD lights what comes after a line,
    # materials off or not)
    set items [list {materials off}]
    # the boost's tank
    lassign [Tank] a b top bottom
    lappend items {color black} {*}[Box [expr {$a - 0.011 * $k}] [expr {$bottom - 0.011 * $k}] [expr {$b + 0.011 * $k}] [expr {$top + 0.011 * $k}] 0]
    lappend items {color gray} {*}[Box $a $bottom $b $top 1]
    # the times', and the speed's
    lappend items {color black} {*}[Box {*}[dict get $places times] 0] {*}[Box {*}[dict get $places speed] 0]
    if {$Maps} {
        lappend items {color black} {*}[Box $x0 $y0 $x1 $y1 0] {*}[Box $x0 $v0 $x1 $v1 0]
        lappend items {color gray} {*}[Frame $x0 $y0 $x1 $y1 1] {*}[Frame $x0 $v0 $x1 $v1 1]
        set opts [dict create color ss residues $residues f {} shades [::racetrack::road::shades]]
        # the circuit, coloured by structure
        set last ""
        set points [dict get $map points]
        foreach p $points q [concat [lrange $points 1 end] [list [lindex $points 0]]] {
            set shade [::racetrack::road::BandColor [lindex [dict get $c res] [lindex $p 2]] $opts]
            if {$shade ne $last} { lappend items [list color $shade]; set last $shade }
            lappend items [Line $p $q 2 2]
        }
        # the line, the loops (rings), the jumps (notches)
        set n [dict get $c n]
        lappend items {color white} {*}[Notch $map $c 0 [expr {0.018 * $k}] 2]
        foreach o [dict get $c stands] {
            dict incr marks [lindex $o 0]
            set at [expr {int([lindex $o 1]) % $n}]
            if {[lindex $o 0] eq "loop"} {
                lassign [onto $map [lindex [dict get $c P] $at]] x y
                lappend items {color white}
                set r [expr {0.012 * $k}]
                set was [list [expr {$x + $r}] $y]
                for {set i 1} {$i <= 10} {incr i} {
                    set a [expr {$i * acos(-1) / 5}]
                    set now [list [expr {$x + $r * cos($a)}] [expr {$y + $r * sin($a)}]]
                    lappend items [Line $was $now 3 2]
                    set was $now
                }
            } else {
                lappend items {color orange} {*}[Notch $map $c $at [expr {0.016 * $k}] 2]
            }
        }
        # the fold
        set last ""
        set i 0
        foreach p [lrange $fold 0 end-1] q [lrange $fold 1 end] {
            set shade [::racetrack::road::BandColor $i $opts]
            if {$shade ne $last} { lappend items [list color $shade]; set last $shade }
            lappend items [Line $p $q 2 2]
            incr i
        }
    }
    lappend items {color gray} {*}[Frame {*}[dict get $places times] 1] {*}[Frame {*}[dict get $places speed] 1]
    lappend items {color white} [Words BOOST 0 [expr {$bottom + 0.016 * $k}] 0.5 middle]
    dict set Drawn marks $marks
    vmdkit vmd overlay $m panels $items -host $HOST
}

# A short stroke across the circuit at a metre.
proc ::racetrack::hud::Notch {map c at half width} {
    set P [dict get $c P]
    set n [llength $P]
    lassign [lindex $P $at] x0 y0
    lassign [lindex $P [expr {($at + 1) % $n}]] x1 y1
    set len [expr {max(1e-9, hypot($x1 - $x0, $y1 - $y0))}]
    set dx [expr {-($y1 - $y0) / $len * $half}]; set dy [expr {($x1 - $x0) / $len * $half}]
    lassign [onto $map [lindex $P $at]] x y
    list [Line [list [expr {$x - $dx}] [expr {$y - $dy}]] [list [expr {$x + $dx}] [expr {$y + $dy}]] 3 $width]
}

# Where the tank is: {left right top bottom}.
proc ::racetrack::hud::Tank {} {
    variable Drawn
    set k [dict get $Drawn k]
    set y [expr {-[dict get $Drawn layout hh] + 0.035 * $k}]
    list [expr {-0.2 * $k}] [expr {0.2 * $k}] [expr {$y + 0.032 * $k}] $y
}

# A message in the middle of the screen, for some seconds of the race.
proc ::racetrack::hud::say {text {seconds 2}} {
    variable Message
    variable Now
    set Message [list $text [expr {$Now + $seconds}]]
}

# What the HUD shows, from the race's status, the ghost's place (or "") and the
# time now, in s of the race going on.
proc ::racetrack::hud::refresh {st ghost now} {
    variable HOST
    variable Drawn
    variable Maps
    variable Message
    variable Said
    variable SaidAt
    variable WORDS
    variable Now
    if {$Drawn eq ""} return
    set Now $now
    # (one of its molecules deleted by hand: the race goes on without a HUD)
    set m [::racetrack::road::mol_of hudlive]
    if {$m eq "" || [::racetrack::road::mol_of hud] eq ""} { hide; return }
    # (the window's shape, as often as the words may change)
    set due [expr {$now - $SaidAt >= $WORDS || $now < $SaidAt}]
    if {$due} {
        set L [Layout]
        if {$L ne [dict get $Drawn layout]} { Panels $L; set Said "" }
    }
    set c [dict get $Drawn c]
    set k [dict get $Drawn k]
    set hw [dict get $Drawn layout hw]; set hh [dict get $Drawn layout hh]

    # the dots and the tank
    set dots [list {materials off}]
    if {$Maps} {
        set n [dict get $c n]
        if {$ghost ne ""} {
            set at [expr {int([dict get $ghost s]) % $n}]
            lappend dots {color silver} [list sphere "[onto [dict get $Drawn map] [lindex [dict get $c P] $at]] [Layer 4]" radius [expr {0.010 * $k}] resolution 12]
        }
        set at [expr {int([dict get $st s]) % $n}]
        lappend dots {color red} [list sphere "[onto [dict get $Drawn map] [lindex [dict get $c P] $at]] [Layer 4]" radius [expr {0.012 * $k}] resolution 12]
        set r [lindex [dict get $c res] $at]
        if {$r >= 0} { dict set Drawn residue $r }
        if {[dict exists $Drawn residue]} {
            lappend dots {color orange} [list sphere "[lindex [dict get $Drawn fold] [dict get $Drawn residue]] [Layer 4]" radius [expr {0.013 * $k}] resolution 12]
        }
    }
    if {[dict get $st charge] > 0} {
        foreach {a b top bottom} [Tank] break
        lappend dots {color orange} {*}[Box $a $bottom [expr {$a + ($b - $a) * [dict get $st charge]}] $top 2]
    }
    # (drawn when they are not what is there: the car is some ticks on a metre.
    # And after the words were: the dots are kept after them in the molecule, as
    # when both were drawn each tick, since VMD lights what comes after a line)
    if {$dots ne [dict get $Drawn dots]} {
        vmdkit vmd overlay $m dots $dots -host $HOST
        dict set Drawn dots $dots
    }

    # the words
    set state [dict get $st state]
    if {!$due && $state eq [lindex $Said 0]} return
    set text {}
    foreach {x0 - - y1} [dict get [Places] times] break
    set x [expr {$x0 + 0.02 * $k}]
    set lap [expr {max(1, [dict get $st lap])}]
    set time [expr {max(0.0, [dict get $st time])}]
    lappend text white [Words "LAP $lap/[dict get $st laps]" $x [expr {$y1 - 0.055 * $k}] 0.75]
    lappend text white [Words [clock_words $time] $x [expr {$y1 - 0.12 * $k}] 0.95]
    if {[dict get $st best] ne ""} { lappend text white [Words "BEST [clock_words [dict get $st best]]" $x [expr {$y1 - 0.165 * $k}] 0.5] }
    if {[dict get $st rival] ne "" && [dict get $st gap] ne "" && $state ne "lights"} {
        if {[dict get $st gap] > 0} { set shade orange } else { set shade green }
        lappend text $shade [Words "[gap_words [dict get $st gap]] [dict get $st rival]" $x [expr {$y1 - 0.215 * $k}] 0.55]
    } elseif {[dict get $st rival] ne ""} {
        lappend text white [Words "against: [dict get $st rival]" $x [expr {$y1 - 0.215 * $k}] 0.55]
    }
    lappend text white [Words "[expr {round(3.6 * [dict get $st v])}] km/h" $x [expr {-$hh + 0.05 * $k}] 1.0]
    if {$Maps} {
        foreach {lx ly} [dict get $Drawn label] break
        lappend text white [Words [string trim "[dict get $st residue]  [dict get $st element]"] $lx $ly 0.5 middle]
    }
    set light ""
    if {$state in {lights racing}} { set light [::racetrack::race::lights [dict get $st time]] }
    if {$light eq "go"} {
        lappend text green [Words "GO!" 0 [expr {0.25 * $k}] 2 middle]
    } elseif {$light ne ""} {
        lappend text red [Words $light 0 [expr {0.25 * $k}] 2.5 middle]
    } elseif {$state eq "finished"} {
        set res [dict get $st result]
        set rows [list white FINISH 1.0 white [clock_words [dict get $res t]] 1.2 white "best lap [clock_words [dict get $res lap]]" 0.55]
        switch -- [dict get $res medal] {
            gold { lappend rows yellow "GOLD MEDAL" 0.9 }
            silver { lappend rows silver "SILVER MEDAL" 0.9 }
            bronze { lappend rows orange "BRONZE MEDAL" 0.9 }
            none { lappend rows white "no medal this time" 0.55 }
        }
        if {"best" in [dict get $res new]} {
            lappend rows green "your best race" 0.55
        } else {
            lappend rows white "[gap_words [expr {[dict get $res t] - [dict get $st best]}]] s to your best" 0.55
        }
        lappend rows silver "R race again    Esc leave" 0.5
        set y [expr {0.19 * $k}]
        foreach {shade words size} $rows {
            set y [expr {$y - 0.075 * $k * $size}]
            lappend text $shade [Words $words 0 $y $size middle]
            set y [expr {$y - 0.017 * $k}]
        }
    } elseif {$Message ne "" && $now < [lindex $Message 1]} {
        lappend text yellow [Words [lindex $Message 0] 0 [expr {0.25 * $k}] 1 middle]
    }
    if {[list $state $text] eq $Said} return
    set Said [list $state $text]
    set SaidAt $now
    set items [list {materials off}]
    if {$state eq "finished"} {
        lappend items {color black} {*}[Box [expr {-0.31 * $k}] [expr {-0.31 * $k}] [expr {0.31 * $k}] [expr {0.21 * $k}] 0]
    }
    foreach {shade words} $text { lappend items [list color $shade] $words }
    vmdkit vmd overlay $m words $items -host $HOST
    dict set Drawn dots ""
}

package provide racetrack::hud 0.2.0
