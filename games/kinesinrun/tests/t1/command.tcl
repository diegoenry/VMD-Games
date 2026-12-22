# T1 · kinesinrun's commands in VMD: what they return, what they refuse, the 3D window's
# keys taken for the game and given back, VMD as it was found.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-command-[pid]-[clock clicks]"]
testkit begin command
package require kinesinrun
package require vmdkit::sandbox
set ::kinesinrun::drive::Timer 0
set ::kinesinrun::sound::Command ""
set now 1000.0
proc go {secs} { while {$secs > 0} { set secs [expr {$secs - 0.02}]; set ::now [expr {$::now + 20}]; ::kinesinrun::drive::tick $::now } }
proc st {k} { dict get [kinesinrun status] $k }
# (text mode has no window to hand keys to: said to have one, so that they are taken)
proc ::vmdgames::hotkeys::able {} { return 1 }
set mine [mol new]
set before [vmdkit sandbox state]
set keys [user list keys]

testkit same "its version" [kinesinrun version] [package provide kinesinrun]
testkit same "closed" [kinesinrun status] {state closed}
testkit same "the choices before the first game" [list [kinesinrun sound] [kinesinrun calm]] {on off}
testkit same "no records yet" [kinesinrun records] {}
testkit same "nothing of VMD's is touched until it is played" [vmdkit sandbox diff $before [vmdkit sandbox state]] {}
testkit err "no circuit 7" {kinesinrun play 7} "*1 to 6*"
testkit err "no circuit x" {kinesinrun play x} "*1 to 6*"
foreach call {{play 1 2} {press} {pause 1} {stop 1} {status 1} {version 1} {gui 1} {sound on off} {records all more}} {
    testkit same "a call written wrong: $call" [list [catch { kinesinrun {*}$call } - o] [dict get $o -errorcode]] {1 {KINESINRUN USAGE}}
}
proc after_failure {} { list [st state] [vmdkit sandbox diff $::before [vmdkit sandbox state]] [string equal [user list keys] $::keys] }
foreach call {{press fly} {sound loud} {calm maybe} {records all}} {
    testkit same "a value refused: $call" [list [catch { kinesinrun {*}$call } - o] [dict get $o -errorcode]] {1 {KINESINRUN VALUE}}
}
testkit same "no game to press a key in, or to pause" [list [catch { kinesinrun press jump } - o] [dict get $o -errorcode] [catch { kinesinrun pause } - o] [dict get $o -errorcode]] {1 {KINESINRUN STATE} 1 {KINESINRUN STATE}}

kinesinrun play 2
testkit same "circuit 2 at its title" [list [st state] [st circuit] [st name]] {title 2 {KIF17 Delivery}}
testkit check "the 3D window's keys are the game's" {[user list keys] ne $keys}
kinesinrun press go
go 2
testkit same "running" [st state] running
kinesinrun pause
testkit same "paused" [st state] paused
kinesinrun pause
testkit same "and on" [st state] running
kinesinrun calm on
kinesinrun sound off
testkit same "the choices, in a game" [list [kinesinrun calm] [kinesinrun sound] [st calm] [st sound]] {on off on none}
testkit check "where it is" {[st s] > 1 && [st length] > 700 && [st goal] == 24}
kinesinrun play
testkit same "play again: this circuit's title" [list [st state] [st circuit]] {title 2}
kinesinrun stop
testkit same "VMD as it was" [vmdkit sandbox diff $before [vmdkit sandbox state]] {}
testkit same "its keys too" [user list keys] $keys
testkit same "the choices are kept" [list [kinesinrun calm] [kinesinrun sound]] {on off}
kinesinrun play
testkit same "play: the circuit played last" [st circuit] 2
kinesinrun stop

# a start that fails half way leaves nothing behind
rename ::kinesinrun::hud::show ::kinesinrun::hud::show_
proc ::kinesinrun::hud::show {} { error "no screen" }
testkit err "a start that fails says why" {kinesinrun play 1} "*no screen*"
testkit same "and leaves VMD as it was" [list [st state] [vmdkit sandbox diff $before [vmdkit sandbox state]] [string equal [user list keys] $keys]] {closed {} 1}
rename ::kinesinrun::hud::show {}
rename ::kinesinrun::hud::show_ ::kinesinrun::hud::show

# … nor one that fails later
foreach {what proc} {"the path" ::kinesinrun::hud::route "the sound" ::kinesinrun::sound::start} {
    rename $proc ::kept_proc
    proc $proc {args} { error "not today" }
    testkit err "a start that fails at $what says why" {kinesinrun play 1} "*not today*"
    testkit same "and at $what leaves VMD as it was" [after_failure] {closed {} 1}
    rename $proc {}
    rename ::kept_proc $proc
}
kinesinrun play 1
testkit same "after it the game starts" [st state] title
set newer [mol new]
kinesinrun stop
testkit same "a molecule the user made meanwhile stays the top one" [molinfo top] $newer
mol delete $newer
mol top $mine

::kinesinrun::records::add 1 {score 700 count 24 medal bronze life 2}
testkit same "the records, by circuit" [dict get [kinesinrun records] 2 score] 700
kinesinrun records clear
testkit same "cleared" [kinesinrun records] {}
mol delete $mine
testkit done -min 43
