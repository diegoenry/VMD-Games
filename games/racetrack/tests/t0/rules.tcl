# T0 · RaceTrack's rules: its copy of VMDKit is the release VENDOR.json
# names, unchanged and declared, and the copy is what loads; VMDKit's lint
# finds nothing in its files (lint.allow says what was looked at); every
# command has its section in docs/commands.md, and every section a
# command; its version is said alike everywhere.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require vmdkit::vendor
package require vmdkit::lint
package require vmdkit::json
package require racetrack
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
testkit same "every command has its section in docs/commands.md, and every section a command" [vmdkit lint pages ::racetrack $page racetrack] {}
set index [vmdkit files read_text [file join $root pkgIndex.tcl]]
set changelog [vmdkit files read_text [file join $root CHANGELOG.md]]
set indexed ""
regexp {package ifneeded racetrack (\S+) } $index -> indexed
set v [package provide racetrack]
testkit same "its version is the same in racetrack.tcl, pkgIndex.tcl and the changelog" [list [racetrack version] $indexed [expr {[string first "\n## $v " $changelog] >= 0}]] [list $v $v 1]

# FoldPark's pieces, copied renamed by tools/foldpark_copy.tcl, never edited by hand.
set fromfile [file join $root lib fp FROM.json]
if {[file exists $fromfile]} {
    set from [vmdkit json parse [vmdkit files read_text $fromfile]]
    testkit check "FROM.json records FoldPark's commit" {[regexp {^[0-9a-f]{40}$} [dict get $from commit]]}
    set bad {}
    dict for {name sum} [dict get $from files] {
        set f [file join $root lib fp $name]
        if {![file exists $f] || [vmdkit files sha256 $f] ne $sum} { lappend bad $name }
    }
    testkit same "the copied files are as copied (tools/foldpark_copy.tcl again to refresh)" $bad {}
    set named {}
    foreach f [glob -directory [file join $root lib fp] *.tcl] {
        set text [vmdkit files read_text $f]
        if {[string first foldpark:: $text] >= 0 || [string first FOLDPARK $text] >= 0} { lappend named [file tail $f] }
    }
    testkit same "no copied file names FoldPark's namespace or error codes" $named {}
    testkit same "four files copied" [lsort [dict keys [dict get $from files]]] {carts.tcl chain.tcl curve.tcl vec.tcl}
} else {
    testkit check "lib/fp/FROM.json exists (tools/foldpark_copy.tcl writes it)" {0}
}
testkit done -min 9
