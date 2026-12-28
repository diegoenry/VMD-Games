# T1 · The game's clock and states in VMD, with the time given by hand (Timer 0).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source -encoding utf-8 [file join $::plugintest::root tests player.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-drive-[pid]-[clock clicks]"]
testkit begin drive
package require kinesinrun::drive
package require vmdkit::sandbox
namespace eval ::d { namespace import ::kinesinrun::drive::* }
set ::kinesinrun::drive::Timer 0
set ::kinesinrun::sound::Command ""
set now 1000.0
proc go {secs {dt 0.016}} { while {$secs > 1e-9} { set h [expr {min($dt, $secs)}]; set secs [expr {$secs - $h}]; set ::now [expr {$::now + 1000 * $h}]; ::d::tick $::now } }
proc st {k} { dict get [::d::status] $k }
proc press {args} { foreach k $args { ::d::press $k } }
# Enter at the title, and the wait until the course stands: {seconds}
proc begin_run {} { press go; set n 0; while {[st state] ne "running" && [incr n] < 125} { go 0.016 }; expr {$n * 0.016} }
# a won run, by the scripted player
proc win {} {
    ::player::reset
    for {set i 0} {$i < 20000 && [st state] eq "running"} {incr i} {
        foreach k [::player::keys [::d::status] [st circuit]] { ::d::press $k }
        go 0.05 0.05
    }
}
set mine [mol new]
set before [vmdkit sandbox state]

testkit same "closed at first" [st state] closed
testkit same "a key does nothing then" [list [catch { press jump go left }] [st state] [molinfo list]] [list 0 closed $mine]

set heard {}
set token [::d::on [list apply {{what args} { lappend ::heard [list $what {*}$args] }}]]
::d::start 0
testkit same "the title" [list [st state] [dict get [st circuit] n]] {title 0}
set waited [begin_run]
testkit same "Enter while it is built starts it once it stands ($waited s)" [list [st state] [st waiting] [expr {[st s] < 1}] [expr {$waited < 2}]] {running 0 1 1}
testkit same "started once" [llength [lsearch -all $heard {state running}]] 1
set s0 [st s]
go 1.0
testkit near "one second is one second of the course" [expr {[st s] - $s0}] 6.0 0.06

# asleep for five seconds: the run goes on where it was
set s0 [st s]
set now [expr {$now + 5000}]
::d::tick $now
testkit check "after a gap of 5 s the run moves 0.1 s ([expr {[st s] - $s0}] m)" {[st s] - $s0 < 0.61 && [st s] > $s0}

# keys, pause
press right
go 0.3
testkit check "a key moves the runner" {[st x] > 0.9}
press pause
set s0 [st s]
go 0.5
testkit same "paused it stands" [list [st state] [st s]] [list paused $s0]
press right
testkit same "a key does not steer then" [st lane] 1
press pause
go 0.1
testkit check "and goes on" {[st state] eq "running" && [st s] > $s0}

# the picture is between two steps
set drawn [::kinesinrun::drive::Between {s 1.0 x 0.0 y 2.0 lane 0} {s 2.0 x 1.0 y 1.0 lane 1} 0.25]
testkit same "the picture is between two steps" [lmap k {s x y lane} { dict get $drawn $k }] {1.25 0.25 1.75 1}

# a hit: the picture stands for 0.08 s, the run is lost in time only
::d::start 3
begin_run
set heard {}
for {set i 0} {$i < 400 && [lsearch -index 0 $heard hit] < 0} {incr i} { go 0.016 }
testkit check "a hit is said" {[lsearch -index 0 $heard hit] >= 0}
set s0 [st s]
go 0.07 0.01
testkit near "it stands for 0.08 s" [st s] $s0 1e-9
go 0.05 0.01
testkit check "and goes on" {[st s] > $s0}

# a listener that fails is logged and the run goes on
set log {}
::vmdgames::arcade::say_to [list apply {{level text} { lappend ::log $text }}]
set bad [::d::on [list error "no good"]]
go 0.5
testkit check "a listener that fails stops nothing" {[st state] eq "running" && [llength $log] >= 1 && [string match "*no good*" [lindex $log 0]]}
::d::off $bad
::vmdgames::arcade::say_to ""

# the user deletes things
mol delete [::kinesinrun::stage::id solid]
testkit same "a molecule deleted ends the game quietly" [list [catch { go 0.05 }] [st state]] {0 closed}
testkit same "and VMD is as it was" [vmdkit sandbox diff $before [vmdkit sandbox state]] {}
::d::start 2
begin_run
foreach m [molinfo list] { mol delete $m }
testkit same "all of them, too" [list [catch { go 0.05 }] [st state] [molinfo list]] {0 closed {}}

::d::start 2
go 0.2
::d::stop
::d::stop
testkit same "stopped, twice" [list [st state] [molinfo list]] {closed {}}
# --- a second of play: nothing in it that is slow in VMD (its lassign is a script procedure)
set ::slow {}
proc slow {call op} {
    # (only the game's own: its parts are in its namespace)
    if {[string match ::kinesinrun* [uplevel 1 {namespace current}]]} { lappend ::slow [lindex [info level -1] 0] }
}
::d::start 0
begin_run
go 0.3
trace add execution ::lassign enter slow
set s0 [st s]
go 1.0
trace remove execution ::lassign enter slow
testkit same "a second of play makes no lassign call of the game's" [list [expr {[st s] > $s0}] [lsort -unique $::slow]] {1 {}}
# (and the trace does see one)
trace add execution ::lassign enter slow
namespace eval ::kinesinrun::drive { lassign {1 2} ::seen_a ::seen_b }
trace remove execution ::lassign enter slow
testkit same "one would be seen" [llength $::slow] 1
::d::stop
testkit done -min 22
