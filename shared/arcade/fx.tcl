# arcade part fx — what is seen on a game's canvas after something happened: sparks, words
# that rise, the field shaking, and words in the middle for a while. Placed in the game's
# view, which has Pic and Word (the canvas's), T (its time, seconds), and adds
#   Other what key x y u f     an effect of its own drawn: u is how far it is, 0 to 1, f
#                              all that was kept of it {what from for x y …}
# The game's drive says whether it is calm.
#
# Settings: FX {burst s rise s lift n fade n banner y below size}: how long sparks and
# rising words last, how far these rise, how much of the shake goes in a second, where the
# words in the middle are and the size of those below them.

::vmdgames::arcade::first {Fx {} Shake 0.0 Banner {}}
# (Fx: what flies about, {what from for x y …} each. Banner: words, words below, until when)

# Nothing flies, nothing shakes, nothing is said.
proc Still {} { variable Fx {}; variable Shake 0.0; variable Banner {} }

proc Burst {x y colour {for ""}} {
    variable Fx
    variable T
    variable FX
    if {$for eq ""} { set for [dict get $FX burst] }
    lappend Fx [list burst $T $for $x $y $colour]
}
proc Rise {x y text colour {size 18}} { variable Fx; variable T; variable FX; lappend Fx [list rise $T [dict get $FX rise] $x $y $text $colour $size] }
proc Kick {n} { variable Shake; if {![@GAME@::drive::calm]} { set Shake [expr {max($Shake, $n)}] } }
proc banner {text below for} { variable Banner; variable T; set Banner [list $text $below [expr {$T + $for}]] }

# The shake dies down; and how far the field is off now, x y.
proc Calmer {dt} { variable Shake; variable FX; set Shake [expr {max(0.0, $Shake - [dict get $FX fade] * $dt)}] }
proc Shift {} { variable Shake; variable T; list [expr {$Shake * sin($T * 71)}] [expr {$Shake * cos($T * 53)}] }

# What flies about, drawn dx dy from where it is; what is over is forgotten. (One that
# begins later waits.)
proc Effects {dx dy} {
    variable Fx
    variable T
    variable FX
    set left {}
    foreach f $Fx {
        foreach {what from for x y} $f break
        set u [expr {($T - $from) / $for}]
        if {$u >= 1} continue
        lappend left $f
        if {$u < 0} continue
        # (its name: when and where it began)
        set key f$what$from,$x,$y
        set x [expr {$x + $dx}]
        set y [expr {$y + $dy}]
        switch $what {
            burst { Pic $key fx $x $y [lindex $f 5][expr {int($u * 6)}] }
            rise { Word $key fx $x [expr {$y - [dict get $FX lift] * $u}] [lindex $f 5] [lindex $f 7] [lindex $f 6] }
            default { Other $what $key $x $y $u $f }
        }
    }
    set Fx $left
}

# The words in the middle, while they last.
proc banners {} {
    variable Banner
    variable T
    variable FX
    if {![llength $Banner]} return
    foreach {text below until} $Banner break
    if {$T > $until} { set Banner {}; return }
    set y [dict get $FX banner]
    Word banner0 fx 643 [expr {$y + 3}] $text 46 #0a0e28
    Word banner1 fx 640 $y $text 46 #ffffff
    Word banner2 fx 640 [expr {$y + 42}] $below [dict get $FX below] #cfe3ff
}
