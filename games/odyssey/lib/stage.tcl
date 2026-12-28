# odyssey::stage — VMD's display taken for the game and given back (the arcade part of that
# name), this game's colours and materials, and where a molecule stands before the eye.
#
# The space is the rules': x to the right, y up, and Finch at s along the way is at z = -s.
# Molecules loaded from structures keep their own coordinates in A; put brings them here.

package require Tcl 8.6-
package require vmdgames::arcade 0.1
package require odyssey::camera 0.1

::vmdgames::arcade::use stage ::odyssey::stage {
    NIGHT night
    SURFACE OdysseySurface
    GLOW OdysseyGlow
    PALETTE {
        15 night    {0.075 0.008 0.022}
        17 wall     {0.55 0.075 0.095}
        18 fold     {0.72 0.17 0.15}
        19 deep     {0.20 0.015 0.045}
        20 blood    {0.72 0.035 0.05}
        21 crowdA   {0.36 0.085 0.14}
        22 crowdB   {0.26 0.075 0.20}
        23 dark     {0.11 0.03 0.07}
        24 scarlet  {1.00 0.17 0.10}
        25 gold     {1.00 0.73 0.14}
        26 air      {0.16 0.95 0.42}
        27 cyan     {0.20 0.88 0.98}
        28 hazard   {1.00 0.16 0.13}
        29 violet   {0.72 0.42 1.00}
        30 pale     {0.95 0.95 0.98}
        31 heme     {0.95 0.42 0.12}
        32 hull     {0.60 0.68 0.78}
    }
}

namespace eval ::odyssey::stage {
    variable TISSUE OdysseyTissue      ;# lit all round: its light comes from everywhere
    variable CROWD OdysseyCrowd
    variable NEAR 14.0                 ;# the haze begins, and is whole
    variable FAR 42.0
    # the view of the moment: eye, the three rows of its rotation
    variable Eye {0 0 0}
    variable Rows {{1 0 0} {0 1 0} {0 0 1}}
}

# The display taken.
proc ::odyssey::stage::begin {} {
    variable TISSUE
    variable CROWD
    on ""
    if {[catch {
        display height [expr {8.0 * $::odyssey::camera::HALF}]
        # (both worlds are closed all round: shadows of their walls would only be blots)
        catch { display shadows off }
        clips 0.05 90
        haze 1.0
        variable Lit 0.12
        variable Cool 0
        stuff $TISSUE {ambient 0.16 specular 0.30 diffuse 0.70 shininess 0.50 emission 0.05}
        stuff $CROWD {ambient 0.12 specular 0.08 diffuse 0.75 shininess 0.30 emission 0.0}
    } err opts]} {
        putback
        return -options $opts $err
    }
}

# The haze: 1 as in flight, towards 0 closing in, more than 1 further off.
proc ::odyssey::stage::haze {open} {
    variable NEAR
    variable FAR
    clips 0.05 [expr {max(90.0, 1.3 * $FAR * $open)}]
    fog [expr {max(0.2, $NEAR * $open)}] [expr {max(2.0, $FAR * $open)}]
}

# The crowd's light with a heartbeat, 0 to 1. VMD is told only of a change that is seen.
proc ::odyssey::stage::lit {beat} {
    variable CROWD
    variable Lit
    set ambient [format %.2f [expr {0.12 + 0.10 * $beat}]]
    if {$ambient ne $Lit} { set Lit $ambient; catch { material change ambient $CROWD $ambient } }
}

# The tissue's colours cool while on, as in a Focus, else their own.
proc ::odyssey::stage::cool {on} {
    variable Cool
    variable PALETTE
    if {$on == $Cool} return
    set Cool $on
    foreach {id name rgb} $PALETTE {
        if {$name ni {wall fold crowdA crowdB}} continue
        color change rgb $id {*}[lmap v $rgb c {0.08 0.20 0.42} { expr {$v + 0.5 * $on * ($c - $v)} }]
    }
}

# A structure as a molecule of the game's: reps are {selection style colour material} each.
# (What the user set for new representations stays as it is.)
proc ::odyssey::stage::loaded {key title file reps} {
    variable Mols
    set top [molinfo top]
    set m [mol new $file type pdb waitfor all]
    dict set Mols $key $m
    mol off $m
    mol rename $m $title
    if {$top >= 0} { mol top $top }
    while {[molinfo $m get numreps] > 0} { mol delrep 0 $m }
    set i 0
    foreach rep $reps {
        lassign $rep selection style colour material
        mol addrep $m
        mol modselect $i $m $selection
        mol modstyle $i $m {*}$style
        mol modcolor $i $m ColorID [hue $colour]
        mol modmaterial $i $m $material
        incr i
    }
    return $m
}

# The view of the moment; put uses it.
proc ::odyssey::stage::look {pose} {
    variable Eye
    variable Rows
    set Eye [dict get $pose eye]
    set Rows [list [dict get $pose right] [dict get $pose up] [dict get $pose back]]
}

# A molecule stood at a place of the game's space: turned (three rows), k units long for
# each of its own, its point middle there; first: a 4x4 matrix applied before all else, a
# turn with a shift, or a stretch without one.
# (The view is set, never its atoms.)
proc ::odyssey::stage::put {m place {turn {{1 0 0} {0 1 0} {0 0 1}}} {k 1.0} {middle {0 0 0}} {first ""}} {
    variable Eye
    variable Rows
    foreach {a b c} $middle break
    if {$first ne ""} {
        # VMD keeps only the shift of a center_matrix, so its turn F goes with the others:
        # turn (F p + t - middle) = (turn F) (p + F' (t - middle)), F' being F the other way
        foreach {f0 f1 f2} $first break
        set turn [times $turn [lmap row [list $f0 $f1 $f2] { lrange $row 0 2 }]]
        set u [expr {[lindex $f0 3] - $a}]
        set v [expr {[lindex $f1 3] - $b}]
        set w [expr {[lindex $f2 3] - $c}]
        foreach {a b c} [lmap i {0 1 2} { expr {-([lindex $f0 $i] * $u + [lindex $f1 $i] * $v + [lindex $f2 $i] * $w)} }] break
    }
    set own [list [list 1 0 0 [expr {-$a}]] [list 0 1 0 [expr {-$b}]] [list 0 0 1 [expr {-$c}]] {0 0 0 1}]
    foreach {tx ty tz} $turn break
    foreach {xx xy xz} $tx break
    foreach {yx yy yz} $ty break
    foreach {zx zy zz} $tz break
    foreach {px py pz} $place break
    foreach {ex ey ez} $Eye break
    set dx [expr {$px - $ex}]
    set dy [expr {$py - $ey}]
    set dz [expr {$pz - $ez}]
    set rot {}
    set at {}
    # (VMD's eye is at z 2)
    foreach row $Rows more {0 0 2} {
        foreach {u v w} $row break
        lappend rot [list [expr {$u * $xx + $v * $yx + $w * $zx}] [expr {$u * $xy + $v * $yy + $w * $zy}] [expr {$u * $xz + $v * $yz + $w * $zz}] 0]
        lappend at [expr {$u * $dx + $v * $dy + $w * $dz + $more}]
    }
    lappend rot {0 0 0 1}
    molinfo $m set {center_matrix rotate_matrix scale_matrix global_matrix} [list $own $rot \
        [list [list $k 0 0 0] [list 0 $k 0 0] [list 0 0 $k 0] {0 0 0 1}] \
        [list [list 1 0 0 [lindex $at 0]] [list 0 1 0 [lindex $at 1]] [list 0 0 1 [lindex $at 2]] {0 0 0 1}]]
}

# Seen or not; VMD is told only of a change.
proc ::odyssey::stage::seen {key on} {
    # (under the title some are still to be built)
    if {![has $key]} return
    set m [id $key]
    if {[molinfo $m get drawn] == $on} return
    if {$on} { mol on $m } else { mol off $m }
}

# A molecule of shapes emptied. (delete all forgets its material too.)
proc ::odyssey::stage::empty {m material} {
    graphics $m delete all
    graphics $m materials on
    graphics $m material $material
}

# A turn about x, y or z, degrees, as three rows; two turns, the second first.
proc ::odyssey::stage::turn {axis degrees} {
    set a [expr {$degrees * acos(-1) / 180.0}]
    set c [expr {cos($a)}]
    set s [expr {sin($a)}]
    switch $axis {
        x { list {1 0 0} [list 0 $c [expr {-$s}]] [list 0 $s $c] }
        y { list [list $c 0 $s] {0 1 0} [list [expr {-$s}] 0 $c] }
        z { list [list $c [expr {-$s}] 0] [list $s $c 0] {0 0 1} }
    }
}
proc ::odyssey::stage::times {a b} {
    foreach {p q r} $b break
    lmap row $a {
        foreach {u v w} $row break
        lmap i $p j $q k $r { expr {$u * $i + $v * $j + $w * $k} }
    }
}

package provide odyssey::stage 0.1.0
