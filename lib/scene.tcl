# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::scene — the track drawn in VMD: two rails and cross-ties as the
# website's VMD exporter draws them (exporters.js, generateVMDScript), the
# website's central rail and its struts beneath (coasterScene.js), in a
# graphics molecule FoldPark owns, over the user's structure; the cart in a
# second one; the line between two residues in contact. The user's top
# molecule and views are left as they were.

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
    variable SPINE_RADIUS
    variable STRUT_RADIUS
    set M [dict get $track M]
    set closed [dict get $track closeLoop]
    set step [expr {max(1, $M / $SEGMENTS)}]
    set idx {}
    for {set i 0} {$i < $M} {incr i $step} { lappend idx $i }
    if {!$closed && [lindex $idx end] != $M - 1} { lappend idx [expr {$M - 1}] }
    set values [::foldpark::colors::values $track $mode]
    set points [dict get $track points]
    set binormals [dict get $track binormals]
    set normals [dict get $track normals]
    set nodes {}
    foreach i $idx {
        set c [::foldpark::track::to_angstrom $track [lindex $points $i]]
        set b [lindex $binormals $i]
        lappend nodes [list [F3 [addscaled $c $b -$HALF_GAUGE]] [F3 [addscaled $c $b $HALF_GAUGE]] \
            [::foldpark::colors::vmd [lindex $values $i] $mode] [F3 [addscaled $c [lindex $normals $i] -$SPINE_DEPTH]]]
    }
    if {$closed && [llength $nodes] > 2} { lappend nodes [lindex $nodes 0] }
    set items [list {material Glossy}]
    set last ""
    for {set k 0} {$k < [llength $nodes] - 1} {incr k} {
        lassign [lindex $nodes $k] aL aR colour aS
        lassign [lindex $nodes [expr {$k + 1}]] bL bR - bS
        if {$colour ne $last} {
            lappend items [list color $colour]
            set last $colour
        }
        lappend items [list cylinder $aL $bL radius 0.11 resolution 10]
        lappend items [list cylinder $aR $bR radius 0.11 resolution 10]
        if {$spine} { lappend items [list cylinder $aS $bS radius $SPINE_RADIUS resolution 10] }
        if {$k % 2 == 0} {
            lappend items {color white}
            lappend items [list cylinder $aL $aR radius 0.06 resolution 8]
            if {$spine} {
                lappend items [list cylinder $aS $aL radius $STRUT_RADIUS resolution 6]
                lappend items [list cylinder $aS $aR radius $STRUT_RADIUS resolution 6]
            }
            set last white
        }
    }
    return $items
}

proc ::foldpark::scene::CheckMode {mode} {
    if {$mode ni [::foldpark::colors::modes]} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "colour \"$mode\": must be one of [join [::foldpark::colors::modes] {, }]"
    }
}

# Draw the track (a rebuild reuses the molecule): returns the track
# molecule's id. Option -color ss|rainbow|hydro|bfactor.
proc ::foldpark::scene::draw_track {track args} {
    variable HOST
    variable Track
    variable Mode
    variable Spine
    set o [vmdkit opts FOLDPARK "foldpark::scene::draw_track" {-color ss -spine 1} $args]
    set mode [dict get $o -color]
    CheckMode $mode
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
    CheckMode $mode
    set t [vmdkit vmd owned foldpark/track -host $HOST]
    if {$Track eq "" || $t eq ""} {
        return -code error -errorcode {FOLDPARK STATE} "colour: no track is drawn"
    }
    variable Spine
    vmdkit vmd overlay $t rails [RailItems $Track $mode $Spine] -host $HOST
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
    set t [vmdkit vmd owned foldpark/track -host $HOST]
    if {$t eq ""} { return "" }
    if {$a eq ""} {
        vmdkit vmd erase pair -mol $t -host $HOST
        return ""
    }
    vmdkit vmd overlay $t pair [list {color orange} \
        [list cylinder [F3 $a] [F3 $b] radius 0.08 resolution 10] \
        [list sphere [F3 $a] radius 0.6 resolution 12] \
        [list sphere [F3 $b] radius 0.6 resolution 12]] -host $HOST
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
    set W $::foldpark::track::WORLD_SCALE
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
