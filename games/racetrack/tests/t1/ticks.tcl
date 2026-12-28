# T1 · what a build and a tick ask of VMD and of the kit, counted (1UBQ with a soft
# stretch, a ghost, the HUD): VMD's Structure colours asked once for a road and once
# for the maps; in a tick, the register read for no molecule, VMD's lassign (a script there)
# left out of it, each car's view set once and the road's not read, the dots and the
# soft road drawn only when they are not what is there, a trajectory's sway drawn once
# a frame. What is drawn is the other suites' matter (drive, hud, road).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-ticks-[pid]-[clock clicks]"]
package require racetrack
testkit begin ticks
set data [file join $::plugintest::repo tests data]
set ::racetrack::drive::Timer 0
proc steps {n {dt 0.016}} { for {set k 0} {$k < $n} {incr k} { ::racetrack::drive::step $dt } }
proc shapes {m} { lmap i [graphics $m list] { graphics $m info $i } }
proc rivals {} {
    while {[llength [vmdkit job running -host $::racetrack::drive::RIVALS_HOST]]} { after 20 {set ::waited 1}; vwait ::waited }
}
# How many times a script calls a command, counting the calls that match a pattern.
proc calls {cmd pattern script} {
    set ::counted 0
    set t [list apply {{pattern call op} { if {[string match $pattern $call]} { incr ::counted } }} $pattern]
    trace add execution $cmd enter $t
    set code [catch {uplevel 1 $script} err opts]
    trace remove execution $cmd enter $t
    if {$code} { return -options $opts $err }
    return $::counted
}

set ubq [mol new [file join $data 1UBQ.pdb] waitfor all]
set s [atomselect $ubq "resid 8 to 14"]
set beta [$s get beta]
$s set beta 90
set asked [calls ::color "*Structure*" { racetrack build -mol $ubq }]
$s set beta $beta
$s delete
testkit check "ticks: a stretch sways" {[llength [dict get [racetrack::circuit_built] stretches]] >= 1}
testkit same "ticks_colours: VMD's Structure colours asked once for a road, not for each metre" $asked 3
rivals
racetrack rival flat-out
testkit same "ticks_colours: and once for the HUD's maps" [calls ::color "*Structure*" { racetrack drive }] 3
set car [::racetrack::road::mol_of car]; set ghost [::racetrack::road::mol_of ghost]
set road [::racetrack::road::mol_of road]; set live [::racetrack::road::mol_of hudlive]
testkit check "ticks: the car, the ghost and the HUD are in it" {$car ne "" && $ghost ne "" && $live ne ""}

# at the lights nothing moves: the dots are drawn again only after the words were
steps 5
set n [calls ::vmdkit::vmd::overlay "* dots *" { steps 60 }]
testkit check "ticks_dots: standing at the lights, drawn $n times in 60 ticks (6 or less)" {$n <= 6}
set dots [lsearch -all -inline -index 0 [shapes $live] sphere]
racetrack input throttle on
steps 150
set seen [calls ::vmdkit::vmd::overlay "* dots *" { steps 60 }]
testkit check "ticks_dots: and follow the car" {$seen >= 10 && [lsearch -all -inline -index 0 [shapes $live] sphere] ne $dots}

# a tick of the race
testkit same "ticks_register: read for no molecule in 30 ticks" [calls ::vmdkit::vmd::owned * { steps 30 }] 0
set n [calls ::lassign * { steps 30 }]
testkit note "ticks_lassign: VMD's lassign called $n times in 30 ticks"
testkit check "ticks_lassign: VMD's lassign called $n times in 30 ticks (the kit's own: 20 a tick or less)" {$n <= 600}
testkit same "ticks_views: the car's and the ghost's view set once a tick" \
    [list [calls ::molinfo "*molinfo $car set *" { steps 10 }] [calls ::molinfo "*molinfo $ghost set *" { steps 10 }]] {10 10}
testkit same "ticks_views: the road's view not read back" [calls ::molinfo "*molinfo $road get *matrix*" { steps 10 }] 0
racetrack camera overview
testkit same "ticks_views: but the user's is, once a tick (overview)" [calls ::molinfo "*molinfo $road get *matrix*" { steps 10 }] 10
racetrack camera chase

# the soft road: drawn each tick it is near, not at all away from it
set n [dict get [racetrack status] length]
set near ""; set far ""
for {set s 0} {$s < $n} {incr s 10} {
    if {[llength [::racetrack::road::near $s]]} { if {$near eq ""} { set near $s } } elseif {$far eq ""} { set far $s }
}
testkit check "ticks_sway: the circuit has road near a soft stretch and road away from any" {$near ne "" && $far ne ""}
racetrack input throttle off
::racetrack::drive::set_car $near 0.0
steps 1
set sway [::racetrack::road::mol_of sway]
set before [shapes $sway]
testkit same "ticks_sway: near it, drawn each tick" [calls ::racetrack::road::sway_road * { steps 20 }] 20
testkit check "ticks_sway: and it moves" {[llength $before] > 10 && [shapes $sway] ne $before}
::racetrack::drive::set_car $far 0.0
steps 1
testkit same "ticks_sway: away from it, not drawn" [calls ::racetrack::road::sway_road * { steps 20 }] 0
testkit same "ticks_sway: and nothing sways there" [llength [lsearch -all -inline -index 0 [shapes $sway] trinorm]] 0
::racetrack::drive::set_car $near 0.0
steps 1
testkit check "ticks_sway: back near it, it sways again" {[llength [shapes $sway]] > 10}
racetrack stop
racetrack rival auto
racetrack clear

# a trajectory's sway: its frames go by 8 a second, the ticks 60
for {set k 0} {$k < 3} {incr k} { animate dup frame 0 $ubq }
foreach frame {1 2 3} dz {4.0 -4.0 2.0} {
    set s [atomselect $ubq "resid 8 to 14" frame $frame]
    $s moveby [list 0 0 $dz]
    $s delete
}
racetrack build -mol $ubq -flex trajectory
testkit check "ticks_frames: a stretch sways with the trajectory" \
    {[llength [dict get [racetrack::circuit_built] stretches]] >= 1 && [llength [dict get [racetrack::circuit_built] disp]] == 4}
racetrack drive
steps 2
set sway [::racetrack::road::mol_of sway]
set before [shapes $sway]
set n [calls ::racetrack::road::sway_road * { steps 125 }]
testkit check "ticks_frames: 2 s of ticks, 16 frames: drawn $n times (14 to 20)" {$n >= 14 && $n <= 20}
# (2 s on, the trajectory's four frames have gone round to the first: a frame further)
steps 10
testkit check "ticks_frames: and it moves" {[llength $before] > 10 && [shapes $sway] ne $before}
racetrack stop
racetrack clear
mol delete $ubq
testkit done -min 20
