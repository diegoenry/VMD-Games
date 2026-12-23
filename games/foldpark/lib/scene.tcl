# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::scene — the track drawn in VMD: two rails and cross-ties as the
# website's VMD exporter draws them (exporters.js, generateVMDScript), the
# website's central rail and its struts beneath (coasterScene.js). The ties
# and struts are graphics in a molecule FoldPark owns, over the user's
# structure; the rails are VMD NewTubes, smooth along the track, through a
# molecule of stand-in residues of their own; the cars in two more; the
# line between two residues in contact. The user's top molecule and views
# are left as they were. Sizes are in the ride's Å: what is drawn along a
# chromosome is multiplied by its track's unit, the model's Å in one of them.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require foldpark::vec 0.1
package require foldpark::track 0.1
package require foldpark::colors 0.1
package require foldpark::carts 0.1

namespace eval ::foldpark::scene {
    namespace import ::foldpark::vec::*
    variable HOST FoldPark
    # the track drawn last, its colour mode and its central rail, for recolor
    variable Track ""
    # the car drawn in each car molecule
    variable Car {foldpark/cart "" foldpark/cart2 ""}
    # the rails' view the cars were last seated in (scene::moved)
    variable Seen ""
    # VMD's materials for the website's finishes (Opaque where a VMD lacks one)
    variable FINISH_MATERIAL {paint Glossy accent Glossy metal Steel graphite HardPlastic rubber Diffuse
        headlamp Opaque taillamp Opaque}
    variable Mode ss
    variable Spine 1
    # one rail segment every max(1, M / SEGMENTS) samples
    variable SEGMENTS 600
    variable HALF_GAUGE 0.52
    # the rails' NewTubes: a stand-in residue at most RAIL_SPACING Å along
    # the track from the last (never closer than the track's samples: the
    # tube then follows the rail within a few hundredths of an Å, measured),
    # the exporter's rail radius; the rails' layout {rails residues} as
    # made, for a recolour
    variable RAIL_SPACING 0.7
    variable RAIL_RADIUS 0.11
    # a chromosome's rails are long, and VMD's time for a frame goes with
    # their stand-ins: they are placed by the bend, √(tolerance ÷ curvature)
    # Å apart (RAIL_SPACING to RAIL_FARTHEST), the first of the tolerances
    # (Å) that makes RAIL_LIMIT or fewer a rail, or the last; beyond
    # ROUND_LIMIT a rail the tubes have 6 sides, not 12. Measured with 5,000
    # beads in VMD 2.1a1: 3,232 a rail, 38 ms a frame, the tube within 0.27 Å
    # of the rail (at 0.7 Å apart, as a protein's, 200 ms)
    variable RAIL_TOLERANCES {1.0 1.5 2.5}
    variable RAIL_FARTHEST 12.0
    variable RAIL_LIMIT 3600
    variable ROUND_LIMIT 1000
    variable RailsLayout ""
    # the website's central rail (coasterScene.js: the spine tube, SPINE_DEPTH
    # 0.42 below the centre line, radius 0.125, and the V-struts, radius
    # 0.032, from it to the rails at each tie), in the exporter's proportions:
    # rails 0.068 → 0.11 at a half gauge 0.48 → 0.52
    variable SPINE_DEPTH 0.455
    variable SPINE_RADIUS 0.2
    variable STRUT_RADIUS 0.05
    # the website's support columns (_buildSupportColumns), drawn or not (the
    # window traces it); their sizes in world units: the column's mean
    # radius, the foot's mean radius and height, the central rail's depth
    variable Pillars 0
    variable COLUMN_RADIUS 0.2
    variable FOOT_RADIUS 0.725
    variable FOOT_HEIGHT 0.35
    variable WEB_SPINE_DEPTH 0.42
}

# Every loaded molecule's view: a dict molid → its four matrices.
proc ::foldpark::scene::views {} { vmdkit vmd views [molinfo list] }

# Views set back; molecules gone are passed over.
proc ::foldpark::scene::set_views {views} {
    vmdkit vmd set_views $views
    return ""
}

# The molecule FoldPark owns under key, made empty when there is none (the
# user's top molecule and every view put back), named name.
proc ::foldpark::scene::Molecule {key name} {
    variable HOST
    set t [vmdkit vmd owned $key -host $HOST]
    if {$t eq ""} {
        set top [molinfo top]
        set kept [views]
        set t [mol new]
        if {$top >= 0} { mol top $top }
        set_views $kept
        vmdkit vmd own $key $t -host $HOST
    }
    # (molinfo gives the name as a list element)
    if {[lindex [molinfo $t get name] 0] ne $name} { mol rename $t $name }
    return $t
}

# Molecule t seen as molecule src is, so that Ångström coordinates line up.
proc ::foldpark::scene::SameView {t src} {
    if {$src eq "" || $src ni [molinfo list]} return
    set_views [dict create $t [dict get [vmdkit vmd views [list $src]] $src]]
}

proc ::foldpark::scene::Source {track} {
    if {[dict exists $track mol]} { return [dict get $track mol] }
    return ""
}

proc ::foldpark::scene::F3 {v} { lmap x $v { format %.3f $x } }

# The graphics items of the rails and ties: the exporter's
# extractPDBSpaceCoaster nodes, one every max(1, M / 600) samples, coloured
# by the segment's start, a colour sent only when it changes.
proc ::foldpark::scene::RailItems {track mode {spine 1}} {
    variable SEGMENTS
    variable HALF_GAUGE
    variable SPINE_DEPTH
    variable STRUT_RADIUS
    set M [dict get $track M]
    set closed [dict get $track closeLoop]
    set step [expr {max(1, $M / $SEGMENTS)}]
    set idx {}
    for {set i 0} {$i < $M} {incr i $step} { lappend idx $i }
    if {!$closed && [lindex $idx end] != $M - 1} { lappend idx [expr {$M - 1}] }
    set unit [::foldpark::track::unit $track]
    set gauge [expr {$HALF_GAUGE * $unit}]
    set depth [expr {$SPINE_DEPTH * $unit}]
    set strut [expr {$STRUT_RADIUS * $unit}]
    set points [dict get $track points]
    set binormals [dict get $track binormals]
    set normals [dict get $track normals]
    set nodes {}
    foreach i $idx {
        set c [::foldpark::track::to_angstrom $track [lindex $points $i]]
        set b [lindex $binormals $i]
        lappend nodes [list [F3 [addscaled $c $b -$gauge]] [F3 [addscaled $c $b $gauge]] \
            [F3 [addscaled $c [lindex $normals $i] -$depth]]]
    }
    if {$closed && [llength $nodes] > 2} { lappend nodes [lindex $nodes 0] }
    # the ties (and struts) of the segments between nodes, one each two
    set items [list {material Glossy} {color white}]
    for {set k 0} {$k < [llength $nodes] - 1} {incr k 2} {
        lassign [lindex $nodes $k] aL aR aS
        lappend items [list cylinder $aL $aR radius [expr {0.06 * $unit}] resolution 8]
        if {$spine} {
            lappend items [list cylinder $aS $aL radius $strut resolution 6]
            lappend items [list cylinder $aS $aR radius $strut resolution 6]
        }
    }
    return $items
}

# The rails' molecule, "" when none.
proc ::foldpark::scene::rails_mol {} {
    variable HOST
    vmdkit vmd owned foldpark/rails -host $HOST
}

# The rails as NewTubes, in a molecule FoldPark owns: a stand-in residue
# about every RAIL_SPACING Å along the left rail (user2 0), the right (1)
# and the central rail (2, with spine), bonded along its rail only, ending
# where it began on a closed track. VMD draws tubes only through residues
# it sees as protein. The stand-ins are a protein residue's N CA C O copied
# (Template), so that they add no value to VMD's colour categories. A build
# makes the molecule again (fresh 1); a recolour (fresh 0) sets the values
# and tubes of the one made, when its layout is the one asked. The colour:
# VMD's Structure colours for secondary structure (the structure set on the
# stand-ins), else Beta along the colour scale (the mode's value 0–1 in
# beta, as the track's colour ids), or a chromosome's compartments, a tube a
# colour (its number in user); the lift silver. Seen in the rails'
# view (follow). Returns the molecule.
proc ::foldpark::scene::Rails {track mode spine {fresh 1}} {
    variable HOST
    variable RAIL_SPACING
    variable RAIL_RADIUS
    variable RailsLayout
    variable HALF_GAUGE
    variable SPINE_DEPTH
    variable SPINE_RADIUS
    set unit [::foldpark::track::unit $track]
    set gauge [expr {$HALF_GAUGE * $unit}]
    set depth [expr {$SPINE_DEPTH * $unit}]
    set stands [Stands $track [RailSamples $track]]
    set rails {0 1}
    if {$spine} { lappend rails 2 }
    set n [llength $stands]
    set layout [list [llength $rails] $n]
    set src [Source $track]
    set r [rails_mol]
    if {$r ne "" && ($fresh || $RailsLayout ne $layout)} {
        vmdkit vmd remove_owned -key foldpark/rails -exact 1 -host $HOST
        set r ""
    }
    if {$r eq ""} {
        set r [MakeRails $src [llength $rails] $n]
        set RailsLayout $layout
    }
    set values [::foldpark::colors::values $track $mode]
    # (a chromosome has none: its beads are drawn as coil)
    set ss {}
    if {![dict get $track chain isChromosome]} { set ss [::foldpark::colors::values $track ss] }
    # the compartments' colours present, each a number in user from 2 on
    set codes [dict create]
    set points [dict get $track points]
    set binormals [dict get $track binormals]
    set normals [dict get $track normals]
    set tangents [dict get $track tangents]
    # each stand-in atom's place by its name: on the rail (CA), a hair
    # before (N) and after (C, O) along it
    set all [atomselect $r "user2 0 and resid 1"]
    set offsets [lmap name [$all get name] {
        dict get {N {-0.02 0} CA {0 0} C {0.02 0} O {0.02 0.02}} $name
    }]
    $all delete
    set xyz {}
    set beta {}
    set user {}
    set structure {}
    foreach rail $rails {
        foreach stand $stands {
            lassign $stand i as along
            set c [::foldpark::track::to_angstrom $track [lindex $points $i]]
            set nrm [lindex $normals $i]
            switch -- $rail {
                0 { set p [addscaled $c [lindex $binormals $i] -$gauge] }
                1 { set p [addscaled $c [lindex $binormals $i] $gauge] }
                2 { set p [addscaled $c $nrm -$depth] }
            }
            set tg [lindex $tangents $i]
            set v [lindex $values $as]
            set lift [expr {$v eq "LIFT"}]
            set code $lift
            if {$mode eq "compartment" && !$lift} {
                set name [::foldpark::colors::vmd $v $mode]
                if {![dict exists $codes $name]} { dict set codes $name [expr {2 + [dict size $codes]}] }
                set code [dict get $codes $name]
            }
            if {$lift || $mode in {ss compartment}} { set b 0 } else { set b [expr {min(1.0, max(0.0, $v))}] }
            set st C
            if {[llength $ss]} { set st [dict get {HELIX H SHEET E LOOP C DNA C LIFT C} [lindex $ss $as]] }
            foreach o $offsets {
                lassign $o d h
                lappend xyz [addscaled [addscaled $p $tg [expr {($d + $along) * $unit}]] $nrm [expr {$h * $unit}]]
                lappend beta $b
                lappend user $code
                lappend structure $st
            }
        }
    }
    set all [atomselect $r all]
    $all set {x y z} $xyz
    $all set beta $beta
    $all set user $user
    $all set structure $structure
    $all delete
    set label [dict get $track chain label]
    if {$src ne "" && $src in [molinfo list]} {
        set name "FoldPark rails [lindex [molinfo $src get name] 0]:$label"
    } else {
        set name "FoldPark rails $label"
    }
    if {[lindex [molinfo $r get name] 0] ne $name} { mol rename $r $name }
    follow $r
    while {[molinfo $r get numreps] > 0} { mol delrep 0 $r }
    if {$mode eq "ss"} { set colour Structure } else { set colour Beta }
    set sides 12
    if {[dict get $track chain isChromosome] && $n > $::foldpark::scene::ROUND_LIMIT} { set sides 6 }
    set tubes [list "user2 0 1" [expr {$RAIL_RADIUS * $unit}]]
    if {$spine} { lappend tubes "user2 2" [expr {$SPINE_RADIUS * $unit}] }
    foreach {sel radius} $tubes {
        if {$mode eq "compartment"} {
            dict for {name code} $codes {
                Tube $r $radius [list ColorID [colorinfo index $name]] "$sel and user $code" $sides
            }
        } else {
            set i [Tube $r $radius $colour "$sel and user 0" $sides]
            if {$colour eq "Beta"} { mol scaleminmax $r $i 0 1 }
        }
        Tube $r $radius [list ColorID [colorinfo index silver]] "$sel and user 1" $sides
    }
    return $r
}

# The rails' stand-ins, {sample as along} each: the sample it stands at, the
# one whose colour it has, and how far along the track from its place (Å of
# the ride). Where a chromosome's compartment changes there are two, a
# hundredth of an Å apart, so that the tubes of both colours reach it.
proc ::foldpark::scene::Stands {track idx} {
    if {![dict get $track chain isChromosome]} { return [lmap i $idx { list $i $i 0 }] }
    set values [::foldpark::colors::values $track compartment]
    set out {}
    set prev ""
    foreach i $idx {
        if {$prev ne "" && [::foldpark::colors::vmd [lindex $values $i] compartment] ne
                [::foldpark::colors::vmd [lindex $values $prev] compartment]} {
            lappend out [list $i $prev -0.005] [list $i $i 0.005]
        } else {
            lappend out [list $i $i 0]
        }
        set prev $i
    }
    return $out
}

# The samples the rails' stand-ins stand at: the first, then each sample
# just before the track's length from the last one kept would pass
# RAIL_SPACING Å (the samples are not evenly spaced), the last; on a closed
# track the first again, so that each rail ends where it began. A
# chromosome's: BeadRailSamples.
proc ::foldpark::scene::RailSamples {track} {
    variable RAIL_SPACING
    if {[dict get $track chain isChromosome]} { return [BeadRailSamples $track] }
    set M [dict get $track M]
    set points [dict get $track points]
    set limit [expr {$RAIL_SPACING * $::foldpark::track::WORLD_SCALE}]
    set idx {0}
    set walked 0.0
    set prev [lindex $points 0]
    for {set i 1} {$i < $M} {incr i} {
        set p [lindex $points $i]
        set step [dist $prev $p]
        if {$walked > 0 && $walked + $step > $limit} {
            lappend idx [expr {$i - 1}]
            set walked 0.0
        }
        set walked [expr {$walked + $step}]
        set prev $p
    }
    if {[dict get $track closeLoop]} {
        if {$M > 1 && $walked + [dist $prev [lindex $points 0]] > $limit && [lindex $idx end] != $M - 1} {
            lappend idx [expr {$M - 1}]
        }
        lappend idx 0
    } elseif {[lindex $idx end] != $M - 1} {
        lappend idx [expr {$M - 1}]
    }
    return $idx
}

# The samples a chromosome's stand-ins stand at: close in the bends, far
# apart where the track is straight, one at each change of compartment.
proc ::foldpark::scene::BeadRailSamples {track} {
    variable RAIL_SPACING
    variable RAIL_FARTHEST
    variable RAIL_LIMIT
    variable RAIL_TOLERANCES
    set W $::foldpark::track::WORLD_SCALE
    set M [dict get $track M]
    # Å between samples; the last of them to stand at
    set h [expr {[dict get $track ds] / $W}]
    set end $M
    if {![dict get $track closeLoop]} { incr end -1 }
    # the stretches of one colour, each from a cut to the next
    set cuts {0}
    set was ""
    set i 0
    foreach v [::foldpark::colors::values $track compartment] {
        set c [::foldpark::colors::vmd $v compartment]
        if {$was ne "" && $c ne $was && $i < $end} { lappend cuts $i }
        set was $c
        incr i
    }
    lappend cuts $end
    # shortcut: a colour a few beads (more changes than RAIL_LIMIT / 4) has no
    # stand-in at each change, which would make thousands: the colours then
    # change at the stand-in nearest, a short stretch may not show; place
    # them by colour runs when such models need it
    if {[llength $cuts] > $RAIL_LIMIT / 4} { set cuts [list 0 $end] }
    set least [expr {max(1.0, $RAIL_SPACING / $h)}]
    set most [expr {max($least, $RAIL_FARTHEST / $h)}]
    foreach tolerance $RAIL_TOLERANCES {
        # how far apart they may be at each sample, in samples: by the bend,
        # and no farther than its stretch is long
        set apart {}
        set k 0
        set i 0
        foreach bend [dict get $track curvatures] {
            while {$k + 2 < [llength $cuts] && $i >= [lindex $cuts [expr {$k + 1}]]} { incr k }
            set long [expr {[lindex $cuts [expr {$k + 1}]] - [lindex $cuts $k]}]
            set a [expr {sqrt($tolerance / max(1e-9, [len $bend] * $W)) / $h}]
            lappend apart [expr {max(1.0, min($most, $long, max($least, $a)))}]
            incr i
        }
        # growing by a third a step at most, from either side: VMD's tube
        # overshoots where a short span meets a long one
        foreach pass {1 2} {
            set a Inf
            set out {}
            foreach x $apart { lappend out [set a [expr {min($x, $a + 0.26)}]] }
            set apart [lreverse $out]
        }
        # each stretch shared out evenly in that measure
        set idx {}
        foreach from [lrange $cuts 0 end-1] to [lrange $cuts 1 end] {
            set sum 0.0
            set sums {}
            foreach a [lrange $apart $from [expr {$to - 1}]] { lappend sums $sum; set sum [expr {$sum + 1.0 / $a}] }
            set share [expr {$sum / max(1.0, ceil($sum - 1e-6))}]
            set next 0.0
            set i $from
            foreach s $sums {
                if {$s >= $next - 1e-9} {
                    lappend idx $i
                    while {$next <= $s + 1e-9} { set next [expr {$next + $share}] }
                }
                incr i
            }
        }
        if {[llength $idx] < $RAIL_LIMIT} break
    }
    if {[dict get $track closeLoop]} { lappend idx 0 } else { lappend idx $end }
    return $idx
}

# The rails' molecule made: count rails of n stand-in residues each, copies
# of Template's residue (resid 1 … n a rail, user2 the rail), bonded N–CA–C–O
# and C to the next residue's N along each rail only (VMD's own bonds would
# join the rails, 1 Å apart), seen by VMD as protein (mol reanalyze: VMD
# also crashes setting structure on atoms it has not). The user's top
# molecule and views kept.
proc ::foldpark::scene::MakeRails {src count n} {
    variable HOST
    set top [molinfo top]
    set kept [views]
    lassign [Template $src] from indices made
    set one [atomselect $from "index $indices"]
    set r [mol fromsels [lrepeat [expr {$count * $n}] $one]]
    set names [$one get name]
    $one delete
    if {$made ne ""} { mol delete $made }
    if {$top >= 0 && $top in [molinfo list]} { mol top $top }
    set_views $kept
    vmdkit vmd own foldpark/rails $r -host $HOST
    foreach role {N CA C O} { set at($role) [lsearch -exact $names $role] }
    set resid {}
    set rail {}
    set bonds {}
    set a 0
    for {set k 0} {$k < $count} {incr k} {
        for {set j 1} {$j <= $n} {incr j} {
            set prevC {}
            if {$j > 1} { set prevC [expr {$a - 4 + $at(C)}] }
            set nextN {}
            if {$j < $n} { set nextN [expr {$a + 4 + $at(N)}] }
            set of(N) [concat [expr {$a + $at(CA)}] $prevC]
            set of(CA) [list [expr {$a + $at(N)}] [expr {$a + $at(C)}]]
            set of(C) [concat [expr {$a + $at(CA)}] [expr {$a + $at(O)}] $nextN]
            set of(O) [list [expr {$a + $at(C)}]]
            foreach name $names {
                lappend bonds $of($name)
                lappend resid $j
                lappend rail $k
            }
            incr a 4
        }
    }
    set all [atomselect $r all]
    $all set resid $resid
    $all set user2 $rail
    $all setbonds $bonds
    $all delete
    mol reanalyze $r
    return $r
}

# The residue the rails' stand-ins copy, {molecule indices made}: a protein
# residue's N CA C O (once each) of the source, else of any molecule loaded
# not FoldPark's, so that the copies add nothing to VMD's colour
# categories; with none loaded, one made in a molecule of its own (made:
# its id, to delete once copied), which lists VMD's default values (X,
# UNK) in them.
proc ::foldpark::scene::Template {src} {
    variable HOST
    set own [dict values [vmdkit vmd owned_all -host $HOST]]
    foreach m [concat [list $src] [molinfo list]] {
        if {$m eq "" || $m ni [molinfo list] || $m in $own} continue
        set ca [atomselect $m "protein and name CA"]
        set first [lrange [$ca get index] 0 49]
        $ca delete
        foreach i $first {
            set one [atomselect $m "(same residue as index $i) and name N CA C O"]
            set ok [expr {[$one num] == 4 && [lsort [$one get name]] eq {C CA N O}}]
            set indices [$one get index]
            $one delete
            if {$ok} { return [list $m $indices ""] }
        }
    }
    set made [mol new atoms 4]
    animate dup $made
    set one [atomselect $made all]
    $one set name {N CA C O}
    $one set type {N CA C O}
    $one set element {N C C O}
    $one set resname ALA
    $one setbonds {{1} {0 2} {1 3} {2}}
    $one delete
    mol reanalyze $made
    list $made {0 1 2 3} $made
}

# A NewTube added to molecule r, set on itself only (mol modstyle …, never
# mol representation …: those change what the user's next representation
# takes). Returns its index.
proc ::foldpark::scene::Tube {r radius colour sel sides} {
    mol addrep $r
    set i [expr {[molinfo $r get numreps] - 1}]
    mol modstyle $i $r NewTube $radius $sides
    mol modcolor $i $r {*}$colour
    mol modselect $i $r $sel
    mol modmaterial $i $r Glossy
    return $i
}

proc ::foldpark::scene::CheckMode {mode track} {
    if {$mode ni [::foldpark::colors::modes $track]} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "colour \"$mode\": must be one of [join [::foldpark::colors::modes $track] {, }]"
    }
}

# Draw the track (a rebuild reuses the molecule): returns the track
# molecule's id. Option -color, one of colors::modes (its first, when not given).
proc ::foldpark::scene::draw_track {track args} {
    variable HOST
    variable Track
    variable Mode
    variable Spine
    set o [vmdkit opts FOLDPARK "foldpark::scene::draw_track" {-color "" -spine 1} $args]
    set mode [dict get $o -color]
    if {$mode eq ""} { set mode [::foldpark::colors::default $track] }
    CheckMode $mode $track
    set spine [dict get $o -spine]
    if {![string is boolean -strict $spine]} {
        return -code error -errorcode {FOLDPARK VALUE} "-spine \"$spine\": must be 1 or 0"
    }
    set spine [expr {$spine ? 1 : 0}]
    set src [Source $track]
    set label [dict get $track chain label]
    if {$src ne "" && $src in [molinfo list]} {
        set name "FoldPark track [lindex [molinfo $src get name] 0]:$label"
    } else {
        set name "FoldPark track $label"
    }
    set t [Molecule foldpark/track $name]
    SameView $t $src
    vmdkit vmd erase pair -mol $t -host $HOST
    vmdkit vmd overlay $t rails [RailItems $track $mode $spine] -host $HOST
    DrawPillars $t $track
    Rails $track $mode $spine
    set Track $track
    set Mode $mode
    set Spine $spine
    return $t
}

# The track drawn again in another colour mode, without rebuilding it.
proc ::foldpark::scene::recolor {mode} {
    variable HOST
    variable Track
    variable Mode
    CheckMode $mode $Track
    set t [vmdkit vmd owned foldpark/track -host $HOST]
    if {$Track eq "" || $t eq ""} {
        return -code error -errorcode {FOLDPARK STATE} "colour: no track is drawn"
    }
    variable Spine
    Rails $Track $mode $Spine 0
    set Mode $mode
    return $t
}

# The colour mode of the track drawn.
proc ::foldpark::scene::mode {} { variable Mode; return $Mode }

# The cars (foldpark::carts), each in a molecule of its own: the lead car
# (FoldPark cart) and the second car (FoldPark car 2), drawn once in their
# own frames and the website's units, then placed by their molecules' views
# (place): a tick never draws. Returns the two molecules' ids. The same car
# again is not redrawn; another car is drawn over in the same molecules.
proc ::foldpark::scene::cars {name} {
    variable HOST
    variable Car
    ::foldpark::carts::title $name
    set out {}
    foreach {key title lead} {foldpark/cart "FoldPark cart" 1 foldpark/cart2 "FoldPark car 2" 0} {
        set made [expr {[vmdkit vmd owned $key -host $HOST] eq ""}]
        set c [Molecule $key $title]
        if {$made || [dict get $Car $key] ne $name} {
            vmdkit vmd overlay $c car [CarItems $name $lead] -host $HOST
            dict set Car $key $name
            mol off $c
        }
        lappend out $c
    }
    return $out
}

# A car's parts as graphics items: by finish, its colour and material.
proc ::foldpark::scene::CarItems {name lead} {
    variable FINISH_MATERIAL
    set colors [::foldpark::carts::colors $name]
    set have [material list]
    set items {}
    set by [dict create]
    foreach p [::foldpark::carts::parts $name $lead] { dict lappend by [lindex $p 0] $p }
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

proc ::foldpark::scene::F4 {v} { lmap x $v { format %.4f $x } }

# The molecule whose view the cars ride in: the rails' (the cars stay on
# them when the user fixes the source), else the source's; "" when neither.
proc ::foldpark::scene::CarView {} {
    variable HOST
    variable Track
    set src [vmdkit vmd owned foldpark/track -host $HOST]
    if {$src eq ""} { set src [Source $Track] }
    if {$src ne "" && $src in [molinfo list]} { return $src }
    return ""
}

# Molecule m (FoldPark's: the rails, the scenery) seen in the rails' view,
# as the cars are (CarView); nothing when there is none.
proc ::foldpark::scene::follow {m} {
    set src [CarView]
    if {$src ne "" && $src != $m} { SameView $m $src }
}

# Whether that view, or the cars' own, has changed since the cars were last
# seated (a display resetview while paused gives every molecule one view).
proc ::foldpark::scene::moved {} {
    variable Seen
    set src [CarView]
    expr {$src ne "" && [SeenNow $src] ne $Seen}
}

# The rails' view and the cars' views, as seat_car leaves them.
proc ::foldpark::scene::SeenNow {src} {
    variable HOST
    set ids [list $src]
    foreach key {foldpark/cart foldpark/cart2} {
        set c [vmdkit vmd owned $key -host $HOST]
        if {$c ne ""} { lappend ids $c }
    }
    vmdkit vmd views $ids
}

# seat_car: a car (lead or second) placed at a frame {position right up forward} (Å),
# size Å to the website's unit, as seen in the rails' view (CarView): its
# matrices composed with the frame (VMD keeps only a center
# matrix's translation, so the turn goes into the rotate matrix: rotate
# R·Rc, scale S·size, center the frame's point brought into the car's
# frame). Shows the car.
proc ::foldpark::scene::seat_car {which frame size} {
    variable HOST
    variable Track
    if {$which eq "lead"} { set key foldpark/cart } else { set key foldpark/cart2 }
    variable Seen
    set c [vmdkit vmd owned $key -host $HOST]
    if {$c eq ""} return
    set src [CarView]
    if {$src eq ""} {
        hide $which
        return
    }
    lassign [dict get [vmdkit vmd views [list $src]] $src] C R S G
    set right [dict get $frame right]
    set up [dict get $frame up]
    set back [mul [dict get $frame forward] -1]
    set q [add [dict get $frame position] [lmap row [lrange $C 0 2] { lindex $row 3 }]]
    set t [lmap axis [list $right $up $back] { expr {[dot $axis $q] / $size} }]
    set center [list [list 1 0 0 [lindex $t 0]] [list 0 1 0 [lindex $t 1]] [list 0 0 1 [lindex $t 2]] {0 0 0 1}]
    # rows of R·Rc: row i of R dotted with column j of Rc (Rc's columns are right, up, back)
    set rotate {}
    foreach row [lrange $R 0 2] {
        set r3 [lrange $row 0 2]
        lappend rotate [list [dot $r3 $right] [dot $r3 $up] [dot $r3 $back] 0]
    }
    lappend rotate {0 0 0 1}
    set k [expr {[lindex $S 0 0] * $size}]
    set scale [list [list $k 0 0 0] [list 0 $k 0 0] [list 0 0 $k 0] {0 0 0 1}]
    set_views [dict create $c [list $center $rotate $scale $G]]
    set Seen [SeenNow $src]
    # (only when hidden: mol on rebuilds the molecule's drawing)
    if {![molinfo $c get drawn]} { mol on $c }
}

# The cars hidden (their graphics kept): both, or lead or second.
proc ::foldpark::scene::hide {{which ""}} {
    variable HOST
    set keys [dict get {"" {foldpark/cart foldpark/cart2} lead foldpark/cart second foldpark/cart2} $which]
    foreach key $keys {
        set c [vmdkit vmd owned $key -host $HOST]
        if {$c ne "" && [molinfo $c get drawn]} { mol off $c }
    }
}

# A line between two points (Å) in the track's molecule, a sphere at each:
# two residues in contact. pair "" erases it.
proc ::foldpark::scene::pair {a {b ""}} {
    variable HOST
    variable Track
    set t [vmdkit vmd owned foldpark/track -host $HOST]
    if {$t eq ""} { return "" }
    set unit 1.0
    if {$Track ne ""} { set unit [::foldpark::track::unit $Track] }
    if {$a eq ""} {
        vmdkit vmd erase pair -mol $t -host $HOST
        return ""
    }
    vmdkit vmd overlay $t pair [list {color orange} \
        [list cylinder [F3 $a] [F3 $b] radius [expr {0.08 * $unit}] resolution 10] \
        [list sphere [F3 $a] radius [expr {0.6 * $unit}] resolution 12] \
        [list sphere [F3 $b] radius [expr {0.6 * $unit}] resolution 12]] -host $HOST
    return ""
}

# The pillars' anchors, in world space, as _buildSupportColumns chooses
# them: under the central rail every max(12, round(26 / ds)) samples, none
# below y 1.2 or above 95, none where another part of the track (more than
# 18 samples away, every 4th sample) passes within 2.2 and 1.2 below.
proc ::foldpark::scene::pillar_sites {track} {
    variable WEB_SPINE_DEPTH
    set points [dict get $track points]
    set normals [dict get $track normals]
    set M [dict get $track M]
    set step [expr {max(12, int([jsround [expr {26.0 / [dict get $track ds]}]]))}]
    set out {}
    for {set i 0} {$i < $M} {incr i $step} {
        set anchor [addscaled [lindex $points $i] [lindex $normals $i] -$WEB_SPINE_DEPTH]
        lassign $anchor ax ay az
        if {$ay < 1.2 || $ay > 95} continue
        set blocked 0
        for {set j 0} {$j < $M} {incr j 4} {
            if {abs($j - $i) < 18} continue
            lassign [lindex $points $j] x y z
            if {$y < $ay - 1.2 && ($x - $ax) ** 2 + ($z - $az) ** 2 < 4.8} {
                set blocked 1
                break
            }
        }
        if {!$blocked} { lappend out $anchor }
    }
    return $out
}

# The pillars drawn (1) or not (0) under the track, now and for every
# track drawn after; with no value, the current choice.
proc ::foldpark::scene::pillars {{on ""}} {
    variable HOST
    variable Pillars
    variable Track
    if {$on eq ""} { return $Pillars }
    if {![string is boolean -strict $on]} {
        return -code error -errorcode {FOLDPARK VALUE} "pillars \"$on\": must be 1 or 0"
    }
    set Pillars [expr {$on ? 1 : 0}]
    set t [vmdkit vmd owned foldpark/track -host $HOST]
    if {$Track ne "" && $t ne ""} { DrawPillars $t $Track }
    return $Pillars
}

# The pillars of track in molecule t: drawn when chosen, else erased.
proc ::foldpark::scene::DrawPillars {t track} {
    variable HOST
    variable Pillars
    variable COLUMN_RADIUS
    variable FOOT_RADIUS
    variable FOOT_HEIGHT
    if {!$Pillars} {
        vmdkit vmd erase pillars -mol $t -host $HOST
        return
    }
    set W [expr {$::foldpark::track::WORLD_SCALE / [::foldpark::track::unit $track]}]
    set columns [list {material Opaque} {color gray}]
    set feet [list {color black}]
    foreach anchor [pillar_sites $track] {
        lassign $anchor x - z
        set ground [F3 [::foldpark::track::to_angstrom $track [list $x 0 $z]]]
        lappend columns [list cylinder $ground [F3 [::foldpark::track::to_angstrom $track $anchor]] \
            radius [expr {$COLUMN_RADIUS / $W}] resolution 10]
        lappend feet [list cylinder $ground [F3 [::foldpark::track::to_angstrom $track [list $x $FOOT_HEIGHT $z]]] \
            radius [expr {$FOOT_RADIUS / $W}] resolution 12 filled yes]
    }
    vmdkit vmd overlay $t pillars [concat $columns $feet] -host $HOST
}

# Everything FoldPark drew erased and its molecules removed.
proc ::foldpark::scene::clear {} {
    variable HOST
    variable Track
    vmdkit vmd erase -host $HOST
    vmdkit vmd remove_owned -key foldpark -host $HOST
    set Track ""
    return ""
}

package provide foldpark::scene 0.1.0
