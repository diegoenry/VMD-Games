# vmdkit::diffusion — how atoms and groups move, and how vectors turn, over
# the frames: the mean square displacement (positions unwrapped through
# the periodic box, a drift removed, every time origin or a few), the
# diffusion coefficient D with its standard errors and the exponent α; the
# rotation of vectors about a normal (C1 = <cos Δφ>, C2 = <cos 2Δφ>, the
# angular MSD and D_rot) and their P2 correlation.
#
# From the user's MembraneView (VMD-Membrane-Analysis/membraneview,
# 2026-10-09), for its port's gap G3 and VMDFlow's MSD node:
#   lib/core.tcl    the lateral tracer unwrapped with the minimum image of
#                   each step, the in-plane angle unwrapped by whole turns
#   lib/results.tcl lags, _lipcorr_c (per-item correlations at each lag,
#                   at most a number of time origins), _msd (the fit over a
#                   share of the longest lag, D from the slope, its error
#                   over the items, α from the log-log slope), _rotation
#                   (D_rot from the angular MSD and from ln C1, ln C2; the
#                   P2 correlation's plateau and decay time), linfit
# and the user's msdtool (VMD-MSD/msdtool, a rewrite of Giorgino's
# diffusion_coefficient): the dimensions asked, the drift removed, every
# time origin (N − τ of them; its -legacy_compat count of N − τ − 1, the
# first tool's, is not ported). Where they differ: the drift removed here
# is the mean of the unwrapped positions, as MembraneView's (the first tool
# centred the coordinates as VMD had them, wrapped or not); the box any
# VMD box (a, b, c and their angles), not only its sides in the plane.
#
# The positions are VMD's, read and never changed: unwrapped in memory.
# Its arithmetic works on lists (positions, orientations, msd, rotation,
# fit, table, lags run in tclsh); track and vectors read a VMD molecule.
# Selections are borrowed through vmdkit vmd sel and freed; the loops over
# frames and items are procedures (T-PERF1).

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::vmd 1.9
package require vmdkit::table 1.9

namespace eval ::vmdkit::diffusion {
    # 1 Å²/ns in µm²/s
    variable um2s 10.0
    namespace export {[a-z]*}
    namespace ensemble create
}

proc ::vmdkit::diffusion::_fail {kind call message} {
    ::vmdkit::fail [list DIFFUSION $kind] $call $message
}

# A number given, decimal; refused with what it is for.
proc ::vmdkit::diffusion::_num {call what v} {
    if {![::vmdkit::num::isnum $v]} { _fail VALUE $call "$what is no number (\"$v\")" }
    expr {double([::vmdkit::num::dec $v])}
}

# A list of frames: each a flat list of 3n numbers (x y z per item), the
# same n at every frame. Returns n.
proc ::vmdkit::diffusion::_check_frames {call what frames} {
    if {[catch {llength $frames} K]} { _fail VALUE $call "$what is a list of frames, each a list of numbers" }
    if {$K < 1} { _fail VALUE $call "$what has no frame" }
    set len -1
    set f 0
    foreach fr $frames {
        if {[catch {llength $fr} n]} { _fail VALUE $call "$what: frame $f is not a list of numbers" }
        if {$n == 0 || $n % 3} { _fail VALUE $call "$what: frame $f has $n numbers: three (x y z) for each item" }
        if {$len < 0} {
            set len $n
        } elseif {$n != $len} {
            _fail VALUE $call "$what: frame $f has [expr {$n / 3}] items, frame 0 [expr {$len / 3}]"
        }
        incr f
    }
    expr {$len / 3}
}

# Frames as numbers (decimal, finite), frame-major.
proc ::vmdkit::diffusion::_numbers {call what frames} {
    set out {}
    set f 0
    foreach fr $frames {
        set row {}
        foreach v $fr {
            if {![::vmdkit::num::isnum $v]} { _fail VALUE $call "$what: frame $f has a value that is no number (\"$v\")" }
            lappend row [expr {double([::vmdkit::num::dec $v])}]
        }
        lappend out $row
        incr f
    }
    return $out
}

#---------------------------------------------------------------------------
# The periodic cell
#---------------------------------------------------------------------------

# VMD's box {a b c alpha beta gamma} as its cell: {a bx by cx cy cz}, the
# lattice A = (a, 0, 0), B = (bx, by, 0), C = (cx, cy, cz) (VMD's
# convention: a along x, b in the xy plane). A side of 1 Å or less is no
# side (VMD's placeholder box of a PDB file is 1 × 1 × 1): without c the
# cell has no height (cz 0: nothing is wrapped along it). Without a and b,
# "" (no box).
proc ::vmdkit::diffusion::_cell {call f box} {
    if {[catch {llength $box} n] || $n != 6} {
        _fail VALUE $call "frame $f: a box is {a b c alpha beta gamma}, not \"$box\""
    }
    set v {}
    foreach x $box {
        if {![::vmdkit::num::isnum $x]} { _fail VALUE $call "frame $f: the box is not numbers ($box)" }
        lappend v [expr {double([::vmdkit::num::dec $x])}]
    }
    lassign $v a b c al be ga
    if {!($a > 1.0) || !($b > 1.0)} { return "" }
    foreach x [list $a $b $c] {
        if {$x > 1e6} { _fail VALUE $call "frame $f: a box side of $x Å is not a simulation's" }
    }
    foreach x [list $al $be $ga] nm {alpha beta gamma} {
        if {!($x > 0.0 && $x < 180.0)} { _fail VALUE $call "frame $f: the box's $nm of $x degrees makes no cell" }
    }
    set d2r 0.017453292519943295
    set cg [expr {cos($ga * $d2r)}]; set sg [expr {sin($ga * $d2r)}]
    if {abs($sg) < 1e-3} { _fail VALUE $call "frame $f: the box's gamma of $ga degrees makes no cell" }
    set bx [expr {$b * $cg}]; set by [expr {$b * $sg}]
    if {abs($ga - 90.0) <= 1e-6} { set bx 0.0; set by $b }
    if {!($c > 1.0)} { return [list $a $bx $by 0.0 0.0 0.0] }
    set ca [expr {cos($al * $d2r)}]; set cb [expr {cos($be * $d2r)}]
    if {abs($al - 90.0) <= 1e-6} { set ca 0.0 }
    if {abs($be - 90.0) <= 1e-6} { set cb 0.0 }
    set cx [expr {$c * $cb}]
    set cy [expr {$c * ($ca - $cb * $cg) / $sg}]
    set z2 [expr {$c * $c - $cx * $cx - $cy * $cy}]
    if {!($z2 > 1e-6 * $c * $c)} { _fail VALUE $call "frame $f: the box's angles ($al $be $ga) make no cell" }
    list $a $bx $by $cx $cy [expr {sqrt($z2)}]
}

# The boxes of K frames: one box for every frame, or one a frame. Returns
# the cells, one a frame; refused when one has none.
proc ::vmdkit::diffusion::_cells {call boxes K} {
    if {[catch {llength $boxes} nb]} { _fail VALUE $call "-boxes is a box {a b c alpha beta gamma}, or a list of one a frame" }
    if {$nb == 6 && ![catch {llength [lindex $boxes 0]} l0] && $l0 == 1} {
        set boxes [lrepeat $K $boxes]
        set nb $K
    }
    if {$nb != $K} { _fail VALUE $call "-boxes has $nb boxes for $K frames: one box, or one a frame" }
    set out {}
    set f 0
    foreach b $boxes {
        set c [_cell $call $f $b]
        if {$c eq ""} {
            _fail VALUE $call "frame $f has no periodic box (sides a and b more than 1 Å): give one, or -unwrap 0 for positions already unwrapped"
        }
        lappend out $c
        incr f
    }
    return $out
}

#---------------------------------------------------------------------------
# Positions and their unwrapping
#---------------------------------------------------------------------------

# Item-major series {xs ys zs} of each item, from frame-major frames.
proc ::vmdkit::diffusion::_items {frames n} {
    for {set i 0} {$i < $n} {incr i} { set X($i) {}; set Y($i) {}; set Z($i) {} }
    foreach fr $frames {
        set i 0
        foreach {x y z} $fr { lappend X($i) $x; lappend Y($i) $y; lappend Z($i) $z; incr i }
    }
    set out {}
    for {set i 0} {$i < $n} {incr i} { lappend out [list $X($i) $Y($i) $Z($i)] }
    return $out
}

# Each item's series unwrapped: each step from one frame to the next its
# nearest image in that frame's cell (the fractions of the cell rounded:
# right while an item moves less than half the cell between frames).
# Returns {series far}: far, the number of steps of more than a third of
# the cell along one of its sides (frames too far apart to unwrap
# surely).
proc ::vmdkit::diffusion::_unwrap {series cells} {
    set A {}; set BX {}; set BY {}; set CX {}; set CY {}; set CZ {}
    foreach c $cells {
        lassign $c a bx by cx cy cz
        lappend A $a; lappend BX $bx; lappend BY $by; lappend CX $cx; lappend CY $cy; lappend CZ $cz
    }
    set far 0
    set out {}
    foreach s $series {
        lassign $s xs ys zs
        set ux [lindex $xs 0]; set uy [lindex $ys 0]; set uz [lindex $zs 0]
        set px $ux; set py $uy; set pz $uz
        set UX [list $ux]; set UY [list $uy]; set UZ [list $uz]
        foreach x [lrange $xs 1 end] y [lrange $ys 1 end] z [lrange $zs 1 end] \
                a [lrange $A 1 end] bx [lrange $BX 1 end] by [lrange $BY 1 end] \
                cx [lrange $CX 1 end] cy [lrange $CY 1 end] cz [lrange $CZ 1 end] {
            set dx [expr {$x - $px}]; set dy [expr {$y - $py}]; set dz [expr {$z - $pz}]
            if {$cz > 0} { set fc [expr {$dz / $cz}] } else { set fc 0.0 }
            set fb [expr {($dy - $fc * $cy) / $by}]
            set fa [expr {($dx - $fb * $bx - $fc * $cx) / $a}]
            set ra [expr {round($fa)}]; set rb [expr {round($fb)}]; set rc [expr {round($fc)}]
            if {abs($fa - $ra) > 0.3333 || abs($fb - $rb) > 0.3333 || abs($fc - $rc) > 0.3333} { incr far }
            set dx [expr {$dx - $ra * $a - $rb * $bx - $rc * $cx}]
            set dy [expr {$dy - $rb * $by - $rc * $cy}]
            set dz [expr {$dz - $rc * $cz}]
            set ux [expr {$ux + $dx}]; set uy [expr {$uy + $dy}]; set uz [expr {$uz + $dz}]
            lappend UX $ux; lappend UY $uy; lappend UZ $uz
            set px $x; set py $y; set pz $z
        }
        lappend out [list $UX $UY $UZ]
    }
    list $out $far
}

# Labels: a list of n, each a list as long as label_cols (with one column,
# each label is its value). None: the items numbered from 0, column item.
proc ::vmdkit::diffusion::_labels {call n labels cols} {
    if {[catch {llength $cols}]} { _fail USAGE $call "-label_cols is a list of column names" }
    if {[catch {llength $labels} nl]} { _fail VALUE $call "-labels is a list, a label for each item" }
    if {!$nl} {
        if {[llength $cols]} { _fail USAGE $call "-label_cols names the columns of -labels, which is not given" }
        set out {}
        for {set i 0} {$i < $n} {incr i} { lappend out [list $i] }
        return [list $out {item}]
    }
    if {$nl != $n} { _fail VALUE $call "-labels has $nl labels for $n items" }
    if {![llength $cols]} { set cols {label} }
    set w [llength $cols]
    if {$w == 1} { return [list [lmap l $labels { list $l }] $cols] }
    foreach l $labels {
        if {[catch {llength $l} k] || $k != $w} { _fail VALUE $call "a label is $w values ([join $cols {, }]), not \"$l\"" }
    }
    list $labels $cols
}

proc ::vmdkit::diffusion::positions {coords args} {
    set call "vmdkit diffusion positions"
    set o [::vmdkit::opts DIFFUSION $call {-boxes {} -unwrap 1 -labels {} -label_cols {} -frames {}} $args]
    set n [_check_frames $call "the positions" $coords]
    set coords [_numbers $call "the positions" $coords]
    set K [llength $coords]
    set uw [dict get $o -unwrap]
    if {$uw ni {0 1}} { _fail USAGE $call "-unwrap is 1 or 0, not \"$uw\"" }
    lassign [_labels $call $n [dict get $o -labels] [dict get $o -label_cols]] labels cols
    set frames [dict get $o -frames]
    if {![llength $frames]} {
        for {set f 0} {$f < $K} {incr f} { lappend frames $f }
    } elseif {[catch {llength $frames} nf] || $nf != $K} {
        _fail VALUE $call "-frames names each of the $K frames"
    }
    set boxes [dict get $o -boxes]
    _record $call $coords $n $K $uw $boxes $labels $cols $frames
}

proc ::vmdkit::diffusion::_record {call coords n K uw boxes labels cols frames} {
    set series [_items $coords $n]
    set far 0
    set cells {}
    if {$uw} {
        if {![llength $boxes]} {
            _fail VALUE $call "unwrapping needs the periodic box: -boxes, or -unwrap 0 for positions already unwrapped"
        }
        set cells [_cells $call $boxes $K]
        lassign [_unwrap $series $cells] series far
    }
    dict create kind track n $n frames $frames unwrapped $uw far $far \
        label_cols $cols labels $labels series $series
}

# A VMD molecule's atoms, or their residues or fragments, over frames.
proc ::vmdkit::diffusion::track {m text args} {
    set call "vmdkit diffusion track"
    set o [::vmdkit::opts DIFFUSION $call {-frames {} -by atom -point centre -unwrap 1 -progress ""} $args]
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    set by [dict get $o -by]
    if {$by ni {atom residue fragment}} { _fail USAGE $call "-by is atom, residue or fragment, not \"$by\"" }
    set point [dict get $o -point]
    if {$point ni {centre mass}} { _fail USAGE $call "-point is centre or mass, not \"$point\"" }
    set uw [dict get $o -unwrap]
    if {$uw ni {0 1}} { _fail USAGE $call "-unwrap is 1 or 0, not \"$uw\"" }
    set frames [_vmd_frames $call $m [dict get $o -frames]]
    set progress [dict get $o -progress]
    ::vmdkit::vmd::scope {
        if {[catch {::vmdkit::vmd::sel $m $text} S]} { _fail VALUE $call [regsub {^vmdkit [a-z]+ [a-z_]+: } $S ""] }
        if {[$S num] == 0} { _fail VALUE $call "\"$text\" selects no atom" }
        set res [_read $call $m $S $frames $by $point $uw $progress]
    }
    lassign $res coords boxes labels cols n
    _record $call $coords $n [llength $frames] $uw $boxes $labels $cols $frames
}

# The frames of molecule m: those given, or every one.
proc ::vmdkit::diffusion::_vmd_frames {call m frames} {
    if {[catch {llength $frames}]} { _fail USAGE $call "-frames is a list of frames, not \"$frames\"" }
    set nf [molinfo $m get numframes]
    if {![llength $frames]} {
        if {$nf == 0} { _fail VALUE $call "molecule $m has no frames" }
        for {set f 0} {$f < $nf} {incr f} { lappend frames $f }
        return $frames
    }
    lmap f $frames {
        if {[catch {::vmdkit::vmd::check_frame $m $f} d]} { _fail VALUE $call [regsub {^vmdkit [a-z]+ [a-z_]+: } $d ""] }
        set d
    }
}

# Every frame's positions of the items (frame-major), boxes, labels.
proc ::vmdkit::diffusion::_read {call m S frames by point uw progress} {
    set props [$S get {index name resname resid insertion chain segname residue fragment mass}]
    set groups {}
    set members [dict create]
    set labels {}
    set k 0
    foreach p $props {
        lassign $p idx name rn rid ins ch seg res frag mass
        if {$ins eq " "} { set ins "" }
        switch -- $by {
            atom { set g $k }
            residue { set g $res }
            fragment { set g $frag }
        }
        if {![dict exists $members $g]} {
            lappend groups $g
            dict set members $g {}
            switch -- $by {
                atom { lappend labels [list $idx $name $rn $ch $seg $rid $ins] }
                residue { lappend labels [list $rn $ch $seg $rid $ins] }
                fragment { lappend labels [list $frag $rn $ch $seg $rid $ins] }
            }
        }
        dict lappend members $g $k
        lappend masses $mass
        incr k
    }
    switch -- $by {
        atom { set cols {index name resname chain segname resid insertion} }
        residue { set cols {resname chain segname resid insertion} }
        fragment { set cols {fragment resname chain segname resid insertion} }
    }
    set G [lmap g $groups { dict get $members $g }]
    if {$point eq "mass"} {
        foreach g $G {
            set s 0.0
            foreach j $g { set s [expr {$s + [lindex $masses $j]}] }
            if {!($s > 0)} { _fail VALUE $call "an item's atoms have no mass: -point centre" }
        }
    }
    set coords {}
    set boxes {}
    set done 0
    set total [llength $frames]
    foreach f $frames {
        $S frame $f
        set xs [$S get x]; set ys [$S get y]; set zs [$S get z]
        set box [molinfo $m get {a b c alpha beta gamma} frame $f]
        lappend boxes $box
        if {$by eq "atom"} {
            set fr {}
            foreach x $xs y $ys z $zs { lappend fr $x $y $z }
        } else {
            set cell ""
            if {$uw} { set cell [_cell $call $f $box] }
            set fr [_points $xs $ys $zs $G $masses $point $cell]
        }
        foreach v $fr {
            if {[catch {expr {abs($v) < 1e12}} ok] || !$ok} { _fail VALUE $call "frame $f: a coordinate is not a finite number" }
        }
        lappend coords $fr
        incr done
        if {$progress ne ""} { uplevel #0 [list {*}$progress $done $total] }
    }
    list $coords $boxes $labels $cols [llength $G]
}

# Each group's point at one frame: its atoms made whole around its first
# atom (each the nearest image of it in the cell, when there is one), then
# their centre or centre of mass.
proc ::vmdkit::diffusion::_points {xs ys zs G masses point cell} {
    set fr {}
    if {$cell ne ""} { lassign $cell a bx by cx cy cz }
    foreach g $G {
        set j0 [lindex $g 0]
        set x0 [lindex $xs $j0]; set y0 [lindex $ys $j0]; set z0 [lindex $zs $j0]
        set sx 0.0; set sy 0.0; set sz 0.0; set sw 0.0
        foreach j $g {
            set dx [expr {[lindex $xs $j] - $x0}]; set dy [expr {[lindex $ys $j] - $y0}]; set dz [expr {[lindex $zs $j] - $z0}]
            if {$cell ne ""} {
                if {$cz > 0} { set fc [expr {round($dz / $cz)}] } else { set fc 0 }
                set fb [expr {round(($dy - $fc * $cy) / $by)}]
                set fa [expr {round(($dx - $fb * $bx - $fc * $cx) / $a)}]
                set dx [expr {$dx - $fa * $a - $fb * $bx - $fc * $cx}]
                set dy [expr {$dy - $fb * $by - $fc * $cy}]
                set dz [expr {$dz - $fc * $cz}]
            }
            if {$point eq "mass"} { set w [lindex $masses $j] } else { set w 1.0 }
            set sx [expr {$sx + $w * $dx}]; set sy [expr {$sy + $w * $dy}]; set sz [expr {$sz + $w * $dz}]
            set sw [expr {$sw + $w}]
        }
        lappend fr [expr {$x0 + $sx / $sw}] [expr {$y0 + $sy / $sw}] [expr {$z0 + $sz / $sw}]
    }
    return $fr
}

#---------------------------------------------------------------------------
# Vectors and their angles
#---------------------------------------------------------------------------

proc ::vmdkit::diffusion::_axes {n} {
    dict get {z {0 1} x {1 2} y {2 0}} $n
}

proc ::vmdkit::diffusion::orientations {vectors args} {
    set call "vmdkit diffusion orientations"
    set o [::vmdkit::opts DIFFUSION $call {-normal z -labels {} -label_cols {} -frames {}} $args]
    set normal [dict get $o -normal]
    if {$normal ni {x y z}} { _fail USAGE $call "-normal is x, y or z, not \"$normal\"" }
    set n [_check_frames $call "the vectors" $vectors]
    set vectors [_numbers $call "the vectors" $vectors]
    set K [llength $vectors]
    lassign [_labels $call $n [dict get $o -labels] [dict get $o -label_cols]] labels cols
    set frames [dict get $o -frames]
    if {![llength $frames]} {
        for {set f 0} {$f < $K} {incr f} { lappend frames $f }
    } elseif {[catch {llength $frames} nf] || $nf != $K} {
        _fail VALUE $call "-frames names each of the $K frames"
    }
    _orient $vectors $n $normal $labels $cols $frames
}

# Each item's unit vectors and its angle about the normal, unwrapped by
# whole turns (each step the shortest way round); an item with a vector of
# no length at a frame has none (its series "").
proc ::vmdkit::diffusion::_orient {vectors n normal labels cols frames} {
    lassign [_axes $normal] ip iq
    set series [_items $vectors $n]
    set out {}
    set phis {}
    set missing 0
    set tau 6.283185307179586
    foreach s $series {
        lassign $s xs ys zs
        set UX {}; set UY {}; set UZ {}; set PH {}
        set ok 1
        set prev ""
        foreach x $xs y $ys z $zs {
            set r [expr {sqrt($x * $x + $y * $y + $z * $z)}]
            if {!($r > 1e-12)} { set ok 0; break }
            set u [list [expr {$x / $r}] [expr {$y / $r}] [expr {$z / $r}]]
            lappend UX [lindex $u 0]; lappend UY [lindex $u 1]; lappend UZ [lindex $u 2]
            set v [list $x $y $z]
            set a [expr {atan2([lindex $v $iq], [lindex $v $ip])}]
            if {$prev ne ""} {
                set d [expr {$a - $prev}]
                set d [expr {$d - $tau * round($d / $tau)}]
                set a [expr {$prev + $d}]
            }
            lappend PH $a
            set prev $a
        }
        if {!$ok} {
            incr missing
            lappend out ""
            lappend phis ""
        } else {
            lappend out [list $UX $UY $UZ]
            lappend phis $PH
        }
    }
    dict create kind vectors n $n frames $frames normal $normal missing $missing \
        label_cols $cols labels $labels series $out phi $phis
}

# The vectors from one atom to another of each pair, over frames.
proc ::vmdkit::diffusion::vectors {m pairs args} {
    set call "vmdkit diffusion vectors"
    set o [::vmdkit::opts DIFFUSION $call {-frames {} -normal z -labels {} -label_cols {} -progress ""} $args]
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    set normal [dict get $o -normal]
    if {$normal ni {x y z}} { _fail USAGE $call "-normal is x, y or z, not \"$normal\"" }
    if {[catch {llength $pairs} np] || $np == 0} { _fail VALUE $call "the pairs are a list of {a b}, atom indices" }
    set atoms {}
    foreach p $pairs {
        if {[catch {llength $p} k] || $k != 2} { _fail VALUE $call "a pair is two atom indices {a b}, not \"$p\"" }
        foreach a $p {
            if {[catch {::vmdkit::num::whole $a -min 0} d]} { _fail VALUE $call "an atom index is a whole number, not \"$a\"" }
            lappend atoms $d
        }
    }
    set natoms [molinfo $m get numatoms]
    foreach a $atoms {
        if {$a >= $natoms} { _fail VALUE $call "atom $a is not in molecule $m ($natoms atoms)" }
    }
    lassign [_labels $call $np [dict get $o -labels] [dict get $o -label_cols]] labels cols
    set frames [_vmd_frames $call $m [dict get $o -frames]]
    set progress [dict get $o -progress]
    set uniq [lsort -integer -unique $atoms]
    ::vmdkit::vmd::scope {
        set S [::vmdkit::vmd::sel $m [::vmdkit::vmd::index_text $uniq]]
        set vecs [_read_vectors $call $m $S $frames $uniq $atoms $progress]
    }
    _orient $vecs $np $normal $labels $cols $frames
}

proc ::vmdkit::diffusion::_read_vectors {call m S frames uniq atoms progress} {
    set pos [dict create]
    set k 0
    foreach a $uniq { dict set pos $a $k; incr k }
    set ia [lmap a $atoms { dict get $pos $a }]
    set out {}
    set done 0
    set total [llength $frames]
    foreach f $frames {
        $S frame $f
        set xs [$S get x]; set ys [$S get y]; set zs [$S get z]
        set cell [_cell $call $f [molinfo $m get {a b c alpha beta gamma} frame $f]]
        if {$cell ne ""} { lassign $cell a bx by cx cy cz }
        set fr {}
        foreach {i j} $ia {
            set dx [expr {[lindex $xs $j] - [lindex $xs $i]}]
            set dy [expr {[lindex $ys $j] - [lindex $ys $i]}]
            set dz [expr {[lindex $zs $j] - [lindex $zs $i]}]
            if {$cell ne ""} {
                if {$cz > 0} { set fc [expr {round($dz / $cz)}] } else { set fc 0 }
                set fb [expr {round(($dy - $fc * $cy) / $by)}]
                set fa [expr {round(($dx - $fb * $bx - $fc * $cx) / $a)}]
                set dx [expr {$dx - $fa * $a - $fb * $bx - $fc * $cx}]
                set dy [expr {$dy - $fb * $by - $fc * $cy}]
                set dz [expr {$dz - $fc * $cz}]
            }
            lappend fr $dx $dy $dz
        }
        lappend out $fr
        incr done
        if {$progress ne ""} { uplevel #0 [list {*}$progress $done $total] }
    }
    return $out
}

#---------------------------------------------------------------------------
# Lags and time origins
#---------------------------------------------------------------------------

proc ::vmdkit::diffusion::lags {K args} {
    set call "vmdkit diffusion lags"
    set o [::vmdkit::opts DIFFUSION $call {-maxlag 0.5 -spacing log} $args]
    if {[catch {::vmdkit::num::whole $K -min 2} K]} { _fail VALUE $call "the frames are a whole number, 2 or more" }
    set frac [_frac $call [dict get $o -maxlag]]
    set sp [dict get $o -spacing]
    if {$sp ni {log all}} { _fail USAGE $call "-spacing is log or all, not \"$sp\"" }
    _lags $K $frac $sp
}

proc ::vmdkit::diffusion::_frac {call v} {
    if {![::vmdkit::num::isnum $v] || $v <= 0 || $v > 1} {
        _fail USAGE $call "-maxlag is a share of the frames, more than 0 and at most 1, not \"$v\""
    }
    expr {double([::vmdkit::num::dec $v])}
}

# MembraneView's lags (frames): every lag up to 10, then each about 1.12
# times the last, up to the share frac of the frames; "all": every lag.
proc ::vmdkit::diffusion::_lags {K frac sp} {
    set kmax [expr {max(1, int(floor($frac * ($K - 1))))}]
    set out {}
    if {$sp eq "all"} {
        for {set l 1} {$l <= $kmax} {incr l} { lappend out $l }
        return $out
    }
    for {set l 1} {$l <= min(10, $kmax)} {incr l} { lappend out $l }
    set l 10.0
    while {1} {
        set l [expr {$l * 1.12}]
        set r [expr {int(round($l))}]
        if {$r > $kmax} break
        if {$r > [lindex $out end]} { lappend out $r }
    }
    if {[lindex $out end] != $kmax} { lappend out $kmax }
    return $out
}

# The lags asked (frames: whole numbers from 1 to K − 1, sorted), or
# MembraneView's.
proc ::vmdkit::diffusion::_lag_list {call K lags frac} {
    if {[catch {llength $lags}]} { _fail USAGE $call "-lags is a list of lags (frames)" }
    if {![llength $lags]} { return [_lags $K $frac log] }
    set out {}
    foreach l $lags {
        if {[catch {::vmdkit::num::whole $l -min 1} d] || $d > $K - 1} {
            _fail VALUE $call "a lag is a whole number of frames from 1 to [expr {$K - 1}], not \"$l\""
        }
        lappend out $d
    }
    lsort -integer -unique $out
}

proc ::vmdkit::diffusion::_origins_opt {call v} {
    if {[catch {::vmdkit::num::whole $v -min 0} d]} { _fail USAGE $call "-origins is a whole number (0: every time origin), not \"$v\"" }
    return $d
}

# The time origins of lag l in K frames: every one (maxo 0), or every
# step-th, step = max(1, (K − l) / maxo) (MembraneView's: at most about
# maxo of them).
proc ::vmdkit::diffusion::_origins {K l maxo} {
    set e [expr {$K - 1 - $l}]
    set step 1
    if {$maxo > 0} { set step [expr {max(1, ($K - $l) / $maxo)}] }
    list $e $step
}

proc ::vmdkit::diffusion::_dt {call v} {
    if {$v eq ""} { return "" }
    if {![::vmdkit::num::isnum $v] || $v <= 0} { _fail USAGE $call "-dt is the time between frames in ns, more than 0, not \"$v\"" }
    expr {double([::vmdkit::num::dec $v])}
}

#---------------------------------------------------------------------------
# Mean square displacement
#---------------------------------------------------------------------------

proc ::vmdkit::diffusion::_check_kind {call rec kinds} {
    if {[catch {dict get $rec kind} k] || $k ni $kinds} {
        _fail VALUE $call "the record is not one of [join $kinds {, }] (a dict this package made)"
    }
    return $k
}

proc ::vmdkit::diffusion::msd {rec args} {
    set call "vmdkit diffusion msd"
    set o [::vmdkit::opts DIFFUSION $call {-dims xyz -lags {} -maxlag 0.5 -origins 0 -drift none -groups {} -dt ""} $args]
    _check_kind $call $rec track
    set dims [dict get $o -dims]
    if {![regexp {^[xyz]{1,3}$} $dims] || [llength [lsort -unique [split $dims ""]]] != [string length $dims]} {
        _fail USAGE $call "-dims is the axes, each once (x, y, z, xy, xyz …), not \"$dims\""
    }
    set di [lmap c [lsort [split $dims ""]] { dict get {x 0 y 1 z 2} $c }]
    set n [dict get $rec n]
    set series [dict get $rec series]
    set K [llength [lindex $series 0 0]]
    if {$K < 2} { _fail VALUE $call "the mean square displacement needs 2 frames or more ($K)" }
    set frac [_frac $call [dict get $o -maxlag]]
    set L [_lag_list $call $K [dict get $o -lags] $frac]
    set maxo [_origins_opt $call [dict get $o -origins]]
    set dt [_dt $call [dict get $o -dt]]
    set drift [dict get $o -drift]
    if {$drift ni {none all groups}} { _fail USAGE $call "-drift is none, all or groups, not \"$drift\"" }
    set groups [dict get $o -groups]
    if {$drift eq "groups"} {
        if {[catch {llength $groups} ng] || $ng != $n} { _fail VALUE $call "-groups gives a group for each of the $n items (\"\" for none: the drift of them all)" }
    } elseif {[llength $groups]} {
        _fail USAGE $call "-groups is for -drift groups"
    }
    if {$drift ne "none"} { set series [_undrift $series $di $drift $groups $K] }
    set M {}
    foreach s $series { lappend M [_msd_item $s $di $L $K $maxo] }
    lassign [_mean_se $M [llength $L]] msd se
    set time $L
    set unit frames
    if {$dt ne ""} { set time [lmap l $L { expr {$l * $dt} }]; set unit ns }
    dict create kind msd dims [join [lmap i $di { lindex {x y z} $i }] ""] ndim [llength $di] \
        n $n frames $K lags $L time $time time_unit $unit dt $dt msd $msd se $se items $M \
        label_cols [dict get $rec label_cols] labels [dict get $rec labels] \
        options [dict create -origins $maxo -drift $drift -maxlag $frac]
}

# The series with each frame's mean of its group taken away (all: the
# mean of every item; groups: of the items of its group, "" the mean of
# every item), along the axes used.
proc ::vmdkit::diffusion::_undrift {series di drift groups K} {
    if {$drift eq "all"} { set groups [lrepeat [llength $series] ""] }
    set zero [lrepeat $K 0.0]
    set keys [lsort -unique [concat [list ""] $groups]]
    foreach g $keys { foreach d $di { set S($g,$d) $zero }; set C($g) 0 }
    foreach s $series g $groups {
        foreach d $di {
            set S($g,$d) [lmap a $S($g,$d) b [lindex $s $d] { expr {$a + $b}}]
            if {$g ne ""} { set S(,$d) [lmap a $S(,$d) b [lindex $s $d] { expr {$a + $b}}] }
        }
        incr C($g)
        if {$g ne ""} { incr C() }
    }
    foreach g $keys {
        if {!$C($g)} continue
        foreach d $di { set Mn($g,$d) [lmap a $S($g,$d) { expr {$a / $C($g)}}] }
    }
    set out {}
    foreach s $series g $groups {
        foreach d $di {
            lset s $d [lmap a [lindex $s $d] b $Mn($g,$d) { expr {$a - $b}}]
        }
        lappend out $s
    }
    return $out
}

# One item's MSD at each lag: the mean over the time origins of the
# squared displacement along the axes used.
proc ::vmdkit::diffusion::_msd_item {s di L K maxo} {
    set row {}
    foreach l $L {
        lassign [_origins $K $l $maxo] e step
        set sum 0.0
        set no 0
        foreach d $di {
            set x [lindex $s $d]
            if {$step == 1} {
                set o [lrange $x 0 $e]; set p [lrange $x $l end]
            } else {
                set o {}; set p {}
                for {set a 0} {$a <= $e} {incr a $step} { lappend o [lindex $x $a]; lappend p [lindex $x [expr {$a + $l}]] }
            }
            foreach a $o b $p { set sum [expr {$sum + ($b - $a) * ($b - $a)}] }
            set no [llength $o]
        }
        lappend row [expr {$sum / $no}]
    }
    return $row
}

# The mean over the rows of each column, and its standard error (sd over
# n − 1, over √n; "" for one row). Rows "" are left out.
proc ::vmdkit::diffusion::_mean_se {M nc} {
    set rows [lmap r $M { if {$r eq ""} continue; set r }]
    set n [llength $rows]
    set mean {}; set se {}
    for {set j 0} {$j < $nc} {incr j} {
        set s 0.0
        foreach r $rows { set s [expr {$s + [lindex $r $j]}] }
        if {$n == 0} { lappend mean ""; lappend se ""; continue }
        set m [expr {$s / $n}]
        lappend mean $m
        if {$n < 2} { lappend se ""; continue }
        set q 0.0
        foreach r $rows { set q [expr {$q + ([lindex $r $j] - $m) ** 2}] }
        lappend se [expr {sqrt($q / ($n - 1)) / sqrt($n)}]
    }
    list $mean $se
}

#---------------------------------------------------------------------------
# Rotation
#---------------------------------------------------------------------------

proc ::vmdkit::diffusion::rotation {rec args} {
    set call "vmdkit diffusion rotation"
    set o [::vmdkit::opts DIFFUSION $call {-lags {} -maxlag 0.5 -origins 0 -dt ""} $args]
    _check_kind $call $rec vectors
    set n [dict get $rec n]
    set K [llength [dict get $rec frames]]
    if {$K < 2} { _fail VALUE $call "the rotation needs 2 frames or more ($K)" }
    if {[dict get $rec missing] == $n} { _fail VALUE $call "no item has a vector at every frame" }
    set frac [_frac $call [dict get $o -maxlag]]
    set L [_lag_list $call $K [dict get $o -lags] $frac]
    set maxo [_origins_opt $call [dict get $o -origins]]
    set dt [_dt $call [dict get $o -dt]]
    foreach k {c1 c2 amsd p2} { set M($k) {} }
    foreach s [dict get $rec series] ph [dict get $rec phi] {
        if {$s eq ""} {
            foreach k {c1 c2 amsd p2} { lappend M($k) "" }
            continue
        }
        set r [_rot_item $s $ph $L $K $maxo]
        foreach k {c1 c2 amsd p2} v $r { lappend M($k) $v }
    }
    set out [dict create kind rotation n [expr {$n - [dict get $rec missing]}] frames $K lags $L dt $dt]
    set time $L
    set unit frames
    if {$dt ne ""} { set time [lmap l $L { expr {$l * $dt} }]; set unit ns }
    dict set out time $time
    dict set out time_unit $unit
    foreach k {c1 c2 amsd p2} {
        lassign [_mean_se $M($k) [llength $L]] mean se
        dict set out $k $mean
        dict set out ${k}_se $se
    }
    dict set out items [lmap a $M(c1) b $M(c2) c $M(amsd) d $M(p2) {
        if {$a eq ""} { list } else { list $a $b $c $d }
    }]
    dict set out label_cols [dict get $rec label_cols]
    dict set out labels [dict get $rec labels]
    dict set out options [dict create -origins $maxo -maxlag $frac]
    # (since 1.6.0) each item's ⟨P2(cos θ)⟩ over the frames, θ its vector's
    # angle to the normal, and their mean over the items
    lassign [_p2_normal $rec] pn items
    dict set out p2_normal $pn
    dict set out p2_normal_items $items
    return $out
}

# Each item's ⟨P2(cos θ)⟩ = ⟨(3 cos² θ − 1) / 2⟩ over its frames, θ the
# angle of its unit vector to the normal ("" for an item without its
# vector), and their mean over the items: {mean items}.
proc ::vmdkit::diffusion::_p2_normal {rec} {
    set c [lsearch -exact {x y z} [dict get $rec normal]]
    set items {}
    set s 0.0; set n 0
    foreach it [dict get $rec series] {
        if {$it eq ""} { lappend items ""; continue }
        set u [lindex $it $c]
        set t 0.0
        foreach v $u { set t [expr {$t + 1.5 * $v * $v - 0.5}] }
        set p [expr {$t / [llength $u]}]
        lappend items $p
        set s [expr {$s + $p}]; incr n
    }
    set mean ""
    if {$n} { set mean [expr {$s / $n}] }
    list $mean $items
}

# One item's C1, C2, angular MSD and P2 at each lag.
proc ::vmdkit::diffusion::_rot_item {s ph L K maxo} {
    lassign $s ux uy uz
    set r1 {}; set r2 {}; set ra {}; set rp {}
    foreach l $L {
        lassign [_origins $K $l $maxo] e step
        # (since 1.6.0: the pairs of frames as two lists each, as _msd_item
        # takes them; the same sums in the same order)
        if {$step == 1} {
            set pa [lrange $ph 0 $e]; set pb [lrange $ph $l end]
            set xa [lrange $ux 0 $e]; set xb [lrange $ux $l end]
            set ya [lrange $uy 0 $e]; set yb [lrange $uy $l end]
            set za [lrange $uz 0 $e]; set zb [lrange $uz $l end]
        } else {
            foreach v {pa pb xa xb ya yb za zb} { set $v {} }
            for {set a 0} {$a <= $e} {incr a $step} {
                set b [expr {$a + $l}]
                lappend pa [lindex $ph $a]; lappend pb [lindex $ph $b]
                lappend xa [lindex $ux $a]; lappend xb [lindex $ux $b]
                lappend ya [lindex $uy $a]; lappend yb [lindex $uy $b]
                lappend za [lindex $uz $a]; lappend zb [lindex $uz $b]
            }
        }
        set c1 0.0; set c2 0.0; set am 0.0; set p2 0.0
        foreach p $pa q0 $pb x1 $xa x2 $xb y1 $ya y2 $yb z1 $za z2 $zb {
            set d [expr {$q0 - $p}]
            set c1 [expr {$c1 + cos($d)}]
            set c2 [expr {$c2 + cos(2.0 * $d)}]
            set am [expr {$am + $d * $d}]
            set q [expr {$x1 * $x2 + $y1 * $y2 + $z1 * $z2}]
            set p2 [expr {$p2 + 1.5 * $q * $q - 0.5}]
        }
        set no [llength $pa]
        lappend r1 [expr {$c1 / $no}]; lappend r2 [expr {$c2 / $no}]
        lappend ra [expr {$am / $no}]; lappend rp [expr {$p2 / $no}]
    }
    list $r1 $r2 $ra $rp
}

#---------------------------------------------------------------------------
# Fits
#---------------------------------------------------------------------------

# The least-squares line through points: {slope intercept r2 slope_se};
# "" for each when there are fewer than two points or the x are all alike;
# r2 and slope_se "" when they cannot be had (r2 for y all alike,
# slope_se for two points).
proc ::vmdkit::diffusion::_linfit {xs ys} {
    set n [llength $xs]
    if {$n < 2} { return {{} {} {} {}} }
    set sx 0.0; set sy 0.0
    foreach x $xs y $ys { set sx [expr {$sx + $x}]; set sy [expr {$sy + $y}] }
    set mx [expr {$sx / $n}]; set my [expr {$sy / $n}]
    set sxx 0.0; set sxy 0.0; set syy 0.0
    foreach x $xs y $ys {
        set sxx [expr {$sxx + ($x - $mx) ** 2}]
        set sxy [expr {$sxy + ($x - $mx) * ($y - $my)}]
        set syy [expr {$syy + ($y - $my) ** 2}]
    }
    if {!($sxx > 1e-300)} { return {{} {} {} {}} }
    set b [expr {$sxy / $sxx}]
    set a [expr {$my - $b * $mx}]
    set ss 0.0
    foreach x $xs y $ys { set ss [expr {$ss + ($y - $a - $b * $x) ** 2}] }
    set r2 ""
    if {$syy > 0} { set r2 [expr {1.0 - $ss / $syy}] }
    set se ""
    if {$n > 2} { set se [expr {sqrt($ss / ($n - 2) / $sxx)}] }
    list $b $a $r2 $se
}

proc ::vmdkit::diffusion::fit {rec args} {
    set call "vmdkit diffusion fit"
    set o [::vmdkit::opts DIFFUSION $call {-range {0.1 0.5}} $args]
    set kind [_check_kind $call $rec {msd rotation}]
    set range [dict get $o -range]
    if {[catch {llength $range} nr] || $nr != 2} { _fail USAGE $call "-range is two shares of the longest lag {from to}, not \"$range\"" }
    lassign $range f0 f1
    foreach v [list $f0 $f1] {
        if {![::vmdkit::num::isnum $v] || $v < 0 || $v > 1} { _fail USAGE $call "-range is two shares of the longest lag, from 0 to 1, not \"$range\"" }
    }
    set f0 [expr {double([::vmdkit::num::dec $f0])}]; set f1 [expr {double([::vmdkit::num::dec $f1])}]
    if {$f1 < $f0} { _fail USAGE $call "-range goes from a share to a larger one, not \"$range\"" }
    set taus [dict get $rec time]
    set tmax [lindex $taus end]
    set t0 [expr {$f0 * $tmax}]; set t1 [expr {$f1 * $tmax}]
    set idx {}
    set q 0
    foreach t $taus {
        if {$t >= $t0 - 1e-9 * $tmax && $t <= $t1 + 1e-9 * $tmax} { lappend idx $q }
        incr q
    }
    if {[llength $idx] < 2 && [llength $taus] >= 2} { set idx {0 1} }
    if {$kind eq "msd"} { return [_fit_msd $rec $idx $t0 $t1] }
    _fit_rotation $rec $idx $t0 $t1
}

proc ::vmdkit::diffusion::_pick {list idx} { lmap q $idx { lindex $list $q } }

proc ::vmdkit::diffusion::_sd_se {vals} {
    set v [lmap x $vals { if {$x eq ""} continue; set x }]
    set n [llength $v]
    if {$n < 2} { return "" }
    set s 0.0
    foreach x $v { set s [expr {$s + $x}] }
    set m [expr {$s / $n}]
    set q 0.0
    foreach x $v { set q [expr {$q + ($x - $m) ** 2}] }
    expr {sqrt($q / ($n - 1)) / sqrt($n)}
}

proc ::vmdkit::diffusion::_fit_msd {rec idx t0 t1} {
    variable um2s
    set taus [dict get $rec time]
    set fx [_pick $taus $idx]
    set fy [_pick [dict get $rec msd] $idx]
    set nd [dict get $rec ndim]
    if {[dict get $rec dt] ne ""} {
        set conv [expr {$um2s / (2.0 * $nd)}]
        set unit "µm²/s"
    } else {
        set conv [expr {1.0 / (2.0 * $nd)}]
        set unit "Å²/frame"
    }
    lassign [_linfit $fx $fy] b a r2 bse
    set D ""; set Dfse ""; set per {}
    if {$b ne ""} {
        set D [expr {$b * $conv}]
        if {$bse ne ""} { set Dfse [expr {$bse * $conv}] }
        foreach row [dict get $rec items] {
            set bi [lindex [_linfit $fx [_pick $row $idx]] 0]
            if {$bi eq ""} { lappend per "" } else { lappend per [expr {$bi * $conv}] }
        }
    } else {
        set per [lrepeat [dict get $rec n] ""]
    }
    # the exponent: the slope of log MSD against log time over the range
    set lx {}; set ly {}
    foreach t $fx m $fy { if {$t > 0 && $m > 0} { lappend lx [expr {log($t)}]; lappend ly [expr {log($m)}] } }
    set alpha [lindex [_linfit $lx $ly] 0]
    dict create kind fit of msd D $D D_se [_sd_se $per] D_fit_se $Dfse alpha $alpha \
        slope $b intercept $a r2 $r2 range [list $t0 $t1] points [llength $fx] unit $unit \
        items $per label_cols [dict get $rec label_cols] labels [dict get $rec labels]
}

proc ::vmdkit::diffusion::_fit_rotation {rec idx t0 t1} {
    set taus [dict get $rec time]
    set fx [_pick $taus $idx]
    if {[dict get $rec dt] ne ""} { set unit "rad²/ns" } else { set unit "rad²/frame" }
    # from the angular MSD: <Δφ²> = 2 D_rot t
    lassign [_linfit $fx [_pick [dict get $rec amsd] $idx]] b a r2 bse
    set Da ""; set Dase ""
    if {$b ne ""} { set Da [expr {$b / 2.0}] }
    if {$bse ne ""} { set Dase [expr {$bse / 2.0}] }
    set per {}
    foreach it [dict get $rec items] {
        if {$it eq "" || $b eq ""} { lappend per ""; continue }
        set bi [lindex [_linfit $fx [_pick [lindex $it 2] $idx]] 0]
        if {$bi eq ""} { lappend per "" } else { lappend per [expr {$bi / 2.0}] }
    }
    # from the decay of C1 and C2: ln C = −n² D_rot t, over the early decay
    # (C > 0.2), from the start to the end of the range
    foreach k {c1 c2} n2 {1.0 4.0} {
        set lx {}; set ly {}
        foreach t $taus v [dict get $rec $k] {
            if {$v ne "" && $v > 0.2 && $t <= $t1 + 1e-9 * max(1.0, $t1)} { lappend lx $t; lappend ly [expr {log($v)}] }
        }
        set bb [lindex [_linfit $lx $ly] 0]
        if {$bb eq ""} { set D($k) "" } else { set D($k) [expr {-$bb / $n2}] }
    }
    # P2: the plateau (the mean of the last third) and the time it takes to
    # come 1/e of the way down to it
    set vals [dict get $rec p2]
    set tail [lrange $vals [expr {2 * [llength $vals] / 3}] end]
    set s 0.0
    foreach v $tail { set s [expr {$s + $v}] }
    set plat [expr {$s / [llength $tail]}]
    set target [expr {$plat + (1.0 - $plat) / exp(1.0)}]
    set tau_e ""
    foreach t $taus v $vals { if {$v <= $target} { set tau_e $t; break } }
    set out [dict create kind fit of rotation Drot $Da Drot_se [_sd_se $per] Drot_fit_se $Dase \
        Drot_c1 $D(c1) Drot_c2 $D(c2) p2_plateau $plat p2_tau $tau_e \
        range [list $t0 $t1] points [llength $fx] unit $unit \
        items $per label_cols [dict get $rec label_cols] labels [dict get $rec labels]]
    # (since 1.6.0) the plateau P2 comes to when each item turns freely
    # about the normal: the mean over the items of ⟨P2(cos θ)⟩², θ the
    # vector's angle to the normal (Lipari and Szabo's S²); "" from a
    # rotation record made before 1.6.0
    set s2 ""
    if {[dict exists $rec p2_normal_items]} {
        set s 0.0; set n 0
        foreach p [dict get $rec p2_normal_items] {
            if {$p eq ""} continue
            set s [expr {$s + $p * $p}]; incr n
        }
        if {$n} { set s2 [expr {$s / $n}] }
    }
    dict set out p2_plateau_normal $s2
    return $out
}

#---------------------------------------------------------------------------
# Tables
#---------------------------------------------------------------------------

proc ::vmdkit::diffusion::table {rec what} {
    set call "vmdkit diffusion table"
    set kind [_check_kind $call $rec {msd rotation fit}]
    if {$what ni {msd rotation items}} { _fail USAGE $call "there is no table \"$what\"; the tables are msd, rotation, items" }
    switch -- $what {
        msd {
            if {$kind ne "msd"} { _fail VALUE $call "the msd table is made from msd's record" }
            set rows [lmap l [dict get $rec lags] t [dict get $rec time] m [dict get $rec msd] s [dict get $rec se] {
                list $l $t $m $s
            }]
            return [::vmdkit::table::from_rows {lag time msd se} $rows]
        }
        rotation {
            if {$kind ne "rotation"} { _fail VALUE $call "the rotation table is made from rotation's record" }
            set rows [lmap l [dict get $rec lags] t [dict get $rec time] \
                    a [dict get $rec c1] as [dict get $rec c1_se] b [dict get $rec c2] bs [dict get $rec c2_se] \
                    c [dict get $rec amsd] cs [dict get $rec amsd_se] d [dict get $rec p2] ds [dict get $rec p2_se] {
                list $l $t $a $as $b $bs $c $cs $d $ds
            }]
            return [::vmdkit::table::from_rows {lag time c1 c1_se c2 c2_se amsd amsd_se p2 p2_se} $rows]
        }
        items {
            if {$kind ne "fit"} { _fail VALUE $call "the items table is made from fit's result" }
            set col D
            if {[dict get $rec of] eq "rotation"} { set col Drot }
            set rows [lmap l [dict get $rec labels] v [dict get $rec items] { list {*}$l $v }]
            return [::vmdkit::table::from_rows [concat [dict get $rec label_cols] [list $col]] $rows]
        }
    }
}

#---------------------------------------------------------------------------
# A window on the frames (since 1.5.0)
#---------------------------------------------------------------------------

# A track or vectors record of the frames from first to last only (the
# frames' numbers, both included): each item's series (and angles) cut to
# them, MembraneView's analysis window (its port's _cut_items); far stays
# the whole record's count.
proc ::vmdkit::diffusion::window {rec first last} {
    set call "vmdkit diffusion window"
    _check_kind $call $rec {track vectors}
    if {![regexp {^[0-9]+$} $first] || ![regexp {^[0-9]+$} $last] || [scan $first %d a] != 1 || [scan $last %d b] != 1 || $a > $b} {
        _fail USAGE $call "the window is two frames, first and last, the first not after the last, not \"$first $last\""
    }
    set keep {}
    set k 0
    foreach f [dict get $rec frames] {
        if {![::vmdkit::num::isnum $f]} { _fail VALUE $call "the record's frames are not numbers (\"$f\")" }
        if {$f >= $a && $f <= $b} { lappend keep $k }
        incr k
    }
    if {![llength $keep]} { _fail VALUE $call "no frame of the record is within $a to $b" }
    set fr [dict get $rec frames]
    dict set rec frames [lmap k $keep {lindex $fr $k}]
    dict set rec series [lmap s [dict get $rec series] {
        if {![llength $s]} { list } else { lmap c $s { lmap k $keep {lindex $c $k} } }
    }]
    if {[dict exists $rec phi]} {
        dict set rec phi [lmap p [dict get $rec phi] { if {![llength $p]} { list } else { lmap k $keep {lindex $p $k} } }]
    }
    return $rec
}

package provide vmdkit::diffusion 1.9.0
