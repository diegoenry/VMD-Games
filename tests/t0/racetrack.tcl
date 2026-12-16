# T0 · racetrack's commands.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require racetrack
testkit begin racetrack

testkit same "version: the package's" [racetrack version] [package provide racetrack]
testkit same "commands: the spec's set" [lsort [dict keys [namespace ensemble configure ::racetrack -map]]] \
    [lsort {build pieces drive pause stop reset camera car map rival records status input clear gui version}]
testkit err "commands: an unknown one" { racetrack fly } "*fly*" *
testkit done -min 3
