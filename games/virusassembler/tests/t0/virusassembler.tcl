# T0 · virusassembler's commands.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require virusassembler
testkit begin virusassembler

testkit same "version: the package's" [virusassembler version] [package provide virusassembler]
testkit done -min 1
