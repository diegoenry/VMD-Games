# druginvaders::art — the pictures, cut from a strip for each size the game is drawn at
# and row (made by tools/make_art.py: Tk reads one tall see-through sheet five times slower). Needs Tk.

package require Tcl 8.6-
package require Tk

namespace eval ::druginvaders::art {
    namespace export use forget photo sizes size fitting tiled
    variable HERE [file join [file dirname [file dirname [file normalize [info script]]]] art]
    variable SIZES {0.75 1 1.25 1.5}
    variable Size ""
    variable Image             ;# name -> photo
    array set Image {}
}

proc ::druginvaders::art::sizes {} { variable SIZES; return $SIZES }
proc ::druginvaders::art::size {} { variable Size; return $Size }

# The largest size whose window fits a screen (with its title bar and the menu bar).
proc ::druginvaders::art::fitting {wide high} {
    variable SIZES
    set best [lindex $SIZES 0]
    foreach z $SIZES { if {1280 * $z <= $wide - 8 && 720 * $z <= $high - 96} { set best $z } }
    return $best
}

proc ::druginvaders::art::use {z} {
    variable HERE
    variable Size
    variable Image
    if {$Size eq $z} return
    forget
    source -encoding utf-8 [file join $HERE index.tcl]
    foreach {name r} $at($z) {
        lassign $r s x y w h
        if {![info exists strip($s)]} { set strip($s) [image create photo -file [file join $HERE $z $s.png]] }
        set Image($name) [image create photo]
        $Image($name) copy $strip($s) -from $x $y [expr {$x + $w}] [expr {$y + $h}]
    }
    foreach {s img} [array get strip] { image delete $img }
    set Image(back) [image create photo -file [file join $HERE $z back.png]]
    set Size $z
}

proc ::druginvaders::art::photo {name} { variable Image; return $Image($name) }

# A see-through panel (dark or pale) of w by h in the field's measure; kept, once made.
proc ::druginvaders::art::tiled {name w h} {
    variable Image
    variable Size
    set key $name,$w,$h
    if {![info exists Image($key)]} {
        set Image($key) [image create photo]
        $Image($key) copy $Image($name) -to 0 0 [expr {int($w * $Size)}] [expr {int($h * $Size)}]
    }
    return $Image($key)
}

proc ::druginvaders::art::forget {} {
    variable Size
    variable Image
    foreach {name img} [array get Image] { image delete $img }
    array unset Image
    set Size ""
}

package provide druginvaders::art 0.1.0
