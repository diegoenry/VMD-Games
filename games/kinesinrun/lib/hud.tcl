# kinesinrun::hud — what is written on the screen. boxes and words (pure Tcl) say where
# everything is for a state of the game and a size of window; paint draws it in two
# molecules that stand still before the eye: hudback (panels, the route), redrawn when
# the places change, and hud, redrawn for each picture.
#
# Units: the picture is 2 high, from -1 to 1, and as wide as the window's shape makes it.
# A status is a state of the rules with: circuit, state (title flyover running paused
# replay result), next_up (of the rules), best (a record or ""), medal, new_best, built
# (0..1), metre (the flyover's), sound (on off none), calm, waiting, cause (of a loss),
# and, if there are, banner and fact.

package require Tcl 8.6-
package require kinesinrun::course 0.1
package require kinesinrun::stage 0.1

namespace eval ::kinesinrun::hud {
    variable Z 1.90            ;# the depth it stands at: the eye is at 2, the near clip at 1.95
    variable HALF 0.55         ;# half the picture's height at 1 from the eye (stage: height 4.4)
    # how far the pen goes for each of VMD's letters at size 1, from space to ~
    variable WIDTHS {
        .0300 .0150 .0240 .0315 .0300 .0360 .0390 .0150 .0210 .0210 .0240 .0300 .0120 .0300 .0300 .0330
        .0300 .0300 .0300 .0300 .0300 .0300 .0300 .0300 .0300 .0300 .0120 .0120 .0360 .0390 .0360 .0270
        .0405 .0270 .0315 .0315 .0315 .0285 .0270 .0315 .0330 .0120 .0240 .0315 .0255 .0360 .0330 .0330
        .0315 .0330 .0315 .0300 .0240 .0330 .0270 .0360 .0300 .0270 .0300 .0210 .0210 .0210 .0240 .0270
        .0120 .0285 .0285 .0270 .0285 .0270 .0180 .0285 .0285 .0120 .0150 .0255 .0120 .0450 .0285 .0285
        .0285 .0285 .0195 .0255 .0180 .0285 .0240 .0330 .0255 .0240 .0255 .0210 .0120 .0210 .0360
    }
    variable HUES {gold gold atp atp shield shield magnet magnet spring spring boots pale
        block hazard wall hazard gap hazard mine hazard sweep hazard breach breach arch leg2}
    variable CAUSES {block "a spike" wall "the wall of spikes" gap "the red gap" mine "a mine" breach "the wide break" sweep "the sweeper" arch "the purple arch"}
    variable S
    array set S {key "" banner "" until 0 t 0 pulse 0 flash 0 flashhue hazard route {}}
}

proc ::kinesinrun::hud::width {text size} {
    variable WIDTHS
    set w 0.0
    foreach c [split $text ""] {
        set i [expr {[scan $c %c] - 32}]
        if {$i < 0 || $i >= [llength $WIDTHS]} { set i 0 }
        set w [expr {$w + [lindex $WIDTHS $i]}]
    }
    expr {$w * $size}
}

# --- where everything is --------------------------------------------------------------------------

# {k a}: k how large the things are (less in a narrow window), a half the picture's width.
proc ::kinesinrun::hud::Scale {w h} {
    set a [expr {double(max(1, $w)) / max(1, $h)}]
    list [expr {min(1.0, $a / 1.33)}] $a
}

# The places of a status: name {x0 y0 x1 y1} …
proc ::kinesinrun::hud::boxes {st w h} {
    lassign [Scale $w $h] k a
    set l [expr {-$a + 0.04 * $k}]
    set r [expr {$a - 0.04 * $k}]
    set top [expr {1 - 0.04 * $k}]
    set low [expr {-1 + 0.04 * $k}]
    set b {}
    switch [dict get $st state] {
        title {
            dict set b name [list [expr {-1.1 * $k}] [expr {$top - 0.26 * $k}] [expr {1.1 * $k}] $top]
            dict set b card [list [expr {-1.27 * $k}] $low [expr {1.27 * $k}] [expr {$low + 0.70 * $k}]]
        }
        flyover { dict set b caption [list [expr {-1.1 * $k}] $low [expr {1.1 * $k}] [expr {$low + 0.24 * $k}]] }
        result {
            set low -0.70
            if {[dict get $st over] eq "lost"} { set low -0.22 }
            dict set b card [list [expr {-1.27 * $k}] [expr {$low * $k}] [expr {1.27 * $k}] [expr {0.62 * $k}]]
        }
        default {
            dict set b counter [list $l [expr {$top - 0.46 * $k}] [expr {$l + 0.60 * $k}] $top]
            dict set b score [list [expr {$r - 0.52 * $k}] [expr {$top - 0.22 * $k}] $r $top]
            dict set b ring [list $l $low [expr {$l + 0.42 * $k}] [expr {$low + 0.42 * $k}]]
            dict set b route [list [expr {$r - 0.80 * $k}] $low $r [expr {$low + 0.38 * $k}]]
            if {[llength [Powers $st]]} {
                dict set b powers [list $l [expr {$low + (0.46) * $k}] [expr {$l + 0.60 * $k}] [expr {$low + (0.48 + 0.075 * [llength [Powers $st]]) * $k}]]
            }
            if {[dict get $st state] eq "running" && [dict get $st next_up] ne ""} {
                dict set b word [list [expr {-0.60 * $k}] [expr {0.56 * $k}] [expr {0.60 * $k}] [expr {0.74 * $k}]]
            }
            if {[dict get $st state] eq "running" && [dict exists $st banner] && [dict get $st banner] ne ""} {
                dict set b banner [list [expr {-0.75 * $k}] [expr {0.24 * $k}] [expr {0.75 * $k}] [expr {0.46 * $k}]]
            }
            if {[dict get $st state] eq "paused"} { dict set b card [list [expr {-0.62 * $k}] [expr {-0.16 * $k}] [expr {0.62 * $k}] [expr {0.20 * $k}]] }
            if {[dict get $st state] eq "replay"} { dict set b caption [list [expr {-0.50 * $k}] [expr {0.56 * $k}] [expr {0.50 * $k}] [expr {0.74 * $k}]] }
        }
    }
    return $b
}

# The powers that are on: {name hue part} each, part of its time left (0..1).
proc ::kinesinrun::hud::Powers {st} {
    set out {}
    if {[dict get $st boost] > 0} { lappend out [list BOOST atp [expr {[dict get $st boost] / 2.4}]] }
    if {[dict get $st magnet] > 0} { lappend out [list MAGNET magnet [expr {[dict get $st magnet] / 5.0}]] }
    if {[dict get $st spring] > 0} { lappend out [list SPRING spring [expr {[dict get $st spring] / 6.0}]] }
    if {[dict get $st shield]} { lappend out {SHIELD shield 1.0} }
    if {[dict get $st boots]} { lappend out {BOOTS pale 1.0} }
    return $out
}

# --- the words ------------------------------------------------------------------------------------

# Words in a box: x, y from its lower left corner in k, side left middle right; made
# smaller when they would be wider than most (in k; 0: than the box).
proc ::kinesinrun::hud::Put {box name k x y size hue text {side left} {most 0}} {
    lassign $box x0 y0 x1 y1
    set wide [expr {$x1 - $x0 - 0.06 * $k}]
    if {$most > 0} { set wide [expr {min($wide, $most * $k)}] }
    set size [expr {$size * $k}]
    set w [width $text $size]
    if {$w > $wide} { set size [expr {$size * $wide / $w}]; set w $wide }
    switch $side {
        left { set at [expr {$x0 + $x * $k}] }
        middle { set at [expr {($x0 + $x1) / 2 + $x * $k - $w / 2}] }
        right { set at [expr {$x1 - $x * $k - $w}] }
    }
    list $name $at [expr {$y0 + $y * $k}] $size $hue $text
}

# A text cut in lines no wider than that at a size.
proc ::kinesinrun::hud::Lines {text size wide} {
    set lines {}
    set line ""
    foreach w [split $text " "] {
        set more [string trimleft "$line $w"]
        if {$line ne "" && [width $more $size] > $wide} { lappend lines $line; set line $w } else { set line $more }
    }
    lappend lines $line
}

# All that is written for a status: {place x y size hue text} each.
proc ::kinesinrun::hud::words {st w h} {
    variable CAUSES
    lassign [Scale $w $h] k a
    set b [boxes $st $w $h]
    set c [dict get $st circuit]
    set out {}
    foreach {name box} $b {
        switch $name {
            name { lappend out [Put $box name $k 0 0.12 4.2 pale "KINESIN RUN" middle] }
            card {
                switch [dict get $st state] {
                    title { lappend out {*}[Title $box $k $st $c] }
                    paused {
                        lappend out [Put $box card $k 0 0.22 2.6 pale PAUSED middle]
                        lappend out [Put $box card $k 0 0.09 1.15 leg1 "P, J or Enter to go on" middle]
                    }
                    result { lappend out {*}[Result $box $k $st $c] }
                }
            }
            caption {
                if {[dict get $st state] eq "flyover"} {
                    set leg [expr {min(4, 1 + int([dict get $st metre] / [dict get $c span]))}]
                    lappend out [Put $box caption $k 0 0.145 1.7 pale "FLYOVER   LEG $leg / 4" middle]
                    lappend out [Put $box caption $k 0 0.05 1.15 leg1 "J or Enter to run     V to fly again" middle]
                } else {
                    lappend out [Put $box caption $k 0 0.10 1.7 gold REPLAY middle]
                    lappend out [Put $box caption $k 0 0.035 0.95 leg1 "J or Enter to skip" middle]
                }
            }
            counter {
                lappend out [Put $box counter $k 0.03 0.372 1.15 silver LIVES left 0.2]
                set count [dict get $st count]
                set goal [dict get $c goal]
                lappend out [Put $box counter $k 0.03 0.185 3.3 [expr {$count >= $goal ? "atp" : "gold"}] $count left 0.24]
                lappend out [Put $box counter $k 0.29 0.235 1.25 silver "of $goal" left 0.28]
                lappend out [Put $box counter $k 0.29 0.180 1.05 silver "pickups" left 0.28]
                lappend out [Put $box counter $k 0.03 0.052 1.15 silver "ATP (F)"]
            }
            score {
                lappend out [Put $box score $k 0.03 0.115 2.1 pale [dict get $st score] right]
                set best [dict get $st best]
                lappend out [Put $box score $k 0.03 0.045 0.95 silver [expr {$best eq "" ? "no best yet" : "best [dict get $best score]"}] right]
            }
            route {
                set part [expr {int(100 * [dict get $st s] / [dict get $c length])}]
                lappend out [Put $box route $k 0.03 0.32 0.95 silver [string toupper [dict get $c destination]] left 0.58]
                lappend out [Put $box route $k 0.03 0.32 1.0 gold "$part%" right 0.14]
            }
            powers {
                set y [expr {0.02 + 0.075 * ([llength [Powers $st]] - 1) + 0.03}]
                foreach p [Powers $st] {
                    lappend out [Put $box powers $k 0.03 $y 1.1 [lindex $p 1] [lindex $p 0]]
                    set y [expr {$y - 0.075}]
                }
            }
            word {
                set u [dict get $st next_up]
                set hue [dict get $::kinesinrun::hud::HUES [dict get $u kind]]
                lappend out [Put $box word $k 0 0.092 2.1 $hue [string toupper [dict get $u words]] middle 0.74]
                set turn [dict get $u turn]
                if {$turn < 0} { lappend out [Put $box word $k 0.03 0.095 1.6 pale "<< [expr {-$turn}]" left 0.16] }
                if {$turn > 0} { lappend out [Put $box word $k 0.03 0.095 1.6 pale "$turn >>" right 0.16] }
            }
            banner { lappend out [Put $box banner $k 0 0.075 3.4 pale [dict get $st banner] middle] }
        }
    }
    return $out
}

proc ::kinesinrun::hud::Title {box k st c} {
    set out {}
    set n [dict get $c n]
    lappend out [Put $box card $k 0 0.58 2.3 leg1 [string toupper [dict get $c name]] middle 1.7]
    lappend out [Put $box card $k 0.05 0.585 1.5 pale "<" left] [Put $box card $k 0.05 0.585 1.5 pale ">" right]
    lappend out [Put $box card $k 0 0.485 1.2 pale "[dict get $c motor] carries [dict get $c payload] to the [dict get $c destination]" middle]
    lappend out [Put $box card $k 0 0.405 1.1 gold "Circuit [expr {$n + 1}] of 6     deliver with [dict get $c goal] of [dict get $c pickups] pickups" middle]
    set best [dict get $st best]
    if {$best eq ""} { set text "Not delivered yet" } else {
        set text "Best [dict get $best score]     [dict get $best count] pickups     [dict get $best medal] medal"
    }
    lappend out [Put $box card $k 0 0.325 1.1 silver $text middle]
    if {[dict get $st waiting]} { set text "Starting ..." } else { set text "J or Enter to run" }
    lappend out [Put $box card $k 0 0.20 2.0 atp $text middle]
    set sound [dict get {on "N sound off     " off "N sound on     " none ""} [dict get $st sound]]
    lappend out [Put $box card $k 0 0.105 1.0 silver "Left / Right circuit     V flyover     ${sound}C [expr {[dict get $st calm] ? "calm off" : "calm on"}]" middle]
    lappend out [Put $box card $k 0 0.035 1.0 silver "Arrows move     Up jumps     M mega jump     Down lands     F ATP boost     P pause" middle]
    return $out
}

proc ::kinesinrun::hud::Result {box k st c} {
    variable CAUSES
    set out {}
    set count [dict get $st count]
    set goal [dict get $c goal]
    if {[dict get $st over] eq "won"} {
        set medal [dict get $st medal]
        lappend out [Put $box card $k 0 1.16 3.0 atp DELIVERED middle]
        lappend out [Put $box card $k 0 1.055 1.2 pale "[dict get $c payload] is at the [dict get $c destination]" middle]
        lappend out [Put $box card $k 0 0.68 2.0 [dict get {gold gold silver silver bronze leg3} $medal] "[string toupper $medal] MEDAL" middle]
        if {$medal ne "gold"} {
            set text [expr {$medal eq "bronze" ? "silver: 80% of the pickups" : "gold: 95% of the pickups and no life lost"}]
            lappend out [Put $box card $k 0 0.61 1.0 silver $text middle]
        }
        set next "J or Enter for the next circuit"
    } else {
        lappend out [Put $box card $k 0 0.68 3.0 hazard "NOT DELIVERED" middle]
        set cause [dict get $st cause]
        if {$cause eq "short"} { set text "At the end with $count pickups: $goal were needed" } else {
            set text "Stopped by [dict get $CAUSES $cause] at [expr {int([dict get $st s])}] m of [expr {int([dict get $c length])}]"
        }
        lappend out [Put $box card $k 0 0.565 1.4 pale $text middle]
        lappend out [Put $box card $k 0 0.405 1.1 gold "[expr {int(100 * [dict get $st s] / [dict get $c length])}]% of the way" middle]
        lappend out [Put $box card $k 0 0.29 1.5 pale "[dict get $st score] points     $count of [dict get $c pickups] pickups" middle]
        lappend out [Put $box card $k 0 0.145 1.8 atp "J or Enter to run again" middle]
        lappend out [Put $box card $k 0 0.04 1.0 silver "Left / Right another circuit     Esc to the panel" middle]
        return $out
    }
    set best [dict get $st best]
    lappend out [Put $box card $k 0 0.51 1.7 pale "[dict get $st score] points     $count of [dict get $c pickups] pickups" middle]
    if {[dict get $st new_best]} { lappend out [Put $box card $k 0 0.425 1.3 gold "NEW BEST" middle] } elseif {$best ne ""} {
        lappend out [Put $box card $k 0 0.425 1.1 silver "best [dict get $best score]" middle]
    }
    if {[dict exists $st fact]} {
        set y 0.33
        foreach line [Lines [dict get $st fact] [expr {1.05 * $k}] [expr {2.4 * $k}]] {
            lappend out [Put $box card $k 0 $y 1.05 leg1 $line middle]
            set y [expr {$y - 0.062}]
        }
    }
    lappend out [Put $box card $k 0 0.115 1.6 atp $next middle]
    lappend out [Put $box card $k 0 0.04 1.0 silver "Left / Right another circuit     Esc to the panel" middle]
    return $out
}

# --- drawn ----------------------------------------------------------------------------------------

proc ::kinesinrun::hud::At {x y {layer 0}} {
    variable Z
    variable HALF
    set z [expr {$Z + 0.0006 * $layer}]
    set f [expr {(2 - $z) * $HALF}]
    list [expr {$x * $f}] [expr {$y * $f}] $z
}
# (The corners go round away from the eye: facing it, VMD's lights shine on the panel,
# materials off or not, and black comes out grey.)
proc ::kinesinrun::hud::Box {m x0 y0 x1 y1 layer} {
    set p [At $x0 $y0 $layer]; set q [At $x1 $y0 $layer]; set r [At $x1 $y1 $layer]; set s [At $x0 $y1 $layer]
    graphics $m triangle $p $r $q
    graphics $m triangle $p $s $r
}
# (Flat, its corners going round away from the eye too: a ball near the picture's edge
# is seen from the side and comes out as an egg.)
proc ::kinesinrun::hud::Disc {m x y r layer} {
    set mid [At $x $y $layer]
    set was [At [expr {$x + $r}] $y $layer]
    for {set i 1} {$i <= 16} {incr i} {
        set a [expr {$i * acos(-1) / 8}]
        set now [At [expr {$x + $r * cos($a)}] [expr {$y + $r * sin($a)}] $layer]
        graphics $m triangle $mid $now $was
        set was $now
    }
}
proc ::kinesinrun::hud::Hue {m name} { graphics $m color [::kinesinrun::stage::hue $name] }

proc ::kinesinrun::hud::show {} {
    variable S
    array set S {key "" banner "" until 0 t 0 pulse 0 flash 0}
    set I {{1 0 0 0} {0 1 0 0} {0 0 1 0} {0 0 0 1}}
    foreach {key title} {hudback "Kinesin Run panel" hud "Kinesin Run words"} {
        set m [::kinesinrun::stage::made $key $title]
        molinfo $m set {center_matrix rotate_matrix scale_matrix global_matrix} [list $I $I $I $I]
        mol fix $m
    }
}
proc ::kinesinrun::hud::hide {} { ::kinesinrun::stage::drop hud* }

# The path as a line for the route's panel, {x y} each, from 0 to 1 both ways.
proc ::kinesinrun::hud::route {c p} {
    variable S
    set from [lindex [::kinesinrun::course::at $p 0] 0]
    set to [lindex [::kinesinrun::course::at $p [dict get $c length]] 0]
    set dx [expr {[lindex $to 0] - [lindex $from 0]}]
    set dz [expr {[lindex $to 2] - [lindex $from 2]}]
    set n [expr {max(1e-6, hypot($dx, $dz))}]
    set line {}
    for {set i 0} {$i <= 120} {incr i} {
        lassign [lindex [::kinesinrun::course::at $p [expr {[dict get $c length] * $i / 120.0}]] 0] x y z
        lappend line [list [expr {($x * $dx + $z * $dz) / $n}] $y]
    }
    set xs [lmap q $line { lindex $q 0 }]
    set ys [lmap q $line { lindex $q 1 }]
    set x0 [tcl::mathfunc::min {*}$xs]; set wx [expr {max(1e-6, [tcl::mathfunc::max {*}$xs] - $x0)}]
    set y0 [tcl::mathfunc::min {*}$ys]; set wy [expr {max(1e-6, [tcl::mathfunc::max {*}$ys] - $y0)}]
    set S(route) [lmap q $line { list [expr {([lindex $q 0] - $x0) / $wx}] [expr {([lindex $q 1] - $y0) / $wy}] }]
    set S(key) ""
}
proc ::kinesinrun::hud::OnRoute {box k part} {
    variable S
    lassign $box x0 y0 x1 y1
    set f [expr {120 * max(0.0, min(1.0, $part))}]
    set i [expr {min(119, int($f))}]
    lassign [lindex $S(route) $i] a b
    lassign [lindex $S(route) [expr {$i + 1}]] c d
    set t [expr {$f - $i}]
    list [expr {$x0 + 0.05 * $k + ($x1 - $x0 - 0.10 * $k) * ($a + $t * ($c - $a))}] [expr {$y0 + 0.05 * $k + ($y1 - $y0 - 0.15 * $k) * ($b + $t * ($d - $b))}]
}

# An event of the rules, for what is said large and for what lights up.
proc ::kinesinrun::hud::heard {event} {
    variable S
    switch [lindex $event 0] {
        leg { banner "LEG [lindex $event 1] / 4" 1.4 }
        lastlife { banner "LAST LIFE" 1.4 }
        pickup { set S(pulse) 1.0 }
    }
}
proc ::kinesinrun::hud::banner {text secs} { variable S; set S(banner) $text; set S(until) [expr {$S(t) + $secs}] }

# The screen for a status, dt seconds after the last; flash and hue the light at the edge.
proc ::kinesinrun::hud::paint {st dt {flash 0} {hue hazard}} {
    variable S
    variable HUES
    set S(t) [expr {$S(t) + $dt}]
    set S(pulse) [expr {$S(pulse) * exp(-$dt / 0.15)}]
    dict set st banner ""
    if {$S(t) < $S(until)} { dict set st banner $S(banner) }
    lassign [display get size] w h
    lassign [Scale $w $h] k a
    set boxes [boxes $st $w $h]
    set key [list $w $h $boxes]
    if {$key ne $S(key)} { set S(key) $key; Back $boxes $k }
    set m [::kinesinrun::stage::id hud]
    graphics $m delete all
    graphics $m materials off
    # boxes, discs, lines, words, in this order: VMD lights what comes after a line
    foreach {name box} $boxes {
        lassign $box x0 y0 x1 y1
        switch $name {
            powers {
                set y [expr {$y1 - 0.055 * $k}]
                foreach p [Powers $st] {
                    lassign $p - ph part
                    Hue $m $ph
                    set from [expr {$x0 + 0.30 * $k}]
                    Box $m $from $y [expr {$from + 0.27 * $k * max(0.02, $part)}] [expr {$y + 0.028 * $k}] 1
                    set y [expr {$y - 0.075 * $k}]
                }
            }
            word {
                set u [dict get $st next_up]
                Hue $m [dict get $HUES [dict get $u kind]]
                set half [expr {0.56 * $k * min(1.0, [dict get $u eta] / 2.5)}]
                Box $m -$half [expr {$y0 + 0.025 * $k}] $half [expr {$y0 + 0.045 * $k}] 1
            }
            card {
                if {[dict get $st state] eq "title" && [dict get $st built] < 1} {
                    Hue $m leg1
                    Box $m $x0 [expr {$y1 - 0.012 * $k}] [expr {$x0 + ($x1 - $x0) * [dict get $st built]}] $y1 1
                }
            }
        }
    }
    if {[dict get $st state] eq "running" && [dict get $st life] == 1 && ![dict get $st calm]} {
        # the last life: a thin red edge that breathes, slowly
        Edges $m $a [expr {0.010 + 0.006 * sin(3.6 * $S(t))}] hazard
    }
    if {$flash > 0} { Edges $m $a [expr {0.045 * $flash}] $hue }
    foreach {name box} $boxes {
        lassign $box x0 y0 x1 y1
        switch $name {
            counter {
                for {set i 0} {$i < 3} {incr i} {
                    Hue $m [expr {$i < [dict get $st life] ? "headA" : "bead2"}]
                    Disc $m [expr {$x0 + (0.27 + 0.11 * $i) * $k}] [expr {$y0 + 0.385 * $k}] [expr {($i < [dict get $st life] ? 0.042 : 0.016) * $k}] 2
                    Hue $m [expr {$i < [dict get $st atp] ? "atp" : "bead2"}]
                    Disc $m [expr {$x0 + (0.31 + 0.10 * $i) * $k}] [expr {$y0 + 0.063 * $k}] [expr {($i < [dict get $st atp] ? 0.034 : 0.014) * $k}] 2
                }
                if {$S(pulse) > 0.05} { Hue $m gold; Box $m $x0 $y0 [expr {$x0 + 0.014 * $k}] $y1 1 }
            }
            ring { Ring $m $box $k $st }
            route {
                Hue $m gold
                lassign [OnRoute $box $k [expr {[dict get $st s] / [dict get $st circuit length]}]] x y
                Disc $m $x $y [expr {0.024 * $k}] 3
            }
            card {
                if {[dict get $st state] eq "result" && [dict get $st over] eq "lost"} {
                    # how far it got
                    Hue $m bead2
                    Box $m [expr {-0.8 * $k}] [expr {$y0 + 0.475 * $k}] [expr {0.8 * $k}] [expr {$y0 + 0.500 * $k}] 1
                    Hue $m gold
                    Box $m [expr {-0.8 * $k}] [expr {$y0 + 0.475 * $k}] [expr {(-0.8 + 1.6 * min(1.0, [dict get $st s] / [dict get $st circuit length])) * $k}] [expr {$y0 + 0.500 * $k}] 2
                }
                if {[dict get $st state] eq "result" && [dict get $st over] eq "won"} {
                    Hue $m leg2
                    Disc $m 0 [expr {$y0 + 0.88 * $k}] [expr {0.125 * $k}] 1
                    Hue $m [dict get {gold gold silver silver bronze leg3} [dict get $st medal]]
                    Disc $m 0 [expr {$y0 + 0.88 * $k}] [expr {0.105 * $k}] 3
                }
            }
        }
    }
    foreach t [words $st $w $h] {
        lassign $t - x y size thue text
        Hue $m $thue
        graphics $m text [At $x $y 5] $text size [format %.3f $size] thickness [format %.1f [expr {max(1.0, $size * $h / 560.0)}]]
    }
}

proc ::kinesinrun::hud::Edges {m a wide hue} {
    Hue $m $hue
    set w [expr {$a - $wide}]
    Box $m -$a [expr {1 - $wide}] $a 1 1
    Box $m -$a -1 $a [expr {-1 + $wide}] 1
    Box $m -$a -1 -$w 1 1
    Box $m $w -1 $a 1 1
}

# The tube's cross-section turning under the runner, who is always at the top; the lanes
# of the next object are lit.
proc ::kinesinrun::hud::Ring {m box k st} {
    variable HUES
    lassign $box x0 y0 x1 y1
    set x [expr {($x0 + $x1) / 2}]
    set y [expr {($y0 + $y1) / 2 - 0.012 * $k}]
    lassign [lindex [dict get $st circuit events] [dict get $st next]] - kind lane
    for {set i 0} {$i < 13} {incr i} {
        set a [expr {2 * acos(-1) * ($i - [dict get $st x]) / 13}]
        set hue bead2
        set r 0.020
        if {$kind ne ""} {
            set off [expr {abs([::kinesinrun::course::delta $lane $i])}]
            if {$kind in {gap breach arch} || $off < 0.5 || ($kind in {wall sweep} && $off < 1.5)} { set hue [dict get $HUES $kind]; set r 0.032 }
        }
        Hue $m $hue
        Disc $m [expr {$x + 0.135 * $k * sin($a)}] [expr {$y + 0.135 * $k * cos($a)}] [expr {$r * $k}] 2
    }
    Hue $m headA
    Disc $m $x [expr {$y + (0.186 + 0.012 * min(1.5, [dict get $st y])) * $k}] [expr {0.018 * $k}] 3
}

# The panels and the route: drawn when their places change.
proc ::kinesinrun::hud::Back {boxes k} {
    variable S
    set m [::kinesinrun::stage::id hudback]
    graphics $m delete all
    graphics $m materials off
    foreach {name box} $boxes {
        if {$name in {name banner}} continue
        Hue $m black
        Box $m {*}$box 0
    }
    foreach {name box} $boxes {
        if {$name in {name banner}} continue
        lassign $box x0 y0 x1 y1
        Hue $m bead2
        foreach {a b c d} [list $x0 $y0 $x1 $y0 $x1 $y0 $x1 $y1 $x1 $y1 $x0 $y1 $x0 $y1 $x0 $y0] {
            graphics $m line [At $a $b 1] [At $c $d 1] width 1
        }
        if {$name eq "route" && [llength $S(route)]} {
            for {set leg 1} {$leg <= 4} {incr leg} {
                Hue $m leg$leg
                set was ""
                for {set i 0} {$i <= 30} {incr i} {
                    set now [OnRoute $box $k [expr {($leg - 1 + $i / 30.0) / 4}]]
                    if {$was ne ""} { graphics $m line [At {*}$was 1] [At {*}$now 1] width 2 }
                    set was $now
                }
            }
        }
    }
}

package provide kinesinrun::hud 0.1.0
