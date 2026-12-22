# druginvaders::view — the field on a Tk canvas. Each picture says what is there now (Pic,
# Word, Stroke, Panel, each with a name of its own); what was not said again is gone. The
# measures are the field's, 1280 x 720; the canvas is that times art's size.

package require Tcl 8.6-
package require Tk
package require druginvaders::art 0.1
package require druginvaders::stages 0.1
package require druginvaders::targets 0.1

namespace eval ::druginvaders::view {
    namespace export begin end field felt reset Pic Word Stroke Panel
    variable LAYERS {star boss foe beam shot ship bullet fx hud card top}
    variable COLOUR {X #4c9cff Y #ffcd40 A #54d66a B #ff5c5c}
    variable C ""              ;# the canvas
    variable Z 1
    variable N 0               ;# this picture's number
    variable Item              ;# name -> its item on the canvas
    variable Was               ;# name -> what it showed
    variable When              ;# name -> the last picture it was in
    variable Fx {}             ;# what flies about after a hit
    variable Shake 0.0
    variable White             ;# what is white after a hit -> until when
    variable T 0.0
    variable Banner {}         ;# words, words below, until when
    variable Stars {}
    variable Fonts {}
    variable Dx 0
    variable Dy 0
    foreach a {Item Was When White} { array set $a {} }
}

proc ::druginvaders::view::Font {size} {
    variable Fonts
    variable Z
    if {![dict exists $Fonts family]} {
        # (Tk's own list: a family it does not have would become another, wider one)
        set has [font families]
        set family Helvetica
        foreach f {"Avenir Next" "Helvetica Neue" "DejaVu Sans"} { if {$f in $has} { set family $f; break } }
        dict set Fonts family $family
    }
    # (pixels, not points: points are of another size from one Tk to the next)
    list [dict get $Fonts family] [expr {-int($size * $Z)}] bold
}

proc ::druginvaders::view::onto {canvas} {
    variable C $canvas
    variable Z [::druginvaders::art::size]
    variable LAYERS
    variable Stars {}
    variable Item
    variable Was
    variable When
    $C delete all
    foreach a {Item Was When} { array unset $a }
    $C create image 0 0 -anchor nw -image [::druginvaders::art::photo back] -tags back
    foreach l $LAYERS { $C create line -9 -9 -9 -9 -tags m_$l }
    # specks that drift down, some faster: the ship goes on
    set seed 7
    for {set i 0} {$i < 34} {incr i} {
        set seed [expr {($seed * 1103515245 + 12345) % 2147483648}]
        set far [expr {$i % 3}]
        lappend Stars [list [expr {$seed / 65536 % 1280}] [expr {$seed / 4096 % 720}] [expr {26 + 34 * $far}] [lindex {#3d4c80 #5a6ba6 #8c9fd6} $far] [expr {1 + $far * 0.5}]]
    }
    reset
}

# The canvas is empty.
proc ::druginvaders::view::forget {} { foreach a {Item Was When} { variable $a; array unset $a }; reset }

proc ::druginvaders::view::reset {} {
    variable Fx {}
    variable Shake 0.0
    variable Banner {}
    variable White
    array unset White
}

# --- saying what is there -----------------------------------------------------------------------

proc ::druginvaders::view::begin {dt} {
    variable N
    variable T
    incr N
    set T [expr {$T + $dt}]
}
# What this picture did not say is taken away.
proc ::druginvaders::view::end {} {
    variable N
    variable C
    variable Item
    variable Was
    variable When
    foreach {k n} [array get When] { if {$n != $N} { $C delete $Item($k); unset Item($k) Was($k) When($k) } }
}

proc ::druginvaders::view::Pic {key layer x y name {anchor center}} {
    set key i:$key
    variable C
    variable Z
    variable N
    variable Item
    variable Was
    variable When
    set x [expr {round($x * $Z)}]
    set y [expr {round($y * $Z)}]
    if {![info exists Item($key)]} {
        set Item($key) [$C create image $x $y -image [::druginvaders::art::photo $name] -anchor $anchor]
        $C lower $Item($key) m_$layer
        set Was($key) $name
    } else {
        $C coords $Item($key) $x $y
        if {$Was($key) ne $name} { $C itemconfigure $Item($key) -image [::druginvaders::art::photo $name]; set Was($key) $name }
    }
    set When($key) $N
}

proc ::druginvaders::view::Panel {key layer x y w h {name dark}} {
    set key p:$key
    variable C
    variable Z
    variable N
    variable Item
    variable Was
    variable When
    if {![info exists Item($key)]} {
        set Item($key) [$C create image 0 0 -anchor nw]
        $C lower $Item($key) m_$layer
        set Was($key) ""
    }
    if {$Was($key) ne [list $x $y $w $h $name]} {
        $C coords $Item($key) [expr {round($x * $Z)}] [expr {round($y * $Z)}]
        $C itemconfigure $Item($key) -image [::druginvaders::art::tiled $name $w $h]
        set Was($key) [list $x $y $w $h $name]
    }
    set When($key) $N
}

proc ::druginvaders::view::Word {key layer x y text size colour {anchor center} {width 0}} {
    set key w:$key
    variable C
    variable Z
    variable N
    variable Item
    variable Was
    variable When
    set x [expr {round($x * $Z)}]
    set y [expr {round($y * $Z)}]
    set now [list $text $size $colour]
    if {![info exists Item($key)]} {
        set Item($key) [$C create text $x $y -anchor $anchor -width [expr {round($width * $Z)}] \
            -justify [lindex {left center} [expr {$anchor in {center n s}}]]]
        $C lower $Item($key) m_$layer
        set Was($key) ""
    } else { $C coords $Item($key) $x $y }
    if {$Was($key) ne $now} { $C itemconfigure $Item($key) -text $text -fill $colour -font [Font $size]; set Was($key) $now }
    set When($key) $N
}

# A line, rectangle or oval: shape, its corners, how it looks.
proc ::druginvaders::view::Stroke {key layer shape at args} {
    set key s:$key
    variable C
    variable Z
    variable N
    variable Item
    variable Was
    variable When
    set at [lmap v $at { expr {$v * $Z} }]
    if {![info exists Item($key)]} {
        set Item($key) [$C create $shape $at]
        $C lower $Item($key) m_$layer
        set Was($key) ""
    } else { $C coords $Item($key) $at }
    if {$Was($key) ne $args} { $C itemconfigure $Item($key) {*}$args; set Was($key) $args }
    set When($key) $N
}

# --- what happened ------------------------------------------------------------------------------------

proc ::druginvaders::view::Burst {x y colour {for 0.34}} { variable Fx; variable T; lappend Fx [list burst $T $for $x $y $colour] }
proc ::druginvaders::view::Rise {x y text colour {size 18}} { variable Fx; variable T; lappend Fx [list rise $T 0.75 $x $y $text $colour $size] }
proc ::druginvaders::view::Kick {n} { variable Shake; if {![::druginvaders::drive::calm]} { set Shake [expr {max($Shake, $n)}] } }
proc ::druginvaders::view::Flash {key for} { variable White; variable T; if {![::druginvaders::drive::calm]} { set White($key) [expr {$T + $for}] } }
proc ::druginvaders::view::white {key} { variable White; variable T; expr {[info exists White($key)] && $White($key) > $T} }
proc ::druginvaders::view::banner {text below for} { variable Banner; variable T; set Banner [list $text $below [expr {$T + $for}]] }

proc ::druginvaders::view::felt {e st} {
    variable Fx
    variable T
    switch [lindex $e 0] {
        right { lassign $e - id kind x y points; Burst $x $y gold; Rise $x [expr {$y - 10}] +$points #ffe08a }
        wrong {
            lassign $e - id kind x y drug
            Flash e$id 0.07
            lappend Fx [list bounce $T 0.5 $x $y $drug [Slot $st $drug] [lindex {-1 1} [expr {$id % 2}]]]
            # (a Cadet is told what would fit, the others what it is)
            set fits [::druginvaders::targets::drug [::druginvaders::targets::of $kind drug]]
            if {[dict get $st level] == 0} { set text "needs $fits" } else { set text "[::druginvaders::targets::of $kind short]!" }
            Rise $x [expr {$y + 46}] $text #ffb0a0 15
        }
        bossright { lassign $e - x y; Flash boss 0.05; lappend Fx [list clink $T 0.16 $x $y] }
        bosswrong { lassign $e - x y drug; if {$drug ne ""} { lappend Fx [list bounce $T 0.5 $x $y $drug [Slot $st $drug] [lindex {-1 1} [expr {$x > 640}]]] } }
        virion { lassign $e - x y; Burst $x $y gold 0.2 }
        graze { lassign $e - x y; lappend Fx [list clink $T 0.2 $x $y] }
        hit { lassign $e - x y; Burst $x $y red 0.45; Kick 15 }
        dash { lassign $e - x y; Burst $x $y blue 0.22 }
        blast { lappend Fx [list ring $T 0.55 [dict get $st x] [dict get $st y]]; Kick 12 }
        full { banner "BLAST READY" "" 1.1 }
        twin { lassign $e - x y; Burst $x $y red 0.24 }
        slow { Rise [dict get $st x] [expr {[dict get $st y] - 50}] "adenosine: slow" #7fe6f0 15 }
        took {
            lassign $e - drug slot
            Burst [dict get $st x] [dict get $st y] green 0.4
            banner [::druginvaders::targets::drug $drug] "is on $slot now" 1.6
        }
        mutate {
            set kind [lindex $e 1]
            Kick 10
            banner "MUTATION [::druginvaders::targets::boss $kind mutation]" "[::druginvaders::targets::drug [::druginvaders::targets::of $kind drug]] does not hold any more. Catch the capsule." 3.2
        }
        bossdown {
            lassign $e - x y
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

proc ::druginvaders::view::Stars {dt} {
    variable Stars
    set i 0
    set out {}
    foreach s $Stars {
        lassign $s x y v colour r
        set y [expr {$y + $v * $dt}]
        if {$y > 724} { set y -4 }
        lappend out [list $x $y $v $colour $r]
        Stroke star$i star oval [list [expr {$x - $r}] [expr {$y - $r}] [expr {$x + $r}] [expr {$y + $r}]] -fill $colour -outline ""
        incr i
    }
    set Stars $out
}

proc ::druginvaders::view::field {st dt} {
    variable Shake
    variable T
    variable COLOUR
    Stars $dt
    set Shake [expr {max(0.0, $Shake - 42 * $dt)}]
    set dx [expr {$Shake * sin($T * 71)}]
    set dy [expr {$Shake * cos($T * 53)}]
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

proc ::druginvaders::view::Effects {dx dy} {
    variable Fx
    variable T
    set left {}
    set n 0
    foreach f $Fx {
        lassign $f what from for x y
        set u [expr {($T - $from) / $for}]
        if {$u >= 1} continue
        lappend left $f
        if {$u < 0} continue
        incr n
        # (its name: when and where it began)
        set key f$what$from,$x,$y
        set x [expr {$x + $dx}]
        set y [expr {$y + $dy}]
        switch $what {
            burst { Pic $key fx $x $y [lindex $f 5][expr {int($u * 6)}] }
            clink { Pic $key fx $x $y clink[expr {int($u * 4)}] }
            rise { Word $key fx $x [expr {$y - 34 * $u}] [lindex $f 5] [lindex $f 7] [lindex $f 6] }
            bounce { lassign [lrange $f 5 7] drug slot way; Pic $key fx [expr {$x + $way * 150 * $u}] [expr {$y + 30 + 260 * $u * $u}] s_${slot}_$drug }
            ring { foreach {k c w} {0 #bfefff 5 90 #5cb8ff 9} { set r [expr {max(2, 1100 * $u - $k)}]; Stroke $key$k fx oval [list [expr {$x - $r}] [expr {$y - $r}] [expr {$x + $r}] [expr {$y + $r}]] -outline $c -width $w } }
        }
    }
    set Fx $left
}

# The words in the middle, while they last.
proc ::druginvaders::view::banners {} {
    variable Banner
    variable T
    if {![llength $Banner]} return
    lassign $Banner text below until
    if {$T > $until} { set Banner {}; return }
    Word banner0 fx 643 363 $text 46 #0a0e28
    Word banner1 fx 640 360 $text 46 #ffffff
    Word banner2 fx 640 402 $below 19 #cfe3ff
}

package provide druginvaders::view 0.1.0
