# T0 · The game controller, by stand-ins for its helper (shared/arcade/pad.js): a button does
# what its key does, a held stick goes on, and when the helper dies it is said, with no
# process left.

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
set ::odyssey::pad::Command [list /bin/sh -c "echo ready; echo connected Stand-in; echo down A; echo 'exec ls'; echo down VIEW; echo down LB; echo down RB; while read l; do :; done"]
::odyssey::pad::start
testkit same "connected" [until connected] connected
::plugintest::settle 200
testkit same "its buttons do what the keys do; both shoulders are one; what is none is nothing" $pressed {act focus}
::odyssey::pad::let_go
set pressed {}
foreach {b k} {A act B pause MENU pause X lab Y go LB focus RB focus LEFT left RIGHT right UP up DOWN down LT slower RT faster} {
    ::odyssey::pad::Heard down $b
    ::odyssey::pad::Heard up $b
    lappend want $k
}
testkit same "each button's action" $pressed $want
set pressed {}
foreach xy {{-0.46 0} {0.46 0} {0 -0.46} {0 0.46} {0.44 -0.44} {0 0}} { ::odyssey::pad::Heard stick {*}$xy }
testkit same "the stick steers, up being less than nothing" $pressed {left right up down}
set pressed {}
::odyssey::pad::Heard stick 1 0
::odyssey::pad::Heard down RIGHT
::odyssey::pad::Heard down A
::plugintest::settle 380
::odyssey::pad::Heard stick 0 0
testkit same "held, it goes on (0.145 s), once for stick and cross; A does not" $pressed {right act right right}
set pressed {}
::plugintest::settle 200
testkit check "still held by the cross" {[llength $pressed] in {1 2}}
::odyssey::pad::Heard up RIGHT
set pressed {}
::plugintest::settle 200
testkit same "let go, it stops" $pressed {}
::odyssey::pad::Heard stick 1 0
::odyssey::pad::let_go
set pressed {}
::plugintest::settle 200
testkit same "all let go at once" $pressed {}
testkit same "said as it went" $states {starting waiting connected}
set pid [::odyssey::pad::pid_of]
::odyssey::pad::start
testkit same "asked for twice, one helper" [::odyssey::pad::pid_of] $pid
::odyssey::pad::stop
testkit same "stopped: off, and its process gone" [list [::odyssey::pad::state] [gone $pid]] {off 1}

set ::odyssey::pad::Command [list /bin/sh -c "echo ready; echo connected Stand-in; sleep 0.2"]
::odyssey::pad::start
testkit same "one that ends by itself is said to be gone" [list [until failed] [::odyssey::pad::why] [::odyssey::pad::pid_of]] {failed {its helper ended} {}}
set ::odyssey::pad::Command /no/such/helper
::odyssey::pad::start
testkit check "one that cannot start says why" {[::odyssey::pad::state] eq "failed" && [string match "*no such file*" [::odyssey::pad::why]]}
::odyssey::pad::stop

# in a flight, by the drive
proc ::odyssey::drive::press {k} { lappend ::pressed $k }
set pressed {}
set ::odyssey::drive::S(state) flight
set ::odyssey::pad::Command [list /bin/sh -c "echo ready; echo connected Stand-in; echo down LEFT; sleep 0.3"]
::odyssey::drive::gamepad 1
until failed
testkit same "gone in flight: the game pauses, and can say why" [list [lindex $pressed end] $::odyssey::drive::S(lost)] {pause 1}
set pressed {}
::plugintest::settle 200
testkit same "and what was held is not" $pressed {}
set ::odyssey::drive::S(state) closed
set ::odyssey::pad::Command [list /bin/sh -c "echo ready; while read l; do :; done"]
::odyssey::drive::gamepad 1
until waiting
set pid [::odyssey::pad::pid_of]
::odyssey::drive::stop
testkit same "the game closed: no helper left" [list [::odyssey::pad::state] [gone $pid]] {off 1}
testkit done -min 17
