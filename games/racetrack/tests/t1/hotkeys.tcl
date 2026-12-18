# T1 · the 3D window's keys taken for a race and given back (lib/hotkeys.tcl).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-hotkeys-[pid]-[clock clicks]"]
package require racetrack
testkit begin hotkeys
set H ::racetrack::hotkeys
proc command_of {key} {
    foreach k [user list keys] { if {[lindex $k 0] eq $key} { return [lindex $k 1] } }
    return "(none)"
}
proc keys {} { user list keys }
proc heard {sym} { lappend ::heard $sym }

user add key w {puts "the user's own"}
user add key p {rock y by 2} "Rocks it"
set was [keys]
${H}::take heard
set missing {}
foreach k [set ${H}::KEYS] { if {![string match "heard *" [command_of $k]]} { lappend missing $k } }
testkit same "hotkeys_take: each of them" $missing {}
set ::heard {}
foreach k {Up w P Escape} { uplevel #0 [command_of $k] }
testkit same "hotkeys_take: each says its keysym" $::heard {Up w P Escape}
testkit same "hotkeys_take: x still VMD's" [string match "heard *" [command_of x]] 0
${H}::take heard
${H}::put_back
testkit same "hotkeys_round_trip: taken twice, put back once: the user's own" [list [command_of w] [command_of p]] {{puts "the user's own"} {rock y by 2}}
testkit same "hotkeys_round_trip: the whole list as it was" [keys] $was
${H}::put_back
testkit same "hotkeys_round_trip: nothing to put back, nothing done" [keys] $was

# a race without Tk takes none
set ubq [mol new [file join $::plugintest::root tests data 1UBQ.pdb] waitfor all]
set ::racetrack::drive::Timer 0
racetrack build -mol $ubq
racetrack drive
testkit same "hotkeys_no_window: VMD's keys left alone" [keys] $was
racetrack stop
set ${H}::Able 1
racetrack drive
testkit check "hotkeys_race: taken for the race" {[keys] ne $was}
racetrack pause
testkit check "hotkeys_race: and while it is paused" {[keys] ne $was}
racetrack stop
testkit same "hotkeys_race: put back after it" [keys] $was
racetrack clear
mol delete $ubq
testkit done -min 10
