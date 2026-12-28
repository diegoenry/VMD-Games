# T0 · FoldPark's rules: every command has its section in docs/commands.md, and every
# section a command; its version is said alike everywhere. (The copy of VMDKit and the
# lint are the repository's: tests/t0/rules.tcl.)

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require vmdkit::lint
package require foldpark
testkit begin rules
set root $::plugintest::root

set page [file join $root docs commands.md]
testkit same "every command has its section in docs/commands.md, and every section a command" [vmdkit lint pages ::foldpark $page foldpark] {}
set index [vmdkit files read_text [file join $root pkgIndex.tcl]]
set changelog [vmdkit files read_text [file join $root CHANGELOG.md]]
set indexed ""
regexp {package ifneeded foldpark (\S+) } $index -> indexed
set v [package provide foldpark]
testkit same "its version is the same in foldpark.tcl, pkgIndex.tcl and the changelog" [list [foldpark version] $indexed [expr {[string first "\n## $v " $changelog] >= 0}]] [list $v $v 1]
# Attribution: FoldPark for VMD is a port of FoldPark (MIT) and of parts of
# three.js (MIT); each licence travels with it as published, the README
# says so, and every Tcl file names where it comes from.
testkit check "its licence is MIT, as FoldPark's" {[string match "MIT License*" [vmdkit files read_text [file join $root LICENSE]]]}
set fp [vmdkit files read_text [file join $root LICENSE-FoldPark]]
set three [vmdkit files read_text [file join $root LICENSE-three.js]]
set readme [vmdkit files read_text [file join $root README.md]]
set notice "The above copyright notice and this permission notice shall be included in all\ncopies or substantial portions of the Software."
testkit same "FoldPark's MIT licence is carried as published" \
    [list [string match "MIT License\n\nCopyright (c) 2026 Foldpark contributors\n*" $fp] [expr {[string first $notice $fp] >= 0}]] {1 1}
testkit same "three.js's MIT licence is carried as published" \
    [string match "The MIT License\n\nCopyright © 2010-2026 three.js authors\n*" $three] 1
testkit same "the README says it is a port of FoldPark, its site, its source and its licence" \
    [lmap s {https://contessotolab.org/foldpark/ https://github.com/contessoto/Foldpark LICENSE-FoldPark LICENSE-three.js "MIT License"} {
        expr {[string first $s $readme] >= 0}
    }] {1 1 1 1 1}
set unnamed {}
# (four of its files are in shared/foldpark, with RaceTrack)
set shared [file join $::plugintest::repo shared foldpark]
foreach f [concat [list [file join $root foldpark.tcl]] [lsort [glob -directory [file join $root lib] *.tcl]] [lsort [glob -directory $shared *.tcl]]] {
    set head [join [lrange [split [vmdkit files read_text $f] \n] 0 12] \n]
    # vec and curve are three.js's; landscape is FoldPark's with three.js's
    # shapes (icosahedron, box, grid), quaternions and colour conversion
    switch -- [file tail $f] {
        vec.tcl - curve.tcl { set want {LICENSE-three.js} }
        landscape.tcl - carts.tcl { set want {LICENSE-FoldPark LICENSE-three.js} }
        default { set want {LICENSE-FoldPark} }
    }
    foreach w $want { if {[string first $w $head] < 0} { lappend unnamed "$f: $w" } }
}
testkit same "every Tcl file names where it comes from and its licence" $unnamed {}
set credit [string range $readme [string first "- **three.js**" $readme] end]
set credit [string range $credit 0 [string first "\n- **" $credit 2]]
testkit same "the README's three.js credit names every file that ports three.js" \
    [lmap f {shared/foldpark/vec.tcl shared/foldpark/curve.tcl lib/landscape.tcl shared/foldpark/carts.tcl} { expr {[string first $f $credit] >= 0} }] {1 1 1 1}
foreach l {LICENSE LICENSE-FoldPark LICENSE-three.js} {
    testkit same "$l travels with the shared files" [vmdkit files read_text [file join $shared $l]] [vmdkit files read_text [file join $root $l]]
}
# VMD's lassign is a script procedure, some ten times slower than Tcl's: none where the
# code runs for every sample, atom or tick
set slow {}
foreach f [concat [lsort [glob -directory $shared *.tcl]] [lmap n {track ride player contacts} { file join $root lib $n.tcl }]] {
    if {[regexp -line {^[^#\n]*\mlassign\M} [vmdkit files read_text $f]]} { lappend slow [file tail $f] }
}
testkit same "no lassign in the vectors, the curves, the cars, the chain, the track, the ride and the player" $slow {}
testkit done -min 12
