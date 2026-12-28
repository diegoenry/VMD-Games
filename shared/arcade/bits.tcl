# arcade part bits — sparks, dust and pieces, and the light at the edge of the picture. The
# game adds heard, which says what an event throws, and step, which moves the time on. Only
# paint speaks to VMD.
#
# A bit is {born life place speed fall radius hue glow home}: it flies from its place, falls
# (units/s2, against S(out)), shrinks to nothing over its life; home 1 flies to the counter
# at the upper left instead. It wants the parts view (as camera) and stage.

::vmdgames::arcade::first {MOST 150 FLASHES 3}
# (MOST: shapes at once; FLASHES: in any second)
variable S
if {![info exists S]} { array set S {t 0.0 bits {} flash 0.0 flashhue hazard flashes {} seed 1 trail 0.0 out {0 1 0} calm 0} }

proc reset {} {
    variable S
    array set S {t 0.0 bits {} flash 0.0 flashes {} seed 1 trail 0.0}
}

proc calm {on} { variable S; set S(calm) $on; @GAME@::camera::calm $on }

# A number from -1 to 1, the same ones after each reset, so that a replay looks alike.
proc Any {} {
    variable S
    set S(seed) [expr {($S(seed) * 16807) % 2147483647}]
    expr {$S(seed) / 1073741823.5 - 1}
}

proc Bit {place speed life radius hue {glow 0} {fall 0} {home 0}} {
    variable S
    variable MOST
    lappend S(bits) [list $S(t) $life $place $speed $fall $radius [@GAME@::stage::hue $hue] $glow $home]
    if {[llength $S(bits)] > $MOST} { set S(bits) [lrange $S(bits) end-[expr {$MOST - 1}] end] }
}

# n bits from a place, thrown away from the track at up to v m/s, and along at f m/s.
proc Burst {n place stand v along life radius hue {glow 0} {fall 9}} {
    foreach {- out side fwd} $stand break
    for {set i 0} {$i < $n} {incr i} {
        set speed [@GAME@::camera::Move {0 0 0} $side [expr {$v * [Any]}] $out [expr {$v * (0.55 + 0.45 * [Any])}] $fwd [expr {$along + 0.6 * $v * [Any]}]]
        Bit $place $speed [expr {$life * (0.8 + 0.2 * [Any])}] [expr {$radius * (0.75 + 0.25 * [Any])}] $hue $glow $fall
    }
}

# The edge of the picture lights up, if it has not done so too often.
proc Flash {hue} {
    variable S
    variable FLASHES
    if {$S(calm)} return
    set S(flashes) [lmap t $S(flashes) { if {$t <= $S(t) - 1.0} continue; set t }]
    if {[llength $S(flashes)] >= $FLASHES} return
    lappend S(flashes) $S(t)
    set S(flash) 1.0
    set S(flashhue) $hue
}

proc flash {} { variable S; return $S(flash) }

proc flash_hue {} { variable S; return $S(flashhue) }

# What is to be drawn, for a pose of the camera: {radius hue place glow} each. (It runs for
# every bit of every picture: no lassign, which in VMD is a slow procedure.)
proc shapes {pose} {
    variable S
    foreach {ox oy oz} $S(out) break
    set goal [@GAME@::camera::Move [dict get $pose eye] [dict get $pose back] -7.0 [dict get $pose right] -5.4 [dict get $pose up] 3.2]
    set shapes {}
    foreach b $S(bits) {
        foreach {born life place speed fall radius hue glow home} $b break
        set t [expr {$S(t) - $born}]
        if {$t >= $life} continue
        foreach {x y z} $place break
        foreach {u v w} $speed break
        set g [expr {0.5 * $fall * $t * $t}]
        set at [list [expr {$x + $u * $t - $ox * $g}] [expr {$y + $v * $t - $oy * $g}] [expr {$z + $w * $t - $oz * $g}]]
        set k [expr {double($t) / $life}]
        if {$home} {
            set at [@GAME@::camera::Mix $at $goal [expr {$k * $k * (3 - 2 * $k)}]]
            set r [expr {$radius * (1 - 0.55 * $k)}]
        } else { set r [expr {$radius * (1 - $k * $k)}] }
        lappend shapes [list $r $hue $at $glow]
    }
    return $shapes
}

# The two molecules they are drawn in: lit ones, and those that give light.
proc mols {} {
    variable TITLE
    list [@GAME@::stage::made bits "$TITLE dust"] [@GAME@::stage::made sparks "$TITLE sparks"]
}

# (A colour is said when it is another than the last one said in that molecule, not for
# each bit.)
proc paint {pose} {
    set both [mols]
    foreach x $both material [list [set @GAME@::stage::SURFACE] [set @GAME@::stage::GLOW]] {
        graphics $x delete all
        graphics $x materials on
        graphics $x material $material
        set said($x) ""
    }
    foreach shape [shapes $pose] {
        foreach {r hue at glow} $shape break
        set x [lindex $both $glow]
        if {$hue ne $said($x)} { graphics $x color $hue; set said($x) $hue }
        graphics $x sphere $at radius $r resolution 7
    }
}
