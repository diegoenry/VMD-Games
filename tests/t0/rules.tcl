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
# These games and the shared arcade parts use nothing of VMDKit: no package of it, no command.
# (Their tests do: the harness is the repository's. A comment may name it, and the folder
# of the records is still ~/.vmdkit.)
set uses {}
set files [glob -nocomplain -directory [file join $repo shared] *.tcl arcade/*.tcl]
foreach g {druginvaders kinesinquest kinesinrun odyssey} {
    lappend files {*}[glob -nocomplain -directory [file join $repo games $g] *.tcl lib/*.tcl]
}
foreach f $files {
    # (shared/foldpark is FoldPark's and RaceTrack's, which are built on the kit)
    set n 0
    foreach line [split [vmdkit files read_text $f] \n] {
        incr n
        if {[regexp {^\s*#} $line]} continue
        if {[regexp {(^|[\s\[;\{"])(::)?vmdkit(::|\s)} $line]} { lappend uses "[file tail [file dirname $f]]/[file tail $f]:$n" }
    }
}
testkit check "there are such files ([llength $files])" {[llength $files] > 60}
testkit same "Drug Invaders, Kinesin Quest, Kinesin Run, Odyssey and shared/arcade use nothing of VMDKit" $uses {}
# and they load, and say their version, where there is no VMDKit to load: in an interpreter
# of its own, in which every package of the kit fails when asked for
set alone [interp create]
set loaded {}
foreach g {druginvaders kinesinquest kinesinrun odyssey} {
    lappend loaded [$alone eval [list apply {{repo g} {
        if {![info exists ::barred]} {
            set ::auto_path [list $repo {*}$::auto_path]
            catch { package require no-such-package-of-anybody }
            foreach p [package names] {
                if {[string match vmdkit* $p]} { foreach v [package versions $p] { package ifneeded $p $v [list error "$p was asked for"] } }
            }
            set ::barred 1
        }
        list [catch { package require $g; $g version } said] [regexp {^\d+\.\d+\.\d+$} $said] [namespace exists ::vmdkit]
    }} $repo $g]]
}
testkit same "each loads and says its version with no VMDKit to load" $loaded {{0 1 0} {0 1 0} {0 1 0} {0 1 0}}
testkit same "there, a game of the kit's does ask for it (the check sees)" [$alone eval { catch { package require racetrack } }] 1
interp delete $alone
testkit done -min 15
