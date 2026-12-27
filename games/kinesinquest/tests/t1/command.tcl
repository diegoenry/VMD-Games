# T1 · The command, inside VMD: its answers, its errors, and VMD left as it was.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin command
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-kqc-[pid]-[clock clicks]"]
package require vmdkit::sandbox
package require kinesinquest
set ::kinesinquest::sound::Command {}
set ::kinesinquest::pad::Command {}
vmdkit sandbox check "opened and closed, VMD is as it was" {
    ::kinesinquest::drive::start
    ::plugintest::settle 200
    kinesinquest press go
    ::plugintest::settle 500
    kinesinquest press right
    kinesinquest release right
    ::plugintest::settle 300
    set ::now [kinesinquest status]
    kinesinquest play 3
    set ::third [dict get [kinesinquest status] level]
    kinesinquest stop
}
testkit same "a level is begun by its number" $third 3
testkit same "where it was" [list [dict get $now state] [dict get $now level] [dict get $now lives]] {play 1 4}
testkit err "a level with no game open" { kinesinquest play 2 } "*no game is open*" {KINESINQUEST STATE}
testkit err "there is no fifth level" { kinesinquest play 5 } "*1 to 4*" {KINESINQUEST VALUE}
testkit same "closed" [dict get [kinesinquest status] state] closed
testkit err "a key that is none" { kinesinquest press fly } "*no key*" {KINESINQUEST VALUE}
testkit err "no game open" { kinesinquest press go } "*no game is open*" {KINESINQUEST STATE}
testkit err "too many words" { kinesinquest sound on off } "wrong # args*" {KINESINQUEST USAGE}
testkit err "neither on nor off" { kinesinquest calm maybe } "*on or off*" {KINESINQUEST VALUE}
testkit err "records: only clear" { kinesinquest records forget } "*clear*" {KINESINQUEST VALUE}
testkit same "sound off and on" [list [kinesinquest sound off] [kinesinquest sound] [kinesinquest sound on]] {off off on}
testkit same "calm on and off" [list [kinesinquest calm on] [kinesinquest calm off]] {on off}
testkit same "no record, then none to clear" [list [kinesinquest records] [kinesinquest records clear]] {{} {}}
testkit done -min 14
