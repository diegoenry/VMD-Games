# T0 · racetrack's commands.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require racetrack
testkit begin racetrack

testkit same "version: the package's" [racetrack version] [package provide racetrack]
testkit done -min 1
