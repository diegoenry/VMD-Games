# racetrack::road — the stage and the car drawn in VMD.
#
# Two molecules of RaceTrack's own (VMDKit's register, host RaceTrack): the
# road ("RaceTrack road <label>") and the car ("RaceTrack car"). The road is
# drawn once, as overlays by part: surface, ramps, lanes, kerbs, ends,
# ground, markers, one gate<k> a gate and one flex<k> a flexible stretch.
# A tick redraws only the flex<k> overlays (their sway) and a gate whose
# state changed. The car is drawn once in its own frame (FoldPark's cars,
# in m) and placed by its molecule's view (seat), never redrawn.
#
# The road is seen in the source molecule's view, so that it lies under the
# protein as the user turns it; the car in the road's view.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require racetrack::fp::vec 0.1
package require racetrack::fp::carts 0.1
package require racetrack::stage 0.1
package require racetrack::features 0.1

namespace eval ::racetrack::road {
    variable HOST RaceTrack
    variable HALF 3.3
    variable KERB 0.5
    variable LANE_D 1.1
    variable GATE_HALF 1.3
    variable GATE_H 3.0
    variable GROUND_PAD 60.0
    # m: the flexible stretches redrawn swaying, behind and ahead of the car
    # (the chase camera sees about 550 m ahead; the far ones barely move)
    variable NEAR_BEHIND 40.0
    variable NEAR_AHEAD 400.0
    variable GATE_COLORS {open white through green missed red}
    # (FoldPark's scene.tcl FINISH_MATERIAL)
    variable FINISH_MATERIAL {paint Glossy accent Glossy metal Steel graphite HardPlastic rubber Diffuse
        headlamp Opaque taillamp Opaque}
    # what was drawn: {stage placement f stretches color gates} and the car's name
    variable Drawn ""
    variable CarName ""
}

proc ::racetrack::road::F3 {v} { lmap x $v { format %.3f $x } }
proc ::racetrack::road::F4 {v} { lmap x $v { format %.4f $x } }

# The molecule RaceTrack owns under key, made empty when there is none (the
# user's top molecule and every view put back), named name. (Port of
# FoldPark's lib/scene.tcl Molecule.)
proc ::racetrack::road::Molecule {key name} {
    variable HOST
    set t [vmdkit vmd owned $key -host $HOST]
    if {$t eq ""} {
        set top [molinfo top]
        set kept [vmdkit vmd views [molinfo list]]
        set t [mol new]
        if {$top >= 0} { mol top $top }
        vmdkit vmd set_views $kept
        vmdkit vmd own $key $t -host $HOST
    }
    if {[lindex [molinfo $t get name] 0] ne $name} { mol rename $t $name }
    return $t
}

# The road's molecule, "" when there is none.
proc ::racetrack::road::road_mol {} {
    variable HOST
    vmdkit vmd owned racetrack/road -host $HOST
}

# The car's molecule, "" when there is none.
proc ::racetrack::road::car_molecule {} {
    variable HOST
    vmdkit vmd owned racetrack/car -host $HOST
}

# Molecule t seen as molecule src is (FoldPark's SameView).
proc ::racetrack::road::SameView {t src} {
    if {$src eq "" || $src ni [molinfo list] || $t ni [molinfo list]} return
    vmdkit vmd set_views [dict create $t [dict get [vmdkit vmd views [list $src]] $src]]
}

# The road seen in molecule m's view (the source's).
proc ::racetrack::road::follow {m} {
    set r [road_mol]
    if {$r ne ""} { SameView $r $m }
}

# --- the road's geometry ------------------------------------------------------------------------

# The point (Å) of sample i at d m across (+ right), dh m above the road;
# heights a dict sample → offset (the sway).
proc ::racetrack::road::P {st pl i d dh {sway {}}} {
    set x [lindex [dict get $st xs] $i]
    set y [lindex [dict get $st ys] $i]
    set th [lindex [dict get $st ths] $i]
    set h [expr {[lindex [dict get $st hs] $i] + $dh}]
    if {[dict exists $sway $i]} { set h [expr {$h + [dict get $sway $i]}] }
    F3 [::racetrack::stage::to_world $pl [list [expr {$x + $d * sin($th)}] [expr {$y - $d * cos($th)}] $h]]
}

# A quad as two triangles with an upward normal.
proc ::racetrack::road::Quad {a b c d up} {
    list [list trinorm $a $b $c $up $up $up] [list trinorm $a $c $d $up $up $up]
}

# The colour of a sample's segment: its residue's secondary structure in
# VMD's Structure colours, or its flexibility on VMD's colour scale; grey
# off the residues.
proc ::racetrack::road::SegColor {st i mode f residues} {
    set r [lindex [dict get $st res] $i]
    if {$r < 0} { return gray }
    if {$mode eq "flex"} {
        return [expr {33 + int(round(max(0.0, min(1.0, [lindex $f $r])) * 1023))}]
    }
    switch -- [dict get [lindex $residues $r] ss] {
        HELIX { return [color Structure "Alpha Helix"] }
        SHEET { return [color Structure Extended_Beta] }
        default { return [color Structure Coil] }
    }
}

# Surface items over samples idx (each to the next), coloured, swayed.
proc ::racetrack::road::SurfaceItems {st pl idx mode f residues {sway {}}} {
    variable HALF
    set up [F4 [lindex $pl 3]]
    set items [list {material Opaque}]
    set last ""
    foreach i $idx {
        set j [expr {$i + 1}]
        set c [SegColor $st $i $mode $f $residues]
        if {$c ne $last} { lappend items [list color $c]; set last $c }
        lappend items {*}[Quad [P $st $pl $i -$HALF 0 $sway] [P $st $pl $i $HALF 0 $sway] \
            [P $st $pl $j $HALF 0 $sway] [P $st $pl $j -$HALF 0 $sway] $up]
    }
    return $items
}

# The samples of each part: surface (fixed), ramps, and each flexible
# stretch's; a segment i belongs where sample i is, breaks belong nowhere.
proc ::racetrack::road::Parts {st stretches} {
    set flexof [dict create]
    set k 0
    foreach s $stretches {
        lassign $s a b
        for {set r $a} {$r <= $b} {incr r} { dict set flexof $r $k }
        incr k
    }
    set surface {}; set ramps {}
    set flex [dict create]
    set kinds [dict get $st kind]
    set res [dict get $st res]
    set last [expr {[llength $kinds] - 1}]
    for {set i 0} {$i < $last} {incr i} {
        set kd [lindex $kinds $i]
        if {$kd eq "break" || [lindex $kinds $i+1] eq "break"} continue
        set r [lindex $res $i]
        if {$r >= 0 && [dict exists $flexof $r]} {
            dict lappend flex [dict get $flexof $r] $i
        } elseif {$kd eq "ramp"} {
            lappend ramps $i
        } else {
            lappend surface $i
        }
    }
    list $surface $ramps $flex
}

# --- drawing ------------------------------------------------------------------------------------

# The stage drawn in the road's molecule (made or reused), named for label,
# seen in molecule src's view. opts: color ss|flex, f, stretches,
# residues, gates. Returns the molecule.
proc ::racetrack::road::paint {st pl label src opts} {
    variable HOST
    variable Drawn
    set r [Molecule racetrack/road "RaceTrack road $label"]
    vmdkit vmd erase -mol $r -host $HOST
    set mode [dict get $opts color]
    set f [dict get $opts f]
    set residues [dict get $opts residues]
    set stretches [dict get $opts stretches]
    lassign [Parts $st $stretches] surface ramps flex
    vmdkit vmd overlay $r surface [SurfaceItems $st $pl $surface $mode $f $residues] -host $HOST
    vmdkit vmd overlay $r ramps [RampItems $st $pl $ramps] -host $HOST
    vmdkit vmd overlay $r lanes [LaneItems $st $pl [concat $surface]] -host $HOST
    vmdkit vmd overlay $r kerbs [KerbItems $st $pl [concat $surface $ramps]] -host $HOST
    vmdkit vmd overlay $r ends [EndItems $st $pl] -host $HOST
    vmdkit vmd overlay $r ground [GroundItems $st $pl] -host $HOST
    vmdkit vmd overlay $r markers [MarkerItems $st $pl $residues] -host $HOST
    set k 0
    foreach g [dict get $opts gates] {
        vmdkit vmd overlay $r gate$k [GateItems $st $pl $g] -host $HOST
        incr k
    }
    # the flexible stretches: at rest in a molecule of their own, those near
    # the car swaying in another (redraw_flex)
    set bases [dict create]
    set ranges [dict create]
    dict for {k idx} $flex {
        dict set bases $k [FlexBase $st $pl $idx $mode $f $residues]
        dict set ranges $k [list [tcl::mathfunc::min {*}$idx] [expr {[tcl::mathfunc::max {*}$idx] + 1}]]
    }
    set rest ""; set live ""
    if {[dict size $flex]} {
        set rest [Molecule racetrack/flex "RaceTrack flex $label"]
        set live [Molecule racetrack/sway "RaceTrack sway $label"]
        foreach m [list $rest $live] { vmdkit vmd erase -mol $m -host $HOST }
    } else {
        foreach key {racetrack/flex racetrack/sway} {
            set m [vmdkit vmd owned $key -host $HOST]
            if {$m ne ""} { vmdkit vmd erase -mol $m -host $HOST }
        }
    }
    set Drawn [dict create stage $st placement $pl mode $mode f $f residues $residues flex $flex bases $bases \
        ranges $ranges mol $r rest $rest live $live near {}]
    if {$rest ne ""} {
        vmdkit vmd overlay $rest flex [RestItems [dict keys $flex]] -host $HOST
        SameView $rest $src
        SameView $live $src
    }
    SameView $r $src
    return $r
}

# The flexible stretches drawn again with this sway (a dict sample → m).
# The flexible stretches near the car at s (m) drawn swaying (sway: a dict
# sample → m), the others at rest; with no s, every stretch swaying.
proc ::racetrack::road::redraw_flex {sway {s ""}} {
    variable HOST
    variable Drawn
    if {$Drawn eq ""} return
    set r [dict get $Drawn mol]
    if {$r ni [molinfo list]} return
    set pl [dict get $Drawn placement]
    set rest [dict get $Drawn rest]
    set live [dict get $Drawn live]
    if {$rest eq "" || $rest ni [molinfo list] || $live ni [molinfo list]} return
    set ks [dict keys [dict get $Drawn bases]]
    if {$s ne ""} { set ks [near $s] }
    if {$ks ne [dict get $Drawn near]} {
        # (the stretches near the car changed: the others drawn at rest again)
        dict set Drawn near $ks
        vmdkit vmd overlay $rest flex [RestItems [lmap k [dict keys [dict get $Drawn bases]] { if {$k in $ks} continue; set k }]] -host $HOST
    }
    set items [list {material Opaque}]
    foreach k $ks { lappend items {*}[lrange [FlexItems [dict get $Drawn bases $k] $pl $sway] 1 end] }
    vmdkit vmd overlay $live sway $items -host $HOST
    return ""
}

# The flexible stretches near s (m): those from NEAR_BEHIND m behind to
# NEAR_AHEAD m ahead, the ones the camera sees sway.
proc ::racetrack::road::near {s} {
    variable Drawn
    variable NEAR_BEHIND
    variable NEAR_AHEAD
    if {$Drawn eq ""} { return {} }
    set lo [expr {$s - $NEAR_BEHIND}]
    set hi [expr {$s + $NEAR_AHEAD}]
    set out {}
    dict for {k range} [dict get $Drawn ranges] {
        lassign $range a b
        if {$b >= $lo && $a <= $hi} { lappend out $k }
    }
    return $out
}

# Stretches ks drawn at rest.
proc ::racetrack::road::RestItems {ks} {
    variable Drawn
    set pl [dict get $Drawn placement]
    set items [list {material Opaque}]
    foreach k $ks { lappend items {*}[lrange [FlexItems [dict get $Drawn bases $k] $pl {}] 1 end] }
    return $items
}

# A flexible stretch's segments idx, kept to be drawn each tick: the
# samples' edges at rest (Å) and the segments' colours. {samples {i …}
# left {xyz …} right {xyz …} segs {{a b colour} …}}, a and b positions in
# samples.
proc ::racetrack::road::FlexBase {st pl idx mode f residues} {
    variable HALF
    set samples [lsort -integer -unique [concat $idx [lmap i $idx {expr {$i + 1}}]]]
    set at [dict create]
    set n 0
    set left {}; set right {}
    foreach i $samples {
        dict set at $i $n
        lappend left [P $st $pl $i -$HALF 0]
        lappend right [P $st $pl $i $HALF 0]
        incr n
    }
    set segs [lmap i $idx {
        list [dict get $at $i] [dict get $at [expr {$i + 1}]] [SegColor $st $i $mode $f $residues]
    }]
    dict create samples $samples left $left right $right segs $segs
}

# A flexible stretch drawn swaying: each sample's edges raised by its sway
# (m, along the stage's up). (The edges are kept: SurfaceItems would place
# every corner again, 4 a segment.)
proc ::racetrack::road::FlexItems {base pl sway} {
    set S $::racetrack::stage::SCALE
    lassign [lindex $pl 3] zx zy zz
    set up [F4 [lindex $pl 3]]
    set L {}; set R {}
    foreach i [dict get $base samples] l [dict get $base left] r [dict get $base right] {
        if {[dict exists $sway $i]} {
            set o [expr {[dict get $sway $i] / $S}]
            lassign $l x y z
            set l [list [format %.3f [expr {$x + $zx * $o}]] [format %.3f [expr {$y + $zy * $o}]] [format %.3f [expr {$z + $zz * $o}]]]
            lassign $r x y z
            set r [list [format %.3f [expr {$x + $zx * $o}]] [format %.3f [expr {$y + $zy * $o}]] [format %.3f [expr {$z + $zz * $o}]]]
        }
        lappend L $l
        lappend R $r
    }
    set items [list {material Opaque}]
    set last ""
    foreach seg [dict get $base segs] {
        lassign $seg a b c
        if {$c ne $last} { lappend items [list color $c]; set last $c }
        lappend items {*}[Quad [lindex $L $a] [lindex $R $a] [lindex $R $b] [lindex $L $b] $up]
    }
    return $items
}

# Gate k drawn again in its state.
proc ::racetrack::road::gate {k g} {
    variable HOST
    variable Drawn
    if {$Drawn eq ""} return
    set r [dict get $Drawn mol]
    if {$r ni [molinfo list]} return
    vmdkit vmd overlay $r gate$k [GateItems [dict get $Drawn stage] [dict get $Drawn placement] $g] -host $HOST
    return ""
}

proc ::racetrack::road::RampItems {st pl idx} {
    variable HALF
    set up [F4 [lindex $pl 3]]
    set items [list {material Opaque} {color orange}]
    foreach i $idx {
        set j [expr {$i + 1}]
        lappend items {*}[Quad [P $st $pl $i -$HALF 0] [P $st $pl $i $HALF 0] [P $st $pl $j $HALF 0] [P $st $pl $j -$HALF 0] $up]
    }
    # the lip, black and yellow
    foreach g [dict get $st gaps] {
        set i [expr {int(floor([dict get $g lip]))}]
        lappend items {color black} [list cylinder [P $st $pl $i -$HALF 0.1] [P $st $pl $i $HALF 0.1] radius 0.15 resolution 10 filled yes]
    }
    return $items
}

# Dashes between the lanes: 3 m in every 6.
proc ::racetrack::road::LaneItems {st pl idx} {
    variable LANE_D
    set up [F4 [lindex $pl 3]]
    set items [list {material Opaque} {color black}]
    foreach i $idx {
        if {($i / 3) % 2} continue
        set j [expr {$i + 1}]
        foreach d [list -$LANE_D $LANE_D] {
            set a [expr {$d - 0.08}]; set b [expr {$d + 0.08}]
            lappend items {*}[Quad [P $st $pl $i $a 0.03] [P $st $pl $i $b 0.03] [P $st $pl $j $b 0.03] [P $st $pl $j $a 0.03] $up]
        }
    }
    return $items
}

# Kerbs on both edges, red and white, 2 m each.
proc ::racetrack::road::KerbItems {st pl idx} {
    variable HALF
    variable KERB
    set up [F4 [lindex $pl 3]]
    set items [list {material Opaque}]
    set last ""
    set out [expr {$HALF + $KERB}]
    foreach i [lsort -integer $idx] {
        set c [lindex {red white} [expr {($i / 2) % 2}]]
        if {$c ne $last} { lappend items [list color $c]; set last $c }
        set j [expr {$i + 1}]
        lappend items {*}[Quad [P $st $pl $i -$out 0.05] [P $st $pl $i -$HALF 0.05] [P $st $pl $j -$HALF 0.05] [P $st $pl $j -$out 0.05] $up]
        lappend items {*}[Quad [P $st $pl $i $HALF 0.05] [P $st $pl $i $out 0.05] [P $st $pl $j $out 0.05] [P $st $pl $j $HALF 0.05] $up]
    }
    return $items
}

# Chequered start and finish lines; the barrier at the end of the run-off.
proc ::racetrack::road::EndItems {st pl} {
    variable HALF
    variable KERB
    set up [F4 [lindex $pl 3]]
    set items [list {material Opaque}]
    foreach s [list [dict get $st start] [dict get $st finish]] {
        set i [expr {int(round($s))}]
        foreach row {0 1} {
            set a [expr {$i + $row}]; set b [expr {$a + 1}]
            for {set col 0} {$col < 6} {incr col} {
                set d0 [expr {-$HALF + $col * 2 * $HALF / 6}]; set d1 [expr {$d0 + 2 * $HALF / 6}]
                lappend items [list color [lindex {white black} [expr {($row + $col) % 2}]]]
                lappend items {*}[Quad [P $st $pl $a $d0 0.04] [P $st $pl $a $d1 0.04] [P $st $pl $b $d1 0.04] [P $st $pl $b $d0 0.04] $up]
            }
        }
    }
    set i [expr {[llength [dict get $st xs]] - 1}]
    set out [expr {$HALF + $KERB}]
    lappend items {color red} [list cylinder [P $st $pl $i -$out 0.6] [P $st $pl $i $out 0.6] radius 0.6 resolution 16 filled yes]
    return $items
}

# The ground: one plane under the whole stage.
proc ::racetrack::road::GroundItems {st pl} {
    variable GROUND_PAD
    set xs [dict get $st xs]; set ys [dict get $st ys]
    set x0 [expr {[tcl::mathfunc::min {*}$xs] - $GROUND_PAD}]; set x1 [expr {[tcl::mathfunc::max {*}$xs] + $GROUND_PAD}]
    set y0 [expr {[tcl::mathfunc::min {*}$ys] - $GROUND_PAD}]; set y1 [expr {[tcl::mathfunc::max {*}$ys] + $GROUND_PAD}]
    set h [expr {[tcl::mathfunc::min {*}[dict get $st hs]] - 0.8}]
    set up [F4 [lindex $pl 3]]
    set corners [lmap c [list [list $x0 $y0] [list $x1 $y0] [list $x1 $y1] [list $x0 $y1]] {
        F3 [::racetrack::stage::to_world $pl [list {*}$c $h]]
    }]
    concat [list {material Diffuse} {color green3}] [Quad {*}$corners $up]
}

# A residue's name and number beside the road, every 10 residues.
proc ::racetrack::road::MarkerItems {st pl residues} {
    variable HALF
    set items [list {color white}]
    set rs [dict get $st rs]
    for {set r 0} {$r < [llength $residues]} {incr r 10} {
        set i [::racetrack::stage::Sample $st [lindex $rs $r]]
        set res [lindex $residues $r]
        lappend items [list text [P $st $pl $i [expr {-$HALF - 2.5}] 1.0] "[dict get $res name] [dict get $res num]" size 0.8 thickness 2]
    }
    return $items
}

# A gate: two posts 2.6 m apart and a crossbar at 3 m, with its label,
# coloured by its state.
proc ::racetrack::road::GateItems {st pl g} {
    variable GATE_HALF
    variable GATE_H
    variable GATE_COLORS
    set i [::racetrack::stage::Sample $st [dict get $g s]]
    set d [dict get $g d]
    set a [expr {$d - $GATE_HALF}]; set b [expr {$d + $GATE_HALF}]
    set items [list {material Opaque} [list color [dict get $GATE_COLORS [dict get $g state]]]]
    foreach x [list $a $b] {
        lappend items [list cylinder [P $st $pl $i $x 0] [P $st $pl $i $x $GATE_H] radius 0.12 resolution 12 filled yes]
    }
    lappend items [list cylinder [P $st $pl $i $a $GATE_H] [P $st $pl $i $b $GATE_H] radius 0.1 resolution 12 filled yes]
    lappend items [list text [P $st $pl $i [expr {$a + 0.2}] [expr {$GATE_H + 0.6}]] [dict get $g label] size 1.0 thickness 2]
    return $items
}

# --- the car ------------------------------------------------------------------------------------

# FoldPark's car name drawn in the car's molecule (made or reused), once:
# the same car again is not redrawn. Hidden until seated. Returns the
# molecule. (Port of FoldPark's lib/scene.tcl cars.)
proc ::racetrack::road::car {name} {
    variable HOST
    variable CarName
    ::racetrack::fp::carts::title $name
    set made [expr {[car_molecule] eq ""}]
    set c [Molecule racetrack/car "RaceTrack car"]
    if {$made || $CarName ne $name} {
        vmdkit vmd overlay $c car [CarItems $name] -host $HOST
        set CarName $name
        mol off $c
    }
    return $c
}

# A car's parts as graphics items, by finish (FoldPark's CarItems).
proc ::racetrack::road::CarItems {name} {
    variable FINISH_MATERIAL
    set colors [::racetrack::fp::carts::colors $name]
    set have [material list]
    set items {}
    set by [dict create]
    foreach p [::racetrack::fp::carts::parts $name 1] { dict lappend by [lindex $p 0] $p }
    dict for {finish parts} $by {
        set mat [dict get $FINISH_MATERIAL $finish]
        if {$mat ni $have} { set mat Opaque }
        lappend items [list color [dict get $colors $finish]] [list material $mat]
        foreach p $parts {
            switch -- [lindex $p 1] {
                tri {
                    lassign $p - - vs ns
                    lappend items [list trinorm {*}[lmap v $vs { F4 $v }] {*}[lmap n $ns { F4 $n }]]
                }
                cyl {
                    lassign $p - - a b r
                    lappend items [list cylinder [F4 $a] [F4 $b] radius $r resolution 20 filled yes]
                }
                sph {
                    lassign $p - - c r
                    lappend items [list sphere [F4 $c] radius $r resolution 10]
                }
            }
        }
    }
    return $items
}

# The car placed at a frame {position right up forward} (Å, unit vectors),
# size Å a car unit, as seen in the road's view. (Port of FoldPark's
# lib/scene.tcl seat_car: VMD keeps only a center matrix's translation, so
# the turn goes into the rotate matrix: rotate R·Rc, scale S·size, center
# the frame's point brought into the car's frame.) Shows the car.
proc ::racetrack::road::seat {frame size} {
    set c [car_molecule]
    set src [road_mol]
    if {$c eq "" || $src eq ""} return
    lassign [dict get [vmdkit vmd views [list $src]] $src] C R S G
    set right [dict get $frame right]
    set up [dict get $frame up]
    set back [::racetrack::fp::vec::mul [dict get $frame forward] -1]
    set q [::racetrack::fp::vec::add [dict get $frame position] [lmap row [lrange $C 0 2] { lindex $row 3 }]]
    set t [lmap axis [list $right $up $back] { expr {[::racetrack::fp::vec::dot $axis $q] / $size} }]
    set center [list [list 1 0 0 [lindex $t 0]] [list 0 1 0 [lindex $t 1]] [list 0 0 1 [lindex $t 2]] {0 0 0 1}]
    set rotate {}
    foreach row [lrange $R 0 2] {
        set r3 [lrange $row 0 2]
        lappend rotate [list [::racetrack::fp::vec::dot $r3 $right] [::racetrack::fp::vec::dot $r3 $up] [::racetrack::fp::vec::dot $r3 $back] 0]
    }
    lappend rotate {0 0 0 1}
    set k [expr {[lindex $S 0 0] * $size}]
    set scale [list [list $k 0 0 0] [list 0 $k 0 0] [list 0 0 $k 0] {0 0 0 1}]
    vmdkit vmd set_views [dict create $c [list $center $rotate $scale $G]]
    if {![molinfo $c get drawn]} { mol on $c }
}

# The car hidden (its graphics kept).
proc ::racetrack::road::hide {} {
    set c [car_molecule]
    if {$c ne "" && [molinfo $c get drawn]} { mol off $c }
}

# Everything RaceTrack drew and made deleted.
proc ::racetrack::road::clear {} {
    variable HOST
    variable Drawn
    variable CarName
    vmdkit vmd erase -host $HOST
    vmdkit vmd remove_owned -host $HOST
    set Drawn ""
    set CarName ""
    return ""
}

package provide racetrack::road 0.1.0
