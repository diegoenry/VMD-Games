# racetrack::road — a circuit, the cars and the rest drawn in VMD.
#
# Molecules of RaceTrack's own (VMDKit's register, host RaceTrack). Made by a
# build: road, flex (the flexible stretches at rest) and sway (those near the
# car, redrawn each tick). Only while driving: car, ghost, pickups, marker. The
# road is drawn once from the circuit's frames, as overlays by part; a car is
# drawn once in its own frame (FoldPark's cars, in m) and placed by its
# molecule's view (seat_at), never redrawn.
#
# The road is seen in the source molecule's view, so that it lies under the
# protein as the user turns it. Only VMD's own colours are used: its colour
# table is the user's.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require foldpark::vec 0.1
package require foldpark::carts 0.1
package require racetrack::circuit 0.2
package require racetrack::features 0.2

namespace eval ::racetrack::road {
    variable HOST RaceTrack
    # m from the middle: the asphalt, the band in the structure's colour, the
    # kerb, the grass at the road's height, the fence, the rail round a loop
    variable ASPHALT 2.5
    variable BAND 3.3
    variable KERB 3.8
    variable VERGE 6.9
    variable FENCE 6.8
    variable RAIL 3.7
    variable GROUND_PAD 900.0
    # m: the flexible stretches redrawn swaying, behind and ahead of the car
    # (the chase camera sees about 550 m ahead; the far ones barely move)
    variable NEAR_BEHIND 40.0
    variable NEAR_AHEAD 400.0
    variable BALL 2.6          ;# Å: the ball on the protein
    # what was drawn: {c placement runs samples bases near n}; the cars' names,
    # the pickups shown, what the ball is on
    variable Laid ""
    variable CarName [dict create]
    variable Shown ""
    variable BallOn ""
    # its molecules found once: short name → molecule (mol_of); the soft runs near
    # a place, asked for twice a tick: {s n runs answer} (near)
    variable Mols [dict create]
    variable NearAt ""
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

# A molecule of RaceTrack's by its short name (road, car, ghost …), "" when
# there is none. (Asked a dozen times a tick: the register is read once for each,
# and again when the molecule is no longer loaded.)
proc ::racetrack::road::mol_of {what} {
    variable HOST
    variable Mols
    if {[dict exists $Mols $what]} {
        set m [dict get $Mols $what]
        if {$m in [molinfo list]} { return $m }
        dict unset Mols $what
    }
    set m [vmdkit vmd owned racetrack/$what -host $HOST]
    if {$m ne ""} { dict set Mols $what $m }
    return $m
}

# What RaceTrack drew in one of its molecules gone. (All at once first: VMD looks
# for each object it deletes through all the others, which took 17 s for the
# road of 884 residues.)
proc ::racetrack::road::Wipe {m} {
    variable HOST
    graphics $m delete all
    vmdkit vmd erase -mol $m -host $HOST
}

# Molecule t seen as molecule src is (FoldPark's SameView).
proc ::racetrack::road::SameView {t src} {
    if {$src eq "" || $src ni [molinfo list] || $t ni [molinfo list]} return
    vmdkit vmd set_views [dict create $t [dict get [vmdkit vmd views [list $src]] $src]]
}

# --- the road's geometry ------------------------------------------------------------------------

# A frame of the circuit in VMD's space: {px py pz lx ly lz ux uy uz normal}, the
# point in Å, left and up in Å a metre, and its up as VMD's lights want it,
# written once for all the strips that end there.
proc ::racetrack::road::Station {pl frame} {
    set S $::racetrack::circuit::SCALE
    set per [expr {1.0 / $S}]
    foreach {pos - up left} $frame break
    set st [concat [::racetrack::circuit::to_world $pl $pos] \
        [::foldpark::vec::mul [::racetrack::circuit::direction $pl $left] $per] \
        [::foldpark::vec::mul [::racetrack::circuit::direction $pl $up] $per]]
    lappend st [format "%.4f %.4f %.4f" [expr {$S * [lindex $st 6]}] [expr {$S * [lindex $st 7]}] [expr {$S * [lindex $st 8]}]]
}

# The point d m to the left and h m up from a station, written for VMD.
proc ::racetrack::road::Pt {st d h} {
    foreach {px py pz lx ly lz ux uy uz} $st break
    format "%.3f %.3f %.3f" [expr {$px + $d * $lx + $h * $ux}] [expr {$py + $d * $ly + $h * $uy}] [expr {$pz + $d * $lz + $h * $uz}]
}

# A strip of road between stations a and b, from d0 to d1 m across, h m up,
# lit from above (or from below). (Its four corners are Pt's, worked out here:
# a road is some 50 000 strips.)
proc ::racetrack::road::Strip {a b d0 d1 {h 0.0} {side 1}} {
    foreach {ax ay az alx aly alz aux auy auz na} $a {bx by bz blx bly blz bux buy buz nb} $b break
    if {$side < 0} {
        set S [expr {$side * $::racetrack::circuit::SCALE}]
        set na [format "%.4f %.4f %.4f" [expr {$S * $aux}] [expr {$S * $auy}] [expr {$S * $auz}]]
        set nb [format "%.4f %.4f %.4f" [expr {$S * $bux}] [expr {$S * $buy}] [expr {$S * $buz}]]
    }
    set p [format "%.3f %.3f %.3f" [expr {$ax + $d0 * $alx + $h * $aux}] [expr {$ay + $d0 * $aly + $h * $auy}] [expr {$az + $d0 * $alz + $h * $auz}]]
    set q [format "%.3f %.3f %.3f" [expr {$ax + $d1 * $alx + $h * $aux}] [expr {$ay + $d1 * $aly + $h * $auy}] [expr {$az + $d1 * $alz + $h * $auz}]]
    set r [format "%.3f %.3f %.3f" [expr {$bx + $d1 * $blx + $h * $bux}] [expr {$by + $d1 * $bly + $h * $buy}] [expr {$bz + $d1 * $blz + $h * $buz}]]
    set s [format "%.3f %.3f %.3f" [expr {$bx + $d0 * $blx + $h * $bux}] [expr {$by + $d0 * $bly + $h * $buy}] [expr {$bz + $d0 * $blz + $h * $buz}]]
    # (a triangle is lit on the side its corners go round to the left)
    if {$side > 0} { return [list [list trinorm $p $s $r $na $nb $nb] [list trinorm $p $r $q $na $nb $na]] }
    list [list trinorm $p $q $r $na $na $nb] [list trinorm $p $r $s $na $nb $nb]
}

# VMD's Structure colours now, for a helix, a strand and the rest: asked once
# for a road or a map (opts' shades), not for each metre.
proc ::racetrack::road::shades {} {
    dict create HELIX [color Structure "Alpha Helix"] SHEET [color Structure Extended_Beta] COIL [color Structure Coil]
}

# The colour of a residue's road: its secondary structure in VMD's Structure
# colours (opts' shades, else asked of VMD), or its flexibility on VMD's colour
# scale; gray off the chain.
proc ::racetrack::road::BandColor {r opts} {
    if {$r < 0} { return gray }
    if {[dict get $opts color] eq "flex"} {
        return [expr {33 + int(round(max(0.0, min(1.0, [lindex [dict get $opts f] $r])) * 1023))}]
    }
    set ss [dict get [lindex [dict get $opts residues] $r] ss]
    if {$ss ni {HELIX SHEET}} { set ss COIL }
    if {![dict exists $opts shades]} { dict set opts shades [shades] }
    dict get $opts shades $ss
}

# Items by colour as one list, the material first.
proc ::racetrack::road::ByColor {groups {material Opaque}} {
    set items [list [list material $material]]
    dict for {c them} $groups { lappend items [list color $c] {*}$them }
    return $items
}

# --- drawing ------------------------------------------------------------------------------------

# Circuit c drawn at placement pl in the road's molecule (made or reused),
# named for label, seen in molecule src's view. opts: color ss|flex, f (the
# residues' flexibility), residues. Returns the molecule.
proc ::racetrack::road::paint {c pl label src opts} {
    variable HOST
    variable Laid
    variable ASPHALT
    variable BAND
    variable KERB
    variable VERGE
    variable FENCE
    variable NearAt
    set r [Molecule racetrack/road "RaceTrack road $label"]
    Wipe $r
    set NearAt ""
    dict set opts shades [shades]
    set n [dict get $c n]
    set sways [::racetrack::features::sway_runs $c [::racetrack::features::stretches [dict get $opts f]]]
    set swaying [dict create]
    set k 0
    foreach run [dict get $sways runs] {
        for {set i [lindex $run 0]} {$i <= [lindex $run 1]} {incr i} { dict set swaying $i $k }
        incr k
    }
    # where nothing is under the wheels
    set breaks [dict create]
    foreach o [dict get $c stands] {
        if {[lindex $o 0] ne "jump"} { continue }
        for {set i [expr {int([lindex $o 1])}]} {$i < int([lindex $o 1] + [lindex $o 2])} {incr i} { dict set breaks $i 1 }
    }
    set low [expr {[lindex [lsort -real [dict get $c height]] 0] - 0.8}]
    set stations [lmap f [dict get $c frames] { Station $pl $f }]
    set K [dict get $c K]; set res [dict get $c res]; set slope [dict get $c slope]

    set asphalt [list {material Opaque} {color gray}]
    set line [list {material Opaque} {color white}]
    set grass [list {material Diffuse} {color green3}]
    set fence [list {color silver}]
    set bands [dict create]
    set kerbs [dict create red {} white {}]
    set bases [dict create]
    set i 0
    while {$i < $n} {
        if {[dict exists $breaks $i]} { incr i; continue }
        set next [expr {$i + 1}]
        set a [lindex $stations $i]
        set c0 [BandColor [lindex $res $i] $opts]
        set run ""
        if {[dict exists $swaying $i]} { set run [dict get $swaying $i] }
        set foot [dict exists $c feet $i]
        # straights by two metres, and soft road, which is drawn again each tick
        if {!$foot && $next < $n && ![dict exists $breaks $next] && ![dict exists $c feet $next]
            && [dict exists $swaying $next] == ($run ne "") && [BandColor [lindex $res $next] $opts] eq $c0
            && ($run ne "" || ([lindex $K $i] == 0 && [lindex $K $next] == 0
                && abs([lindex $slope $i] - [lindex $slope $next]) < 0.002))} {
            incr next
        }
        set b [lindex $stations [expr {$next % $n}]]
        if {$run ne ""} {
            dict lappend bases $run [list $i $next [SoftStation $a] [SoftStation $b] $c0]
        }
        if {$foot} {
            # into the loop, and out of it
            set around [dict get $c rounds [dict get $c feet $i]]
            set pieces [list [list $a [Station $pl [lindex $around 0]]] [list [Station $pl [lindex $around end]] $b]]
        } else {
            set pieces [list [list $a $b]]
        }
        foreach piece $pieces {
            foreach {p q} $piece break
            foreach side {-1 1} {
                # (soft road has no kerbs: the grass comes up to it)
                set edge $KERB
                if {$run ne ""} { set edge $ASPHALT }
                lappend grass {*}[Strip $p $q [expr {min($side * $edge, $side * $VERGE)}] [expr {max($side * $edge, $side * $VERGE)}] -0.05]
                # the bank down to the ground
                set e [expr {$side * $VERGE}]
                set n1 [::foldpark::vec::mul [lrange $p 3 5] [expr {$side * $::racetrack::circuit::SCALE}]]
                set n1 [format "%.4f %.4f %.4f" {*}$n1]
                set hp [expr {$low - [Height $c $i]}]; set hq [expr {$low - [Height $c $next]}]
                set e2 [expr {$e + $side * 0.1}]
                # (wound the other way on the left: VMD lights the side the corners
                # go round anticlockwise)
                set top1 [Pt $p $e -0.05]; set top2 [Pt $q $e -0.05]; set foot1 [Pt $p $e2 $hp]; set foot2 [Pt $q $e2 $hq]
                if {$side > 0} { foreach {top1 top2 foot1 foot2} [list $top2 $top1 $foot2 $foot1] break }
                lappend grass [list trinorm $top2 $top1 $foot1 $n1 $n1 $n1] [list trinorm $top2 $foot1 $foot2 $n1 $n1 $n1]
                if {$i % 4 < $next - $i} {
                    lappend fence [list line [Pt $p [expr {$side * $FENCE}] 0] [Pt $p [expr {$side * $FENCE}] 0.9] width 2]
                }
                lappend fence [list line [Pt $p [expr {$side * $FENCE}] 0.8] [Pt $q [expr {$side * $FENCE}] 0.8] width 2]
            }
            if {$run ne ""} { continue }
            lappend asphalt {*}[Strip $p $q -$ASPHALT $ASPHALT]
            set shade [lindex {red white} [expr {($i / 2) % 2}]]
            foreach side {-1 1} {
                dict lappend bands $c0 {*}[Strip $p $q [expr {min($side * $ASPHALT, $side * $BAND)}] [expr {max($side * $ASPHALT, $side * $BAND)}]]
                dict lappend kerbs $shade {*}[Strip $p $q [expr {min($side * $BAND, $side * $KERB)}] [expr {max($side * $BAND, $side * $KERB)}] 0.06]
            }
            if {$i % 8 < 3} { lappend line {*}[Strip $p $q -0.08 0.08 0.03] }
        }
        set i $next
    }
    foreach {key items} [list asphalt $asphalt bands [ByColor $bands] kerbs [ByColor $kerbs] line $line grass $grass fence $fence \
        start [StartItems $c $pl] ground [GroundItems $c $pl $low] loops [LoopItems $c $pl $opts] jumps [JumpItems $c $pl $stations]] {
        if {[llength $items] > 1} { vmdkit vmd overlay $r $key $items -host $HOST }
    }

    # the flexible stretches: at rest in a molecule of their own, those near the
    # car swaying in another (sway_road)
    set Laid [dict create c $c placement $pl n $n runs [dict get $sways runs] samples [dict get $sways samples] \
        bases $bases near ""]
    if {[llength [dict get $sways runs]]} {
        set rest [Molecule racetrack/flex "RaceTrack flex $label"]
        set live [Molecule racetrack/sway "RaceTrack sway $label"]
        foreach m [list $rest $live] { Wipe $m }
        vmdkit vmd overlay $rest flex [SoftItems [dict keys $bases] {}] -host $HOST
        SameView $rest $src
        SameView $live $src
    } else {
        foreach what {flex sway} {
            set m [mol_of $what]
            if {$m ne ""} { Wipe $m }
        }
    }
    SameView $r $src
    return $r
}

proc ::racetrack::road::Height {c i} { lindex [dict get $c height] [expr {$i % [dict get $c n]}] }

# A station of soft road, kept to be raised each tick: its normal, written for
# VMD, its up (Å a metre), and the road's four edges there (Å).
proc ::racetrack::road::SoftStation {st} {
    variable ASPHALT
    variable BAND
    foreach {px py pz lx ly lz ux uy uz normal} $st break
    set out [list $normal $ux $uy $uz]
    foreach d [list -$BAND -$ASPHALT $ASPHALT $BAND] {
        lappend out [expr {$px + $d * $lx}] [expr {$py + $d * $ly}] [expr {$pz + $d * $lz}]
    }
    return $out
}

# Its four edges h m higher, written for VMD.
proc ::racetrack::road::Edges {soft h} {
    foreach {- ux uy uz x0 y0 z0 x1 y1 z1 x2 y2 z2 x3 y3 z3} $soft break
    set a [expr {$h * $ux}]; set b [expr {$h * $uy}]; set c [expr {$h * $uz}]
    list [format "%.3f %.3f %.3f" [expr {$x0 + $a}] [expr {$y0 + $b}] [expr {$z0 + $c}]] \
        [format "%.3f %.3f %.3f" [expr {$x1 + $a}] [expr {$y1 + $b}] [expr {$z1 + $c}]] \
        [format "%.3f %.3f %.3f" [expr {$x2 + $a}] [expr {$y2 + $b}] [expr {$z2 + $c}]] \
        [format "%.3f %.3f %.3f" [expr {$x3 + $a}] [expr {$y3 + $b}] [expr {$z3 + $c}]]
}

# Soft road: runs ks, each metre raised by its sway (a dict metre → m). It has
# no kerbs: what moves is asphalt and its bands.
proc ::racetrack::road::SoftItems {ks sway} {
    variable Laid
    set asphalt [list {material Opaque} {color gray}]
    set bands [dict create]
    foreach k $ks {
        set at -1
        foreach piece [dict get $Laid bases $k] {
            foreach {i j a b shade} $piece break
            if {$i != $at} {
                set h 0.0
                if {[dict exists $sway $i]} { set h [dict get $sway $i] }
                set A [Edges $a $h]
            }
            set h 0.0
            if {[dict exists $sway $j]} { set h [dict get $sway $j] }
            set B [Edges $b $h]
            set at $j
            foreach {a0 a1 a2 a3} $A {b0 b1 b2 b3} $B break
            set na [lindex $a 0]; set nb [lindex $b 0]
            lappend asphalt [list trinorm $a1 $b1 $b2 $na $nb $nb] [list trinorm $a1 $b2 $a2 $na $nb $na]
            dict lappend bands $shade [list trinorm $a0 $b0 $b1 $na $nb $nb] [list trinorm $a0 $b1 $a1 $na $nb $na] \
                [list trinorm $a2 $b2 $b3 $na $nb $nb] [list trinorm $a2 $b3 $a3 $na $nb $na]
            set A $B
        }
    }
    concat $asphalt [lrange [ByColor $bands] 1 end]
}

# The runs of soft road near s (m, any lap): those from NEAR_BEHIND m behind to
# NEAR_AHEAD m ahead, over the line too. (A tick asks twice for the same place:
# the answer is kept until another place, or other runs, are asked about.)
proc ::racetrack::road::near {s} {
    variable Laid
    variable NearAt
    variable NEAR_BEHIND
    variable NEAR_AHEAD
    if {$Laid eq ""} { return {} }
    set n [dict get $Laid n]
    set runs [dict get $Laid runs]
    if {[lindex $NearAt 0] == $s && [lindex $NearAt 1] == $n && [lindex $NearAt 2] eq $runs} { return [lindex $NearAt 3] }
    set at $s
    set s [expr {$s - $n * floor($s / double($n))}]
    set lo [expr {$s - $NEAR_BEHIND}]; set hi [expr {$s + $NEAR_AHEAD}]
    set out {}
    set k 0
    foreach run $runs {
        foreach {a b} $run break
        if {($b >= $lo && $a <= $hi) || ($b - $n >= $lo && $a - $n <= $hi) || ($b + $n >= $lo && $a + $n <= $hi)} { lappend out $k }
        incr k
    }
    set NearAt [list $at $n $runs $out]
    return $out
}

# The soft road near the car at s drawn swaying (sway: a dict metre → m), the
# rest at rest; with no s, all of it swaying.
proc ::racetrack::road::sway_road {sway {s ""}} {
    variable HOST
    variable Laid
    if {$Laid eq ""} return
    set rest [mol_of flex]; set live [mol_of sway]
    if {$rest eq "" || $live eq ""} return
    set ks [dict keys [dict get $Laid bases]]
    if {$s ne ""} { set ks [near $s] }
    if {$ks ne [dict get $Laid near]} {
        dict set Laid near $ks
        vmdkit vmd overlay $rest flex [SoftItems [lmap k [dict keys [dict get $Laid bases]] { if {$k in $ks} { continue }; set k }] {}] -host $HOST
    }
    vmdkit vmd overlay $live sway [SoftItems $ks $sway] -host $HOST
    return ""
}

# The start line, chequered, under its gantry.
proc ::racetrack::road::StartItems {c pl} {
    variable BAND
    set groups [dict create white {} black {}]
    foreach row {0 1} {
        set a [Station $pl [::racetrack::circuit::frame_at $c [expr {$row - 1}]]]
        set b [Station $pl [::racetrack::circuit::frame_at $c $row]]
        for {set col 0} {$col < 8} {incr col} {
            set d [expr {-$BAND + $col * 2 * $BAND / 8}]
            dict lappend groups [lindex {white black} [expr {($row + $col) % 2}]] {*}[Strip $a $b $d [expr {$d + 2 * $BAND / 8}] 0.05]
        }
    }
    set at [Station $pl [::racetrack::circuit::frame_at $c 0]]
    foreach d {-4.6 4.6} { dict lappend groups black [list cylinder [Pt $at $d 0] [Pt $at $d 5.6] radius 0.12 resolution 12 filled yes] }
    foreach h {5.0 5.6} { dict lappend groups red [list cylinder [Pt $at -4.6 $h] [Pt $at 4.6 $h] radius 0.12 resolution 12 filled yes] }
    ByColor $groups
}

# The loops: the road round, its underside, a rail either side.
proc ::racetrack::road::LoopItems {c pl opts} {
    variable ASPHALT
    variable BAND
    variable RAIL
    set groups [dict create]
    dict for {k around} [dict get $c rounds] {
        set at [lindex [dict get $c stands] $k 1]
        set shade [BandColor [lindex [dict get $c res] [expr {int($at)}]] $opts]
        set a [Station $pl [lindex $around 0]]
        set q 0
        foreach frame [lrange $around 1 end] {
            incr q
            set b [Station $pl $frame]
            dict lappend groups gray {*}[Strip $a $b -$ASPHALT $ASPHALT] {*}[Strip $a $b -$RAIL $RAIL -0.35 -1]
            dict lappend groups $shade {*}[Strip $a $b $ASPHALT $RAIL] {*}[Strip $a $b -$RAIL -$ASPHALT]
            foreach side {-1 1} {
                set d [expr {$side * $RAIL}]
                dict lappend groups silver [list cylinder [Pt $a $d 0.6] [Pt $b $d 0.6] radius 0.06 resolution 8]
                if {$q % 4 == 1} { dict lappend groups silver [list cylinder [Pt $a $d 0] [Pt $a $d 0.6] radius 0.05 resolution 8] }
            }
            set a $b
        }
    }
    ByColor $groups
}

# The jumps: chevrons up the ramp, a black lip either side of the break.
proc ::racetrack::road::JumpItems {c pl stations} {
    variable BAND
    variable ASPHALT
    set groups [dict create]
    foreach o [dict get $c stands] {
        lassign $o what lip size
        if {$what ne "jump"} { continue }
        set lip [expr {int($lip)}]
        set land [expr {int($lip + $size)}]
        for {set i [expr {$lip - 10}]} {$i < $lip} {incr i 2} {
            dict lappend groups orange {*}[Strip [lindex $stations $i] [lindex $stations [expr {$i + 1}]] -$ASPHALT $ASPHALT 0.04]
        }
        foreach i [list $lip $land] {
            set at [lindex $stations $i]
            dict lappend groups black [list cylinder [Pt $at -$BAND -0.05] [Pt $at $BAND -0.05] radius 0.15 resolution 10 filled yes]
        }
    }
    ByColor $groups
}

# The ground, one plane under it all, as far as the haze.
proc ::racetrack::road::GroundItems {c pl low} {
    variable GROUND_PAD
    set xs [lmap p [dict get $c P] {lindex $p 0}]; set ys [lmap p [dict get $c P] {lindex $p 1}]
    set x0 [expr {[tcl::mathfunc::min {*}$xs] - $GROUND_PAD}]; set x1 [expr {[tcl::mathfunc::max {*}$xs] + $GROUND_PAD}]
    set y0 [expr {[tcl::mathfunc::min {*}$ys] - $GROUND_PAD}]; set y1 [expr {[tcl::mathfunc::max {*}$ys] + $GROUND_PAD}]
    set up [F4 [lindex $pl 3]]
    # (in tiles: the haze is worked out at their corners on some displays)
    set items [list {material Diffuse} {color green3}]
    set nx [expr {int(ceil(($x1 - $x0) / 150.0))}]; set ny [expr {int(ceil(($y1 - $y0) / 150.0))}]
    for {set i 0} {$i < $nx} {incr i} {
        for {set j 0} {$j < $ny} {incr j} {
            set q {}
            foreach {u v} [list $i $j [expr {$i + 1}] $j [expr {$i + 1}] [expr {$j + 1}] $i [expr {$j + 1}]] {
                lappend q [F3 [::racetrack::circuit::to_world $pl \
                    [list [expr {$x0 + ($x1 - $x0) * $u / $nx}] [expr {$y0 + ($y1 - $y0) * $v / $ny}] $low]]]
            }
            foreach {p0 p1 p2 p3} $q break
            lappend items [list trinorm $p0 $p1 $p2 $up $up $up] [list trinorm $p0 $p2 $p3 $up $up $up]
        }
    }
    return $items
}

# --- only while driving -------------------------------------------------------------------------

# The pickups not in taken (indices), in a molecule of their own; only what
# changed is redrawn. Returns the molecule.
proc ::racetrack::road::pickups_shown {c taken} {
    variable HOST
    variable Laid
    variable Shown
    set made [expr {[mol_of pickups] eq ""}]
    set m [Molecule racetrack/pickups "RaceTrack pickups"]
    if {$made} {
        set Shown ""
        SameView $m [mol_of road]
    }
    set want {}
    set k 0
    foreach p [dict get $c pickups] {
        if {$k ni $taken} { lappend want $k }
        incr k
    }
    foreach k $Shown { if {$k ni $want} { vmdkit vmd erase p$k -mol $m -host $HOST } }
    set pl [dict get $Laid placement]
    foreach k $want {
        if {$k in $Shown} { continue }
        foreach {s d} [lindex [dict get $c pickups] $k] break
        set at [Station $pl [::racetrack::circuit::frame_at $c $s]]
        vmdkit vmd overlay $m p$k [list {material Glossy} {color orange} [list sphere [Pt $at $d 0.8] radius 0.3 resolution 14]] -host $HOST
    }
    set Shown $want
    return $m
}

# FoldPark's car name drawn in the car's molecule (made or reused), once: the
# same car again is not redrawn. Hidden until seated. Returns the molecule.
# (Port of FoldPark's lib/scene.tcl cars.)
proc ::racetrack::road::car {name} { Cart car "RaceTrack car" $name [::foldpark::carts::items $name 1 [material list]] }

# The same car see-through: the ghost.
proc ::racetrack::road::ghost {name} {
    set material Transparent
    if {$material ni [material list]} { set material Opaque }
    Cart ghost "RaceTrack ghost" $name [lmap item [::foldpark::carts::items $name 1 [material list]] {
        if {[lindex $item 0] eq "material"} { set item [list material $material] }
        set item
    }]
}

proc ::racetrack::road::Cart {which title name items} {
    variable HOST
    variable CarName
    ::foldpark::carts::title $name
    set made [expr {[mol_of $which] eq ""}]
    set m [Molecule racetrack/$which $title]
    if {$made || ![dict exists $CarName $which] || [dict get $CarName $which] ne $name} {
        vmdkit vmd overlay $m car $items -host $HOST
        dict set CarName $which $name
        mol off $m
    }
    return $m
}

# A car (which: car or ghost) placed at a frame {position right up forward} (Å,
# unit vectors), size Å a car unit, as seen in the road's view, and shown. view:
# the road's view {center rotate scale global}, for one who has it (road_view,
# or the view just set); else it is read.
# (Port of FoldPark's lib/scene.tcl seat_car: VMD keeps only a center matrix's
# translation, so the turn goes into the rotate matrix: rotate R·Rc, scale
# S·size, center the frame's point brought into the car's frame.)
proc ::racetrack::road::seat_at {which frame size {view ""}} {
    set c [mol_of $which]
    if {$c eq ""} return
    if {$view eq ""} { set view [road_view] }
    if {$view eq ""} return
    foreach {C R S G} $view break
    set right [dict get $frame right]
    set up [dict get $frame up]
    set back [::foldpark::vec::mul [dict get $frame forward] -1]
    set q [::foldpark::vec::add [dict get $frame position] [lmap row [lrange $C 0 2] { lindex $row 3 }]]
    set t [lmap axis [list $right $up $back] { expr {[::foldpark::vec::dot $axis $q] / $size} }]
    set center [list [list 1 0 0 [lindex $t 0]] [list 0 1 0 [lindex $t 1]] [list 0 0 1 [lindex $t 2]] {0 0 0 1}]
    set rotate {}
    foreach row [lrange $R 0 2] {
        set r3 [lrange $row 0 2]
        lappend rotate [list [::foldpark::vec::dot $r3 $right] [::foldpark::vec::dot $r3 $up] [::foldpark::vec::dot $r3 $back] 0]
    }
    lappend rotate {0 0 0 1}
    set k [expr {[lindex $S 0 0] * $size}]
    set scale [list [list $k 0 0 0] [list 0 $k 0 0] [list 0 0 $k 0] {0 0 0 1}]
    molinfo $c set {center_matrix rotate_matrix scale_matrix global_matrix} [list $center $rotate $scale $G]
    if {![molinfo $c get drawn]} { mol on $c }
}

# The road's view as VMD has it, {center rotate scale global}; "" with no road.
proc ::racetrack::road::road_view {} {
    set src [mol_of road]
    if {$src eq ""} { return "" }
    molinfo $src get {center_matrix rotate_matrix scale_matrix global_matrix}
}

# A car hidden, its graphics kept.
proc ::racetrack::road::unseat {which} {
    set m [mol_of $which]
    if {$m ne "" && [molinfo $m get drawn]} { mol off $m }
}

# The ball on atom index of molecule m, where it is in the frame VMD shows;
# redrawn only when it is elsewhere.
proc ::racetrack::road::marker {m index} {
    variable HOST
    variable BALL
    variable BallOn
    set made [expr {[mol_of marker] eq ""}]
    # (its coordinates deleted: nowhere to put it)
    if {[molinfo $m get numframes] == 0} return
    set on [list $m $index [molinfo $m get frame]]
    if {!$made && $on eq $BallOn} return
    set t [Molecule racetrack/marker "RaceTrack you are here"]
    if {$made} { SameView $t $m }
    vmdkit vmd scope {
        set at [lindex [[vmdkit vmd sel $m "index $index"] get {x y z}] 0]
    }
    vmdkit vmd overlay $t ball [list {material Glossy} {color orange} [list sphere [F3 $at] radius $BALL resolution 24]] -host $HOST
    set BallOn $on
    return ""
}

# One of the molecules only a race needs deleted (car ghost pickups marker).
proc ::racetrack::road::gone {what} {
    variable HOST
    variable CarName
    variable Shown
    variable BallOn
    variable Mols
    if {[mol_of $what] ne ""} { vmdkit vmd remove_owned -key racetrack/$what -exact 1 -host $HOST }
    dict unset Mols $what
    switch -- $what {
        pickups { set Shown "" }
        marker { set BallOn "" }
        default { dict unset CarName $what }
    }
}

# All of them.
proc ::racetrack::road::drive_only {} {
    foreach what {car ghost pickups marker} { gone $what }
    return ""
}

# Everything RaceTrack drew and made deleted.
proc ::racetrack::road::clear {} {
    variable HOST
    variable Laid
    variable Mols
    variable NearAt
    drive_only
    foreach what {road flex sway} {
        set m [mol_of $what]
        if {$m ne ""} { Wipe $m }
    }
    vmdkit vmd erase -host $HOST
    vmdkit vmd remove_owned -host $HOST
    set Laid ""
    set Mols [dict create]
    set NearAt ""
    return ""
}

package provide racetrack::road 0.2.0
