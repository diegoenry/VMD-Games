# T1 · Virus Assembler, RaceTrack and FoldPark in one VMD: nothing of the others is
# redefined, a game ends a race or a ride first, and each leaves VMD as the other had
# it. (They are looked for beside this plugin's folder.)

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-together-[pid]-[clock clicks]"]
testkit begin together
set beside [file dirname $::plugintest::root]
set race [file join $beside VMD-RaceTrack]; set park [file join $beside FoldPark VMD-FoldPark]
foreach {name folder} [list RaceTrack $race FoldPark $park] {
    if {![file exists [file join $folder pkgIndex.tcl]]} { testkit skip together "$name is not at $folder"; testkit done; return }
    lappend ::auto_path $folder
}
package require racetrack
package require foldpark
proc bodies {ns} {
    set out [dict create]
    foreach p [info procs ${ns}::*] { dict set out $p [list [info args $p] [info body $p]] }
    foreach child [namespace children $ns] { set out [dict merge $out [bodies $child]] }
    return $out
}
set before [dict merge [bodies ::racetrack] [bodies ::foldpark]]
package require virusassembler
testkit check "together_procs: nothing of theirs redefined" {[dict merge [bodies ::racetrack] [bodies ::foldpark]] eq $before}
foreach v {::racetrack::drive::Timer ::foldpark::player::Timer ::virusassembler::play::Timer} { set $v 0 }
set ::racetrack::hotkeys::Able 1; set ::virusassembler::hotkeys::Able 1
proc theirs {} {
    set out [list [molinfo list] [molinfo top] [vmdkit vmd views [molinfo list]] [lmap m [molinfo list] {molinfo $m get drawn}] [axes location] [user list keys]]
    for {set i 0} {$i < 33} {incr i} { lappend out [colorinfo rgb $i] }
    foreach i {Background BackgroundTop BackgroundBot} { lappend out [colorinfo category Display $i] }
    foreach k {projection nearclip farclip depthcue cuemode cuestart cueend backgroundgradient} { lappend out [display get $k] }
    return $out
}
set ubq [mol new [file join $race tests data 1UBQ.pdb] waitfor all]
racetrack build -mol $ubq
foldpark build -mol $ubq
foldpark scenery day
set was [theirs]
virusassembler play 2
for {set i 0} {$i < 20} {incr i} { ::virusassembler::play::step 0.05 }
testkit check "together: the game has VMD" {[theirs] ne $was}
virusassembler stop
testkit same "together: over FoldPark's scenery and a circuit, all as it was" [theirs] $was
racetrack drive
for {set i 0} {$i < 20} {incr i} { ::racetrack::drive::step 0.05 }
virusassembler play 1
testkit same "together: a race ends when a game begins" [list [dict get [racetrack status] state] [dict get [virusassembler status] state]] {ready playing}
virusassembler stop
testkit same "together: and VMD is as before the race" [theirs] $was
# (FoldPark keeps its cart, hidden, after a ride)
foldpark ride; foldpark overview
set carts [lmap m [molinfo list] { if {$m in [lindex $was 0]} continue; lindex [molinfo $m get name] 0 }]
testkit check "together: what a ride leaves is FoldPark's ($carts)" {[llength [lsearch -all $carts FoldPark*]] == [llength $carts]}
set was [theirs]
foldpark ride
virusassembler play 1
testkit same "together: so does a ride" [list [dict get [foldpark status] state] [dict get [virusassembler status] state]] {built playing}
# a race begun in the middle of a game: the game goes first
if {[catch {racetrack drive}]} {}
testkit same "together: a race begun during a game: the game was ended" [list [dict get [virusassembler status] state] [dict get [racetrack status] state]] {{} lights}
racetrack stop
testkit same "together: and VMD is as before both" [theirs] $was
# however it is begun: from FoldPark's window, the tour, and a plugin loaded meanwhile
foreach {what script} {
    "its window's button" {::foldpark::cmd_ride} "its restart" {foldpark ride; foldpark overview; virusassembler play 1; foldpark restart}
    "a seek" {foldpark seek 0.3} "a race anew" {racetrack reset}
} {
    virusassembler play 1
    catch $script
    set left [list [dict get [virusassembler status] state] [::virusassembler::look::is_lent]]
    catch {foldpark overview}; catch {racetrack stop}
    testkit same "together: $what: the game ended first, VMD as it was" [list $left [theirs]] [list {{} 0} $was]
}
virusassembler play 1
::virusassembler::play::Watch 0
::virusassembler::play::step 0.05
racetrack drive
testkit same "together: watched also when it was loaded during the game" [dict get [virusassembler status] state] {}
racetrack stop
foldpark clear; racetrack clear
mol delete $ubq
testkit done -min 14
