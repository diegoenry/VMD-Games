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
set data [file join $::plugintest::root tests data]

# The graphics of molecule t: a list of what each object is (cylinder, color …) and its words.
proc drawn {t} { lmap id [graphics $t list] { graphics $t info $id } }
proc kinds {t kind} { llength [lsearch -all -index 0 [drawn $t] $kind] }

set m [mol new [file join $data 1MBN.pdb] waitfor all]
set other [mol new [file join $data 1UBQ.pdb] waitfor all]
mol top $m
set views [${S}::views]
set track [::foldpark::track::build [::foldpark::chain::structure_of $m] A]
set t ""
sandbox check scene_draw_1mbn_only_adds_a_molecule { set t [${S}::draw_track $track] } -changes {molecules}
testkit same scene_draw_1mbn_name [lindex [molinfo $t get name] 0] "FoldPark track 1MBN.pdb:chain A"
testkit same scene_draw_1mbn_top [molinfo top] $m
testkit same scene_draw_1mbn_views [dict remove [${S}::views] $t] $views
testkit same scene_draw_1mbn_view_copied [dict get [${S}::views] $t] [dict get $views $m]
set M [dict get $track M]
set step [expr {max(1, $M / 600)}]
set nodes [expr {($M + $step - 1) / $step}]
set segments $nodes   ;# closed: the last node joins the first
set ties [expr {($segments + 1) / 2}]
# two rails, the central rail and a tie each two segments, two struts a tie
testkit same scene_draw_1mbn_cylinders [kinds $t cylinder] [expr {3 * $segments + 3 * $ties}]
# The cylinders of radius r: their two ends.
proc cylinders {t r} {
    set out {}
    foreach d [drawn $t] {
        if {[lindex $d 0] ne "cylinder"} continue
        if {abs([lindex $d [expr {[lsearch -exact $d radius] + 1}]] - $r) < 1e-6} { lappend out [lrange $d 1 2] }
    }
    return $out
}
set spine [cylinders $t 0.2]
testkit same scene_spine_segments [llength $spine] $segments
set p0 [::foldpark::track::to_angstrom $track [lindex [dict get $track points] 0]]
set n0 [lindex [dict get $track normals] 0]
testkit near scene_spine_below_the_centre [::fptest::maxdiff [lindex $spine 0 0] [lmap c $p0 n $n0 { expr {$c - 0.455 * $n} }]] 0 1e-3
testkit same scene_spine_struts [llength [cylinders $t 0.05]] [expr {2 * $ties}]
# (graphics info gives a colour by its index)
foreach c {magenta cyan white silver} { set idx($c) [colorinfo index $c] }
set colours [lmap d [drawn $t] { if {[lindex $d 0] ne "color"} continue; lindex $d 1 }]
testkit same scene_draw_1mbn_ss_colours [lsort -unique -integer $colours] [lsort -integer [list $idx(magenta) $idx(cyan) $idx(white) $idx(silver)]]
testkit check scene_draw_1mbn_colours_change {[lsearch -all [lmap a [lrange $colours 0 end-1] b [lrange $colours 1 end] {expr {$a eq $b}}] 1] eq ""}

set again ""
sandbox check scene_rebuild_reuses_graphics_only { set again [${S}::draw_track $track -color rainbow] } -changes {graphics}
testkit same scene_rebuild_reuses $again $t

sandbox check scene_recolor_bfactor_graphics_only { ${S}::recolor bfactor } -changes {graphics}
set colours [lmap d [drawn $t] { if {[lindex $d 0] ne "color"} continue; lindex $d 1 }]
testkit check scene_recolor_bfactor_no_magenta {$idx(magenta) ni $colours}
set ids [lmap c $colours { if {$c == $idx(white) || $c == $idx(silver)} continue; set c }]
testkit check scene_recolor_bfactor_ids {[llength $ids] > 10 && [tcl::mathfunc::min {*}$ids] >= 33 && [tcl::mathfunc::max {*}$ids] <= 1056}
testkit check scene_recolor_bfactor_lift {$idx(silver) in $colours}

# the central rail left out with -spine 0 (it reads better from afar); a
# recolour keeps the choice; anything but a boolean refused
${S}::draw_track $track -spine 0
testkit same scene_no_spine_cylinders [kinds $t cylinder] [expr {2 * $segments + $ties}]
${S}::recolor rainbow
testkit same scene_no_spine_recolor_keeps [kinds $t cylinder] [expr {2 * $segments + $ties}]
${S}::draw_track $track
testkit same scene_spine_default_again [kinds $t cylinder] [expr {3 * $segments + 3 * $ties}]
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

# the cart, in a molecule of its own; the pair line in the track's
set frames [::foldpark::ride::seat_frames $track]
set cart ""
sandbox check scene_cart_adds_its_molecule { set cart [${S}::cart [::foldpark::ride::cart_frame $track 0.25]] } -changes {molecules}
testkit same scene_cart_name [lindex [molinfo $cart get name] 0] "FoldPark cart"
testkit same scene_cart_shapes [list [kinds $cart cylinder] [kinds $cart sphere]] {1 5}
${S}::cart [::foldpark::ride::cart_frame $track 0.30]
testkit same scene_cart_redrawn [list [kinds $cart cylinder] [kinds $cart sphere]] {1 5}
${S}::cart ""
testkit same scene_cart_erased [drawn $cart] ""
set before [kinds $t sphere]
${S}::pair {0 0 0} {5 0 0}
testkit same scene_pair_drawn [list [expr {[kinds $t sphere] - $before}]] {2}
${S}::pair ""
testkit same scene_pair_erased [kinds $t sphere] $before
testkit same scene_top_still [molinfo top] $m

mol delete $t
mol delete $cart
sandbox check scene_clear_leaves_vmd_as_found {
    ${S}::draw_track $track -color hydro
    ${S}::cart [::foldpark::ride::cart_frame $track 0.5]
    ${S}::pair {0 0 0} {1 1 1}
    ${S}::clear
}
testkit same scene_set_views_back [${S}::set_views $views] ""
mol delete $other
mol delete $m
testkit done -min 43
