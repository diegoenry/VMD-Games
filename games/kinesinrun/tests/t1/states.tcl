# T1 · The game's states in VMD: title, run, replay, result, the next circuit, the flyover.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source -encoding utf-8 [file join $::plugintest::root tests player.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-states-[pid]-[clock clicks]"]
testkit begin states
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

# won: replay, result, the next circuit; lost: run again at once
::d::start 0
begin_run; win
testkit same "delivered: the replay" [list [st state] [st over] [st medal]] {replay won gold}
press jump
testkit same "a jump on the finish line does not skip it" [st state] replay
go 1.0
testkit same "it is shown for a while" [st state] replay
go 4.3
testkit same "then the result" [list [st state] [st new_best]] {result 1}
testkit check "with a fact and its source" {[string match "*KIF1A*(*PMID*)" [st fact]]}
testkit same "a record is kept" [dict get [st best] score] [st score]
press go
testkit same "Enter: the next circuit" [list [st state] [dict get [st circuit] n]] {title 1}
begin_run
testkit same "and into it" [st state] running
set ::kinesinrun::drive::S(st) [dict replace $::kinesinrun::drive::S(st) life 1]
for {set i 0} {$i < 3000 && [st state] eq "running"} {incr i} { go 0.016 }
testkit same "lost: the result at once" [list [st state] [st over] [expr {[st cause] ne ""}]] {result lost 1}
press jump left right
testkit same "a key of the run, too late, does nothing" [list [st state] [dict get [st circuit] n]] {result 1}
press go
go 0.02
testkit same "Enter: running again" [list [st state] [dict get [st circuit] n] [st life]] {running 1 3}
::d::start 5
begin_run; win
press go
testkit same "J skips the replay" [st state] result
press go
testkit same "after the sixth comes the first" [dict get [st circuit] n] 0

# the title's choice, the flyover
press left
testkit same "left of the first is the sixth" [list [st state] [dict get [st circuit] n]] {title 5}
press right right
testkit same "right" [dict get [st circuit] n] 1
press flyover
testkit same "V flies over it" [st state] flyover
go 6.0
testkit check "on its way" {[st metre] > 100}
go 9.0
testkit same "after it the title" [st state] title
press flyover; go 1.0; press jump
testkit same "J starts from the flyover" [st state] running

# over the circuit before it is all built: at last every piece is shown
::d::start 4
press flyover
go 1.5
testkit same "an early flyover shows the whole track" [list [st built] [lsort -unique [lmap m [::kinesinrun::scene::tracks] { molinfo $m get drawn }]]] {1.0 1}
::d::stop
testkit done -min 20
