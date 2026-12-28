# T1 · the ride player in VMD 2.1a1, its ticks driven by hand (the timer
# off): boarding sets every molecule's view to the rider's, overview puts
# back the views, the projection and the clips exactly; an open track stops
# at its end; seeking pauses; the source deleted mid-ride, or the track
# rebuilt mid-ride, leaves VMD as it was before boarding.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require vmdkit::sandbox
package require foldpark::chain
package require foldpark::track
package require foldpark::ride
package require foldpark::scene
package require foldpark::player
interp alias {} sandbox {} ::vmdkit::sandbox
testkit begin player
set P ::foldpark::player
set ${P}::Timer 0
set data [file join $::plugintest::repo tests data]
set ::bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]

proc display_state {} { list [display get projection] [display get nearclip] [display get farclip] }
# the views of every molecule but FoldPark's two cars (placed by their own views)
proc views_all {} {
    # (FoldPark's cars and rails, made again when the car or the track's size changes)
    set cars [lmap k {foldpark/cart foldpark/cart2 foldpark/rails} { vmdkit vmd owned $k -host FoldPark }]
    vmdkit vmd views [lmap x [molinfo list] { if {$x in $cars} continue; set x }]
}
# FoldPark's cars deleted (the sections below start without them)
proc cars_gone {} {
    foreach key {foldpark/cart foldpark/cart2} {
        set c [vmdkit vmd owned $key -host FoldPark]
        if {$c ne ""} { mol delete $c }
    }
}
proc wait_idle {} { after 150 {set ::waited 1}; vwait ::waited }
# The rotation's first three rows, their first three numbers.
proc rows {m} { lmap r [lrange [lindex [molinfo $m get rotate_matrix] 0] 0 2] { lrange $r 0 2 } }
proc pose_rows {pose} { list [dict get $pose right] [dict get $pose up] [dict get $pose back] }

set m [mol new [file join $data 1UBQ.pdb] waitfor all]
set track [::foldpark::track::build [::foldpark::chain::structure_of $m] A]
set frames [::foldpark::ride::seat_frames $track]
set tmol [::foldpark::scene::draw_track $track]
mol top $m
display projection Orthographic
display nearclip set 0.5
display farclip set 10
rotate y by 30
set views0 [views_all]
set disp0 [display_state]

testkit err player_board_needs_track {${P}::board} * {FOLDPARK STATE*}
${P}::load_track $track $m
testkit same player_loaded [dict get [${P}::status] state] built
testkit err player_speed_refused {${P}::speed 9} *3.5* {FOLDPARK VALUE*}
testkit err player_camera_refused {${P}::camera sideways} *sideways* {FOLDPARK VALUE*}

set rot ""; set want ""; set during ""
sandbox check player_board_then_overview_leaves_vmd_as_found {
    ${P}::board
    ${P}::tick 0.1
    set st [${P}::status]
    set rot [rows $m]
    set want [pose_rows [::foldpark::ride::cockpit_pose $track $frames [dict get $st u]]]
    set during [display_state]
    ${P}::overview
    wait_idle
} -changes {molecules}
# (the cockpit's lead car: its two molecules, hidden, are all it leaves)
testkit same player_board_leaves_hidden_cars [lmap key {foldpark/cart foldpark/cart2} {
    molinfo [vmdkit vmd owned $key -host FoldPark] get drawn
}] {0 0}
cars_gone
testkit same player_board_riding [dict get $st state] riding
testkit near player_board_sets_view [::foldpark::vec::dist [join $rot] [join $want]] 0 1e-4
testkit same player_board_display [lindex $during 0] Perspective
testkit near player_board_clips [expr {abs([lindex $during 1] - 0.035) + abs([lindex $during 2] - 60)}] 0 1e-6
testkit same player_overview_puts_back_views [views_all] $views0
testkit same player_overview_puts_back_display [display_state] $disp0
testkit same player_overview_state [dict get [${P}::status] state] built

# events heard
set heard {}
set tok [${P}::on [list apply {{event status} { lappend ::heard $event }}]]
${P}::board
${P}::tick 0.05
${P}::pause_ride
testkit same player_paused [dict get [${P}::status] state] paused
set u [dict get [${P}::status] u]
${P}::tick 0.05
testkit same player_paused_still [dict get [${P}::status] u] $u
${P}::resume
testkit same player_resumed [dict get [${P}::status] state] riding
testkit check player_events {"tick" in $heard && "state" in $heard}
${P}::off $tok

# seeking pauses, the camera at the place sought
${P}::seek_to 0.5
set st [${P}::status]
testkit same player_seek_pauses [dict get $st state] paused
testkit near player_seek_u [dict get $st u] 0.5 1e-12
testkit near player_seek_view [::foldpark::vec::dist [join [rows $m]] [join [pose_rows [::foldpark::ride::cockpit_pose $track $frames 0.5]]]] 0 1e-4
testkit check player_seek_label {[dict get $st label] ne "" && [string is integer -strict [dict get $st resIdx]]}

# the chase camera shows the cars (drawn once, placed each tick); overview hides them
${P}::camera chase
${P}::resume
foreach k {1 2 3} { ${P}::tick 0.05 }
set cart [vmdkit vmd owned foldpark/cart -host FoldPark]
set cart2 [vmdkit vmd owned foldpark/cart2 -host FoldPark]
testkit check player_chase_draws_cart {$cart ne "" && [llength [graphics $cart list]] > 0 && [molinfo $cart get drawn]}
set g0 [graphics $cart list]
foreach k {1 2 3} { ${P}::tick 0.05 }
testkit same player_ticks_do_not_redraw [graphics $cart list] $g0
testkit same player_car_default [${P}::car] comet
testkit same player_status_car [dict get [${P}::status] cart] comet
${P}::speed 2.0
testkit same player_speed_set [dict get [${P}::status] speed] 2.0
${P}::overview
testkit same player_chase_overview_hides_cars [list [molinfo $cart get drawn] [molinfo $cart2 get drawn]] {0 0}
testkit same player_chase_overview_views [views_all] $views0
${P}::camera cockpit
${P}::speed 0.65
mol delete $cart
mol delete $cart2

# an open track stops at its end
set open [::foldpark::track::build [::foldpark::chain::structure_of $m] A -closed 0]
${P}::load_track $open $m
${P}::board
${P}::speed 3.5
for {set k 0} {$k < 5000 && [dict get [${P}::status] state] eq "riding"} {incr k} { ${P}::tick 0.1 }
set st [${P}::status]
testkit same player_open_track_stops_at_end [list [dict get $st state] [dict get $st u]] {paused 1.0}
# resumed at its end, it rides again from the start (the website's rewind)
${P}::resume
set st [${P}::status]
testkit check player_open_resume_at_end_rewinds {[dict get $st state] eq "riding" && [dict get $st u] < 0.01}
${P}::pause_ride
${P}::overview
testkit same player_open_overview_views [views_all] $views0

# what a seek and a load tell: the cart moved, a track loaded (prevU back to 0)
set heard {}
set tok [${P}::on [list apply {{event status} { lappend ::heard $event }}]]
${P}::load_track $track $m
${P}::seek_to 0.4
testkit same player_seek_told [lindex $heard end] seek
set heard {}
${P}::load_track $track $m
testkit same player_load_told [lindex $heard end] load
testkit same player_load_resets_prevu [dict get [${P}::status] prevU] 0.0
set heard {}
${P}::camera chase
testkit same player_camera_told [lindex $heard end] camera
${P}::camera cockpit
${P}::off $tok

# boarding in the overview camera: the user's own view and display, not the ride's
${P}::camera overview
${P}::board
set during [display_state]
set viewDuring [dict get [views_all] $m]
${P}::overview
${P}::camera cockpit
testkit same player_board_overview_display $during $disp0
testkit same player_board_overview_view $viewDuring [dict get $views0 $m]
# (the cars it drew: gone, as after the chase section)
mol delete [vmdkit vmd owned foldpark/cart -host FoldPark]
mol delete [vmdkit vmd owned foldpark/cart2 -host FoldPark]

# the track rebuilt mid-ride: the ride stops, overview gives the view from before it
${P}::load_track $track $m
${P}::speed 0.65
set stateAfterLoad ""
sandbox check player_rebuild_while_riding_graphics_only {
    ${P}::board
    foreach k {1 2 3} { ${P}::tick 0.1 }
    set again [::foldpark::track::build [::foldpark::chain::structure_of $m] A -smoothing 0.3]
    ::foldpark::scene::draw_track $again
    ${P}::load_track $again $m
    set stateAfterLoad [dict get [${P}::status] state]
    ${P}::overview
    wait_idle
} -changes {graphics molecules}
testkit same player_rebuild_while_riding_state $stateAfterLoad built
testkit same player_rebuild_while_riding [views_all] $views0
testkit same player_rebuild_while_riding_display [display_state] $disp0
cars_gone

# the source deleted mid-ride
${P}::unload_track
set m2 [mol new [file join $data 1UBQ.pdb] waitfor all]
mol top $m
set t2 [::foldpark::track::build [::foldpark::chain::structure_of $m2] A]
::foldpark::scene::draw_track $t2
set before [views_all]
sandbox check player_delete_midride_only_molecules {
    ${P}::load_track $t2 $m2
    ${P}::board
    ${P}::tick 0.1
    mol delete $m2
    wait_idle
} -changes {molecules}
testkit same player_delete_midride_idle [dict get [${P}::status] state] idle
testkit same player_delete_midride_nothing_owned [vmdkit vmd owned_all -host FoldPark] ""
testkit same player_delete_midride_views [views_all] [dict remove $before $m2 $tmol]
testkit same player_delete_midride_display [display_state] $disp0
testkit same player_delete_midride_no_bgerror $::bgerrors ""
${P}::tick 0.1
testkit same player_tick_after_unload [dict get [${P}::status] state] idle

# cruise: told, in the status, and the speed held at the website's cruise speed
set viewBeforeCruise [dict get [views_all] $m]
::foldpark::scene::draw_track $track
${P}::load_track $track $m
set heard {}
set tok [${P}::on [list apply {{event status} { lappend ::heard $event }}]]
testkit same player_cruise_returns [${P}::cruise 1] 1
testkit same player_cruise_told [lindex $heard end] cruise
testkit same player_cruise_status [dict get [${P}::status] cruise] 1
testkit same player_cruise_query [${P}::cruise] 1
${P}::off $tok
${P}::speed 0.65
${P}::board
set worst 0.0
for {set k 1} {$k <= 120} {incr k} {
    ${P}::tick [expr {1.0 / 60}]
    if {$k > 60} { set worst [expr {max($worst, abs([dict get [${P}::status] v] - 17.5 * 0.65))}] }
}
${P}::overview
testkit near player_cruise_steady $worst 0 1e-9
# paused, the view reset (display resetview, the = key): the watch seats the
# cars again in the track's new view, as a tick would
${P}::board
${P}::camera overview
${P}::tick 0.1
${P}::pause_ride
proc carviews {} { vmdkit vmd views [lmap k {foldpark/cart foldpark/cart2} { vmdkit vmd owned $k -host FoldPark }] }
display resetview
set reset [carviews]
${P}::Watch
set watched [carviews]
${P}::Cars [dict get [${P}::status] u]
testkit check player_paused_reset_cars_moved {$reset ne [carviews]}
testkit same player_paused_watch_seats_cars $watched [carviews]
# paused by a seek, or at an open track's end, the watch runs as after a
# pause (with the timer); a failure in it is logged, never a background
# error, and it stops looking
set ${P}::Timer 1
${P}::resume
${P}::seek_to 0.3
testkit check player_seek_paused_watches {[set ${P}::Watching] ne ""}
${P}::Stop
${P}::load_track $open $m
${P}::board
${P}::speed 3.5
${P}::seek_to 0.995
${P}::Stop
${P}::resume
for {set k 0} {$k < 500 && [dict get [${P}::status] state] eq "riding"} {incr k} { ${P}::tick 0.1 }
testkit check player_open_end_watches {[dict get [${P}::status] state] eq "paused" && [set ${P}::Watching] ne ""}
rename ::foldpark::scene::moved ::fptest_moved
proc ::foldpark::scene::moved {} { error "the view could not be read" }
testkit same player_watch_failure_caught [catch {${P}::Watch}] 0
testkit same player_watch_failure_stops [set ${P}::Watching] ""
rename ::foldpark::scene::moved {}
rename ::fptest_moved ::foldpark::scene::moved
${P}::Stop
set ${P}::Timer 0
${P}::speed 0.65
${P}::load_track $track $m
${P}::camera cockpit
testkit same player_cruise_off [${P}::cruise 0] 0
testkit same player_cruise_off_status [dict get [${P}::status] cruise] 0
testkit err player_cruise_refused {${P}::cruise maybe} *maybe* {FOLDPARK VALUE*}
# a tick asks for little: the track's sample twice (the lead car's place, shared by the
# physics, the camera, the car and the status; the second car's), the kit for no
# molecule, no lassign (VMD's is a script procedure), and it keeps no views for the watch
proc counted {cmds script} {
    foreach c $cmds { set ::counted($c) 0; trace add execution $c enter [list apply {{c args} { incr ::counted($c) }} $c] }
    uplevel 1 $script
    foreach c $cmds { trace remove execution $c enter [list apply {{c args} { incr ::counted($c) }} $c] }
    lmap c $cmds { set ::counted($c) }
}
${P}::board
for {set k 0} {$k < 40} {incr k} { ${P}::tick 0.05 }
set tok [${P}::on {apply {{event status} {}}}]
set ticked ""
testkit same player_tick_asks_for_little [counted {::foldpark::track::sample ::vmdkit::vmd::owned ::foldpark::scene::SeenNow ::lassign} {
    set ticked [${P}::tick 0.05]
}] {2 0 0 0}
${P}::off $tok
testkit same player_tick_returns_status $ticked [${P}::status]
# paused, the watch has the views though no tick kept them, and sees them reset
${P}::pause_ride
testkit same player_pause_has_the_views [::foldpark::scene::moved] 0
display resetview
testkit same player_pause_sees_a_reset [::foldpark::scene::moved] 1
${P}::Watch
testkit same player_pause_seated_again [::foldpark::scene::moved] 0
${P}::overview
# the sample kept is the loaded track's: another track loaded, it is that one's
set kept [${P}::sample_at 0.37]
testkit same player_sample_kept [list [expr {$kept eq [::foldpark::track::sample $track 0.37]}] [expr {[${P}::sample_at 0.37] eq $kept}]] {1 1}
${P}::load_track $open $m
testkit same player_sample_of_the_track_loaded [${P}::sample_at 0.37] [::foldpark::track::sample $open 0.37]
${P}::load_track $track $m
${P}::unload_track
::foldpark::scene::clear
testkit same player_cruise_views_back [dict get [views_all] $m] $viewBeforeCruise
testkit same player_cruise_display_back [display_state] $disp0
mol delete $m
testkit done -min 67
