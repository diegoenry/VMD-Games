# T0 · The game controller's helper, by stand-ins: its actions are the keys', words it was
# not told are nothing, and when it dies it is said, with no process left.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin pad
package require odyssey::pad
package require odyssey::drive
set ::odyssey::drive::Timer 0
set pressed {}
set states {}
set ::odyssey::pad::Press [list apply {{k} { lappend ::pressed $k }}]
set ::odyssey::pad::Changed [list apply {{s} { lappend ::states $s }}]
proc until {state} { for {set i 0} {$i < 100 && [::odyssey::pad::state] ne $state} {incr i} { ::plugintest::settle 50 }; ::odyssey::pad::state }
# (the shell's own kill: a small Linux has no /bin/kill)
proc alive {pid} { expr {![catch { exec /bin/sh -c "kill -0 $pid" 2>/dev/null }]} }
proc gone {pid} { for {set i 0} {$i < 100 && [alive $pid]} {incr i} { ::plugintest::settle 50 }; expr {![alive $pid]} }

testkit same "off until asked for" [list [::odyssey::pad::state] [::odyssey::pad::pid_of]] {off {}}
set ::odyssey::pad::Command [list /bin/sh -c "echo ready; echo connected; echo left; echo act; echo 'exec rm'; echo sound; echo focus; while read l; do :; done"]
::odyssey::pad::start
testkit same "connected" [until connected] connected
::plugintest::settle 200
testkit same "its actions; what is none is nothing" $pressed {left act focus}
testkit same "said as it went" $states {starting waiting connected}
set pid [::odyssey::pad::pid_of]
::odyssey::pad::start
testkit same "asked for twice, one helper" [::odyssey::pad::pid_of] $pid
::odyssey::pad::stop
testkit same "stopped: off, and its process gone" [list [::odyssey::pad::state] [gone $pid]] {off 1}

set ::odyssey::pad::Command [list /bin/sh -c "echo ready; echo connected; sleep 0.2"]
::odyssey::pad::start
testkit same "one that ends by itself is said to be gone" [list [until failed] [::odyssey::pad::why] [::odyssey::pad::pid_of]] {failed {its helper ended} {}}
set ::odyssey::pad::Command /no/such/helper
::odyssey::pad::start
testkit check "one that cannot start says why" {[::odyssey::pad::state] eq "failed" && [string match "*no such file*" [::odyssey::pad::why]]}
::odyssey::pad::stop

# (Apple's swift is some seconds at work before it listens to anything)
set ::odyssey::pad::Command [list /bin/sh -c "exec sleep 20"]
::odyssey::pad::start
set pid [::odyssey::pad::pid_of]
testkit check "one that does not listen yet runs" {[alive $pid]}
::odyssey::pad::stop
testkit check "and ends when stopped all the same" {[gone $pid]}

# the helper itself knows the same words
set ch [open [file join $::plugintest::root lib gamepad.swift]]; set swift [read $ch]; close $ch
testkit same "the helper's actions are the game's" [lsort -unique [lmap {- k} [regexp -all -inline {press\("(\w+)"} $swift] { set k }]] [lsort $::odyssey::pad::ACTIONS]

# (VMD is in front, never the helper: without this macOS keeps the controller from it)
testkit check "the helper asks for the controller though it is not in front" {[string first "GCController.shouldMonitorBackgroundEvents = true" $swift] >= 0}

# in a flight, by the drive
proc ::odyssey::drive::press {k} { lappend ::pressed $k }
set pressed {}
set ::odyssey::drive::S(state) flight
set ::odyssey::pad::Command [list /bin/sh -c "echo ready; echo connected; sleep 0.3"]
::odyssey::drive::gamepad 1
until failed
testkit same "gone in flight: the game pauses, and can say why" [list $pressed $::odyssey::drive::S(lost)] {pause 1}
set ::odyssey::drive::S(state) closed
set ::odyssey::pad::Command [list /bin/sh -c "echo ready; while read l; do :; done"]
::odyssey::drive::gamepad 1
until waiting
set pid [::odyssey::pad::pid_of]
::odyssey::drive::stop
testkit same "the game closed: no helper left" [list [::odyssey::pad::state] [gone $pid]] {off 1}
testkit done -min 14
