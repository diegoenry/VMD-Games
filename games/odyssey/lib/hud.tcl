# odyssey::hud — what is written on the screen. boxes and words (pure Tcl) say where
# everything is for a status of the game and a size of window; paint draws it. The drawing
# itself is the arcade part screen.
#
# Units: the picture is 2 high, from -1 to 1, and as wide as the window's shape makes it.
# A status is a state of the rules with: state (title flight paused scene card replay
# result), index, at, inside, scene (s into it), bank golds retries charges focus last,
# best (a record or ""), medal, new_best, built (0..1), sound (on off none), calm, waiting,
# fact, and, if there are, banner and said.

package require Tcl 8.6-
package require vmdgames::arcade 0.1
package require odyssey::legs 0.1
package require odyssey::story 0.1
package require odyssey::stage 0.1
package require odyssey::camera 0.1

::vmdgames::arcade::use screen ::odyssey::hud {TITLE Odyssey}
namespace eval ::odyssey::hud {
    variable HALF $::odyssey::camera::HALF
    variable FULL 40.0         ;# s of air that fill the gauge
    variable MEDALS {gold gold silver silver bronze heme none deep}
    variable S
    array set S {said "" saidtill 0}
}

# --- where everything is --------------------------------------------------------------------------

proc ::odyssey::hud::boxes {st w h} {
    foreach {k a} [Scale $w $h] break
    set l [expr {-$a + 0.04 * $k}]
    set r [expr {$a - 0.04 * $k}]
    set top [expr {1 - 0.04 * $k}]
    set low [expr {-1 + 0.04 * $k}]
    set b {}
    # (half the width, from, to: a box in the middle)
    set mid {{k wide from to} { list [expr {-$wide * $k}] $from [expr {$wide * $k}] $to }}
    switch [dict get $st state] {
        title {
            dict set b name [apply $mid $k 1.1 [expr {$top - 0.26 * $k}] $top]
            dict set b card [apply $mid $k 1.27 $low [expr {$low + 0.80 * $k}]]
        }
        card { dict set b card [apply $mid $k 1.15 [expr {-0.42 * $k}] [expr {0.44 * $k}]] }
        result { dict set b card [apply $mid $k 1.27 [expr {-0.70 * $k}] [expr {0.66 * $k}]] }
        lab { dict set b card [apply $mid $k 1.27 $low [expr {$low + 0.40 * $k}]] }
        replay { dict set b caption [apply $mid $k 0.50 [expr {$top - 0.18 * $k}] $top] }
        scene { dict set b caption [apply $mid $k 1.15 $low [expr {$low + 0.26 * $k}]] }
        default {
            dict set b air [list $l [expr {$top - 0.50 * $k}] [expr {$l + 0.58 * $k}] $top]
            dict set b goal [apply $mid $k 0.62 [expr {$top - 0.19 * $k}] $top]
            dict set b score [list [expr {$r - 0.52 * $k}] [expr {$top - 0.19 * $k}] $r $top]
            dict set b focus [list $l $low [expr {$l + 0.58 * $k}] [expr {$low + 0.16 * $k}]]
            dict set b way [list [expr {$r - 0.80 * $k}] $low $r [expr {$low + 0.16 * $k}]]
            if {[dict get $st state] eq "paused"} { dict set b card [apply $mid $k 0.80 [expr {-0.22 * $k}] [expr {0.24 * $k}]] } else {
                if {[Next $st] ne ""} { dict set b word [apply $mid $k 0.70 [expr {0.54 * $k}] [expr {0.73 * $k}]] }
                if {[dict exists $st banner] && [dict get $st banner] ne ""} { dict set b banner [apply $mid $k 1.0 [expr {0.20 * $k}] [expr {0.44 * $k}]] }
            }
        }
    }
    return $b
}
proc ::odyssey::hud::Next {st} { ::odyssey::story::next_up $st [dict get $st inside] }

# --- the words ------------------------------------------------------------------------------------

# All that is written for a status: {place x y size hue text} each.
proc ::odyssey::hud::words {st w h} {
    foreach {k a} [Scale $w $h] break
    set b [boxes $st $w $h]
    set state [dict get $st state]
    set out {}
    foreach {name box} $b {
        switch $name {
            name { lappend out [Put $box name $k 0 0.11 4.4 pale ODYSSEY middle] }
            card { lappend out {*}[[string totitle $state] $box $k $st] }
            caption {
                if {$state eq "scene"} {
                    foreach {who what} [::odyssey::story::found [dict get $st scene]] break
                    lappend out [Put $box caption $k 0 0.115 2.0 [lindex {cyan gold} [expr {$who eq "KITE"}]] "$who: $what" middle]
                    lappend out [Put $box caption $k 0 0.035 0.95 silver "any key goes on" middle]
                } else {
                    lappend out [Put $box caption $k 0 0.095 1.7 gold REPLAY middle]
                    lappend out [Put $box caption $k 0 0.03 0.95 silver "D or Enter to skip" middle]
                }
            }
            air {
                set hue [lindex {hazard pale} [expr {[dict get $st air] >= $::odyssey::rules::LOW}]]
                lappend out [Put $box air $k 0.03 0.315 4.8 $hue [Secs [dict get $st air]] left 0.36]
                lappend out [Put $box air $k 0.03 0.40 1.15 $hue AIR right]
                lappend out [Put $box air $k 0.03 0.335 0.95 silver seconds right 0.20]
                lappend out [Put $box air $k 0.03 0.045 1.05 silver SHIELDS left 0.22]
            }
            goal {
                set done [expr {[dict get $st made] >= [dict get $st quota]}]
                lappend out [Put $box goal $k 0 0.095 1.75 [lindex {gold air} $done] [::odyssey::story::goal $st] middle]
                lappend out [Put $box goal $k 0 0.03 0.95 silver "LEG [expr {[dict get $st index] + 1}] OF 6     [string toupper [dict get [::odyssey::legs::leg [dict get $st course]] title]]" middle]
            }
            score {
                lappend out [Put $box score $k 0.03 0.107 1.9 pale [expr {[dict get $st bank] + [dict get $st points]}] right]
                set best [dict get $st best]
                set text "no best yet"
                if {$best ne ""} { set text "best [dict get $best score]" }
                lappend out [Put $box score $k 0.03 0.028 0.95 silver $text right]
            }
            focus {
                set hue [lindex {pale cyan} [expr {[dict get $st focus] > 0}]]
                lappend out [Put $box focus $k 0.03 0.085 1.15 $hue "FOCUS (G)" left 0.30]
            }
            way { lappend out [Put $box way $k 0.03 0.095 0.95 silver "THE WAY HOME" left] }
            word {
                set next [Next $st]
                lappend out [Put $box word $k 0 0.098 1.8 [dict get $next hue] [dict get $next name] middle 1.10]
                set hint [dict get $next hint]
                set hue pale
                if {[dict exists $st said] && [dict get $st said] ne ""} { set hint [dict get $st said]; set hue gold }
                lappend out [Put $box word $k 0 0.032 1.15 $hue $hint middle 1.10]
            }
            banner { lappend out [Put $box banner $k 0 0.10 3.3 pale [dict get $st banner] middle] }
        }
    }
    return $out
}
proc ::odyssey::hud::Secs {air} { expr {int(ceil(max(0, $air)))} }

proc ::odyssey::hud::Title {box k st} {
    set out {}
    set y 0.70
    foreach line [::odyssey::story::call] {
        lappend out [Put $box card $k 0 $y 1.35 gold $line middle]
        set y [expr {$y - 0.075}]
    }
    set level [dict get $st level]
    set at -0.60
    foreach n {0 1 2} {
        set hue [lindex {silver cyan} [expr {$n == $level}]]
        lappend out [Put $box card $k $at 0.415 1.6 $hue "[expr {$n + 1}]  [string toupper [::odyssey::story::level $n]]" middle 0.5]
        set at [expr {$at + 0.60}]
    }
    set best [dict get $st best]
    set text "Kite is still out there"
    if {$best ne ""} { set text "Best [dict get $best score]     [dict get $best medal] medal" }
    lappend out [Put $box card $k 0 0.325 1.1 silver $text middle]
    set text "D or Enter to go"
    if {[dict get $st waiting]} { set text "Starting ..." }
    lappend out [Put $box card $k 0 0.205 2.1 air $text middle]
    lappend out [Put $box card $k 0 0.115 1.1 pale "The arrows steer: try them now, nothing can be hit here" middle]
    set sound [dict get {on "N sound off     " off "N sound on     " none ""} [dict get $st sound]]
    lappend out [Put $box card $k 0 0.04 1.0 silver "D acts     F faster     B brakes     G Focus     P pause     I lab     ${sound}C [lindex {{calm on} {calm off}} [dict get $st calm]]" middle]
    return $out
}

proc ::odyssey::hud::Lab {box k st} {
    foreach {title one two} [list {*}[dict get $st lab] {}] break
    list [Put $box card $k 0 0.315 1.8 gold $title middle] [Put $box card $k 0 0.225 1.15 pale $one middle] [Put $box card $k 0 0.155 1.1 cyan $two middle] \
        [Put $box card $k 0 0.06 1.0 silver "Arrows turn it     F nearer     B farther     1 2 3 another     I or Enter: back" middle]
}

proc ::odyssey::hud::Paused {box k st} {
    # (why, when it was not the player's doing)
    set text "P, D or Enter to go on"
    if {[dict exists $st lost] && [dict get $st lost]} { set text "The controller is gone. P, D or Enter to go on" }
    list [Put $box card $k 0 0.33 2.6 pale PAUSED middle] \
        [Put $box card $k 0 0.22 1.2 air $text middle] \
        [Put $box card $k 0 0.12 1.0 silver "Arrows steer     D acts     F faster     B brakes" middle] \
        [Put $box card $k 0 0.05 1.0 silver "G Focus     I the lab     N sound     C calm" middle]
}

proc ::odyssey::hud::Card {box k st} {
    set last [dict get $st last]
    set course [dict get $st course]
    set title [string toupper [dict get [::odyssey::legs::leg $course] title]]
    set out {}
    if {[dict get $st at] eq "retry"} {
        lappend out [Put $box card $k 0 0.69 2.6 hazard "$title: AGAIN" middle]
        lappend out [Put $box card $k 0 0.54 1.5 pale [::odyssey::story::why $last $course] middle]
        lappend out [Put $box card $k 0 0.39 1.1 silver "The same leg from its start, with the shields and the air you came with" middle]
        lappend out [Put $box card $k 0 0.17 2.0 air "D or Enter to try again" middle]
        lappend out [Put $box card $k 0 0.05 1.0 silver "Esc to the panel" middle]
        return $out
    }
    if {[dict get $last gold]} { set text "$title: GOLD"; set hue gold } else { set text "$title: CLEAR"; set hue air }
    lappend out [Put $box card $k 0 0.69 2.6 $hue $text middle]
    set text "+[dict get $last points] points     [Secs [dict get $last air]] s of air left"
    if {[dict get $last restored]} { append text "     a shield back" }
    lappend out [Put $box card $k 0 0.56 1.35 pale $text middle]
    set y 0.44
    foreach line [Lines [::odyssey::story::onward $course] [expr {1.3 * $k}] [expr {2.1 * $k}]] {
        lappend out [Put $box card $k 0 $y 1.3 gold $line middle]
        set y [expr {$y - 0.075}]
    }
    set route [::odyssey::legs::route [dict get $st branch]]
    set next [dict get [::odyssey::legs::leg [lindex $route [expr {[dict get $st index] + 1}]]] title]
    lappend out [Put $box card $k 0 0.17 2.0 air "D or Enter: $next" middle]
    lappend out [Put $box card $k 0 0.05 1.0 silver "[dict get $st bank] points     [dict get $st golds] of [expr {[dict get $st index] + 1}] legs in gold" middle]
    return $out
}

proc ::odyssey::hud::Result {box k st} {
    set medal [dict get $st medal]
    set out {}
    lappend out [Put $box card $k 0 1.20 2.8 air "BOTH CREWS HOME" middle]
    lappend out [Put $box card $k 0 0.745 2.0 [dict get {gold gold silver silver bronze heme} $medal] "[string toupper $medal] MEDAL" middle]
    set text [dict get {bronze "silver: four legs without a hit" silver "gold: six legs without a hit, none flown twice" gold "every leg without a hit, none flown twice"} $medal]
    lappend out [Put $box card $k 0 0.665 1.05 silver $text middle]
    lappend out [Put $box card $k 0 0.545 1.8 pale "[dict get $st bank] points     [::odyssey::story::level [dict get $st level]]" middle]
    set best [dict get $st best]
    if {[dict get $st new_best]} { lappend out [Put $box card $k 0 0.455 1.3 gold "NEW BEST" middle] } elseif {$best ne ""} {
        lappend out [Put $box card $k 0 0.455 1.1 silver "best [dict get $best score], [dict get $best medal] medal" middle]
    }
    set y 0.355
    foreach line [Lines [dict get $st fact] [expr {1.05 * $k}] [expr {2.4 * $k}]] {
        lappend out [Put $box card $k 0 $y 1.05 cyan $line middle]
        set y [expr {$y - 0.062}]
    }
    lappend out [Put $box card $k 0 0.12 1.7 air "D or Enter to fly again" middle]
    lappend out [Put $box card $k 0 0.04 1.0 silver "1 Cadet     2 Pilot     3 Ace     I lab     Esc to the panel" middle]
    return $out
}

# --- drawn ----------------------------------------------------------------------------------------

# The screen put up for a new game: nothing of the last one is still being said.
proc ::odyssey::hud::begin {} {
    variable S
    show
    array set S {said "" saidtill 0}
}

# An event, for what is said large.
proc ::odyssey::hud::heard {event st} {
    variable S
    foreach {what kind} $event break
    switch $what {
        begins { banner "LEG [expr {$kind + 1}]: [string toupper [dict get [::odyssey::legs::leg [dict get $st course]] title]]" 1.8 }
        shrink { banner "1500 x SMALLER" 2.6 }
        grow { banner "BACK TO SIZE" 2.0 }
        noair { banner "NO AIR ABOARD" 2.4 }
        lastshield { banner "LAST SHIELD" 1.4 }
        airlow { banner "AIR IS RUNNING LOW" 1.4 }
        missed { if {$kind eq "kite"} { banner "KITE MISSED" 2.6 } }
        nope { set S(said) [::odyssey::story::nope $kind]; set S(saidtill) [expr {$S(t) + 0.9}] }
        took - decoy - charge { set S(pulse) 1.0 }
    }
}

# The screen for a status, dt seconds after the last; flash and hue the light at the edge.
proc ::odyssey::hud::paint {st dt {flash 0} {hue hazard}} {
    variable S
    variable FULL
    variable MEDALS
    set S(t) [expr {$S(t) + $dt}]
    set S(pulse) [expr {$S(pulse) * exp(-$dt / 0.15)}]
    dict set st banner ""
    dict set st said ""
    if {$S(t) < $S(until)} { dict set st banner $S(banner) }
    if {$S(t) < $S(saidtill)} { dict set st said $S(said) }
    Stand
    foreach {w h} [display get size] break
    foreach {k a} [Scale $w $h] break
    set boxes [boxes $st $w $h]
    set key [list $w $h $boxes]
    if {$key ne $S(key)} { set S(key) $key; Back $boxes }
    set m [::odyssey::stage::id hud]
    graphics $m delete all
    graphics $m materials off
    set flight [expr {[dict get $st state] eq "flight"}]
    set calm [dict get $st calm]
    set low [expr {[dict get $st air] < $::odyssey::rules::LOW}]
    if {$flight && [dict get $st focus] > 0} { Edges $m $a 0.012 cyan }
    if {$flight && !$calm && ($low || [dict get $st lives] == 1)} { Edges $m $a [expr {0.012 + 0.008 * sin(3.6 * $S(t))}] hazard }
    if {$flash > 0} { Edges $m $a [expr {0.045 * $flash}] $hue }
    foreach {name box} $boxes {
        foreach {x0 y0 x1 y1} $box break
        switch $name {
            air {
                # the gauge, and the shields
                set x [expr {$x0 + 0.03 * $k}]
                set wide [expr {$x1 - $x0 - 0.06 * $k}]
                Hue $m deep
                Box $m $x [expr {$y0 + 0.13 * $k}] [expr {$x + $wide}] [expr {$y0 + 0.175 * $k}] 1
                Hue $m [lindex {air hazard} $low]
                if {$low && !$calm && fmod($S(t), 0.7) < 0.25} { Hue $m pale }
                Box $m $x [expr {$y0 + 0.13 * $k}] [expr {$x + $wide * max(0.0, min(1.0, [dict get $st air] / $FULL))}] [expr {$y0 + 0.175 * $k}] 2
                for {set i 0} {$i < 3} {incr i} {
                    set on [expr {$i < [dict get $st lives]}]
                    Hue $m [lindex {deep cyan} $on]
                    Disc $m [expr {$x0 + (0.31 + 0.095 * $i) * $k}] [expr {$y0 + 0.062 * $k}] [expr {[lindex {0.016 0.036} $on] * $k}] 2
                }
            }
            goal { if {$S(pulse) > 0.05} { Hue $m gold; Box $m $x0 $y0 $x1 [expr {$y0 + 0.012 * $k}] 1 } }
            focus {
                for {set i 0} {$i < 3} {incr i} {
                    set on [expr {$i < [dict get $st charges]}]
                    Hue $m [lindex {deep cyan} $on]
                    Disc $m [expr {$x0 + (0.37 + 0.075 * $i) * $k}] [expr {$y0 + 0.103 * $k}] [expr {[lindex {0.013 0.028} $on] * $k}] 2
                }
                Hue $m cyan
                set part [expr {[dict get $st focus] / $::odyssey::rescue::FOCUS}]
                if {$part > 0} { Box $m [expr {$x0 + 0.03 * $k}] [expr {$y0 + 0.03 * $k}] [expr {$x0 + (0.03 + 0.52 * $part) * $k}] [expr {$y0 + 0.052 * $k}] 1 }
            }
            way {
                set wide [expr {($x1 - $x0 - 0.06 * $k) / 6.0}]
                for {set i 0} {$i < 6} {incr i} {
                    set x [expr {$x0 + 0.03 * $k + $wide * $i}]
                    # (the legs before are whole, those to come empty)
                    set part [expr {max(0.0, min(1.0, [dict get $st index] - $i + min(1.0, [dict get $st s] / [dict get $st length])))}]
                    Hue $m deep
                    Box $m $x [expr {$y0 + 0.035 * $k}] [expr {$x + 0.9 * $wide}] [expr {$y0 + 0.065 * $k}] 1
                    Hue $m [lindex {cyan gold} [expr {$i >= 4 && [dict get $st towing]}]]
                    if {$part > 0} { Box $m $x [expr {$y0 + 0.035 * $k}] [expr {$x + 0.9 * $wide * $part}] [expr {$y0 + 0.065 * $k}] 2 }
                }
            }
            word { Arrow $m $box $k [Next $st] }
            card {
                if {[dict get $st state] eq "title" && [dict get $st built] < 1} {
                    Hue $m cyan
                    Box $m $x0 [expr {$y1 - 0.012 * $k}] [expr {$x0 + ($x1 - $x0) * [dict get $st built]}] $y1 1
                }
                if {[dict get $st state] eq "result"} {
                    Hue $m deep
                    Disc $m 0 [expr {$y0 + 0.98 * $k}] [expr {0.125 * $k}] 1
                    Hue $m [dict get $MEDALS [dict get $st medal]]
                    Disc $m 0 [expr {$y0 + 0.98 * $k}] [expr {0.105 * $k}] 3
                }
            }
        }
    }
    foreach t [words $st $w $h] {
        foreach {- x y size thue text} $t break
        Hue $m $thue
        graphics $m text [At $x $y 5] $text size [format %.3f $size] thickness [format %.1f [expr {max(1.0, $size * $h / 560.0)}]]
    }
}

# Which way to steer for the next thing: a pointer at both ends of its box.
proc ::odyssey::hud::Arrow {m box k next} {
    if {$next eq "" || [dict get $next dx] eq ""} return
    set dx [dict get $next dx]
    set dy [dict get $next dy]
    foreach {x0 y0 x1 y1} $box break
    set y [expr {($y0 + $y1) / 2}]
    Hue $m [dict get $next hue]
    set n [expr {hypot($dx, $dy)}]
    foreach x [list [expr {$x0 + 0.085 * $k}] [expr {$x1 - 0.085 * $k}]] {
        if {$n < 0.5} { Disc $m $x $y [expr {0.024 * $k}] 2; continue }
        set u [expr {0.058 * $k * $dx / $n}]
        set v [expr {0.058 * $k * $dy / $n}]
        # (its corners going round away from the eye, as the panels')
        graphics $m triangle [At [expr {$x + $u}] [expr {$y + $v}] 2] [At [expr {$x - 0.7 * $u + 0.75 * $v}] [expr {$y - 0.7 * $v - 0.75 * $u}] 2] \
            [At [expr {$x - 0.7 * $u - 0.75 * $v}] [expr {$y - 0.7 * $v + 0.75 * $u}] 2]
    }
}

# The panels: drawn when their places change.
proc ::odyssey::hud::Back {boxes} {
    set m [::odyssey::stage::id hudback]
    graphics $m delete all
    graphics $m materials off
    Hue $m black
    foreach {name box} $boxes { if {$name ni {name banner}} { Box $m {*}$box 0 } }
    Hue $m hull
    foreach {name box} $boxes {
        if {$name in {name banner}} continue
        foreach {x0 y0 x1 y1} $box break
        foreach {a b c d} [list $x0 $y0 $x1 $y0 $x1 $y0 $x1 $y1 $x1 $y1 $x0 $y1 $x0 $y1 $x0 $y0] { graphics $m line [At $a $b 1] [At $c $d 1] width 1 }
    }
}

package provide odyssey::hud 0.1.0
