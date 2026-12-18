# T1 · the scenery in VMD (the VMD of feature/background-images, or any
# VMD): a setting drawn over the track's park with its sky, fog and colours;
# Off, a switch, a deleted molecule and clear put back the display, the
# borrowed colours and the material exactly as the user had them; a setting
# chosen before any track drawn when one is built; a big park refitted and
# reached by the ride's far clip; the fog following the camera.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark
testkit begin scenery
set S ::foldpark::scenery
set P ::foldpark::player
set ${P}::Timer 0
set data [file join $::plugintest::root tests data]
set ::bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]
proc wait_idle {} { after 150 {set ::waited 1}; vwait ::waited }
set IDS {17 18 19 20 21 22 23 24 25 26 28 29 30 31 32}
set feature [expr {![catch {display get backgroundmode}]}]
set NOFEATURE "needs the VMD of feature/background-images (display backgroundmode)"
set sky [::fptest::json scenery_sky.json]

# Everything the scenery may change, as VMD gives it.
proc kept_state {} {
    global IDS feature
    set st [dict create]
    foreach c {Background BackgroundTop BackgroundBot} { dict set st $c [colorinfo category Display $c] }
    dict set st gradient [display get backgroundgradient]
    if {$feature} {
        foreach k {backgroundmode backgroundimage backgroundrotation backgroundyaw} { dict set st $k [display get $k] }
    }
    foreach k {depthcue cuemode cuedensity} { dict set st $k [display get $k] }
    foreach id $IDS { dict set st rgb$id [colorinfo rgb $id] }
    dict set st materials [material list]
    return $st
}
# The rgb of the colour a Display item shows, as #rrggbb.
proc shown {item} {
    set id [colorinfo index [colorinfo category Display $item]]
    format #%02x%02x%02x {*}[lmap c [colorinfo rgb $id] { expr {round($c * 255)} }]
}
proc rgb_of {hex} { lmap k {1 3 5} { expr {[scan [string range $hex $k [expr {$k + 1}]] %x] / 255.0} } }
proc off_by {item hex} {
    set id [colorinfo index [colorinfo category Display $item]]
    ::fptest::maxdiff [colorinfo rgb $id] [rgb_of $hex]
}
proc scenery_mol {} { vmdkit vmd owned scenery -host FoldPark }
proc source_scale {m} { lindex [lindex [molinfo $m get scale_matrix] 0] 0 0 }

# The user's own display, set before any scenery.
set m [mol new [file join $data 1MBN.pdb] waitfor all]
display depthcue off
display cuemode Linear
display cuedensity 0.25
color Display Background white
display backgroundgradient off
color change rgb 23 0.1 0.2 0.3
set before [kept_state]
set rgb23 [colorinfo rgb 23]

# --- chosen before any track ----------------------------------------------------------------
testkit same scenery_default [foldpark scenery] off
testkit same scenery_before_build_name [foldpark scenery reef] reef
testkit same scenery_before_build_unchanged [kept_state] $before
testkit same scenery_before_build_nothing_drawn [scenery_mol] ""
testkit near scenery_before_build_reach [${S}::reach] 0 0
set t [foldpark build -mol $m]
set view0 [dict get [vmdkit vmd views [list $m]] $m]
testkit check scenery_before_build_drawn {[scenery_mol] ne ""}

# --- drawn ----------------------------------------------------------------------------------
set sm [scenery_mol]
testkit same scenery_draws_name [lindex [molinfo $sm get name] 0] "FoldPark scenery"
testkit check scenery_draws_objects {[llength [graphics $sm list]] >= 1000}
testkit same scenery_draws_depthcue [display get depthcue] on
testkit same scenery_draws_cuemode [display get cuemode] Exp2
testkit check scenery_draws_background_borrowed {[colorinfo index [colorinfo category Display Background]] in $IDS}
testkit near scenery_draws_background_rgb [off_by Background #437e8e] 0 [expr {0.5 / 255}]
testkit check scenery_draws_reach {[${S}::reach] > 0}
# matte, as the website's grounds and shapes: no highlight where the camera looks straight down
set mats [lsort -unique [lmap id [graphics $sm list] {
    set d [graphics $sm info $id]
    if {[lindex $d 0] ne "material"} continue
    # (graphics info gives a material by its place in material list)
    lindex [material list] [lindex $d 1]
}]]
testkit same scenery_draws_matte $mats {Diffuse FoldParkFloor}
testkit near scenery_draws_floor_matte [lindex [material settings FoldParkFloor] 1] 0 1e-6
# the README names the borrowed colours as VMD names them
set readme [vmdkit files read_text [file join [file dirname [file dirname [file dirname [file normalize [info script]]]]] README.md]]
set names [lmap id {17 26 28 32} { lindex [colorinfo colors] $id }]
set said "([lindex $names 0] to [lindex $names 1], [lindex $names 2] to [lindex $names 3])"
testkit same scenery_readme_colour_names [expr {[string first $said [string map {"\n  " " "} $readme]] >= 0}] 1
testkit same scenery_draws_top_kept [molinfo top] $m
testkit same scenery_draws_views_kept [dict get [vmdkit vmd views [list $m]] $m] $view0

# --- the panorama ---------------------------------------------------------------------------
set pictures [set ${S}::Pictures]
if {$feature} {
    testkit same scenery_panorama_sky [${S}::sky] panorama
    testkit same scenery_panorama_mode [display get backgroundmode] panorama
    testkit same scenery_panorama_image [display get backgroundimage] [file join $pictures reef-panorama.jpg]
    testkit same scenery_panorama_rotation [display get backgroundrotation] follow
    testkit near scenery_panorama_yaw [display get backgroundyaw] 0 1e-9
    foldpark scenery aurora
    testkit same scenery_panorama_swaps [display get backgroundimage] [file join $pictures aurora-panorama.jpg]
    testkit same scenery_panorama_swaps_mode [display get backgroundmode] panorama
    foldpark scenery day
    testkit same scenery_panorama_day_mode [display get backgroundmode] gradient
    testkit same scenery_panorama_day_sky [${S}::sky] gradient
} else {
    foreach n {scenery_panorama_sky scenery_panorama_mode scenery_panorama_image scenery_panorama_rotation
        scenery_panorama_yaw scenery_panorama_swaps scenery_panorama_swaps_mode scenery_panorama_day_mode
        scenery_panorama_day_sky} {
        testkit skip $n $NOFEATURE
    }
}

# --- the panorama's fallback: its two sky colours ------------------------------------------
set ${S}::Pictures [file join $data no-such-directory]
testkit same scenery_panorama_fallback_returns [foldpark scenery reef] reef
testkit same scenery_panorama_fallback_sky [${S}::sky] gradient
testkit same scenery_panorama_fallback_gradient [display get backgroundgradient] on
testkit near scenery_panorama_fallback_top [off_by BackgroundTop [dict get $sky reef top]] 0 [expr {0.5 / 255}]
testkit near scenery_panorama_fallback_bottom [off_by BackgroundBot [dict get $sky reef horizon]] 0 [expr {0.5 / 255}]
set ${S}::Pictures $pictures
set ${S}::Panorama 0
foldpark scenery nebula
testkit same scenery_panorama_fallback_without_feature [${S}::sky] gradient
testkit near scenery_panorama_fallback_without_feature_top [off_by BackgroundTop [dict get $sky nebula top]] 0 [expr {0.5 / 255}]
set ${S}::Panorama $feature

# --- a flat sky -----------------------------------------------------------------------------
foldpark scenery night
testkit same scenery_flat_sky [${S}::sky] flat
testkit same scenery_flat_sky_gradient [display get backgroundgradient] off
testkit near scenery_flat_sky_background [off_by Background #050816] 0 [expr {0.5 / 255}]

# --- off, after a series of settings: the user's display as it was before the first ---------
foldpark scenery reef
foldpark scenery nebula
testkit same scenery_off_returns [foldpark scenery off] off
testkit same scenery_switch_then_off_original [kept_state] $before
testkit same scenery_user_colour_kept [colorinfo rgb 23] $rgb23
testkit same scenery_off_puts_back_molecule [scenery_mol] ""
testkit same scenery_off_puts_back_views [dict get [vmdkit vmd views [list $m]] $m] $view0
testkit same scenery_off_sky [${S}::sky] ""
testkit near scenery_off_reach [${S}::reach] 0 0
testkit same scenery_off_name [foldpark scenery] off

# --- the user's own background picture -----------------------------------------------------
if {$feature} {
    set theirs [file join $pictures aurora-panorama.jpg]
    display backgroundimage $theirs
    display backgroundmode image
    display backgroundyaw 30
    set mine [kept_state]
    foldpark scenery nebula
    foldpark scenery off
    testkit same scenery_user_background_kept [lmap k {backgroundmode backgroundimage backgroundyaw} {display get $k}] \
        [list image $theirs 30.000000]
    testkit same scenery_user_background_all_kept [kept_state] $mine
    display backgroundimage ""
    display backgroundyaw 0
    testkit same scenery_user_background_reset [kept_state] $before
} else {
    foreach n {scenery_user_background_kept scenery_user_background_all_kept scenery_user_background_reset} {
        testkit skip $n $NOFEATURE
    }
}

# --- an unknown setting ---------------------------------------------------------------------
foldpark scenery aurora
set drawn [kept_state]
testkit err scenery_bad_name {foldpark scenery mars} *mars* {FOLDPARK VALUE*}
testkit same scenery_bad_name_unchanged [kept_state] $drawn
testkit same scenery_bad_name_kept_name [foldpark scenery] aurora

# --- the fog follows the camera -------------------------------------------------------------
foldpark scenery reef
set size [dict get [::foldpark::landscape::park [::foldpark::player::track]] size]
foldpark ride
testkit near scenery_fog_follows_camera [display get cuedensity] [expr {0.00072 / $size * 1.65 / 0.18}] 1e-6
set far [expr {max(60, 1.1 * 0.18 * [${S}::reach])}]
testkit near scenery_ride_farclip [display get farclip] $far [expr {1e-6 * $far}]
foldpark camera overview
testkit near scenery_fog_follows_camera_overview [display get cuedensity] \
    [expr {0.00072 / $size * 1.65 / [source_scale $m]}] 1e-6
foldpark camera cockpit
foldpark overview
testkit near scenery_fog_follows_camera_left [display get cuedensity] \
    [expr {0.00072 / $size * 1.65 / [source_scale $m]}] 1e-6

# --- the scenery molecule deleted by the user ----------------------------------------------
mol delete [scenery_mol]
wait_idle
testkit same scenery_molecule_deleted [kept_state] $before
testkit same scenery_molecule_deleted_name [foldpark scenery] off
foldpark scenery reef
testkit check scenery_molecule_deleted_again {[scenery_mol] ne ""}

# --- the source fixed, the rest turned: the scenery stays with the track -------------------
# (a switch then, and a scenery chosen during a ride, seen in the track's view)
proc view_of {x} { dict get [vmdkit vmd views [list $x]] $x }
set tm [vmdkit vmd owned foldpark/track -host FoldPark]
set unturned [vmdkit vmd views [molinfo list]]
mol fix $m
rotate y by 40
mol free $m
foldpark scenery nebula
testkit same scenery_switch_in_the_tracks_view [view_of [scenery_mol]] [view_of $tm]
foldpark scenery off
foldpark ride
${P}::tick 0.05
foldpark scenery reef
foldpark overview
testkit same scenery_ride_in_the_tracks_view [view_of [scenery_mol]] [view_of $tm]
::foldpark::scene::set_views [dict filter $unturned script {k v} { expr {$k in [molinfo list]} }]

# --- the source deleted mid-ride ------------------------------------------------------------
foldpark ride
for {set k 0} {$k < 10} {incr k} { ${P}::tick 0.05 }
mol delete $m
wait_idle
testkit same scenery_source_deleted [kept_state] $before
testkit same scenery_source_deleted_molecule [scenery_mol] ""
testkit same scenery_source_deleted_name [foldpark scenery] reef
testkit same scenery_source_deleted_state [dict get [foldpark status] state] idle

# --- a big park: 20 copies of 1MBN side by side ---------------------------------------------
set m [mol new [file join $data 1MBN.pdb] waitfor all]
foldpark build -mol $m
set small [${S}::reach]
set s [::fptest::structure 1MBN_A_s62_c]
set c [lindex [dict get $s chains] 0]
set big {}
for {set k 0} {$k < 20} {incr k} {
    foreach r [dict get $c residues] {
        dict set r x [expr {[dict get $r x] + 40.0 * ($k % 5)}]
        dict set r y [expr {[dict get $r y] + 40.0 * ($k / 5)}]
        lappend big $r
    }
}
dict set c residues $big
set bigtrack [::foldpark::track::build [dict create center {0 0 0} chains [list $c]] A]
::foldpark::scene::draw_track $bigtrack
${P}::load_track $bigtrack $m
set reach [${S}::reach]
testkit check scenery_refits_big_park {$reach > 2 * $small}
testkit check scenery_refits_big_park_size {[dict get [::foldpark::landscape::park $bigtrack] size] > 1}
${P}::board
set far [expr {1.1 * 0.18 * $reach}]
testkit check scenery_refits_big_park_far {$far > 60}
testkit near scenery_refits_big_park_farclip [display get farclip] $far [expr {1e-6 * $far}]
${P}::overview

# --- foldpark clear -------------------------------------------------------------------------
foldpark clear
testkit same scenery_clear [kept_state] $before
testkit same scenery_clear_name [foldpark scenery] off
testkit same scenery_clear_molecule [scenery_mol] ""
mol delete $m

color change rgb 23 {*}$rgb23
testkit same scenery_no_bgerror $::bgerrors {}
testkit done -min 72
