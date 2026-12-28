# T1 · the track drawn in VMD 2.1a1: one molecule FoldPark owns, named after
# the source and the piece, its rails and ties as the website's exporter
# draws them, the user's top molecule and views as they were; a rebuild
# reuses the molecule; a recolour by B-factor uses VMD's colour scale only;
# the cart and the pair line drawn and erased; clear leaves VMD as found.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require vmdkit::sandbox
package require foldpark::chain
package require foldpark::track
package require foldpark::ride
package require foldpark::scene
source [file join $::plugintest::root tests fixtures.tcl]
interp alias {} sandbox {} ::vmdkit::sandbox
testkit begin scene
set S ::foldpark::scene
set data [file join $::plugintest::repo tests data]

# The graphics of molecule t: a list of what each object is (cylinder, color …) and its words.
proc drawn {t} { lmap id [graphics $t list] { graphics $t info $id } }
proc kinds {t kind} { llength [lsearch -all -index 0 [drawn $t] $kind] }

set m [mol new [file join $data 1MBN.pdb] waitfor all]
set other [mol new [file join $data 1UBQ.pdb] waitfor all]
mol top $m
set views [${S}::views]
# VMD's colour categories: a value an atom takes is listed for good (and
# takes the next colour), so the rails' stand-ins must add none
proc cats {} { lmap c {Chain Name Type Resname Segname Element} { colorinfo category $c } }
set cats0 [cats]
set track [::foldpark::track::build [::foldpark::chain::structure_of $m] A]
set t ""
sandbox check scene_draw_1mbn_only_adds_a_molecule { set t [${S}::draw_track $track] } -changes {molecules}
testkit same scene_draw_1mbn_name [lindex [molinfo $t get name] 0] "FoldPark track 1MBN.pdb:chain A"
testkit same scene_draw_1mbn_top [molinfo top] $m
testkit same scene_draw_1mbn_views [dict remove [${S}::views] $t [${S}::rails_mol]] $views
testkit same scene_draw_1mbn_view_copied [dict get [${S}::views] $t] [dict get $views $m]
set M [dict get $track M]
set step [expr {max(1, $M / 600)}]
set nodes [expr {($M + $step - 1) / $step}]
set segments $nodes   ;# closed: the last node joins the first
set ties [expr {($segments + 1) / 2}]
# The cylinders of radius r: their two ends.
proc cylinders {t r} {
    set out {}
    foreach d [drawn $t] {
        if {[lindex $d 0] ne "cylinder"} continue
        if {abs([lindex $d [expr {[lsearch -exact $d radius] + 1}]] - $r) < 1e-6} { lappend out [lrange $d 1 2] }
    }
    return $out
}
# the track's graphics: a tie each two segments and two struts a tie (the
# rails are the rails molecule's NewTubes)
testkit same scene_draw_1mbn_cylinders [kinds $t cylinder] [expr {3 * $ties}]
testkit same scene_spine_struts [llength [cylinders $t 0.05]] [expr {2 * $ties}]
testkit same scene_no_rail_cylinders [list [llength [cylinders $t 0.11]] [llength [cylinders $t 0.2]]] {0 0}

# the rails: a molecule of their own, NewTubes through stand-in residues (a
# protein residue's N CA C O copied from the source, so that VMD sees them
# as protein, draws tubes through them, and lists no new value in its
# colour categories), at most 0.7 Å apart along the track (under 1 Å on
# the outside of a bend: the tube then keeps to the rail, measured) along
# the left rail (user2 0),
# the right (1) and the central rail (2)
set r [${S}::rails_mol]
testkit same scene_rails_name [lindex [molinfo $r get name] 0] "FoldPark rails 1MBN.pdb:chain A"
testkit same scene_rails_view [dict get [${S}::views] $r] [dict get $views $m]
testkit same scene_rails_top [molinfo top] $m
testkit same scene_rails_no_new_colours [cats] $cats0
proc sel {r s what} { set a [atomselect $r $s]; set v [$a get $what]; $a delete; return $v }
testkit same scene_rails_three [lsort -unique -real [sel $r all user2]] {0.0 1.0 2.0}
set nL [llength [sel $r "user2 0 and name CA" index]]
testkit check scene_rails_points {$nL == [llength [sel $r "user2 1 and name CA" index]] && $nL == [llength [sel $r "user2 2 and name CA" index]]}
testkit same scene_rails_protein [llength [sel $r protein index]] [molinfo $r get numatoms]
testkit same scene_rails_residues [lsort -unique [sel $r "user2 0 and resid 1" name]] {C CA N O}
testkit check scene_rails_copied_from_the_source {[lsort -unique [sel $r all chain]] eq "A" && [lsort -unique [sel $r all resname]] in [sel $m "name CA" resname]}
# (the spacing: chords between consecutive stand-ins along the left rail)
set cas [sel $r "user2 0 and name CA" {x y z}]
set gaps [lmap a [lrange $cas 0 end-1] b [lrange $cas 1 end] { ::foldpark::vec::dist $a $b }]
testkit check scene_rails_spacing {[tcl::mathfunc::max {*}$gaps] <= 1.0 && [tcl::mathop::+ {*}$gaps] / [llength $gaps] > 0.45}
set p0 [::foldpark::track::to_angstrom $track [lindex [dict get $track points] 0]]
set b0 [lindex [dict get $track binormals] 0]
set n0 [lindex [dict get $track normals] 0]
testkit near scene_rails_left [::fptest::maxdiff [lindex [sel $r "user2 0 and resid 1 and name CA" {x y z}] 0] [lmap c $p0 b $b0 { expr {$c - 0.52 * $b} }]] 0 1e-3
testkit near scene_rails_right [::fptest::maxdiff [lindex [sel $r "user2 1 and resid 1 and name CA" {x y z}] 0] [lmap c $p0 b $b0 { expr {$c + 0.52 * $b} }]] 0 1e-3
testkit near scene_spine_below_the_centre [::fptest::maxdiff [lindex [sel $r "user2 2 and resid 1 and name CA" {x y z}] 0] [lmap c $p0 n $n0 { expr {$c - 0.455 * $n} }]] 0 1e-3
# closed: each rail ends where it began
testkit near scene_rails_closed [::fptest::maxdiff [lindex [sel $r "user2 0 and resid $nL and name CA" {x y z}] 0] [lindex [sel $r "user2 0 and resid 1 and name CA" {x y z}] 0]] 0 1e-3
# (rep: name, style, colour, selection)
proc reps {r} {
    lmap i [lsearch -all [lrepeat [molinfo $r get numreps] x] x] {
        lassign [molinfo $r get [list "rep $i" "color $i" "selection $i"]] rep colour sel
        list $rep $colour $sel
    }
}
set silver [colorinfo index silver]
testkit same scene_rails_reps [reps $r] [list \
    {{NewTube 0.11 12} Structure {user2 0 1 and user 0}} [list {NewTube 0.11 12} "ColorID $silver" {user2 0 1 and user 1}] \
    {{NewTube 0.2 12} Structure {user2 2 and user 0}} [list {NewTube 0.2 12} "ColorID $silver" {user2 2 and user 1}]]
testkit check scene_rails_ss {"H" in [sel $r "user 0" structure] && [lsort -unique [sel $r all structure]] in {{C H} {C E H}}}
testkit check scene_rails_lift {[llength [sel $r "user 1" index]] > 0}

# a rebuild makes the rails again (another track's rails are another shape);
# a recolour sets the same molecule's values and tubes
set again ""
sandbox check scene_rebuild_makes_rails_again { set again [${S}::draw_track $track -color rainbow] } -changes {molecules}
testkit same scene_rebuild_reuses $again $t
testkit check scene_rebuild_one_rails {[${S}::rails_mol] ne $r && $r ni [molinfo list]}
set r [${S}::rails_mol]

sandbox check scene_recolor_bfactor_rails_only { ${S}::recolor bfactor } -changes {representations}
testkit same scene_recolor_bfactor_beta [lsort -unique [lmap x [reps $r] { lindex $x 1 }]] [list Beta "ColorID $silver"]
# the mode's values 0–1 in beta (the test's 1MBN has every B-factor 0: rainbow)
${S}::recolor rainbow
set betas [sel $r "user 0" beta]
testkit check scene_recolor_rainbow_values {[tcl::mathfunc::min {*}$betas] >= 0 && [tcl::mathfunc::max {*}$betas] <= 1 && [llength [lsort -unique $betas]] > 10}
testkit same scene_recolor_bfactor_scale [lmap i {0 2} { lmap x [mol scaleminmax $r $i] { expr {double($x)} } }] {{0.0 1.0} {0.0 1.0}}

# the rails ride in the track's view, as the cars do: a recolour after the
# user turned the track alone (the source fixed) keeps them on their ties
set tv [lindex [dict values [vmdkit vmd views [list $t]]] 0]
molinfo $t set rotate_matrix [list {{0 0 1 0} {0 1 0 0} {-1 0 0 0} {0 0 0 1}}]
${S}::recolor ss
testkit same scene_rails_in_the_tracks_view [dict get [${S}::views] $r] [dict get [${S}::views] $t]
${S}::set_views [dict create $t $tv $r $tv]

# the central rail left out with -spine 0 (it reads better from afar); a
# recolour keeps the choice; anything but a boolean refused
${S}::draw_track $track -spine 0
testkit same scene_no_spine_cylinders [kinds $t cylinder] $ties
testkit same scene_no_spine_rails [lsort -unique -real [sel [${S}::rails_mol] all user2]] {0.0 1.0}
${S}::recolor rainbow
testkit same scene_no_spine_recolor_keeps [lsort -unique -real [sel [${S}::rails_mol] all user2]] {0.0 1.0}
# two tracks whose rails once had the same number of atoms (three rails of
# one, two of the other: 1UBQ, as a review found): the second's rails are
# its own, the right rail where it starts
set ubq1 [::foldpark::track::build [::foldpark::chain::structure_of $other] A -loops 1.0 -closed 0]
set ubq2 [::foldpark::track::build [::foldpark::chain::structure_of $other] A -loops 0.9 -closed 1]
${S}::draw_track $ubq1
${S}::draw_track $ubq2 -spine 0
set q0 [::foldpark::track::to_angstrom $ubq2 [lindex [dict get $ubq2 points] 0]]
set c0 [lindex [dict get $ubq2 binormals] 0]
testkit near scene_rails_other_track_right [::fptest::maxdiff [lindex [sel [${S}::rails_mol] "user2 1 and resid 1 and name CA" {x y z}] 0] [lmap c $q0 b $c0 { expr {$c + 0.52 * $b} }]] 0 1e-3
testkit same scene_rails_other_track_two [lsort -unique -real [sel [${S}::rails_mol] all user2]] {0.0 1.0}
${S}::draw_track $track
testkit same scene_spine_default_again [list [kinds $t cylinder] [lsort -unique -real [sel [${S}::rails_mol] all user2]]] [list [expr {3 * $ties}] {0.0 1.0 2.0}]
set r [${S}::rails_mol]
testkit err scene_spine_refused {${S}::draw_track $track -spine maybe} *maybe* {FOLDPARK VALUE*}

# the pillars: off at first; on, a gray column from the ground to each site
# and a black foot; off, the track's graphics as they were; a recolour and
# a rebuild keep them
testkit same scene_pillars_default [${S}::pillars] 0
set plain [drawn $t]
set sites [${S}::pillar_sites $track]
testkit check scene_pillars_sites {[llength $sites] > 3}
testkit same scene_pillars_on [${S}::pillars 1] 1
set columns [cylinders $t [expr {0.2 / 1.65}]]
set feet [cylinders $t [expr {0.725 / 1.65}]]
testkit same scene_pillars_drawn [list [llength $columns] [llength $feet]] [list [llength $sites] [llength $sites]]
lassign [lindex $sites 0] ax ay az
testkit near scene_pillars_drawn_column [::fptest::maxdiff [lindex $columns 0] \
    [list [::foldpark::track::to_angstrom $track [list $ax 0 $az]] [::foldpark::track::to_angstrom $track [lindex $sites 0]]]] 0 1e-3
testkit near scene_pillars_drawn_foot [::fptest::maxdiff [lindex $feet 0] \
    [list [::foldpark::track::to_angstrom $track [list $ax 0 $az]] [::foldpark::track::to_angstrom $track [list $ax 0.35 $az]]]] 0 1e-3
set kinds_coloured [lmap d [drawn $t] { if {[lindex $d 0] ne "color"} continue; lindex $d 1 }]
testkit check scene_pillars_drawn_colours {[colorinfo index gray] in $kinds_coloured && [colorinfo index black] in $kinds_coloured}
${S}::recolor ss
testkit same scene_pillars_recolor_keeps [llength [cylinders $t [expr {0.2 / 1.65}]]] [llength $sites]
${S}::draw_track $track
testkit same scene_pillars_rebuild_keeps [llength [cylinders $t [expr {0.2 / 1.65}]]] [llength $sites]
testkit same scene_pillars_off [${S}::pillars 0] 0
testkit same scene_pillars_off_as_before [drawn $t] $plain
testkit err scene_pillars_refused {${S}::pillars maybe} *maybe* {FOLDPARK VALUE*}

# the cars, each in a molecule of its own: drawn once, placed by their
# views (a car point lands where the track frame puts it), hidden, redrawn
# only for another car; the pair line in the track's
set frames [::foldpark::ride::seat_frames $track]
set made ""
sandbox check scene_cars_add_their_molecules { set made [${S}::cars comet] } -changes {molecules}
lassign $made cart cart2
testkit same scene_cars_names [lmap c $made { lindex [molinfo $c get name] 0 }] {{FoldPark cart} {FoldPark car 2}}
set g0 [graphics $cart list]
testkit check scene_cars_drawn {[llength $g0] > 1000 && [llength [graphics $cart2 list]] > 1000}
testkit same scene_cars_same_car_kept [${S}::cars comet] $made
# (its own molecules found again without the kit, while they are there)
testkit same scene_cars_owned_kept [lmap k {foldpark/cart foldpark/cart2} { ${S}::Owned $k }] $made
testkit same scene_cars_same_car_not_redrawn [graphics $cart list] $g0
set colours {}
foreach id $g0 {
    set d [graphics $cart info $id]
    if {[lindex $d 0] eq "color"} { lappend colours [lindex [colorinfo colors] [lindex $d 1]] }
}
testkit same scene_cars_colours [lsort -unique $colours] [lsort -unique [dict values [::foldpark::carts::colors comet]]]
# (4×4 row matrices) the view's transform of a point
proc xform {view p} {
    lassign $view c r s g
    set v [concat $p 1]
    foreach m [list $c $s $r $g] {
        set v [lmap row $m { expr {[lindex $row 0] * [lindex $v 0] + [lindex $row 1] * [lindex $v 1] + [lindex $row 2] * [lindex $v 2] + [lindex $row 3] * [lindex $v 3]} }]
    }
    lrange $v 0 2
}
foreach {u size} {0.25 0.6 0.30 0.3} {
    set fr [::foldpark::ride::cart_frame $track $u]
    ${S}::seat_car lead $fr $size
    set local {0.3 0.5 -1.0}
    set world [dict get $fr position]
    foreach x $local axis [list [dict get $fr right] [dict get $fr up] [::foldpark::vec::mul [dict get $fr forward] -1]] {
        set world [::foldpark::vec::addscaled $world $axis [expr {$x * $size}]]
    }
    set src [lindex [dict values [vmdkit vmd views [list $m]]] 0]
    set car [lindex [dict values [vmdkit vmd views [list $cart]]] 0]
    testkit near scene_cars_placed_$u [::foldpark::vec::dist [xform $car $local] [xform $src $world]] 0 1e-4
}
# the cars ride the rails: placed in the track molecule's view, even when
# it differs from the source's (the source fixed, the track turned and scaled)
set tv [lindex [dict values [vmdkit vmd views [list $t]]] 0]
set a [expr {37 * acos(-1) / 180}]
molinfo $t set rotate_matrix [list [list {1 0 0 0} [list 0 [expr {cos($a)}] [expr {-sin($a)}] 0] [list 0 [expr {sin($a)}] [expr {cos($a)}] 0] {0 0 0 1}]]
molinfo $t set scale_matrix [list [lmap row [lindex $tv 2] { lmap x $row { expr {$x == 0 ? 0 : ($x == 1 ? 1 : $x * 1.3)} } }]]
set fr [::foldpark::ride::cart_frame $track 0.4]
${S}::seat_car lead $fr 0.6
set world [dict get $fr position]
foreach x {0.3 0.5 -1.0} axis [list [dict get $fr right] [dict get $fr up] [::foldpark::vec::mul [dict get $fr forward] -1]] {
    set world [::foldpark::vec::addscaled $world $axis [expr {$x * 0.6}]]
}
set car [lindex [dict values [vmdkit vmd views [list $cart]]] 0]
testkit near scene_cars_follow_the_track [::foldpark::vec::dist [xform $car {0.3 0.5 -1.0}] [xform [lindex [dict values [vmdkit vmd views [list $t]]] 0] $world]] 0 1e-4
# seated for a ride going on (seen 0), the views are not kept for the watch; seated again, they are
set seen [set ${S}::Seen]
set fr [::foldpark::ride::cart_frame $track 0.45]
${S}::seat_car lead $fr 0.6 0
testkit same scene_cars_seated_unseen [list [expr {[set ${S}::Seen] eq $seen}] [${S}::moved]] {1 1}
${S}::seat_car lead $fr 0.6
testkit same scene_cars_seated_seen [${S}::moved] 0
# one view for every molecule (the rider's, at a tick), as set_views sets it for each
set all [${S}::views]
${S}::set_view $tv
testkit same scene_set_view_everyone [lsort -unique [dict values [${S}::views]]] [list [dict get [${S}::views] $t]]
${S}::set_views $all
${S}::set_views [dict create $t $tv]
testkit same scene_cars_placing_not_redrawn [graphics $cart list] $g0
testkit same scene_cars_placed_shown [molinfo $cart get drawn] 1
${S}::hide
testkit same scene_cars_hidden [lmap c $made { molinfo $c get drawn }] {0 0}
testkit same scene_cars_hidden_kept [graphics $cart list] $g0
${S}::cars pulse
testkit check scene_cars_other_car_redrawn {[graphics $cart list] ne $g0}
testkit same scene_cars_other_car_same_molecules [${S}::cars pulse] $made
set before [kinds $t sphere]
${S}::pair {0 0 0} {5 0 0}
testkit same scene_pair_drawn [list [expr {[kinds $t sphere] - $before}]] {2}
${S}::pair ""
testkit same scene_pair_erased [kinds $t sphere] $before
testkit same scene_top_still [molinfo top] $m

mol delete $t
mol delete [${S}::rails_mol]
# no rails and no source to be seen in: the car hidden, not left in its own view
set kept [set ${S}::Track]
set ${S}::Track {}
set cv [vmdkit vmd views [list $cart]]
${S}::seat_car lead [::foldpark::ride::cart_frame $track 0.5] 0.6
testkit same scene_cars_nowhere_hidden [list [molinfo $cart get drawn] [expr {[vmdkit vmd views [list $cart]] eq $cv}]] {0 1}
set ${S}::Track $kept
mol delete $cart
mol delete $cart2
testkit same scene_cars_owned_gone [lmap k {foldpark/cart foldpark/cart2} { ${S}::Owned $k }] {{} {}}
sandbox check scene_clear_leaves_vmd_as_found {
    ${S}::draw_track $track -color hydro
    ${S}::cars nova
    ${S}::seat_car lead [::foldpark::ride::cart_frame $track 0.5] 0.6
    ${S}::pair {0 0 0} {1 1 1}
    ${S}::clear
}
testkit same scene_set_views_back [${S}::set_views $views] ""
mol delete $other
mol delete $m
testkit done -min 71
