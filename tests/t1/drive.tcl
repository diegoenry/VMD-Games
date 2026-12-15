# T1 · driving in VMD (lib/drive.tcl): the car moves under the keys, runs
# are timed, the views, projection and clips come back exactly, the source
# deleted mid-drive ends it all quietly, only the flexible stretches are
# redrawn each tick, the overview camera leaves the user's view alone, and a
# FoldPark ride ends before a drive starts.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require racetrack
testkit begin drive
set data [file join $::plugintest::root tests data]
set ::racetrack::drive::Timer 0
set ::bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]
proc display_now {} { list [display get projection] [display get nearclip] [display get farclip] }
proc steps {n {dt 0.016}} { for {set k 0} {$k < $n} {incr k} { ::racetrack::drive::step $dt } }

set ubq [mol new [file join $data 1UBQ.pdb] waitfor all]
set other [mol new [file join $data 1MBN.pdb] waitfor all]
mol top $ubq
testkit err "drive_state: no stage" { racetrack drive } "*build a stage first*" {RACETRACK STATE*}
racetrack build -mol $ubq -flex none
set mols [list $ubq $other [::racetrack::road::road_mol]]
set views [vmdkit vmd views $mols]
set disp [display_now]
testkit same "drive_state: ready after a build" [dict get [racetrack status] state] ready
racetrack drive
testkit same "drive_state: driving" [dict get [racetrack status] state] driving
testkit same "drive_display: perspective" [display get projection] Perspective
racetrack input throttle on
steps 125
set st [racetrack status]
testkit near "drive_moves: 2 s of throttle, 14 m/s" [dict get $st v] 14.0 0.3
testkit near "drive_moves: 14 m along" [dict get $st s] 44.0 0.5
testkit check "drive_moves: the views follow the car" {[vmdkit vmd views [list $ubq]] ne [dict create $ubq [dict get $views $ubq]]}
testkit same "drive_car: the car shown" [molinfo [::racetrack::road::car_molecule] get drawn] 1
racetrack pause
testkit same "drive_pause: paused" [dict get [racetrack status] state] paused
set s0 [dict get [racetrack status] s]
steps 10
testkit same "drive_pause: a paused car does not move" [dict get [racetrack status] s] $s0
racetrack drive
racetrack stop
testkit same "drive_views_back: every view as before" [vmdkit vmd views $mols] $views
testkit same "drive_views_back: projection and clips" [display_now] $disp
testkit same "drive_views_back: stopped" [dict get [racetrack status] state] stopped
testkit same "drive_views_back: the car hidden" [molinfo [::racetrack::road::car_molecule] get drawn] 0
testkit same "drive_views_back: the top kept" [molinfo top] $ubq

# a run
racetrack drive
::racetrack::drive::set_car [expr {[dict get [racetrack status] length] - 85.0}] 20.0
steps 100
set r [racetrack runs]
testkit same "drive_run_recorded: one run" [llength [dict get $r last]] 1
testkit same "drive_run_recorded: the best is it" [dict get $r best] [lindex [dict get $r last] 0]
racetrack reset
testkit near "drive_reset: back on the grid" [dict get [racetrack status] s] 30.0 1e-9
testkit same "drive_reset: the runs kept" [llength [dict get [racetrack runs] last]] 1
racetrack input throttle off
racetrack stop

# overview: the user's view untouched while driving
racetrack camera overview
set views [vmdkit vmd views $mols]
racetrack drive
racetrack input throttle on
steps 20
testkit same "drive_camera_overview: views untouched" [vmdkit vmd views [list $ubq $other]] [dict filter $views key $ubq $other]
racetrack camera chase
steps 2
racetrack stop
racetrack input throttle off
testkit same "drive_camera_overview: back to chase and stopped, the views as before" [vmdkit vmd views $mols] $views

# the sway: only the flexible stretches redrawn by a tick
set s [atomselect $ubq "resid 8 to 14"]
set beta [$s get beta]
$s set beta 90
racetrack build -mol $ubq
$s set beta $beta
$s delete
testkit check "drive_sway_ticks: a stretch" {[llength [dict get [racetrack::stage_built] stretches]] >= 1}
racetrack drive
set r [::racetrack::road::road_mol]
set live [vmdkit vmd owned racetrack/sway -host RaceTrack]
set road_before [graphics $r list]
steps 1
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

# the source deleted mid-drive
set views [vmdkit vmd views [list $other]]
racetrack drive
steps 3
mol delete $ubq
after 200 {set ::waited 1}; vwait ::waited
testkit same "drive_source_deleted: all cleared" [list [dict get [racetrack status] state] [vmdkit vmd owned_all -host RaceTrack]] {idle {}}
testkit same "drive_source_deleted: the other view back" [vmdkit vmd views [list $other]] $views
testkit same "drive_source_deleted: no background error" $::bgerrors {}
testkit same "drive_source_deleted: the stage forgotten" [racetrack::stage_built] {}

# FoldPark's ride ends first
# (FoldPark for VMD: $FOLDPARK_ROOT, else beside this plugin's folder)
if {[info exists ::env(FOLDPARK_ROOT)]} {
    set fp $::env(FOLDPARK_ROOT)
} else {
    set fp [file join [file dirname $::plugintest::root] FoldPark VMD-FoldPark]
}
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
    testkit same "drive_foldpark_first: RaceTrack drives" [dict get [racetrack status] state] driving
    racetrack stop
    testkit same "drive_foldpark_first: the user's views back, not FoldPark's ride's" [vmdkit vmd views [list $ubq $other]] $views
    foldpark clear
    racetrack clear
    mol delete $ubq
} else {
    testkit skip "drive_foldpark_first: FoldPark is not at $fp"
}
mol delete $other
testkit same "drive: no background error" $::bgerrors {}
testkit done -min 30
