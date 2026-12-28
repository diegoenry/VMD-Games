# druginvaders::view — the field: what is there now, said again for each picture to the
# canvas (the arcade part: Pic, Word, Stroke, Panel, each with a name of its own; what was
# not said again is gone). The measures are the field's, 1280 x 720.

package require Tcl 8.6-
package require Tk
package require druginvaders::canvas 0.1
package require druginvaders::stages 0.1
package require druginvaders::targets 0.1

namespace eval ::druginvaders::view {
    namespace export field felt reset
    ::druginvaders::canvas::into [namespace current]
    variable COLOUR {X #4c9cff Y #ffcd40 A #54d66a B #ff5c5c}
    variable White             ;# what is white after a hit -> until when
    variable T 0.0
    variable Stars {}
    array set White {}
}
::vmdgames::arcade::use fx ::druginvaders::view {FX {burst 0.34 rise 0.75 lift 34 fade 42 banner 360 below 19}}

# Nothing of the last run is left.
proc ::druginvaders::view::reset {} {
    variable White
    Still
    array unset White
}

# The effects that are this game's: a clink, a drug that bounces off, the ring of a blast.
proc ::druginvaders::view::Other {what key x y u f} {
    switch $what {
        clink { Pic $key fx $x $y clink[expr {int($u * 4)}] }
        bounce { foreach {drug slot way} [lrange $f 5 7] break; Pic $key fx [expr {$x + $way * 150 * $u}] [expr {$y + 30 + 260 * $u * $u}] s_${slot}_$drug }
        ring { foreach {k c w} {0 #bfefff 5 90 #5cb8ff 9} { set r [expr {max(2, 1100 * $u - $k)}]; Stroke $key$k fx oval [list [expr {$x - $r}] [expr {$y - $r}] [expr {$x + $r}] [expr {$y + $r}]] -outline $c -width $w } }
    }
}

# --- what happened ------------------------------------------------------------------------------------

proc ::druginvaders::view::Flash {key for} { variable White; variable T; if {![::druginvaders::drive::calm]} { set White($key) [expr {$T + $for}] } }
proc ::druginvaders::view::white {key} { variable White; variable T; expr {[info exists White($key)] && $White($key) > $T} }

proc ::druginvaders::view::felt {e st} {
    variable Fx
    variable T
    switch [lindex $e 0] {
        right { foreach {- id kind x y points} $e break; Burst $x $y gold; Rise $x [expr {$y - 10}] +$points #ffe08a }
        wrong {
            foreach {- id kind x y drug} $e break
            Flash e$id 0.07
            lappend Fx [list bounce $T 0.5 $x $y $drug [Slot $st $drug] [lindex {-1 1} [expr {$id % 2}]]]
            # (a Cadet is told what would fit, the others what it is)
            set fits [::druginvaders::targets::drug [::druginvaders::targets::of $kind drug]]
            if {[dict get $st level] == 0} { set text "needs $fits" } else { set text "[::druginvaders::targets::of $kind short]!" }
            Rise $x [expr {$y + 46}] $text #ffb0a0 15
        }
        bossright { foreach {- x y} $e break; Flash boss 0.05; lappend Fx [list clink $T 0.16 $x $y] }
        bosswrong { foreach {- x y drug} $e break; if {$drug ne ""} { lappend Fx [list bounce $T 0.5 $x $y $drug [Slot $st $drug] [lindex {-1 1} [expr {$x > 640}]]] } }
        virion { foreach {- x y} $e break; Burst $x $y gold 0.2 }
        graze { foreach {- x y} $e break; lappend Fx [list clink $T 0.2 $x $y] }
        hit { foreach {- x y} $e break; Burst $x $y red 0.45; Kick 15 }
        dash { foreach {- x y} $e break; Burst $x $y blue 0.22 }
        blast { lappend Fx [list ring $T 0.55 [dict get $st x] [dict get $st y]]; Kick 12 }
        full { banner "BLAST READY" "" 1.1 }
        twin { foreach {- x y} $e break; Burst $x $y red 0.24 }
        slow { Rise [dict get $st x] [expr {[dict get $st y] - 50}] "adenosine: slow" #7fe6f0 15 }
        took {
            foreach {- drug slot} $e break
            Burst [dict get $st x] [dict get $st y] green 0.4
            banner [::druginvaders::targets::drug $drug] "is on $slot now" 1.6
        }
        mutate {
            set kind [lindex $e 1]
            Kick 10
            banner "MUTATION [::druginvaders::targets::boss $kind mutation]" "[::druginvaders::targets::drug [::druginvaders::targets::of $kind drug]] does not hold any more. Catch the capsule." 3.2
        }
        bossdown {
            foreach {- x y} $e break
            Kick 18
            foreach {dx dy c} {0 0 gold -70 -30 red 60 30 blue -30 60 gold 80 -50 red} { lappend Fx [list burst [expr {$T + rand() * 0.5}] 0.5 [expr {$x + $dx}] [expr {$y + $dy}] $c] }
            Rise $x $y "+1000" #ffe08a 30
        }
        row { if {[lindex $e 1] > 1} { Rise [dict get $st x] [expr {[dict get $st y] - 54}] "x[lindex $e 1]" #ffffff 22 } }
        clear { banner "" "" 0 }
    }
}

# The button a drug is on, for its colour.
proc ::druginvaders::view::Slot {st drug} {
    dict for {b d} [dict get $st slots] { if {$d eq $drug} { return $b } }
    return X
}

# --- the field -------------------------------------------------------------------------------------------

# Specks that drift down, some faster: the ship goes on.
proc ::druginvaders::view::Sky {} {
    set stars {}
    set seed 7
    for {set i 0} {$i < 34} {incr i} {
        set seed [expr {($seed * 1103515245 + 12345) % 2147483648}]
        set far [expr {$i % 3}]
        lappend stars [list [expr {$seed / 65536 % 1280}] [expr {$seed / 4096 % 720}] [expr {26 + 34 * $far}] [lindex {#3d4c80 #5a6ba6 #8c9fd6} $far] [expr {1 + $far * 0.5}]]
    }
    return $stars
}
proc ::druginvaders::view::Stars {dt} {
    variable Stars
    if {![llength $Stars]} { set Stars [Sky] }
    set i 0
    set out {}
    foreach s $Stars {
        foreach {x y v colour r} $s break
        set y [expr {$y + $v * $dt}]
        if {$y > 724} { set y -4 }
        lappend out [list $x $y $v $colour $r]
        Stroke star$i star oval [list [expr {$x - $r}] [expr {$y - $r}] [expr {$x + $r}] [expr {$y + $r}]] -fill $colour -outline ""
        incr i
    }
    set Stars $out
}

proc ::druginvaders::view::field {st dt} {
    variable T
    variable COLOUR
    Stars $dt
    Calmer $dt
    foreach {dx dy} [Shift] break
    set calm [::druginvaders::drive::calm]
    set letters {}
    if {[dict get $st level] == 0} { dict for {b d} [dict get $st slots] { if {$d ne ""} { dict set letters $d $b } } }
    foreach {id e} [dict get $st enemies] {
        set kind [dict get $e kind]
        set x [expr {[dict get $e x] + $dx}]
        set y [expr {[dict get $e y] + $dy}]
        set mode [dict get $e mode]
        set t [dict get $e t]
        set p p_
        if {($mode eq "beam" && $t < 1.6) || $mode eq "burst" || ($mode eq "dive" && $t < 0.45)} { set p c_ }
        if {[white e$id]} { set p w_ }
        Pic e$id foe $x $y $p$kind
        set drug [::druginvaders::targets::of $kind drug]
        if {[dict exists $letters $drug]} { set b [dict get $letters $drug]; Word n$id foe $x [expr {$y + 45}] $b 15 [dict get $COLOUR $b] }
        if {$mode eq "beam" && $t < 1.6} {
            if {$t > 0.5 && $t < 1.05} { Stroke l$id beam line [list $x [expr {$y + 34}] $x 720] -fill #ff9a7a -width 2 }
            if {$t >= 1.05} {
                foreach {k w c} {a 24 #b8483a b 15 #ff9a66 c 6 #fff4d8} { Stroke b$k$id beam rectangle [list [expr {$x - $w}] [expr {$y + 30}] [expr {$x + $w}] 720] -fill $c -outline "" }
            }
        }
    }
    set b [dict get $st boss]
    if {$b ne ""} {
        set name boss_[dict get $b kind]
        if {[dict get $b mutated]} { append name m }
        set how ""
        if {[dict get $b attack] ne "" && [dict get $b at] < 0.6} { set how _c }
        if {[white boss] || (!$calm && [dict get $b inv] > 0 && [dict get $b t] > 2 && int($T * 14) % 2)} { set how _w }
        Pic boss boss [expr {[dict get $b x] + $dx}] [expr {[dict get $b y] + $dy}] $name$how
    }
    foreach s [dict get $st shots] { Pic s[dict get $s id] shot [expr {[dict get $s x] + $dx}] [expr {[dict get $s y] + $dy}] s_[dict get $s slot]_[dict get $s drug] }
    foreach s [dict get $st bullets] { Pic u[dict get $s id] bullet [expr {[dict get $s x] + $dx}] [expr {[dict get $s y] + $dy}] [dict get $s kind] }
    foreach s [dict get $st capsules] { Pic k[dict get $s id] bullet [expr {[dict get $s x] + $dx}] [expr {[dict get $s y] + $dy}] k_[dict get $s drug] }
    if {[dict get $st mode] ne "over"} { Ship $st $dx $dy $calm }
    Effects $dx $dy
}

proc ::druginvaders::view::Ship {st dx dy calm} {
    variable T
    set x [expr {[dict get $st x] + $dx}]
    set y [expr {[dict get $st y] + $dy}]
    set vx [dict get $st vx]
    set p [lindex {ship_l ship ship_r} [expr {1 + ($vx > 120) - ($vx < -120)}]]
    set safe [dict get $st safe]
    if {$safe > 0 && !$calm && int($T * 12) % 2} { append p _w }
    Pic flame ship $x [expr {$y + 54}] fire[expr {int($T * 20) % 3}]
    Pic ship ship $x $y $p
    # the small part of it that can be hit
    Stroke heart ship oval [list [expr {$x - 3.5}] [expr {$y - 2.5}] [expr {$x + 3.5}] [expr {$y + 4.5}]] -fill #ffffff -outline #ff5070
    if {$safe > 0 || [dict get $st dash] > 0} { Pic shield ship $x $y shield }
    if {[dict get $st slow] > 0} { Pic slow ship $x $y adenosine }
}

package provide druginvaders::view 0.1.0
