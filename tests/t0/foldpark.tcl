# T0 · foldpark's commands.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require foldpark
testkit begin foldpark

testkit same "version: the package's" [foldpark version] [package provide foldpark]
testkit done -min 1
