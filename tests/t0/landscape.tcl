# T0 · the landscape: the website's scenery in world space, from the
# website's own numbers (tests/fixtures/scenery.json, written by
# tools/reference_scenery.mjs, and scenery_sky.json by tools/panoramas.py):
# the seeded random numbers, the unit shapes, every shape of Aurora, Reef
# and Nebula, the eclipse's stars and the cells, the park's fit, the skies.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark::vec
package require foldpark::landscape
namespace import ::foldpark::vec::*
testkit begin landscape
set L ::foldpark::landscape
set sc [::fptest::json scenery.json]
set skyRef [::fptest::json scenery_sky.json]
set unit {center {0 0 0} radius 60 size 1}

# --- names --------------------------------------------------------------------------------
testkit same landscape_names [${L}::names] {off cellular eclipse aurora reef nebula night black day lab}
testkit same landscape_labels [${L}::labels] [list {*}{off Off cellular {Cellular Drift} eclipse {Solar Eclipse}
    aurora {Aurora Fjord} reef {Twilight Reef} nebula {Nebula Observatory}
    night {Bioluminescent Night} black {Black studio} day {Sunny Theme Park} lab {Clean Lab}}]

# --- the website's seeded random numbers --------------------------------------------------
foreach seed {29352 48253 9385 75712 6385 50816} {
    set r [${L}::random $seed]
    set mine {}
    for {set k 0} {$k < 8} {incr k} { lappend mine [{*}$r] }
    ${L}::forget $r
    testkit same landscape_random_$seed [::fptest::maxdiff [list $mine] [list [dict get $sc random seed$seed]]] 0.0
}

# --- the unit shapes ----------------------------------------------------------------------
# (three keeps a geometry's corners in 32-bit floats: the website's
# icosahedron is good to about 1e-8)
testkit near landscape_icosahedron [::fptest::maxdiff [${L}::corners rock] [dict get $sc icosahedron]] 0 1e-7
testkit near landscape_box [::fptest::maxdiff [${L}::corners crate] [dict get $sc box]] 0 1e-12
testkit err landscape_corners_unknown {${L}::corners pyramid} *pyramid* {FOLDPARK VALUE*}

# --- every shape of the three pictured settings -------------------------------------------
foreach theme {aurora reef nebula} {
    set mine [${L}::batch $theme]
    set ref [dict get $sc shapes $theme]
    testkit same landscape_shapes_${theme}_count [llength $mine] [llength $ref]
    testkit same landscape_shapes_${theme}_kinds [lmap s $mine {dict get $s kind}] [lmap s $ref {dict get $s kind}]
    testkit same landscape_shapes_${theme}_colours [lmap s $mine {dict get $s color}] [lmap s $ref {dict get $s color}]
    foreach key {position quaternion scale} {
        testkit near landscape_shapes_${theme}_$key \
            [::fptest::maxdiff [lmap s $mine {dict get $s $key}] [lmap s $ref {dict get $s $key}]] 0 1e-9
    }
}

# A shape's corner: q·(s∘v) + p.
proc placed {shape v} {
    lassign [dict get $shape scale] sx sy sz
    lassign $v x y z
    add [q_rotate [dict get $shape quaternion] [list [expr {$sx * $x}] [expr {$sy * $y}] [expr {$sz * $z}]]] \
        [dict get $shape position]
}

set rock [lindex [dict get $sc shapes aurora] 0]
set items [${L}::shape_items $rock]
testkit same landscape_items_rock_count [llength $items] 20
testkit same landscape_items_rock_kind [lsort -unique [lmap it $items {lindex $it 0}]] triangle
testkit same landscape_items_rock_colour [lsort -unique [lmap it $items {lindex $it 1}]] [list [dict get $rock color]]
set got {}
foreach it $items { lappend got {*}[lrange $it 2 4] }
testkit near landscape_items_rock [::fptest::maxdiff $got [lmap v [${L}::corners rock] {placed $rock $v}]] 0 1e-9

set crate [lindex [lmap s [dict get $sc shapes nebula] { if {[dict get $s kind] ne "crate"} continue; set s }] 0]
set items [${L}::shape_items $crate]
set got {}
foreach it $items { lappend got {*}[lrange $it 2 4] }
testkit same landscape_items_crate_count [llength $items] 12
testkit near landscape_items_crate [::fptest::maxdiff $got [lmap v [dict get $sc box] {placed $crate $v}]] 0 1e-9

set rod [lindex [lmap s [dict get $sc shapes reef] { if {[dict get $s kind] ne "rod"} continue; set s }] 0]
set items [${L}::shape_items $rod]
testkit same landscape_items_rod_count [llength $items] 1
lassign [lindex $items 0] kind colour p1 p2 radius
testkit same landscape_items_rod_kind $kind cylinder
testkit near landscape_items_rod [::fptest::maxdiff [list $p1 $p2] [list [placed $rod {0 -0.5 0}] [placed $rod {0 0.5 0}]]] 0 1e-9
testkit near landscape_items_rod_radius $radius [expr {0.8 * [lindex [dict get $rod scale] 0]}] 1e-12

set hoop [lindex [lmap s [dict get $sc shapes nebula] { if {[dict get $s kind] ne "hoop"} continue; set s }] 0]
set items [${L}::shape_items $hoop]
set s [lindex [dict get $hoop scale] 0]
testkit same landscape_items_hoop_count [llength $items] 48
testkit same landscape_items_hoop_kind [lsort -unique [lmap it $items {lindex $it 0}]] cylinder
testkit near landscape_items_hoop_radius [::fptest::maxdiff [list [lmap it $items {lindex $it 4}]] \
    [list [lrepeat 48 [expr {0.035 * $s}]]]] 0 1e-12
set want {}
for {set k 0} {$k < 48} {incr k} {
    set a [expr {2 * acos(-1) * $k / 48}]
    set b [expr {2 * acos(-1) * (($k + 1) % 48) / 48}]
    lappend want [placed $hoop [list [expr {cos($a)}] [expr {sin($a)}] 0]] [placed $hoop [list [expr {cos($b)}] [expr {sin($b)}] 0]]
}
set got {}
foreach it $items { lappend got {*}[lrange $it 2 3] }
testkit near landscape_items_hoop [::fptest::maxdiff $got $want] 0 1e-9

# --- the eclipse's stars and sun, the cells -----------------------------------------------
set stars [${L}::eclipse_stars]
set ref [dict get $sc eclipse stars]
testkit same landscape_eclipse_count [llength $stars] 3300
testkit near landscape_eclipse_directions [::fptest::maxdiff [lmap s $stars {dict get $s d}] [lmap s $ref {dict get $s d}]] 0 1e-6
testkit near landscape_eclipse_light [::fptest::maxdiff [lmap s $stars {dict get $s light}] [lmap s $ref {dict get $s light}]] 0 1e-6
testkit near landscape_eclipse_sun [::fptest::maxdiff [list [${L}::eclipse_sun]] [list [dict get $sc eclipse sun]]] 0 1e-12

set sun [dict get $sc eclipse sun]
set shown 0
foreach s $ref {
    lassign [dict get $s d] x y z
    lassign [dict get $s light] bright tint
    set b [expr {$bright * [smoothstep $y 0.09 0.33] * [smoothstep [dist [dict get $s d] $sun] 0.11 0.20]}]
    if {$b > 0.15} { incr shown }
}
set park {center {10 20 30} radius 120 size 2}
set items [${L}::shapes eclipse $park]
set points [lmap it $items { if {[lindex $it 0] ne "point"} continue; set it }]
testkit same landscape_eclipse_shown [llength $points] $shown
set R [expr {600 * 2}]
testkit check landscape_eclipse_at_horizon {[::fptest::maxdiff [list [lmap p $points {dist [lindex $p 2] {10 20 30}}]] \
    [list [lrepeat [llength $points] $R]]] < 1e-6}
testkit same landscape_eclipse_star_colours [lsort -unique [lmap p $points {lindex $p 1}]] [list #8ab8ff #ffd4ab]
set suns [lmap it $items { if {[lindex $it 0] ne "sphere"} continue; set it }]
testkit same landscape_eclipse_one_sun [llength $suns] 1
lassign [lindex $suns 0] kind colour centre radius material
testkit same landscape_eclipse_sun_colour $colour #0a0921
testkit near landscape_eclipse_sun_place [::fptest::maxdiff [list $centre] [list [add {10 20 30} [mul $sun $R]]]] 0 1e-9
testkit near landscape_eclipse_sun_radius $radius [expr {$R * 0.076}] 1e-9
set glows [lmap it $items { if {[lindex $it 0] ne "disc"} continue; set it }]
testkit same landscape_eclipse_glows [lmap g $glows {lindex $g 1}] [list #ff9a57 #ff9a57 #ff9a57]
testkit near landscape_eclipse_glow_radii [::fptest::maxdiff [list [lmap g $glows {lindex $g 3}]] \
    [list [lmap f {1.15 1.4 1.8} {expr {$f * $R * 0.076}}]]] 0 1e-9
testkit near landscape_eclipse_glow_faces_park [::fptest::maxdiff [lmap g $glows {lindex $g 6}] \
    [lrepeat 3 [mul $sun -1]]] 0 1e-9

set cells [${L}::cells]
set ref [dict get $sc cellular cells]
testkit same landscape_cellular_count [llength $cells] 97
foreach key {d tint} {
    testkit near landscape_cellular_$key [::fptest::maxdiff [lmap c $cells {dict get $c $key}] [lmap c $ref {dict get $c $key}]] 0 1e-6
}
testkit near landscape_cellular_radius [::fptest::maxdiff [list [lmap c $cells {dict get $c radius}]] \
    [list [lmap c $ref {dict get $c radius}]]] 0 1e-6
set particles [${L}::particles 1500]
set ref [dict get $sc cellular particles]
foreach key {d tint} {
    testkit near landscape_particles_$key [::fptest::maxdiff [lmap c $particles {dict get $c $key}] [lmap c $ref {dict get $c $key}]] 0 1e-6
}
set items [${L}::shapes cellular $park]
set spheres [lmap it $items { if {[lindex $it 0] ne "sphere"} continue; set it }]
testkit same landscape_cellular_spheres [llength $spheres] 97
testkit near landscape_cellular_sphere_radii [::fptest::maxdiff [list [lmap s $spheres {lindex $s 3}]] \
    [list [lmap c $cells {expr {$R * [dict get $c radius]}}]]] 0 1e-9
testkit same landscape_cellular_translucent [lsort -unique [lmap s $spheres {lindex $s 4}]] floor
testkit same landscape_cellular_points [llength [lmap it $items { if {[lindex $it 0] ne "point"} continue; set it }]] 1500
testkit check landscape_cellular_four_shades {[llength [${L}::colours $items]] <= 4}

# --- the night's stars ----------------------------------------------------------------------
set night [${L}::shapes night $unit]
set nstars [lmap it $night { if {[lindex $it 0] ne "point"} continue; set it }]
testkit same landscape_night_stars [llength $nstars] 1400
set far [lmap p $nstars {dist [lindex $p 2] {0 0 0}}]
testkit check landscape_night_stars_dome {[tcl::mathfunc::min {*}$far] >= 420 && [tcl::mathfunc::max {*}$far] <= 600}
testkit same landscape_night_stars_seeded [${L}::shapes night $park] $night
testkit same landscape_night_ground [lmap it $night { if {[lindex $it 0] ne "disc"} continue; set it }] \
    {{disc #080d1f {0 0 0} 650 64 opaque {0 1 0}}}
testkit same landscape_night_grid [llength [lmap it $night { if {[lindex $it 0] ne "line"} continue; set it }]] 106

# --- the park and the fit -----------------------------------------------------------------
set p [${L}::park {points {{0 0 0} {10 4 2} {-6 2 8}}}]
testkit near landscape_park_center [::fptest::maxdiff [list [dict get $p center]] {{2 2 4}}] 0 1e-12
testkit near landscape_park_radius [dict get $p radius] 10.4 1e-12
testkit same landscape_park_size [dict get $p size] 1
set p [${L}::park {points {{0 0 0} {600 0 0}}}]
testkit near landscape_park_big [dict get $p size] 6.5 1e-12

set local {}
foreach s [${L}::batch aurora] { lappend local {*}[${L}::shape_items $s] }
set fitted [${L}::shapes aurora {center {5 7 -3} radius 240 size 2}]
set t0 [lindex $local 0]
set t1 [lindex $fitted 0]
testkit near landscape_fit [::fptest::maxdiff [lrange $t1 2 4] \
    [lmap v [lrange $t0 2 4] {add [mul $v 2] {5 0 -3}}]] 0 1e-9
set floor [lindex $fitted end]
testkit same landscape_fit_floor [lrange $floor 0 1] {disc #254755}
testkit near landscape_fit_floor_place [::fptest::maxdiff [list [lindex $floor 2]] {{5 -0.28 -3}}] 0 1e-12
testkit same landscape_fit_floor_rest [lrange $floor 3 end] {1200 72 floor {0 1 0}}
testkit same landscape_colours [${L}::colours $fitted] [list #304957 #758d99 #254755]

# --- the skies ----------------------------------------------------------------------------
foreach {name want} [list \
    cellular {background #080d27 top #080d27 bottom #191642 fog #191642 density 0.00065 picture {}} \
    eclipse {background #0a0921 top #0a0921 bottom #231526 fog #231526 density 0.00057 picture {}} \
    aurora [list background #608295 top [dict get $skyRef aurora top] bottom [dict get $skyRef aurora horizon] \
        fog #608295 density 0.00072 picture aurora-panorama.jpg] \
    reef [list background #437e8e top [dict get $skyRef reef top] bottom [dict get $skyRef reef horizon] \
        fog #437e8e density 0.00072 picture reef-panorama.jpg] \
    nebula [list background #0d142d top [dict get $skyRef nebula top] bottom [dict get $skyRef nebula horizon] \
        fog #0d142d density 0.00072 picture nebula-panorama.jpg] \
    night {background #050816 top {} bottom {} fog #050816 density 0.0019 picture {}} \
    black {background #000000 top {} bottom {} fog {} density 0 picture {}} \
    day {background #7dd3fc top #7dd3fc bottom #bae6fd fog #bae6fd density 0.0018 picture {}} \
    lab {background #0f172a top {} bottom {} fog #0f172a density 0.0015 picture {}} \
    off {background {} top {} bottom {} fog {} density 0 picture {}}] {
    set got [${L}::sky $name]
    testkit same landscape_sky_${name}_keys [lsort [dict keys $got]] {background bottom density fog picture top}
    testkit same landscape_sky_$name [dict remove $got density] [dict remove $want density]
    testkit near landscape_sky_${name}_density [dict get $got density] [dict get $want density] 1e-15
}
testkit near landscape_sky_density_size [dict get [${L}::sky aurora 2] density] [expr {0.00072 / 2}] 1e-15
testkit near landscape_sky_day_not_sized [dict get [${L}::sky day 2] density] 0.0018 1e-15
testkit err landscape_sky_unknown {${L}::sky mars} *mars* {FOLDPARK VALUE*}

# --- every setting, and off ---------------------------------------------------------------
foreach name [${L}::names] {
    foreach size {1 6.5} {
        set n [llength [${L}::shapes $name [dict create center {0 0 0} radius [expr {60 * $size}] size $size]]]
        testkit check landscape_counts_${name}_$size {$n < 20000}
    }
    testkit check landscape_colours_${name} {[llength [${L}::colours [${L}::shapes $name $unit]]] <= 12}
}
testkit same landscape_off [${L}::shapes off $unit] {}
testkit same landscape_black [${L}::shapes black $unit] {}
testkit err landscape_shapes_unknown {${L}::shapes mars $unit} *mars* {FOLDPARK VALUE*}
testkit done -min 148
