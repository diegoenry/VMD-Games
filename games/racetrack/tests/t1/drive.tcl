# T1 · driving in VMD (lib/drive.tcl): the lights, the car under the keys, laps
# and the finish, the views, projection and clips put back exactly, what only a
# drive needs gone after it, the source deleted mid-race, the soft road redrawn
# alone, the overview camera leaving the user's view, a FoldPark ride ended first.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require racetrack
testkit begin drive
set data [file join $::plugintest::root tests data]
set ::racetrack::drive::Timer 0
set ::bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]
proc display_now {} { list [display get projection] [display get nearclip] [display get farclip] }
proc steps {n {dt 0.016}} { for {set k 0} {$k < $n} {incr k} { ::racetrack::drive::step $dt } }
proc st {key} { dict get [racetrack status] $key }
proc owned {} { lsort [dict keys [vmdkit vmd owned_all -host RaceTrack]] }
proc start {} { racetrack drive; steps 190 }

set ubq [mol new [file join $data 1UBQ.pdb] waitfor all]
set other [mol new [file join $data 1MBN.pdb] waitfor all]
mol top $ubq
testkit err "drive_state: no circuit" { racetrack drive } "*build one first*" {RACETRACK STATE*}
racetrack build -mol $ubq -flex none
set mols [list $ubq $other [::racetrack::road::mol_of road]]
set views [vmdkit vmd views $mols]
set disp [display_now]
testkit same "drive_state: ready after a build" [st state] ready
testkit same "drive_only_molecules: the road alone" [owned] racetrack/road

# the lights: 3 s, the throttle dead
racetrack input throttle on
racetrack drive
testkit same "drive_lights: waiting" [list [st state] [st time] [st lap]] {lights -3.0 0}
testkit same "drive_display: perspective" [display get projection] Perspective
steps 100
testkit same "drive_lights: the throttle does nothing" [list [st state] [st v] [st s]] {lights 0.0 -10.0}
steps 88
testkit same "drive_lights: then off" [list [st state] [st lap]] {racing 1}
set t0 [st time]
steps 125
testkit near "drive_moves: 2 s of throttle" [st v] 14.4 0.5
testkit near "drive_moves: the clock runs with it" [expr {[st time] - $t0}] 2.0 0.02
testkit check "drive_moves: the views follow the car" {[vmdkit vmd views [list $ubq]] ne [dict create $ubq [dict get $views $ubq]]}
testkit check "drive_only_molecules: the car and the pickups too" {"racetrack/car" in [owned] && "racetrack/pickups" in [owned]}
testkit same "drive_car: the car shown" [molinfo [::racetrack::road::mol_of car] get drawn] 1
racetrack pause
testkit same "drive_pause: paused" [st state] paused
set s0 [st s]
steps 10
testkit same "drive_pause: a paused car does not move" [st s] $s0
racetrack drive
testkit same "drive_pause: and goes on" [list [st state] [st s]] [list racing $s0]
racetrack stop
testkit same "drive_views_back: every view as before" [vmdkit vmd views $mols] $views
testkit same "drive_views_back: projection and clips" [display_now] $disp
testkit same "drive_views_back: ready" [st state] ready
testkit same "drive_views_back: the top kept" [molinfo top] $ubq
testkit same "drive_only_molecules: gone with the race" [owned] racetrack/road

# paused at the lights, and gone on
racetrack drive
steps 50
racetrack pause
racetrack drive
testkit same "drive_pause: at the lights too" [st state] lights
racetrack stop

# laps and the finish
racetrack build -mol $ubq -flex none -laps 2
start
set n [st length]
testkit same "drive_stop_drive: a new race, from the lights" [list [st lap] [expr {[st s] < 5}]] {1 1}
::racetrack::drive::set_car [expr {$n - 5}] 30
steps 20
testkit same "drive_laps: the second" [st lap] 2
testkit check "drive_laps: the lap's own time" {[st lap_time] < 1.0}
::racetrack::drive::set_car [expr {2 * $n - 5}] 30
steps 20
testkit same "drive_laps: the finish" [list [st state] [st lap]] {finished 2}
set t [st time]
steps 400
testkit same "drive_laps: the clock stopped, the car too, whatever is held" [list [expr {[st time] == $t}] [st v]] {1 0.0}
racetrack drive
testkit same "drive_laps: and again from the lights" [list [st state] [st s]] {lights -10.0}
steps 200
racetrack reset
testkit same "drive_reset: a new race from the lights" [list [st state] [st s]] {lights -10.0}
racetrack stop
racetrack input throttle off

# a pickup taken
racetrack build -mol $ubq -flex none
start
set c [dict get [racetrack::circuit_built] circuit]
lassign [lindex [dict get $c pickups] 0] s d
::racetrack::drive::set_car [expr {$s - 2}] 20 $d
steps 12
testkit same "drive_pickup: in the tank, and off the road" \
    [list [format %.2f [st charge]] [expr {"p0" in [lmap x [vmdkit vmd drawn -host RaceTrack] {lindex $x 0}]}]] {0.20 0}
testkit check "drive_where: the residue and its element" {[regexp {^[A-Z][a-z]{2} \d+$} [st residue]] && [regexp {^(helix|strand|loop)} [st element]]}
racetrack stop

# overview: the user's view untouched while driving
racetrack camera overview
set views [vmdkit vmd views $mols]
racetrack input throttle on
start
testkit same "drive_camera_overview: views untouched" [vmdkit vmd views [list $ubq $other]] [dict filter $views key $ubq $other]
racetrack camera chase
steps 2
racetrack stop
racetrack input throttle off
testkit same "drive_camera_overview: back to chase and stopped, the views as before" [vmdkit vmd views $mols] $views

# the sway: only the soft stretches redrawn by a tick
set s [atomselect $ubq "resid 8 to 14"]
set beta [$s get beta]
$s set beta 90
racetrack build -mol $ubq
$s set beta $beta
$s delete
testkit check "drive_sway_ticks: a stretch" {[llength [dict get [racetrack::circuit_built] stretches]] >= 1}
start
set r [::racetrack::road::mol_of road]
set live [::racetrack::road::mol_of sway]
set road_before [graphics $r list]
# (the ids come back the same in a molecule emptied and drawn again: what they are tells)
proc shapes {m} { lmap i [graphics $m list] { graphics $m info $i } }
set before [shapes $live]
steps 1
set after [shapes $live]
set moved 0
foreach x $before y $after { if {$x ne $y} { incr moved } }
testkit check "drive_sway_ticks: the stretch near the car sways" {[llength $before] > 10}
testkit check "drive_sway_ticks: a tick moves the swaying triangles" {$moved > [llength $before] / 2}
testkit same "drive_sway_ticks: the road untouched" [graphics $r list] $road_before
racetrack stop

# the ball on the protein: on the residue under the car, the last one on the start straight
racetrack build -mol $ubq -flex none
start
set c [dict get [racetrack::circuit_built] circuit]
proc ball {} {
    foreach i [graphics [::racetrack::road::mol_of marker] list] {
        set x [graphics [::racetrack::road::mol_of marker] info $i]
        if {[lindex $x 0] eq "sphere"} { return [lindex $x 1] }
    }
}
proc carbon {m r} {
    set s [atomselect $m "index [dict get [lindex [dict get [racetrack::circuit_built] residues] $r] index]"]
    set at [lindex [$s get {x y z}] 0]
    $s delete
    return $at
}
testkit near "marker_follows: the first residue before any" [::racetrack::fp::vec::dist [ball] [carbon $ubq 0]] 0 0.01
foreach r {20 47} {
    ::racetrack::drive::set_car [expr {[lsearch -integer [dict get $c res] $r] + 2}] 5
    steps 1
    testkit near "marker_follows: residue $r" [::racetrack::fp::vec::dist [ball] [carbon $ubq $r]] 0 0.01
}
racetrack stop

# --- everything put back, however a race ends
racetrack build -mol $ubq
set cue [list [display get cuestart] [display get cueend]]
start
testkit same "drive_haze: from 18 to 75, as designed, over VMD's own" [list [display get cuestart] [display get cueend]] {18.000000 75.000000}
racetrack clear
testkit same "drive_haze: VMD's own again" [list [display get cuestart] [display get cueend]] $cue
# The user's own display, with a background, a haze and a colour of their own.
color change rgb 31 0.11 0.22 0.33
color Display Background tan
color Display BackgroundTop pink
display backgroundgradient on
display depthcue off
display cuemode Exp2
display cueend 100
display cuestart 80
display cuedensity 0.21
axes location LowerRight
user add key w {puts "a key of the user's own"}
# (text mode has no Tk: the keys taken all the same)
set ::racetrack::hotkeys::Able 1
proc theirs {} {
    set out [list [vmdkit vmd views [list $::ubq $::other]] [display_now] [molinfo top] [molinfo list] [axes location]]
    foreach i {Background BackgroundTop BackgroundBot} { lappend out [colorinfo category Display $i] }
    for {set i 0} {$i < 33} {incr i} { lappend out [colorinfo rgb $i] }
    foreach k {backgroundgradient depthcue cuemode cuestart cueend cuedensity} { lappend out [display get $k] }
    if {![catch {display get backgroundmode} mode]} { lappend out $mode }
    lappend out [user list keys]
    return $out
}
# (what is on the screen: not the molecules' list, not the keys, which are the
# race's until it ends)
proc screen {all} { lreplace [lreplace $all end end] 3 3 }
racetrack build -mol $ubq
start
testkit same "drive_haze: from 18 to 75, as designed" [list [display get cuestart] [display get cueend]] {18.000000 75.000000}
racetrack clear
set want [theirs]
testkit same "drive_haze: and the user's own again" [list [display get cuestart] [display get cueend]] {80.000000 100.000000}
foreach how {stop clear build tick delete} {
    racetrack build -mol $ubq
    start
    testkit check "drive_put_back_$how: the race has a sky of its own" {[theirs] ne $want}
    switch -- $how {
        stop { racetrack stop }
        clear { racetrack clear }
        build { racetrack build -mol $ubq -mutations I23K }
        tick {
            rename ::racetrack::car::advance ::racetrack::car::advance_kept
            proc ::racetrack::car::advance {args} { error "a fault on purpose" }
            set ::racetrack::drive::Last [expr {[clock milliseconds] - 50}]
            ::racetrack::drive::Beat
            rename ::racetrack::car::advance {}
            rename ::racetrack::car::advance_kept ::racetrack::car::advance
            testkit same "drive_put_back_tick: the race is over" [st state] ready
        }
        delete {
            set extra [mol new [file join $data 1UBQ.pdb] waitfor all]
            mol top $ubq
            racetrack build -mol $extra
            start
            mol delete $extra
            after 200 {set ::waited 1}; vwait ::waited
        }
    }
    set now [theirs]
    racetrack clear
    racetrack camera chase
    # (RaceTrack's own molecules are in the list until it is cleared)
    testkit same "drive_put_back_$how: everything as it was" [lreplace $now 3 3] [lreplace $want 3 3]
    testkit same "drive_put_back_$how: no molecule left" [molinfo list] [lindex $want 3]
}
# in the overview camera the sky is the user's too
racetrack build -mol $ubq
racetrack camera overview
set want [screen [theirs]]
start
testkit same "drive_overview: nothing of the display changed" [screen [theirs]] $want
racetrack camera chase
testkit check "drive_overview: the race's sky with the chase camera" {[screen [theirs]] ne $want}
racetrack camera overview
testkit same "drive_overview: and the user's again" [screen [theirs]] $want
racetrack camera chase
racetrack stop
# a view turned in the overview camera, the user's own, is kept at the end
start
racetrack camera overview
mol fix $other
rotate y by 30
mol free $other
set turned [vmdkit vmd views [list $ubq]]
steps 5
racetrack stop
testkit same "drive_overview: a view turned in it is kept by stop" [vmdkit vmd views [list $ubq]] $turned
racetrack camera chase

# a race that cannot start leaves nothing of the race behind
racetrack build -mol $ubq
set want [theirs]
rename ::racetrack::road::car ::racetrack::road::car_kept
proc ::racetrack::road::car {args} { error "a fault on purpose" }
testkit err "drive_start_fails: the error said" { racetrack drive } "*a fault on purpose*"
rename ::racetrack::road::car {}
rename ::racetrack::road::car_kept ::racetrack::road::car
testkit same "drive_start_fails: everything as it was" [list [st state] [theirs]] [list ready $want]
start
testkit same "drive_start_fails: and the next race starts" [st state] racing
racetrack stop
# the structure's coordinates deleted: a race without the ball
set bare [mol new [file join $data 1UBQ.pdb] waitfor all]
racetrack build -mol $bare
animate delete all $bare
start
testkit same "drive_no_coordinates: the race goes on without the ball" [st state] racing
racetrack clear
# the structure deleted while its circuit is being built in the background
mol delete $bare
set bare [mol new [file join $data 1EMA.pdb] waitfor all]
proc doomed {} { racetrack::Build [vmdkit spec values $::racetrack::BUILD [list -mol $::bare]] {vmdkit job tick} }
set token [vmdkit job start doomed -host RaceTrackTest -slice 0]
after 60 {set ::waited 1}; vwait ::waited
mol delete $bare
testkit err "drive_deleted_in_build: said" { vmdkit job await $token } "*was deleted while its circuit was being built*" {RACETRACK VALUE*}
testkit same "drive_deleted_in_build: refused, nothing built" [list [dict get [vmdkit job status $token] state] [st state] [racetrack::circuit_built] [owned]] {failed idle {} {}}
mol top $ubq

# a piece of the race deleted: the race goes on without it
foreach what {hud hudlive ghost marker car pickups} {
    racetrack build -mol $ubq -flex none
    start
    mol delete [::racetrack::road::mol_of $what]
    steps 20
    testkit same "drive_piece_deleted: $what" [st state] racing
    racetrack stop
}

# the source deleted mid-race
set views [vmdkit vmd views [list $other]]
start
set ::logged {}
proc logged {args} { lappend ::logged $args }
vmdkit logto logged
mol delete $ubq
# (a tick may come before VMD's news of it)
set ::racetrack::drive::Last [expr {[clock milliseconds] - 50}]
::racetrack::drive::Beat
after 200 {set ::waited 1}; vwait ::waited
vmdkit logto ""
testkit same "drive_source_deleted: nothing to complain about" $::logged {}
testkit same "drive_source_deleted: all cleared" [list [st state] [vmdkit vmd owned_all -host RaceTrack]] {idle {}}
testkit same "drive_source_deleted: the other view back" [vmdkit vmd views [list $other]] $views
testkit same "drive_source_deleted: no background error" $::bgerrors {}
testkit same "drive_source_deleted: the circuit forgotten" [racetrack::circuit_built] {}

# FoldPark's ride ends first
# (FoldPark for VMD: $FOLDPARK_ROOT, else beside this plugin's folder)
if {[info exists ::env(FOLDPARK_ROOT)]} {
    set fp $::env(FOLDPARK_ROOT)
} else {
    set fp [file join [file dirname $::plugintest::root] FoldPark VMD-FoldPark]
}
set min 84
if {[file exists [file join $fp pkgIndex.tcl]]} {
    lappend ::auto_path $fp
    package require foldpark
    set ::foldpark::player::Timer 0
    set ubq [mol new [file join $data 1UBQ.pdb] waitfor all]
    mol top $ubq
    set views [vmdkit vmd views [list $ubq $other]]
    foldpark build -mol $ubq
    racetrack build -mol $ubq
    foldpark ride
    racetrack drive
    testkit same "drive_foldpark_first: FoldPark's ride left" [dict get [foldpark status] state] built
    testkit same "drive_foldpark_first: RaceTrack drives" [st state] lights
    racetrack stop
    testkit same "drive_foldpark_first: the user's views back, not FoldPark's ride's" [vmdkit vmd views [list $ubq $other]] $views
    foldpark clear
    racetrack clear
    mol delete $ubq
} else {
    testkit skip drive_foldpark_first "FoldPark is not at $fp"
    set min 82
}
mol delete $other
testkit same "drive: no background error" $::bgerrors {}
testkit done -min $min
