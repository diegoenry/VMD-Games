# arcade part screen — words and panels that stand still before the eye, in two molecules:
# hudback, for what seldom changes, and hud, redrawn for each picture. Units: the picture is
# 2 high, from -1 to 1, and as wide as the window's shape makes it. It wants the part stage.

::vmdgames::arcade::first {
    Z 1.90
    HALF 0.55
    WIDTHS {
        .0300 .0150 .0240 .0315 .0300 .0360 .0390 .0150 .0210 .0210 .0240 .0300 .0120 .0300 .0300 .0330
        .0300 .0300 .0300 .0300 .0300 .0300 .0300 .0300 .0300 .0300 .0120 .0120 .0360 .0390 .0360 .0270
        .0405 .0270 .0315 .0315 .0315 .0285 .0270 .0315 .0330 .0120 .0240 .0315 .0255 .0360 .0330 .0330
        .0315 .0330 .0315 .0300 .0240 .0330 .0270 .0360 .0300 .0270 .0300 .0210 .0210 .0210 .0240 .0270
        .0120 .0285 .0285 .0270 .0285 .0270 .0180 .0285 .0285 .0120 .0150 .0255 .0120 .0450 .0285 .0285
        .0285 .0285 .0195 .0255 .0180 .0285 .0240 .0330 .0255 .0240 .0255 .0210 .0120 .0210 .0360
    }
}
# Z: the depth it stands at (the eye is at 2, the near clip at 1.95). HALF: half the picture's
# height at 1 from the eye (stage: height 4.4). WIDTHS: how far the pen goes for each of VMD's
# letters at size 1, from space to ~.
variable S
if {![info exists S]} { array set S {key "" banner "" until 0 t 0 pulse 0} }
# What is reckoned for each picture and comes out the same most of the time is kept: Wide, a
# text's width at size 1; Round, a disc's triangles by its place, size and layer; CIRCLE, a
# disc's 16 directions. Both are emptied when they hold many (a number that counts up, a
# disc that moves). The triangles are kept as VMD is to read them, with 7 decimals (a
# thousandth of a pixel): VMD reads a number of 17 digits three times as slowly.
variable Wide
variable Round
array unset Wide
array unset Round
variable CIRCLE [apply {{} {
    for {set i 1} {$i <= 16} {incr i} {
        set a [expr {$i * acos(-1) / 8}]
        lappend out [expr {cos($a)}] [expr {sin($a)}]
    }
    return $out
}}]

proc width {text size} {
    variable Wide
    if {![info exists Wide($text)]} {
        variable WIDTHS
        set w 0.0
        foreach c [split $text ""] {
            set i [expr {[scan $c %c] - 32}]
            if {$i < 0 || $i >= [llength $WIDTHS]} { set i 0 }
            set w [expr {$w + [lindex $WIDTHS $i]}]
        }
        if {[array size Wide] >= 500} { array unset Wide }
        set Wide($text) $w
    }
    expr {$Wide($text) * $size}
}

# {k a}: k how large the things are (less in a narrow window), a half the picture's width.
proc Scale {w h} {
    set a [expr {double(max(1, $w)) / max(1, $h)}]
    list [expr {min(1.0, $a / 1.33)}] $a
}

# Words in a box: x, y from its lower left corner in k, side left middle right; made
# smaller when they would be wider than most (in k; 0: than the box).
proc Put {box name k x y size hue text {side left} {most 0}} {
    foreach {x0 y0 x1 y1} $box break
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
proc Lines {text size wide} {
    set lines {}
    set line ""
    foreach w [split $text " "] {
        set more [string trimleft "$line $w"]
        if {$line ne "" && [width $more $size] > $wide} { lappend lines $line; set line $w } else { set line $more }
    }
    lappend lines $line
}

proc At {x y {layer 0}} {
    variable Z
    variable HALF
    set z [expr {$Z + 0.0006 * $layer}]
    set f [expr {(2 - $z) * $HALF}]
    list [expr {$x * $f}] [expr {$y * $f}] $z
}

# (The corners go round away from the eye: facing it, VMD's lights shine on the panel,
# materials off or not, and black comes out grey.)
proc Box {m x0 y0 x1 y1 layer} {
    set p [At $x0 $y0 $layer]; set q [At $x1 $y0 $layer]; set r [At $x1 $y1 $layer]; set s [At $x0 $y1 $layer]
    graphics $m triangle $p $r $q
    graphics $m triangle $p $s $r
}

# (Flat, its corners going round away from the eye too: a ball near the picture's edge
# is seen from the side and comes out as an egg.)
proc Disc {m x y r layer} {
    variable Round
    set key $x,$y,$r,$layer
    if {![info exists Round($key)]} {
        variable CIRCLE
        set mid [At $x $y $layer]
        set was [At [expr {$x + $r}] $y $layer]
        set all {}
        foreach {c s} $CIRCLE {
            set now [At [expr {$x + $r * $c}] [expr {$y + $r * $s}] $layer]
            lappend all [list [format "%.7f %.7f %.7f" {*}$mid] [format "%.7f %.7f %.7f" {*}$now] [format "%.7f %.7f %.7f" {*}$was]]
            set was $now
        }
        if {[array size Round] >= 300} { array unset Round }
        set Round($key) $all
    }
    foreach t $Round($key) { graphics $m triangle {*}$t }
}

proc Hue {m name} { graphics $m color [@GAME@::stage::hue $name] }

proc show {} {
    variable S
    variable TITLE
    array set S {key "" banner "" until 0 t 0 pulse 0 flash 0}
    foreach {key title} [list hudback "$TITLE panel" hud "$TITLE words"] {
        set m [@GAME@::stage::made $key $title]
        mol fix $m
    }
    Stand
}

# Both where the eye is. VMD centres every molecule anew when one is loaded: a game that
# loads any while the screen is up calls this for each picture.
proc Stand {} {
    set I {{1 0 0 0} {0 1 0 0} {0 0 1 0} {0 0 0 1}}
    foreach key {hudback hud} { molinfo [@GAME@::stage::id $key] set {center_matrix rotate_matrix scale_matrix global_matrix} [list $I $I $I $I] }
}

proc hide {} { @GAME@::stage::drop hud* }

proc banner {text secs} { variable S; set S(banner) $text; set S(until) [expr {$S(t) + $secs}] }

proc Edges {m a wide hue} {
    Hue $m $hue
    set w [expr {$a - $wide}]
    Box $m -$a [expr {1 - $wide}] $a 1 1
    Box $m -$a -1 $a [expr {-1 + $wide}] 1
    Box $m -$a -1 -$w 1 1
    Box $m $w -1 $a 1 1
}
