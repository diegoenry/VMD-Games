# vmdkit::clusters — molecules joined into clusters through the periodic
# box (single linkage: any two of their contact atoms within a cutoff),
# each cluster made whole, the clusters that close a loop through the box
# (periodic: a rod, a bilayer) told apart; the eigenvalues and axes of a
# 3 × 3 symmetric tensor (a cluster's gyration tensor) and the shape they
# describe; clusters followed from frame to frame (fusion, fission,
# formation, dissolution); the survival of runs.
#
# Ported from the user's MembraneView (VMD-Membrane-Analysis/membraneview,
# 2026-10-09), its aggregates mode, for its port's gap G9:
#   lib/agg.tcl         clusters, _contact, eig3
#   lib/aggresults.tcl  shape, _tracking_c, _survival
# Its arithmetic is kept, step for step: the same clusters, images,
# periodic directions, eigenvalues and axes (signs too), the same tracks
# and events. Plain Tcl, lists in and out: vmdkit::aggregates reads VMD and
# calls it; any other clustering of molecules through a box can.
# Orthorhombic boxes only.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9

namespace eval ::vmdkit::clusters {
    namespace export {[a-z]*}
    namespace ensemble create
}

proc ::vmdkit::clusters::_fail {kind call message} {
    ::vmdkit::fail [list CLUSTERS $kind] $call $message
}

# A box {Lx Ly Lz} checked: three sides, each more than 0 and at most
# 1e6 Å. Returns them as doubles.
proc ::vmdkit::clusters::_box {call box} {
    if {[catch {llength $box} n] || $n != 3} { _fail VALUE $call "the box is three sides {Lx Ly Lz}, not \"$box\"" }
    set out {}
    foreach L $box {
        if {![::vmdkit::num::isnum $L] || !($L > 0) || $L > 1e6} {
            _fail VALUE $call "the box's sides are lengths more than 0 and at most 1e6 Å, not \"$box\""
        }
        lappend out [expr {double([::vmdkit::num::dec $L])}]
    }
    return $out
}

#---------------------------------------------------------------------------
# Clusters of one frame
#---------------------------------------------------------------------------

# The clusters of molecules of one frame. X Y Z: the coordinates of every
# atom read; molecules: per molecule, the positions in X of its atoms, its
# reference atom first (a surfactant's head); -contact: per molecule the
# local positions (in its own list) of the atoms that make contacts
# (default: all); -weights: per atom of X its mass (default 1); -cut: the
# contact distance (Å). A dict:
#   root     per molecule: its cluster's first molecule
#   image    per molecule: {kx ky kz} the box lengths it is moved by to sit
#            next to its neighbours in its cluster
#   periodic dict root → directions in which the cluster closes a loop
#            through the box (bits: x 1, y 2, z 4)
#   whole    per molecule: its atoms (flat x y z), whole (each atom the
#            minimum image of its reference atom's), moved by whole box
#            lengths so that its contact atoms' centroid is in the box
#   moments  per molecule: {mass sx sy sz sxx syy szz sxy sxz syz} of whole
proc ::vmdkit::clusters::link {X Y Z box molecules args} {
    set call "vmdkit clusters link"
    set o [::vmdkit::opts CLUSTERS $call {-contact {} -weights {} -cut 6.5} $args]
    lassign [_box $call $box] Lx Ly Lz
    set n [llength $X]
    if {[llength $Y] != $n || [llength $Z] != $n} { _fail VALUE $call "X, Y and Z are lists of as many coordinates ($n, [llength $Y], [llength $Z])" }
    set cut [dict get $o -cut]
    if {![::vmdkit::num::isnum $cut] || !($cut > 0) || $cut > 1000} { _fail USAGE $call "-cut is a distance more than 0 and at most 1000 Å, not \"$cut\"" }
    set cut [expr {double([::vmdkit::num::dec $cut])}]
    set N [llength $molecules]
    if {$N < 1} { _fail VALUE $call "there is no molecule" }
    foreach hv $molecules {
        if {![llength $hv]} { _fail VALUE $call "a molecule has no atom" }
        foreach p $hv {
            if {![string is integer -strict $p] || $p < 0 || $p >= $n} { _fail VALUE $call "a molecule's atom \"$p\" is not a position in X (0 to [expr {$n - 1}])" }
        }
    }
    set CL [dict get $o -contact]
    if {![llength $CL]} {
        set CL [lmap hv $molecules { _seq [llength $hv] }]
    } elseif {[llength $CL] != $N} {
        _fail VALUE $call "-contact holds [llength $CL] lists, for $N molecules"
    } else {
        foreach cl $CL hv $molecules {
            if {![llength $cl]} { _fail VALUE $call "-contact: a molecule has no contact atom" }
            foreach q $cl {
                if {![string is integer -strict $q] || $q < 0 || $q >= [llength $hv]} { _fail VALUE $call "-contact: \"$q\" is not a position in its molecule" }
            }
        }
    }
    set W [dict get $o -weights]
    if {![llength $W]} {
        set W [lrepeat $n 1.0]
    } elseif {[llength $W] != $n} {
        _fail VALUE $call "-weights holds [llength $W] masses, for $n atoms"
    }
    _link $X $Y $Z $Lx $Ly $Lz $W $molecules $CL $cut
}

# 0 to n − 1.
proc ::vmdkit::clusters::_seq {n} {
    set out {}
    for {set i 0} {$i < $n} {incr i} { lappend out $i }
    return $out
}

# MembraneView's Agg::clusters, as it is (the result as a dict).
proc ::vmdkit::clusters::_link {X Y Z Lx Ly Lz W HV CL cut} {
    set N [llength $HV]
    set cut2 [expr {$cut * $cut}]
    # --- molecules made whole, their clustering atoms' centroid wrapped
    # into the box; WC: clustering atoms, CEN, RAD: centroid and radius
    set WA {}; set WC {}; set CEN {}; set RAD {}; set MS {}
    set rmax 0.0
    foreach hv $HV cl $CL {
        set h [lindex $hv 0]
        set x0 [lindex $X $h]; set y0 [lindex $Y $h]; set z0 [lindex $Z $h]
        set a {}
        foreach p $hv {
            set dx [expr {[lindex $X $p] - $x0}]; set dy [expr {[lindex $Y $p] - $y0}]; set dz [expr {[lindex $Z $p] - $z0}]
            lappend a [expr {$x0 + $dx - $Lx * round($dx / $Lx)}] [expr {$y0 + $dy - $Ly * round($dy / $Ly)}] \
                [expr {$z0 + $dz - $Lz * round($dz / $Lz)}]
        }
        set cx 0.0; set cy 0.0; set cz 0.0
        foreach q $cl {
            set j [expr {3 * $q}]
            set cx [expr {$cx + [lindex $a $j]}]; set cy [expr {$cy + [lindex $a $j+1]}]; set cz [expr {$cz + [lindex $a $j+2]}]
        }
        set nc [llength $cl]
        set cx [expr {$cx / $nc}]; set cy [expr {$cy / $nc}]; set cz [expr {$cz / $nc}]
        # shift into the box (by whole box lengths)
        set sx [expr {-$Lx * floor($cx / $Lx)}]; set sy [expr {-$Ly * floor($cy / $Ly)}]; set sz [expr {-$Lz * floor($cz / $Lz)}]
        set wa {}
        foreach {x y z} $a { lappend wa [expr {$x + $sx}] [expr {$y + $sy}] [expr {$z + $sz}] }
        set wc {}
        set r2 0.0
        set cx [expr {$cx + $sx}]; set cy [expr {$cy + $sy}]; set cz [expr {$cz + $sz}]
        foreach q $cl {
            set j [expr {3 * $q}]
            set x [lindex $wa $j]; set y [lindex $wa $j+1]; set z [lindex $wa $j+2]
            lappend wc $x $y $z
            set d [expr {($x - $cx) ** 2 + ($y - $cy) ** 2 + ($z - $cz) ** 2}]
            if {$d > $r2} { set r2 $d }
        }
        set r [expr {sqrt($r2)}]
        if {$r > $rmax} { set rmax $r }
        lappend WA $wa; lappend WC $wc; lappend CEN $cx $cy $cz; lappend RAD $r
        # mass moments (for the gyration tensors)
        set m 0.0; set s1x 0.0; set s1y 0.0; set s1z 0.0
        set sxx 0.0; set syy 0.0; set szz 0.0; set sxy 0.0; set sxz 0.0; set syz 0.0
        foreach p $hv {x y z} $wa {
            set w [lindex $W $p]
            set m [expr {$m + $w}]
            set s1x [expr {$s1x + $w * $x}]; set s1y [expr {$s1y + $w * $y}]; set s1z [expr {$s1z + $w * $z}]
            set sxx [expr {$sxx + $w * $x * $x}]; set syy [expr {$syy + $w * $y * $y}]; set szz [expr {$szz + $w * $z * $z}]
            set sxy [expr {$sxy + $w * $x * $y}]; set sxz [expr {$sxz + $w * $x * $z}]; set syz [expr {$syz + $w * $y * $z}]
        }
        lappend MS [list $m $s1x $s1y $s1z $sxx $syy $szz $sxy $sxz $syz]
    }
    # --- candidate pairs: centroids closer than their radii plus the
    # cutoff, {d2 i j kx ky kz ...} with (kx ky kz) the image of j (box
    # lengths) next to i
    set cs [expr {2.0 * $rmax + $cut}]
    set nx [expr {max(1, int($Lx / $cs))}]; set ny [expr {max(1, int($Ly / $cs))}]; set nz [expr {max(1, int($Lz / $cs))}]
    if {$nx >= 3 && $ny >= 3 && $nz >= 3} {
        set cand [_cand_cells $CEN $RAD $Lx $Ly $Lz $nx $ny $nz $cut]
    } else {
        set cand [_cand_all $CEN $RAD $Lx $Ly $Lz $cut $N]
    }
    # --- union-find, nearest pairs first; a pair in one aggregate already
    # is kept for the periodic check (by the molecule representing it then)
    set par {}
    for {set i 0} {$i < $N} {incr i} { lappend par $i; set adj($i) {} }
    array set later {}
    foreach {d2 i j kx ky kz} [lsort -real -stride 6 -index 0 $cand] {
        set a $i
        while {[set p [lindex $par $a]] != $a} { set g [lindex $par $p]; lset par $a $g; set a $g }
        set b $j
        while {[set p [lindex $par $b]] != $b} { set g [lindex $par $p]; lset par $b $g; set b $g }
        if {$a == $b} { lappend later($a) $i $j $kx $ky $kz; continue }
        if {![_contact [lindex $WC $i] [lindex $WC $j] [expr {$kx * $Lx}] [expr {$ky * $Ly}] [expr {$kz * $Lz}] $cut2]} continue
        if {$a < $b} { lset par $b $a } else { lset par $a $b }
        lappend adj($i) $j $kx $ky $kz
        lappend adj($j) $i [expr {-$kx}] [expr {-$ky}] [expr {-$kz}]
    }
    # --- images: from each aggregate's first molecule through the contacts
    set root [lrepeat $N -1]
    set img [lrepeat $N {}]
    for {set s 0} {$s < $N} {incr s} {
        if {[lindex $root $s] >= 0} continue
        lset root $s $s
        lset img $s {0 0 0}
        set q [list $s]
        while {[llength $q]} {
            set q [lassign $q a]
            lassign [lindex $img $a] ax ay az
            foreach {b kx ky kz} $adj($a) {
                if {[lindex $root $b] >= 0} continue
                lset root $b $s
                lset img $b [list [expr {$ax + $kx}] [expr {$ay + $ky}] [expr {$az + $kz}]]
                lappend q $b
            }
        }
    }
    # --- periodic aggregates: a contact whose images disagree with the
    # tree. Only an aggregate whose molecules (at their images) spread over
    # nearly a box length can close such a loop.
    set i 0
    foreach r $root {x y z} $CEN {
        lassign [lindex $img $i] kx ky kz
        set x [expr {$x + $kx * $Lx}]; set y [expr {$y + $ky * $Ly}]; set z [expr {$z + $kz * $Lz}]
        if {[info exists lo($r)]} {
            lassign $lo($r) a b c; lassign $hi($r) d e f
            set lo($r) [list [expr {min($a, $x)}] [expr {min($b, $y)}] [expr {min($c, $z)}]]
            set hi($r) [list [expr {max($d, $x)}] [expr {max($e, $y)}] [expr {max($f, $z)}]]
        } else {
            set lo($r) [list $x $y $z]; set hi($r) [list $x $y $z]
        }
        incr i
    }
    foreach r [array names lo] {
        lassign $lo($r) a b c; lassign $hi($r) d e f
        if {$d - $a >= $Lx - $cs || $e - $b >= $Ly - $cs || $f - $c >= $Lz - $cs} { set W_($r) 1 }
    }
    set per [dict create]
    set pairs {}
    foreach a [array names later] {
        if {[info exists W_([lindex $root $a])]} { lappend pairs {*}$later($a) }
    }
    foreach {i j kx ky kz} $pairs {
        lassign [lindex $img $i] ax ay az
        lassign [lindex $img $j] bx by bz
        set ex [expr {$bx - $ax - $kx}]; set ey [expr {$by - $ay - $ky}]; set ez [expr {$bz - $az - $kz}]
        if {$ex == 0 && $ey == 0 && $ez == 0} continue
        set r [lindex $root $i]
        set bits [expr {($ex != 0 ? 1 : 0) | ($ey != 0 ? 2 : 0) | ($ez != 0 ? 4 : 0)}]
        set old 0
        if {[dict exists $per $r]} { set old [dict get $per $r] }
        if {($old | $bits) == $old} continue
        if {[_contact [lindex $WC $i] [lindex $WC $j] [expr {$kx * $Lx}] [expr {$ky * $Ly}] [expr {$kz * $Lz}] $cut2]} {
            dict set per $r [expr {$old | $bits}]
        }
    }
    dict create root $root image $img periodic $per whole $WA moments $MS
}

# Candidate pairs from a periodic cell list of the centroids: each pair of
# cells once (the cell itself, and 13 of its neighbours with their
# positions shifted across the box's edge).
proc ::vmdkit::clusters::_cand_cells {CEN RAD Lx Ly Lz nx ny nz cut} {
    set cand {}
    # cells of molecules {i x y z r ...}
    array set G {}
    set i 0
    foreach {x y z} $CEN r $RAD {
        lappend G([expr {min($nx - 1, int($x / $Lx * $nx))}],[expr {min($ny - 1, int($y / $Ly * $ny))}],[expr {min($nz - 1, int($z / $Lz * $nz))}]) \
            $i $x $y $z [expr {$r + $cut}]
        incr i
    }
    foreach key [array names G] {
        lassign [split $key ,] gx gy gz
        set P $G($key)
        # within the cell
        set p 5
        foreach {i xi yi zi ri} $P {
            foreach {j x y z r} [lrange $P $p end] {
                set d2 [expr {($x - $xi) * ($x - $xi) + ($y - $yi) * ($y - $yi) + ($z - $zi) * ($z - $zi)}]
                if {$d2 < ($ri + $r - $cut) * ($ri + $r - $cut)} { lappend cand $d2 $i $j 0 0 0 }
            }
            incr p 5
        }
        foreach {a b c} {1 0 0  -1 1 0  0 1 0  1 1 0  -1 -1 1  0 -1 1  1 -1 1  -1 0 1  0 0 1  1 0 1  -1 1 1  0 1 1  1 1 1} {
            set vx [expr {$gx + $a}]; set vy [expr {$gy + $b}]; set vz [expr {$gz + $c}]
            set ox [expr {$vx % $nx}]; set oy [expr {$vy % $ny}]; set oz [expr {$vz % $nz}]
            if {![info exists G($ox,$oy,$oz)]} continue
            # (the other cell's image next to this one)
            set kx [expr {($vx - $ox) / $nx}]; set ky [expr {($vy - $oy) / $ny}]; set kz [expr {($vz - $oz) / $nz}]
            set Q $G($ox,$oy,$oz)
            foreach {i xi yi zi ri} $P {
                set xs [expr {$xi - $kx * $Lx}]; set ys [expr {$yi - $ky * $Ly}]; set zs [expr {$zi - $kz * $Lz}]
                foreach {j x y z r} $Q {
                    set d2 [expr {($x - $xs) * ($x - $xs) + ($y - $ys) * ($y - $ys) + ($z - $zs) * ($z - $zs)}]
                    if {$d2 < ($ri + $r - $cut) * ($ri + $r - $cut)} {
                        if {$i < $j} {
                            lappend cand $d2 $i $j $kx $ky $kz
                        } else {
                            lappend cand $d2 $j $i [expr {-$kx}] [expr {-$ky}] [expr {-$kz}]
                        }
                    }
                }
            }
        }
    }
    return $cand
}

# Candidate pairs in a box small for the aggregates: every pair, minimum
# image.
proc ::vmdkit::clusters::_cand_all {CEN RAD Lx Ly Lz cut N} {
    set cand {}
    set CX {}; set CY {}; set CZ {}
    foreach {x y z} $CEN { lappend CX $x; lappend CY $y; lappend CZ $z }
    for {set i 0} {$i < $N} {incr i} {
        set xi [lindex $CX $i]; set yi [lindex $CY $i]; set zi [lindex $CZ $i]
        set ri [expr {[lindex $RAD $i] + $cut}]
        set j [expr {$i + 1}]
        foreach x [lrange $CX $j end] y [lrange $CY $j end] z [lrange $CZ $j end] r [lrange $RAD $j end] {
            set dx [expr {$x - $xi}]; set dy [expr {$y - $yi}]; set dz [expr {$z - $zi}]
            set kx [expr {-round($dx / $Lx)}]; set ky [expr {-round($dy / $Ly)}]; set kz [expr {-round($dz / $Lz)}]
            set d2 [expr {($dx + $kx * $Lx) ** 2 + ($dy + $ky * $Ly) ** 2 + ($dz + $kz * $Lz) ** 2}]
            if {$d2 < ($ri + $r) * ($ri + $r)} { lappend cand $d2 $i $j $kx $ky $kz }
            incr j
        }
    }
    return $cand
}

# Any atom of a (flat xyz) within the cutoff of an atom of b shifted by o.
proc ::vmdkit::clusters::_contact {a b ox oy oz cut2} {
    foreach {bx by bz} $b {
        set bx [expr {$bx + $ox}]; set by [expr {$by + $oy}]; set bz [expr {$bz + $oz}]
        foreach {x y z} $a {
            if {($bx - $x) ** 2 + ($by - $y) ** 2 + ($bz - $z) ** 2 < $cut2} { return 1 }
        }
    }
    return 0
}

#---------------------------------------------------------------------------
# A tensor's axes, and the shape they describe
#---------------------------------------------------------------------------

# Eigenvalues (largest first, none below 0) and unit eigenvectors of the
# symmetric matrix [[xx xy xz] [xy yy yz] [xz yz zz]], by cyclic Jacobi
# rotations: {{l1 l2 l3} {e1 e2 e3}}. (MembraneView's eig3: the same signs
# of the axes.)
proc ::vmdkit::clusters::eig3 {xx yy zz xy xz yz} {
    set call "vmdkit clusters eig3"
    foreach v [list $xx $yy $zz $xy $xz $yz] {
        if {![::vmdkit::num::isnum $v]} { _fail VALUE $call "the tensor's entries are numbers, not \"$v\"" }
    }
    _eig3 [::vmdkit::num::dec $xx] [::vmdkit::num::dec $yy] [::vmdkit::num::dec $zz] \
        [::vmdkit::num::dec $xy] [::vmdkit::num::dec $xz] [::vmdkit::num::dec $yz]
}

proc ::vmdkit::clusters::_eig3 {xx yy zz xy xz yz} {
    set A [list [list $xx $xy $xz] [list $xy $yy $yz] [list $xz $yz $zz]]
    set V {{1.0 0.0 0.0} {0.0 1.0 0.0} {0.0 0.0 1.0}}
    set scale [expr {abs($xx) + abs($yy) + abs($zz) + 1e-300}]
    for {set sweep 0} {$sweep < 50} {incr sweep} {
        if {abs([lindex $A 0 1]) + abs([lindex $A 0 2]) + abs([lindex $A 1 2]) < 1e-15 * $scale} break
        foreach {p q} {0 1 0 2 1 2} {
            set apq [lindex $A $p $q]
            if {abs($apq) < 1e-300} continue
            set th [expr {0.5 * ([lindex $A $q $q] - [lindex $A $p $p]) / $apq}]
            set t [expr {($th >= 0 ? 1.0 : -1.0) / (abs($th) + sqrt($th * $th + 1.0))}]
            set c [expr {1.0 / sqrt($t * $t + 1.0)}]; set s [expr {$t * $c}]
            for {set k 0} {$k < 3} {incr k} {
                set akp [lindex $A $k $p]; set akq [lindex $A $k $q]
                lset A $k $p [expr {$c * $akp - $s * $akq}]; lset A $k $q [expr {$s * $akp + $c * $akq}]
            }
            for {set k 0} {$k < 3} {incr k} {
                set apk [lindex $A $p $k]; set aqk [lindex $A $q $k]
                lset A $p $k [expr {$c * $apk - $s * $aqk}]; lset A $q $k [expr {$s * $apk + $c * $aqk}]
            }
            for {set k 0} {$k < 3} {incr k} {
                set vkp [lindex $V $k $p]; set vkq [lindex $V $k $q]
                lset V $k $p [expr {$c * $vkp - $s * $vkq}]; lset V $k $q [expr {$s * $vkp + $c * $vkq}]
            }
        }
    }
    set pairs {}
    for {set k 0} {$k < 3} {incr k} {
        lappend pairs [list [lindex $A $k $k] [list [lindex $V 0 $k] [lindex $V 1 $k] [lindex $V 2 $k]]]
    }
    set pairs [lsort -real -decreasing -index 0 $pairs]
    list [lmap p $pairs {expr {max(0.0, [lindex $p 0])}}] [lmap p $pairs {lindex $p 1}]
}

# The shape a gyration tensor's eigenvalues l1 ≥ l2 ≥ l3 (Å²) describe: a
# dict rg (√(l1 + l2 + l3)), l1 l2 l3, b (asphericity l1 − (l2 + l3)/2), c
# (acylindricity l2 − l3), k2 (relative shape anisotropy), a1 a2 a3 (the
# equivalent ellipsoid's semi-axes, √(5 l)), ratio (a1/a3, "" when a3 is 0)
# and class: sphere (ratio below 1.2), else prolate (a1/a2 > a2/a3) or
# oblate. (MembraneView's AggResults::shape.)
proc ::vmdkit::clusters::shape {l1 l2 l3} {
    set call "vmdkit clusters shape"
    foreach v [list $l1 $l2 $l3] {
        if {![::vmdkit::num::isnum $v] || $v < 0} { _fail VALUE $call "the eigenvalues are numbers of 0 or more, not \"$v\"" }
    }
    _shape [::vmdkit::num::dec $l1] [::vmdkit::num::dec $l2] [::vmdkit::num::dec $l3]
}

proc ::vmdkit::clusters::_shape {l1 l2 l3} {
    set tr [expr {$l1 + $l2 + $l3}]
    set k2 0.0
    if {$tr > 0} { set k2 [expr {1.0 - 3.0 * ($l1 * $l2 + $l2 * $l3 + $l3 * $l1) / ($tr * $tr)}] }
    set a1 [expr {sqrt(5.0 * $l1)}]; set a2 [expr {sqrt(5.0 * $l2)}]; set a3 [expr {sqrt(5.0 * $l3)}]
    set ratio ""
    if {$a3 > 0} { set ratio [expr {$a1 / $a3}] }
    if {$ratio ne "" && $ratio < 1.2} {
        set class sphere
    } elseif {$a2 > 0 && $a3 > 0 && $a1 / $a2 > $a2 / $a3} {
        set class prolate
    } else {
        set class oblate
    }
    dict create rg [expr {sqrt($tr)}] l1 $l1 l2 $l2 l3 $l3 b [expr {$l1 - 0.5 * ($l2 + $l3)}] c [expr {$l2 - $l3}] \
        k2 $k2 a1 $a1 a2 $a2 a3 $a3 ratio $ratio class $class
}

#---------------------------------------------------------------------------
# Clusters followed from frame to frame
#---------------------------------------------------------------------------

# Clusters followed through frames by their shared molecules. frames: per
# frame {labels sizes}: labels, per molecule its cluster's label (−1: none,
# a free molecule), sizes, per label the cluster's molecules. A cluster of
# -nmin molecules or more is followed (a micelle). It continues one of the
# previous frame when that one gives it the most molecules and it is the
# largest heir of that one; a link is a pair sharing at least half of the
# smaller of the two. Events: fusion (two or more become one), fission (one
# becomes two or more), formation (from free molecules), dissolution (into
# free ones). A dict:
#   tid     per frame: per label the id of its track (−1: not followed)
#   tracks  id → {frames labels} (positions in frames)
#   events  {frame kind {ids before} {ids after}} each (frame: a position)
#   ins exp per frame: molecules that joined a followed cluster from the
#           free ones, and that left one for the free ones
# (MembraneView's AggResults::_tracking_c, as it is.)
proc ::vmdkit::clusters::track {frames args} {
    set call "vmdkit clusters track"
    set o [::vmdkit::opts CLUSTERS $call {-nmin 5} $args]
    set nmin [dict get $o -nmin]
    if {![string is integer -strict $nmin] || $nmin < 1} { _fail USAGE $call "-nmin is a whole number of molecules, 1 or more, not \"$nmin\"" }
    if {[catch {llength $frames}]} { _fail VALUE $call "frames is a list of {labels sizes}" }
    set N -1
    foreach fr $frames {
        if {[catch {llength $fr} k] || $k != 2} { _fail VALUE $call "each frame is {labels sizes}" }
        lassign $fr lab size
        if {$N < 0} { set N [llength $lab] }
        if {[llength $lab] != $N} { _fail VALUE $call "every frame labels as many molecules ($N, then [llength $lab])" }
        set ns [llength $size]
        foreach l $lab {
            if {![string is integer -strict $l] || $l < -1 || $l >= $ns} { _fail VALUE $call "a label \"$l\" is not −1 or one of the frame's $ns clusters" }
        }
    }
    _track $frames $nmin
}

proc ::vmdkit::clusters::_track {frames nmin} {
    set K [llength $frames]
    set next 0
    set tid {}; set events {}; set ins {}; set exp {}
    array set T {}
    set plab {}; set pmic {}; set pid {}; set psize {}
    for {set k 0} {$k < $K} {incr k} {
        lassign [lindex $frames $k] lab sz
        # followed clusters of this frame (periodic ones too)
        set mic {}; set size {}
        foreach n $sz { lappend mic [expr {$n >= $nmin}]; lappend size [expr {int($n)}] }
        set ids [lrepeat [llength $sz] -1]
        if {$k == 0} {
            set l 0
            foreach m $mic { if {$m} { lset ids $l $next; lappend T($next) $k $l; incr next }; incr l }
            lappend ins 0; lappend exp 0
        } else {
            # molecules shared by the clusters of the two frames; free <-> followed
            array unset O
            set ni 0; set ne 0
            foreach p $plab c $lab {
                set pm [expr {$p >= 0 && [lindex $pmic $p]}]
                set cm [expr {$c >= 0 && [lindex $mic $c]}]
                if {$pm && $cm} {
                    if {[info exists O($p,$c)]} { incr O($p,$c) } else { set O($p,$c) 1 }
                } elseif {$pm} {
                    incr ne
                } elseif {$cm} {
                    incr ni
                }
            }
            lappend ins $ni; lappend exp $ne
            array unset par; array unset kid
            foreach key [array names O] {
                lassign [split $key ,] p c
                set o $O($key)
                if {$o >= 0.5 * min([lindex $psize $p], [lindex $size $c])} {
                    lappend par($c) [list $o $p]
                    lappend kid($p) [list $o $c]
                }
            }
            # ids: a cluster continues its main parent when it is that
            # parent's main heir
            set l 0
            foreach m $mic {
                if {$m} {
                    if {[info exists par($l)]} {
                        set ps [lsort -integer -decreasing -index 0 $par($l)]
                        set main [lindex $ps 0 1]
                        set heir [lindex [lsort -integer -decreasing -index 0 $kid($main)] 0 1]
                        if {$heir == $l} {
                            lset ids $l [lindex $pid $main]
                        } else {
                            lset ids $l $next; incr next
                        }
                        if {[llength $ps] > 1} {
                            lappend events [list $k fusion [lmap q $ps {lindex $pid [lindex $q 1]}] [list [lindex $ids $l]]]
                        }
                    } else {
                        lset ids $l $next; incr next
                        lappend events [list $k formation {} [list [lindex $ids $l]]]
                    }
                    lappend T([lindex $ids $l]) $k $l
                }
                incr l
            }
            set p 0
            foreach m $pmic {
                if {$m} {
                    if {![info exists kid($p)]} {
                        lappend events [list $k dissolution [list [lindex $pid $p]] {}]
                    } elseif {[llength $kid($p)] > 1} {
                        set cs [lsort -integer -decreasing -index 0 $kid($p)]
                        lappend events [list $k fission [list [lindex $pid $p]] [lmap q $cs {lindex $ids [lindex $q 1]}]]
                    }
                }
                incr p
            }
        }
        lappend tid $ids
        set plab $lab; set pmic $mic; set pid $ids; set psize $size
    }
    set tracks {}
    foreach id [lsort -integer [array names T]] {
        set sm {}; set lb {}
        foreach {k l} $T($id) { lappend sm $k; lappend lb $l }
        dict set tracks $id [list $sm $lb]
    }
    dict create tid $tid tracks $tracks events $events ins $ins exp $exp
}

# The survival of runs (their lengths, in frames): S(l) = Σ max(0, L − l) /
# Σ L at each lag l (frames), and its integral by trapezoids from S(0) = 1,
# in -dt units a frame. {taus S tau}: the lags in those units, S, the
# integral. (MembraneView's AggResults::_survival.)
proc ::vmdkit::clusters::survival {runs lags args} {
    set call "vmdkit clusters survival"
    set o [::vmdkit::opts CLUSTERS $call {-dt 1.0} $args]
    set dt [dict get $o -dt]
    if {![::vmdkit::num::isnum $dt] || !($dt > 0)} { _fail USAGE $call "-dt is the time a frame takes, more than 0, not \"$dt\"" }
    set dt [expr {double([::vmdkit::num::dec $dt])}]
    foreach r $runs {
        if {![string is integer -strict $r] || $r < 0} { _fail VALUE $call "a run is a whole number of frames, not \"$r\"" }
    }
    foreach l $lags {
        if {![string is integer -strict $l] || $l < 1} { _fail VALUE $call "a lag is a whole number of frames, 1 or more, not \"$l\"" }
    }
    _survival $runs $lags $dt
}

proc ::vmdkit::clusters::_survival {runs L dt} {
    set tot 0
    foreach r $runs { incr tot $r }
    set S {}
    foreach l $L {
        set s 0
        foreach r $runs { if {$r > $l} { incr s [expr {$r - $l}] } }
        if {$tot} { lappend S [expr {double($s) / $tot}] } else { lappend S 0.0 }
    }
    # integral: trapezoids from S(0) = 1
    set tau 0.0; set pl 0; set ps 1.0
    foreach l $L s $S {
        set tau [expr {$tau + 0.5 * ($ps + $s) * ($l - $pl) * $dt}]
        set pl $l; set ps $s
    }
    list [lmap l $L {expr {$l * $dt}}] $S $tau
}

package provide vmdkit::clusters 1.9.0
