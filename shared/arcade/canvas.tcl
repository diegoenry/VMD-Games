# arcade part canvas — a field of 1280 x 720 on a Tk canvas, drawn with pictures made
# beforehand in a few sizes. Each picture of the game says what is there now (Pic, Word,
# Stroke, Panel, each with a name of its own); what was not said again is gone. Measures are
# the field's; only this part knows the window's size.
#
# Settings: ART the folder with index.tcl and a folder of strips for each size (made with
# paint.py); LAYERS the names of the layers, the lowest first.

package require Tk

::vmdgames::arcade::first {C "" Z "" N 0 Fonts {}}
# (C: the canvas; Z: the size; N: this picture's number)
foreach a {Image Item Was When At} { variable $a; array set $a {} }
# (Image: name -> photo. Item: name -> its item; Was: what it showed; When: the last picture it
# was in; At: where it was put last: the canvas is told only of a move)

# --- the pictures -----------------------------------------------------------------------------------

proc Index {} { variable ART; variable at; if {![array exists at]} { source -encoding utf-8 [file join $ART index.tcl] } }
proc sizes {} { variable at; Index; lsort -real [array names at] }
proc size {} { variable Z; return $Z }

# The largest size whose window fits a screen (with its title bar and the menu bar).
proc fitting {wide high} {
    set best [lindex [sizes] 0]
    foreach z [sizes] { if {1280 * $z <= $wide - 8 && 720 * $z <= $high - 96} { set best $z } }
    return $best
}

proc Load {z} {
    variable ART
    variable Image
    variable at
    variable Z
    if {$Z eq $z} return
    Unload
    Index
    foreach {name r} $at($z) {
        foreach {s x y w h} $r break
        if {![info exists strip($s)]} { set strip($s) [image create photo -file [file join $ART $z $s.png]] }
        set Image($name) [image create photo]
        $Image($name) copy $strip($s) -from $x $y [expr {$x + $w}] [expr {$y + $h}]
    }
    foreach {s img} [array get strip] { image delete $img }
    set Image(back) [image create photo -file [file join $ART $z back.png]]
    set Z $z
}
proc Unload {} {
    variable Image
    variable Z
    foreach {name img} [array get Image] { image delete $img }
    array unset Image
    set Z ""
}

# A see-through panel of w by h; kept, once made.
proc Tiled {name w h} {
    variable Image
    variable Z
    set key $name,$w,$h
    if {![info exists Image($key)]} {
        set Image($key) [image create photo]
        $Image($key) copy $Image($name) -to 0 0 [expr {int($w * $Z)}] [expr {int($h * $Z)}]
    }
    return $Image($key)
}

proc Font {size} {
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

# --- the canvas ------------------------------------------------------------------------------------------

# The field on a canvas, at a size.
proc onto {canvas z} {
    variable C $canvas
    variable LAYERS
    variable Image
    Load $z
    $C configure -width [expr {round(1280 * $z)}] -height [expr {round(720 * $z)}]
    $C delete all
    foreach a {Item Was When At} { variable $a; array unset $a }
    $C create image 0 0 -anchor nw -image $Image(back) -tags back
    foreach l $LAYERS { $C create line -9 -9 -9 -9 -tags m_$l }
}
# Nothing on it, and the pictures let go.
proc forget {} {
    variable C
    if {$C ne "" && [winfo exists $C]} { $C delete all }
    foreach a {Item Was When At} { variable $a; array unset $a }
    Unload
}

# What is said to the canvas, by its short name in another namespace of the game's.
proc into {ns} { foreach c {Pic Word Stroke Panel Number} { interp alias {} ${ns}::$c {} [namespace current]::$c } }

# A number as it is written on the field: its thousands apart.
proc Number {n} { while {[regsub {^(\d+)(\d{3})} $n {\1 \2} n]} {}; return $n }

proc begin {} { variable N; incr N }
# What this picture did not say is taken away.
proc end {} {
    foreach name {N C Item Was When At} { variable $name }
    foreach {k n} [array get When] { if {$n != $N} { $C delete $Item($k); unset Item($k) Was($k) When($k); unset -nocomplain At($k) } }
}

proc Pic {key layer x y name {anchor center}} {
    foreach v {C Z N Image Item Was When At} { variable $v }
    set key i:$key
    set x [expr {round($x * $Z)}]
    set y [expr {round($y * $Z)}]
    if {![info exists Item($key)]} {
        set Item($key) [$C create image $x $y -image $Image($name) -anchor $anchor]
        $C lower $Item($key) m_$layer
        set Was($key) $name
        set At($key) $x,$y
    } else {
        if {$At($key) ne "$x,$y"} { $C coords $Item($key) $x $y; set At($key) $x,$y }
        if {$Was($key) ne $name} { $C itemconfigure $Item($key) -image $Image($name); set Was($key) $name }
    }
    set When($key) $N
}

proc Panel {key layer x y w h {name dark}} {
    foreach v {C Z N Item Was When} { variable $v }
    set key p:$key
    if {![info exists Item($key)]} {
        set Item($key) [$C create image 0 0 -anchor nw]
        $C lower $Item($key) m_$layer
        set Was($key) ""
    }
    set now [list $x $y $w $h $name]
    if {$Was($key) ne $now} {
        $C coords $Item($key) [expr {round($x * $Z)}] [expr {round($y * $Z)}]
        $C itemconfigure $Item($key) -image [Tiled $name $w $h]
        set Was($key) $now
    }
    set When($key) $N
}

proc Word {key layer x y text size colour {anchor center} {width 0}} {
    foreach v {C Z N Item Was When At} { variable $v }
    set key w:$key
    set x [expr {round($x * $Z)}]
    set y [expr {round($y * $Z)}]
    set now [list $text $size $colour]
    if {![info exists Item($key)]} {
        set Item($key) [$C create text $x $y -anchor $anchor -width [expr {round($width * $Z)}] \
            -justify [lindex {left center} [expr {$anchor in {center n s}}]]]
        $C lower $Item($key) m_$layer
        set Was($key) ""
        set At($key) $x,$y
    } elseif {$At($key) ne "$x,$y"} { $C coords $Item($key) $x $y; set At($key) $x,$y }
    if {$Was($key) ne $now} { $C itemconfigure $Item($key) -text $text -fill $colour -font [Font $size]; set Was($key) $now }
    set When($key) $N
}

# A line, rectangle or oval: shape, its corners, how it looks.
proc Stroke {key layer shape at args} {
    foreach v {C Z N Item Was When At} { variable $v }
    set key s:$key
    set at [lmap v $at { expr {$v * $Z} }]
    if {![info exists Item($key)]} {
        set Item($key) [$C create $shape $at]
        $C lower $Item($key) m_$layer
        set Was($key) ""
        set At($key) $at
    } elseif {$At($key) ne $at} { $C coords $Item($key) $at; set At($key) $at }
    if {$Was($key) ne $args} { $C itemconfigure $Item($key) {*}$args; set Was($key) $args }
    set When($key) $N
}
