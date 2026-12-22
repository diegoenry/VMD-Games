# T1 · The command, inside VMD: its answers, its errors, and VMD left as it was.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin command
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-dic-[pid]-[clock clicks]"]
package require vmdkit::sandbox
package require druginvaders
set ::druginvaders::sound::Command {}
set ::druginvaders::pad::Command {}
vmdkit sandbox check "opened and closed, VMD is as it was" {
    ::druginvaders::drive::start 0
    ::plugintest::settle 200
    druginvaders press go
    ::plugintest::settle 500
    druginvaders press go
    druginvaders release go
    ::plugintest::settle 300
    set ::now [druginvaders status]
    druginvaders stop
}
testkit same "where it was" [list [dict get $now state] [dict get $now level] [dict get $now stage] [dict get $now hearts]] {play 1 1 5}
testkit same "closed" [dict get [druginvaders status] state] closed
testkit err "a level that is none" { druginvaders play 4 } "*1 to 3" {DRUGINVADERS VALUE}
testkit err "a key that is none" { druginvaders press jump } "*no key*" {DRUGINVADERS VALUE}
testkit err "no game open" { druginvaders press go } "*no game is open*" {DRUGINVADERS STATE}
testkit err "too many words" { druginvaders sound on off } "wrong # args*" {DRUGINVADERS USAGE}
testkit err "neither on nor off" { druginvaders calm maybe } "*on or off*" {DRUGINVADERS VALUE}
testkit err "records: only clear" { druginvaders records forget } "*clear*" {DRUGINVADERS VALUE}
testkit same "sound off and on" [list [druginvaders sound off] [druginvaders sound] [druginvaders sound on]] {off off on}
testkit same "calm on and off" [list [druginvaders calm on] [druginvaders calm off]] {on off}
testkit same "no record, then none to clear" [list [druginvaders records] [druginvaders records clear]] {{} {}}
testkit done -min 12
