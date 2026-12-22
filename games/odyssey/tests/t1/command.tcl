# T1 · odyssey's commands in VMD: what they return, what they refuse, the 3D window's
# keys taken for the game and given back, VMD as it was found.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-command-[pid]-[clock clicks]"]
testkit begin command
package require odyssey
package require vmdkit::sandbox
set ::odyssey::drive::Timer 0
set ::odyssey::sound::Command ""
set now 1000.0
proc go {secs} { while {$secs > 0} { set secs [expr {$secs - 0.02}]; set ::now [expr {$::now + 20}]; ::odyssey::drive::tick $::now } }
proc st {k} { dict get [odyssey status] $k }
# (text mode has no window to hand keys to: said to have one, so that they are taken)
proc ::vmdgames::hotkeys::able {} { return 1 }
set mine [mol new]
set before [vmdkit sandbox state]
set keys [user list keys]

testkit same "its version" [odyssey version] [package provide odyssey]
testkit same "closed" [odyssey status] {state closed}
testkit same "the choices before the first game" [list [odyssey sound] [odyssey calm]] {on off}
testkit same "no records yet" [odyssey records] {}
testkit same "nothing of VMD's is touched until it is played" [vmdkit sandbox diff $before [vmdkit sandbox state]] {}
testkit err "no difficulty 4" {odyssey play 4} "*1 to 3*"
testkit err "no difficulty x" {odyssey play x} "*1 to 3*"
foreach call {{play 1 2} {press} {pause 1} {stop 1} {status 1} {version 1} {gui 1} {sound on off} {gamepad on off} {records all more}} {
    testkit same "a call written wrong: $call" [list [catch { odyssey {*}$call } - o] [dict get $o -errorcode]] {1 {ODYSSEY USAGE}}
}
proc after_failure {} { list [st state] [vmdkit sandbox diff $::before [vmdkit sandbox state]] [string equal [user list keys] $::keys] }
foreach call {{press fly} {sound loud} {calm maybe} {gamepad maybe} {records all}} {
    testkit same "a value refused: $call" [list [catch { odyssey {*}$call } - o] [dict get $o -errorcode]] {1 {ODYSSEY VALUE}}
}
testkit same "no game to press a key in, or to pause" [list [catch { odyssey press act } - o] [dict get $o -errorcode] [catch { odyssey pause } - o] [dict get $o -errorcode]] {1 {ODYSSEY STATE} 1 {ODYSSEY STATE}}

odyssey play 2
testkit same "difficulty 2 at the title" [list [st state] [st difficulty] [st leg]] {title 2 1}
testkit check "the 3D window's keys are the game's" {[user list keys] ne $keys}
odyssey press go
for {set i 0} {$i < 200 && [st state] ne "flight"} {incr i} { go 0.1 }
go 2
testkit same "flying" [st state] flight
odyssey pause
testkit same "paused" [st state] paused
odyssey pause
testkit same "and on" [st state] flight
odyssey calm on
odyssey sound off
testkit same "the choices, in a game" [list [odyssey calm] [odyssey sound] [st calm] [st sound]] {on off on none}
testkit check "where it is" {[st s] > 1 && [st length] > 60 && [st quota] == 2 && [st shields] == 3 && [st air] < 31 && [st score] >= 0}
odyssey play
testkit same "play again: the title" [list [st state] [st difficulty]] {title 2}
odyssey stop
testkit same "VMD as it was" [vmdkit sandbox diff $before [vmdkit sandbox state]] {}
testkit same "its keys too" [user list keys] $keys
testkit same "the choices are kept" [list [odyssey calm] [odyssey sound]] {on off}
odyssey play
testkit same "play: the difficulty flown last" [st difficulty] 2
odyssey stop

# a start that fails half way leaves nothing behind
rename ::odyssey::hud::show ::odyssey::hud::show_
proc ::odyssey::hud::show {} { error "no screen" }
testkit err "a start that fails says why" {odyssey play 1} "*no screen*"
testkit same "and leaves VMD as it was" [list [st state] [vmdkit sandbox diff $before [vmdkit sandbox state]] [string equal [user list keys] $keys]] {closed {} 1}
rename ::odyssey::hud::show {}
rename ::odyssey::hud::show_ ::odyssey::hud::show

# … nor one that fails later
foreach {what proc} {"the world" ::odyssey::world::begin "the sound" ::odyssey::sound::start} {
    rename $proc ::kept_proc
    proc $proc {args} { error "not today" }
    testkit err "a start that fails at $what says why" {odyssey play 1} "*not today*"
    testkit same "and at $what leaves VMD as it was" [after_failure] {closed {} 1}
    rename $proc {}
    rename ::kept_proc $proc
}
odyssey play 1
testkit same "after it the game starts" [st state] title
set newer [mol new]
odyssey stop
testkit same "a molecule the user made meanwhile stays the top one" [molinfo top] $newer
mol delete $newer
mol top $mine

::odyssey::records::add 1 {score 700 medal bronze route shelter retries 0}
testkit same "the records, by difficulty" [dict get [odyssey records] 2 score] 700
odyssey records clear
testkit same "cleared" [odyssey records] {}
mol delete $mine
testkit done -min 43
