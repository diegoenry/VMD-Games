# T0 · VirusAssembler's rules: its copy of VMDKit is the release VENDOR.json
# names, unchanged and declared, and the copy is what loads; VMDKit's lint
# finds nothing in its files (lint.allow says what was looked at); every
# command has its section in docs/commands.md, and every section a
# command; its version is said alike everywhere.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require vmdkit::vendor
package require vmdkit::lint
package require virusassembler
testkit begin rules
set root $::plugintest::root

testkit same "its copy of VMDKit is the release VENDOR.json names, unchanged and declared" [vmdkit vendor check $root] {}
testkit same "the VMDKit loaded is its copy" [file normalize [vmdkit root]] [file normalize [file join $root vendor vmdkit]]
set found {}
foreach f [vmdkit lint project $root] {
    if {[dict get $f allowed] eq ""} { lappend found "[dict get $f rule] [dict get $f file]:[dict get $f line]: [dict get $f says]" }
}
testkit same "VMDKit's lint finds nothing (tclsh8.6 vendor/vmdkit/tools/lint.tcl . lists it)" $found {}
set page [file join $root docs commands.md]
testkit same "every command has its section in docs/commands.md, and every section a command" [vmdkit lint pages ::virusassembler $page virusassembler] {}
set index [vmdkit files read_text [file join $root pkgIndex.tcl]]
set changelog [vmdkit files read_text [file join $root CHANGELOG.md]]
set indexed ""
regexp {package ifneeded virusassembler (\S+) } $index -> indexed
set v [package provide virusassembler]
testkit same "its version is the same in virusassembler.tcl, pkgIndex.tcl and the changelog" [list [virusassembler version] $indexed [expr {[string first "\n## $v " $changelog] >= 0}]] [list $v $v 1]
testkit check "its licence is MIT" {[string match "MIT License*" [vmdkit files read_text [file join $root LICENSE]]]}

# The owner's rule: nothing of CageMatch (GPL-3) in the game. The documents of
# the design may name it; no code, level, test or page of the game does.
proc named {folder} {
    set out {}
    foreach f [glob -nocomplain -directory $folder *] {
        if {[file isdirectory $f]} {
            if {[file tail $f] in {vendor out superpowers}} continue
            lappend out {*}[named $f]
            continue
        }
        set ch [open $f rb]
        try { set text [read $ch] } finally { close $ch }
        if {[string match "\x1f\x8b*" $text]} { set text [zlib gunzip $text] }
        if {[file tail $f] ni {rules.tcl 0002-nothing-of-cagematch.md AGENTS.md} && [regexp -nocase {cagematch} $text]} { lappend out $f }
    }
    return $out
}
testkit same "no_cagematch: no file of the game names it" [named $root] {}
testkit done -min 7
