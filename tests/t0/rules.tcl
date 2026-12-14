# T0 · FoldPark's rules: its copy of VMDKit is the release VENDOR.json
# names, unchanged and declared, and the copy is what loads; VMDKit's lint
# finds nothing in its files (lint.allow says what was looked at); every
# command has its section in docs/commands.md, and every section a
# command; its version is said alike everywhere.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require vmdkit::vendor
package require vmdkit::lint
package require foldpark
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
testkit same "every command has its section in docs/commands.md, and every section a command" [vmdkit lint pages ::foldpark $page foldpark] {}
set index [vmdkit files read_text [file join $root pkgIndex.tcl]]
set changelog [vmdkit files read_text [file join $root CHANGELOG.md]]
set indexed ""
regexp {package ifneeded foldpark (\S+) } $index -> indexed
set v [package provide foldpark]
testkit same "its version is the same in foldpark.tcl, pkgIndex.tcl and the changelog" [list [foldpark version] $indexed [expr {[string first "\n## $v " $changelog] >= 0}]] [list $v $v 1]
testkit done -min 5
