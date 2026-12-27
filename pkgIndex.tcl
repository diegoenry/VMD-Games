# The package index of the VMD games: one line on auto_path,
#   lappend auto_path /path/to/VMD-games
# and Tcl knows each game, the code they share and the one copy of VMDKit, which is
# declared below by VMDKit's tools/vendor.tcl.

if {![package vsatisfies [package provide Tcl] 8.6-]} { return }

::apply {{dir} { source -encoding utf-8 [file join $dir pkgIndex.tcl] }} [file join $dir shared]
::apply {{dir} { source -encoding utf-8 [file join $dir pkgIndex.tcl] }} [file join $dir games racetrack]
::apply {{dir} { source -encoding utf-8 [file join $dir pkgIndex.tcl] }} [file join $dir games virusassembler]
::apply {{dir} { source -encoding utf-8 [file join $dir pkgIndex.tcl] }} [file join $dir games foldpark]
::apply {{dir} { source -encoding utf-8 [file join $dir pkgIndex.tcl] }} [file join $dir games kinesinrun]
::apply {{dir} { source -encoding utf-8 [file join $dir pkgIndex.tcl] }} [file join $dir games odyssey]
::apply {{dir} { source -encoding utf-8 [file join $dir pkgIndex.tcl] }} [file join $dir games druginvaders]
::apply {{dir} { source -encoding utf-8 [file join $dir pkgIndex.tcl] }} [file join $dir games kinesinquest]

# >>> VMDKit: the copy in vendor/vmdkit, declared by VMDKit's tools/vendor.tcl (run it again; do not edit)
::apply {{dir} { source -encoding utf-8 [file join $dir pkgIndex.tcl] }} [file join $dir vendor vmdkit]
# <<< VMDKit
