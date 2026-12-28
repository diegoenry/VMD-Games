# T0 · the repository's rules: its copy of VMDKit is of the release VENDOR.json names,
# each file unchanged, and declared; it holds what the games use of the kit and no more
# (tools/kit_needs.txt), and the copy is what loads; VMDKit's lint finds nothing in
# any file (lint.allow says what was looked at); the seven games load from the one
# index, on one copy of the shared code.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require vmdkit::vendor
package require vmdkit::lint
source [file join $::plugintest::repo tools kit.tcl]
testkit begin rules
set repo $::plugintest::repo

testkit same "its copy of VMDKit is of the release VENDOR.json names, each file unchanged, and declared" [vmdkit vendor check $repo] {}
testkit same "the copy holds what the games use of the kit, and no more (tclsh8.6 tools/kit.tcl check lists it)" [::vmdgames::kit::check $repo] {}
testkit same "the VMDKit loaded is its copy" [file normalize [vmdkit root]] [file normalize [file join $repo vendor vmdkit]]
set found {}
foreach f [vmdkit lint project $repo] {
    if {[dict get $f allowed] eq ""} { lappend found "[dict get $f rule] [dict get $f file]:[dict get $f line]: [dict get $f says]" }
}
testkit same "VMDKit's lint finds nothing (tclsh8.6 vendor/vmdkit/tools/lint.tcl . lists it)" $found {}

set games [lsort [glob -tails -directory [file join $repo games] -type d *]]
testkit same "the games" $games {druginvaders foldpark kinesinquest kinesinrun odyssey racetrack virusassembler}
foreach g $games { testkit same "$g loads" [catch {package require $g} err] 0 }

# every package of this repository is declared once (Tcl keeps the last of two), and
# is the file its index names
set declared {}
foreach index [concat [list [file join $repo shared pkgIndex.tcl]] [lmap g $games { file join $repo games $g pkgIndex.tcl }]] {
    foreach {- name} [regexp -all -inline -line {^package ifneeded (\S+)} [vmdkit files read_text $index]] { lappend declared $name }
}
testkit same "no package is declared twice" [lsort $declared] [lsort -unique $declared]
# (read, not loaded: the window modules load Tk, and a tclsh with Tk does not end)
set wrong {}
foreach name $declared {
    set version [lindex [package versions $name] end]
    set file [lindex [package ifneeded $name $version] end]
    if {![file isfile $file] || [string first "\npackage provide $name $version\n" [vmdkit files read_text $file]] < 0} { lappend wrong "$name $version: $file" }
}
testkit same "every package declared is in the file its index names, at that version" $wrong {}
testkit done -min 11
