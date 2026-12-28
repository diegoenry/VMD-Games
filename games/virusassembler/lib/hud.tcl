# virusassembler::hud — what is written on the screen: the level and the score, the
# loose protein, the place under the cursor, the net, the next piece, messages and
# the card at the end.
#
# VMD has no overlay, but each molecule has a view of its own. The HUD is two
# molecules just behind the near clipping plane, fixed, so that neither the mouse nor
# the game moves them: hud (the panels and the empty net: drawn again only when the
# window changes shape) and hudlive (what changes). Its middle is 0 0, its edges ±hw
# and ±hh (layout). VMD's letters are as tall as the window makes them.
#
# (VMD lights what is drawn after a line or a text, materials off or not: so each
# drawing begins with materials off, and has its boxes before its lines and words.)
#
# (What is done at every step, or for the words ten times a second, has no lassign:
# VMD's is a script procedure, and slow. foreach … break does the same where the
# list is never empty.)

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require virusassembler::vec 0.1
package require virusassembler::game 0.1
package require virusassembler::scene 0.1

namespace eval ::virusassembler::hud {
    variable HOST VirusAssembler
    variable Z 1.96            ;# the eye is at 2; the near plane 0.035 before it (virusassembler::look)
    variable LETTER 0.031      ;# of hh, a letter at size 1
    variable WORDS 0.1         ;# s between two changes of the words
    variable Level ""
    variable Window ""         ;# the window's size, for tests without one
    variable L {}              ;# the layout drawn: {hw hh k mode over early}
    variable EARLY 3           ;# pieces for which the keys are said
    variable Cells {}          ;# the net on the screen
    variable Seen [dict create]  ;# what each drawing shows, so as not to draw it again
    variable At -1000.0        ;# when the words were last changed
    variable Message ""        ;# {text until}
    variable Now 0.0
    variable State ""          ;# the state the words were drawn for
    variable Still {}          ;# the views both molecules have, while nothing disturbs them
}

# --- arithmetic and words ---------------------------------------------------------------------------

# The screen's half width and height at the HUD's depth.
proc ::virusassembler::hud::layout {width height dheight distance} {
    variable Z
    set hh [expr {(2 - $Z) * ($dheight / 2.0) / (2 - $distance)}]
    dict create hw [expr {$hh * $width / double($height)}] hh $hh
}

# Flat polygons {x y …} fitted into a box {x0 y0 x1 y1}, their proportions kept.
proc ::virusassembler::hud::Fitted {polygons box} {
    set xs {}; set ys {}
    foreach p $polygons { foreach {x y} $p { lappend xs $x; lappend ys $y } }
    set xs [lsort -real $xs]; set ys [lsort -real $ys]
    lassign $box x0 y0 x1 y1
    set k [expr {min(($x1 - $x0) / max(1e-9, [lindex $xs end] - [lindex $xs 0]), ($y1 - $y0) / max(1e-9, [lindex $ys end] - [lindex $ys 0]))}]
    set cx [expr {([lindex $xs 0] + [lindex $xs end]) / 2}]; set cy [expr {([lindex $ys 0] + [lindex $ys end]) / 2}]
    set mx [expr {($x0 + $x1) / 2.0}]; set my [expr {($y0 + $y1) / 2.0}]
    lmap p $polygons {
        set q {}
        foreach {x y} $p { lappend q [expr {$mx + $k * ($x - $cx)}] [expr {$my + $k * ($y - $cy)}] }
        set q
    }
}
proc ::virusassembler::hud::net_points {level box} { Fitted [dict get $level net] $box }

# A piece laid flat: a polygon for each of its capsomers.
proc ::virusassembler::hud::flat_piece {joins} {
    set out [list [::virusassembler::vec::polygon [lindex $joins 0 0] 0.0 0.0 1.0 0.0]]
    foreach join [lrange $joins 1 end] {
        lassign $join to edge ring
        set p [lindex $out $to]
        set n [expr {[llength $p] / 2}]
        set a [expr {$edge % $n}]; set b [expr {($a + 1) % $n}]
        # (its own edges are counted from the one it was reached by)
        lappend out [::virusassembler::vec::polygon $ring {*}[lrange $p [expr {2 * $b}] [expr {2 * $b + 1}]] {*}[lrange $p [expr {2 * $a}] [expr {2 * $a + 1}]]]
    }
    return $out
}

proc ::virusassembler::hud::clock_words {t} {
    set d [expr {int(round($t * 10))}]
    format "%d:%02d.%d" [expr {$d / 600}] [expr {$d / 10 % 60}] [expr {$d % 10}]
}
proc ::virusassembler::hud::score_words {mode score} {
    if {$mode eq "clock"} { return [clock_words $score] }
    if {$score == 1} { return "1 piece" }
    return "$score pieces"
}
proc ::virusassembler::hud::marks_words {level mode} {
    foreach {gold silver} [::virusassembler::game::marks $level $mode] break
    if {$mode eq "clock"} {
        set gold [format "%d:%02d" [expr {int($gold) / 60}] [expr {int($gold) % 60}]]
        set silver [format "%d:%02d" [expr {int($silver) / 60}] [expr {int($silver) % 60}]]
    }
    return "gold $gold  silver $silver"
}
proc ::virusassembler::hud::bonds_words {bonds holds {falling 0}} {
    if {!$bonds} { return "anywhere will do" }
    set said "$bonds bonds"
    if {$bonds == 1} { set said "1 bond" }
    if {$falling} { append said ", $falling about to fall" }
    if {$holds} { return "$said: holds" }
    return "$said: will tremble"
}
# The place under the cursor: {words colour}.
proc ::virusassembler::hud::place_words {g site spin} {
    set here [::virusassembler::game::here $g $site $spin]
    if {![dict get $here fits]} { return {{does not fit} red} }
    list [bonds_words [dict get $here bonds] [dict get $here holds] [expr {[dict get $here bonds] - [dict get $here stays]}]] [lindex {yellow green} [dict get $here holds]]
}

# --- the molecules ------------------------------------------------------------------------------------

proc ::virusassembler::hud::mols {} {
    lmap what {hud hudlive} { set m [::virusassembler::scene::mol_of $what]; if {$m eq ""} { continue }; set m }
}

# Both seen as the HUD is, and fixed there. (VMD goes on drawing a fixed molecule as it
# last saw it, whatever its matrices say: it is let go while they are set.)
proc ::virusassembler::hud::still {} {
    variable Z
    variable Still
    foreach m [mols] {
        mol free $m
        vmdkit vmd set_views [dict create $m [::virusassembler::view::matrices $::virusassembler::vec::SAME {0.0 0.0 0.0} 1.0 [list 0.0 0.0 $Z]]]
        mol fix $m
    }
    set Still [vmdkit vmd views [mols]]
}

proc ::virusassembler::hud::show {level} {
    variable Level
    variable L
    variable Seen
    variable At
    variable Message
    hide
    foreach what {hud hudlive} { ::virusassembler::scene::Molecule $what "Virus Assembler $what" }
    still
    set Level $level
    set L {}; set Seen [dict create]; set At -1000.0; set Message ""
    return ""
}

proc ::virusassembler::hud::hide {} {
    variable HOST
    variable Level
    foreach what {hud hudlive} {
        if {[::virusassembler::scene::mol_of $what] ne ""} { vmdkit vmd remove_owned -key virusassembler/$what -exact 1 -host $HOST }
    }
    set Level ""
}

# A message for some seconds.
proc ::virusassembler::hud::say {text {seconds 3}} {
    variable Message
    variable Now
    variable At
    set Message [list $text [expr {$Now + $seconds}]]
    set At -1000.0
}

# --- drawing --------------------------------------------------------------------------------------------

# In front of the panels: 1 their frames, 2 cells and bars, 3 lines, 4 the cursor, 5 words.
proc ::virusassembler::hud::Layer {n} { variable Z; expr {$n * 0.002 * (2 - $Z)} }

proc ::virusassembler::hud::Box {x0 y0 x1 y1 layer} { Fill [list $x0 $y0 $x1 $y0 $x1 $y1 $x0 $y1] $layer }
# A convex polygon filled.
proc ::virusassembler::hud::Fill {polygon layer} {
    set z [Layer $layer]
    set a "[lrange $polygon 0 1] $z"
    set out {}
    foreach {x y} [lrange $polygon 2 end-2] {u v} [lrange $polygon 4 end] { lappend out [list triangle $a "$x $y $z" "$u $v $z"] }
    return $out
}
proc ::virusassembler::hud::Round {polygon layer {width 1}} {
    set z [Layer $layer]
    set out {}
    foreach {x y} $polygon {u v} [concat [lrange $polygon 2 end] [lrange $polygon 0 1]] { lappend out [list line "$x $y $z" "$u $v $z" width $width] }
    return $out
}
proc ::virusassembler::hud::Panel {x0 y0 x1 y1} { Box $x0 $y0 $x1 $y1 0 }

# Words from x on, or about its middle; no wider than so much.
proc ::virusassembler::hud::Words {text x y size {side left} {widest ""}} {
    variable L
    variable LETTER
    set hh [lindex $L 1]; set k [lindex $L 2]
    set letter [expr {$LETTER * $k}]
    if {$widest ne ""} { set size [expr {min($size, $widest / (1.08 * $letter * max(1, [string length $text])))}] }
    if {$side eq "middle"} { set x [expr {$x - $size * $letter * [string length $text] / 2}] }
    # (letters are as tall as the window is, whatever its width)
    set s [expr {$size * $k / $hh}]
    list text "$x $y [Layer 5]" $text size [format %.2f $s] thickness [expr {max(1, int(round($s * 1.6)))}]
}

proc ::virusassembler::hud::Draw {which key items} {
    variable HOST
    vmdkit vmd overlay [::virusassembler::scene::mol_of $which] $key [concat [list {materials off}] $items] -host $HOST
}

# The window's shape: the panels and the empty net drawn when it changed.
proc ::virusassembler::hud::Frames {mode over early} {
    variable Window
    variable Level
    variable L
    variable Cells
    variable Seen
    set size $Window
    if {$size eq ""} { set size [display get size] }
    set w [lindex $size 0]; set h [lindex $size 1]
    if {$w < 1 || $h < 1} { set w 600; set h 500 }
    set at [layout $w $h [display get height] [display get distance]]
    set hw [dict get $at hw]; set hh [dict get $at hh]
    set k [expr {min($hw, $hh)}]
    if {$L eq [list $hw $hh $k $mode $over $early]} { return }
    set L [list $hw $hh $k $mode $over $early]
    set Seen [dict create]
    lassign [Places] score net next place
    set black {}; set lines {}
    foreach box [list $score $net $next $place] {
        if {$box eq ""} { continue }
        lappend black {*}[Panel {*}$box]
        lassign $box x0 y0 x1 y1
        lappend lines {*}[Round [list $x0 $y0 $x1 $y0 $x1 $y1 $x0 $y1] 1]
    }
    lassign $net x0 y0 x1 y1
    set pad [expr {0.02 * $k}]
    set Cells [net_points $Level [list [expr {$x0 + $pad}] [expr {$y0 + $pad}] [expr {$x1 - $pad}] [expr {$y1 - $pad}]]]
    set body {}
    foreach c [dict get $Level body] { lappend body {*}[Fill [lindex $Cells $c] 2] }
    set grid {}
    foreach p $Cells { lappend grid {*}[Round $p 3] }
    Draw hud panels [concat [list {color black}] $black [list {color gray}] $body $lines $grid]
}

# Where the panels are: the score, the net, the next piece, the place; "" when not there.
proc ::virusassembler::hud::Places {} {
    variable L
    foreach {hw hh k mode over early} $L break
    set m [expr {0.02 * $k}]
    set left [expr {-$hw + $m}]; set right [expr {$hw - $m}]; set top [expr {$hh - $m}]; set low [expr {-$hh + $m}]
    set tall [lindex {0.26 0.33} [expr {$mode eq "clock"}]]
    set score [list $left [expr {$top - $tall * $k}] [expr {$left + 0.50 * $k}] $top]
    set net [list [expr {$right - 0.42 * $k}] [expr {$top - 0.28 * $k}] $right $top]
    set next [list [expr {$right - 0.42 * $k}] [expr {$top - 0.44 * $k}] $right [expr {$top - 0.295 * $k}]]
    # (the keys are said under it for the first pieces)
    foreach {wide high} [lindex {{0.64 0.075} {0.78 0.125}} $early] break
    set place [list $left $low [expr {$left + $wide * $k}] [expr {$low + $high * $k}]]
    if {$over} { set next ""; set place "" }
    list $score $net $next $place
}

# Everything as a game, its cursor and the time have it. -state playing, paused,
# settling (the last piece on its way), closed or lost; -best the best score in this
# mode, or ""; -new what was bettered; -wait 1 when a shell that grows is not ready to.
# 1 when something had to be drawn.
proc ::virusassembler::hud::refresh {g site spin now args} {
    variable Level
    variable L
    variable Cells
    variable Seen
    variable At
    variable Now
    variable WORDS
    variable EARLY
    variable Message
    if {$Level eq "" || [llength [mols]] < 2} { return 0 }
    set drew 0
    variable State
    set o [dict merge {-best "" -state playing -new {} -wait 0} $args]
    set state [dict get $o -state]
    set over [expr {$state in {closed lost}}]
    set Now $now
    # (another state is said at once, the time ten times a second)
    set due [expr {$now - $At >= $WORDS || $now < $At || $state ne $State}]
    set State $state
    # (VMD's reset view, its = key, turns fixed molecules too)
    variable Still
    if {$due && [vmdkit vmd views [mols]] ne $Still} { still; set drew 1 }
    if {$due || $L eq ""} { Frames [dict get $g mode] $over [expr {[dict get $g n] < $EARLY}] }
    set k [lindex $L 2]

    # the net
    set shell [dict get $g shell]
    set weak [dict keys [dict get $g weak]]
    set sign [list [dict keys $shell] $weak]
    if {![dict exists $Seen net] || [dict get $Seen net] ne $sign} {
        dict set Seen net $sign
        set drew 1
        set trembling {}
        foreach id $weak { lappend trembling {*}[dict get $g pieces $id] }
        set five {}; set six {}; set loose {}
        foreach c [dict get $Level open] {
            if {![dict exists $shell $c]} { continue }
            set cell [Fill [lindex $Cells $c] 2]
            if {$c in $trembling} {
                lappend loose {*}$cell
            } elseif {[lindex [dict get $Level ring] $c] == 5} {
                lappend five {*}$cell
            } else {
                lappend six {*}$cell
            }
        }
        Draw hudlive net [concat [list [list color $::virusassembler::scene::FIVE]] $five [list [list color $::virusassembler::scene::SIX]] $six [list {color yellow}] $loose]
    }
    # the cursor on it, and the next piece
    set sign [list $over $state $site $spin [dict get $g n] [dict get $g piece]]
    if {![dict exists $Seen spot] || [dict get $Seen spot] ne $sign} {
        dict set Seen spot $sign
        set drew 1
        set items {}
        if {$state eq "playing"} {
            set here [::virusassembler::game::here $g $site $spin]
            set sites [dict get $here sites]
            if {![dict get $here fits]} { set sites [list $site] }
            lappend items [list color [lindex [place_words $g $site $spin] 1]]
            foreach c $sites { lappend items {*}[Round [lindex $Cells $c] 4 2] }
        }
        Draw hudlive spot $items
    }
    set sign [list $over [dict get $g coming]]
    if {![dict exists $Seen next] || [dict get $Seen next] ne $sign} {
        dict set Seen next $sign
        set drew 1
        set items {}
        if {!$over && [dict get $g coming] ne ""} {
            lassign [lindex [Places] 2] x0 y0 x1 y1
            set joins [dict get $g coming joins]
            set flat [Fitted [flat_piece $joins] [list [expr {$x0 + 0.15 * $k}] [expr {$y0 + 0.025 * $k}] [expr {$x1 - 0.025 * $k}] [expr {$y1 - 0.025 * $k}]]]
            set lines {}
            foreach p $flat join $joins {
                lappend items [list color [lindex [list $::virusassembler::scene::SIX_LIGHT $::virusassembler::scene::FIVE_LIGHT] [expr {[lindex $join end] == 5}]]] {*}[Fill $p 2]
                lappend lines {*}[Round $p 3 2]
            }
            lappend items {color black} {*}$lines {color white} [Words next [expr {$x0 + 0.02 * $k}] [expr {$y1 - 0.06 * $k}] 0.55]
        }
        Draw hudlive next $items
    }

    # the words
    if {!$due} { return $drew }
    set said [Said $g $site $spin $o]
    if {[dict exists $Seen words] && [dict get $Seen words] eq $said} { return $drew }
    dict set Seen words $said
    set At $now
    Draw hudlive words $said
    return 1
}

# The words' drawing: the boxes it needs first, then bars, then the words.
proc ::virusassembler::hud::Said {g site spin o} {
    variable Level
    variable L
    variable Now
    variable Message
    variable LETTER
    foreach {hw hh k - - early} $L break
    set mode [dict get $g mode]
    set state [dict get $o -state]
    set boxes {}; set words {}
    foreach {score - - place} [Places] break
    foreach {x0 y0 x1 y1} $score break
    set x [expr {$x0 + 0.025 * $k}]
    set all [llength [dict get $Level open]]
    lappend words {color silver} [Words [string toupper [dict get $Level name]] $x [expr {$y1 - 0.055 * $k}] 0.6 left [expr {0.45 * $k}]]
    lappend words {color white} [Words [score_words $mode [::virusassembler::game::score $g]] $x [expr {$y1 - 0.135 * $k}] 1.0]
    lappend words [Words "[expr {$all - [::virusassembler::game::left $g]}]/$all" [expr {$x1 - 0.13 * $k}] [expr {$y1 - 0.135 * $k}] 0.65]
    lappend words {color yellow} [Words [marks_words $Level $mode] $x [expr {$y1 - 0.185 * $k}] 0.5]
    if {[dict get $o -best] ne ""} { lappend words {color silver} [Words "your best: [score_words $mode [dict get $o -best]]" $x [expr {$y1 - 0.23 * $k}] 0.5] }
    if {$mode eq "clock"} {
        # the loose protein: a bar as long as what is too much
        set n [::virusassembler::game::loose $g]
        set a $x; set b [expr {$x + 0.27 * $k}]; set y [expr {$y1 - 0.30 * $k}]
        set shade cyan
        if {$n > $::virusassembler::game::OFFER} { set shade red }
        set full [expr {min(1.0, $n / double($::virusassembler::game::CLUMP))}]
        lappend boxes {color gray} {*}[Box $a $y $b [expr {$y + 0.032 * $k}] 1] [list color $shade] {*}[Box $a $y [expr {$a + $full * ($b - $a)}] [expr {$y + 0.032 * $k}] 2]
        lappend words [list color $shade] [Words "[expr {int($n)}] loose" [expr {$b + 0.02 * $k}] [expr {$y + 0.005 * $k}] 0.55]
    }
    if {$state in {playing paused}} {
        set x0 [lindex $place 0]; set y0 [lindex $place 1]; set x1 [lindex $place 2]; set y1 [lindex $place 3]
        foreach {text shade} [place_words $g $site $spin] break
        if {$state eq "paused"} { set text "paused"; set shade white }
        lappend words [list color $shade] [Words $text [expr {$x0 + 0.025 * $k}] [expr {$y1 - 0.052 * $k}] 0.75 left [expr {$x1 - $x0 - 0.05 * $k}]]
        if {$early} {
            set keys "arrows move  Q E turn  F dock  "
            append keys [lindex {{Z undo  H hint} {T calm  P pause}} [expr {$mode eq "clock"}]]
            lappend words {color silver} [Words $keys [expr {$x0 + 0.025 * $k}] [expr {$y0 + 0.022 * $k}] 0.5]
        }
    }
    # the card, or a message
    set rows {}
    switch -- $state {
        closed {
            set chains [tcl::mathop::+ {*}[lmap c [dict get $Level chains] {llength $c}]]
            set what "[dict get $Level n] capsomers, $chains chains"
            if {[dict get $Level T] ne ""} { append what ", T = [dict get $Level T]" }
            set points [::virusassembler::game::score $g]
            lappend rows white [string toupper [dict get $Level name]] 0.85 silver $what 0.5 white [score_words $mode $points] 1.1
            switch -- [::virusassembler::game::medal $Level $mode $points] {
                gold { lappend rows yellow "GOLD MEDAL" 0.8 }
                silver { lappend rows silver "SILVER MEDAL" 0.8 }
                bronze { lappend rows orange "BRONZE MEDAL" 0.8 }
            }
            if {"best" in [dict get $o -new]} { lappend rows green "your best" 0.55 }
            if {[dict exists $Level then]} { lappend rows white [lindex [list "and it grows into the [dict get $Level then name]" "a moment: it is getting ready to grow"] [dict get $o -wait]] 0.5 }
            lappend rows silver "R the same deal again    Esc leave" 0.5
        }
        lost {
            lappend rows red "THE PROTEIN CLUMPED" 0.85 white "more than $::virusassembler::game::CLUMP loose capsomers stuck together" 0.5 \
                silver "R the same deal again    Esc leave" 0.5
        }
        paused { lappend rows white PAUSED 0.9 silver "P goes on    Esc leave" 0.5 }
        default { if {$Message ne "" && $Now < [lindex $Message 1]} { lappend rows yellow [lindex $Message 0] 0.65 } }
    }
    if {[llength $rows]} {
        set tall 0.03
        foreach {shade text size} $rows { set tall [expr {$tall + 0.025 + 0.065 * $size}] }
        set low [expr {-$hh + 0.03 * $k}]
        if {$state in {playing paused}} { set low [expr {-$hh + 0.18 * $k}] }
        set half [expr {min(0.94 * $hw, 0.48 * $k)}]
        if {$state eq "playing"} { set half [expr {min($half, (0.03 + 0.6 * $LETTER * 0.65 * [string length [lindex $rows 1]]) * $k)}] }
        set y [expr {$low + $tall * $k}]
        lappend boxes {color black} {*}[Box [expr {-$half}] $low $half $y 0]
        foreach {shade text size} $rows {
            set y [expr {$y - (0.025 + 0.065 * $size) * $k}]
            lappend words [list color $shade] [Words $text 0 $y $size middle [expr {1.9 * $half}]]
        }
    }
    concat $boxes $words
}

package provide virusassembler::hud 0.1.0
