# T0 · tools/kit.tcl, on a small kit made here (tests/out): what is not needed is taken
# out and nothing else is touched, VMDKit's own check of the copy still holds, and what
# is wrong is said: a file not needed, a package named and not there, a file edited.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::repo tools kit.tcl]
testkit begin kit

set project [file join $::plugintest::out kit-[pid]-[clock clicks]]
set copy [file join $project vendor vmdkit]
set made {}
proc put {rel text} {
    set f [file join $::project {*}[split $rel /]]
    file mkdir [file dirname $f]
    vmdkit files write_text $f $text -replace 1 -note 0
    if {$rel ni $::made} { lappend ::made $rel }
}
proc there {} {
    lsort [lmap rel $::made { if {![file isfile [file join $::project {*}[split $rel /]]]} continue; set rel }]
}

# the project: its index declares the copy as VMDKit's tool writes it
regexp {# >>> VMDKit.*# <<< VMDKit} [vmdkit files read_text [file join $::plugintest::repo pkgIndex.tcl]] declared
put pkgIndex.tcl "$declared\n"
put game.tcl "package require vmdkit::a\nvmdkit a go\n"
put tools/kit_needs.txt "# what the test uses\nvmdkit::a  the game\nlib/data/  what a reads\n"
# the kit: a requires b; c, d and the tool are not needed
set index ""
foreach {name rel} {a lib/a.tcl b lib/b.tcl c lib/c.tcl d lib/deep/d.tcl} {
    append index "package ifneeded vmdkit::$name 0.1.0 \[list source -encoding utf-8 \[file join \$dir [split $rel /]\]\]\n"
}
set kit [dict create \
    LICENSE "the licence\n" pkgIndex.tcl $index vmdkit.tcl "package provide vmdkit 0.1.0\n" \
    lib/a.tcl "package require vmdkit\npackage require vmdkit::b\n# package require vmdkit::c\n" \
    lib/b.tcl "package require vmdkit\n" lib/c.tcl "package require vmdkit::d\n" lib/deep/d.tcl "\n" \
    lib/data/x.txt "x\n" lib/data/y.txt "y\n" tools/t.sh "true\n"]
set lines {}
dict for {rel text} $kit {
    put vendor/vmdkit/$rel $text
    set f [file join $copy {*}[split $rel /]]
    lappend lines "{\"path\": \"$rel\", \"bytes\": [file size $f], \"sha256\": \"[vmdkit files sha256 $f]\"}"
}
put vendor/vmdkit/VENDOR.json "{\"format\": \"vmdkit-vendor\", \"version\": 1, \"vmdkit\": \"0.1.0\", \"tag\": \"v0.1.0\", \"commit\": \"abc\", \"files\": \[[join $lines ,]\]}\n"
testkit same "the small kit is a copy VMDKit's check takes" [vmdkit vendor check $project] {}

set before [lsort [::vmdgames::kit::check $project]]
testkit same "a whole copy: each file not needed is said" [lmap p $before { lindex $p 0 }] \
    {vendor/vmdkit/lib/c.tcl vendor/vmdkit/lib/deep/d.tcl vendor/vmdkit/tools/t.sh}
set kept {game.tcl pkgIndex.tcl tools/kit_needs.txt vendor/vmdkit/LICENSE vendor/vmdkit/VENDOR.json vendor/vmdkit/lib/a.tcl vendor/vmdkit/lib/b.tcl vendor/vmdkit/lib/data/x.txt vendor/vmdkit/lib/data/y.txt vendor/vmdkit/pkgIndex.tcl vendor/vmdkit/vmdkit.tcl}
testkit same "the trim: what was kept, taken out, and the release had" [::vmdgames::kit::trim $project] {kept 7 removed 3 release 10}
testkit same "what a needs, what it requires and the folder named are there; the rest is not" [there] $kept
testkit same "a folder left empty is gone, one with a file kept is not" \
    [list [file exists [file join $copy lib deep]] [file exists [file join $copy tools]] [file isdirectory [file join $copy lib data]]] {0 0 1}
testkit same "no file kept was changed: VMDKit's check holds" [vmdkit vendor check $project] {}
testkit same "and nothing is wrong" [::vmdgames::kit::check $project] {}
set listing [vmdkit json parse [vmdkit files read_text [file join $copy VENDOR.json]]]
testkit same "VENDOR.json names the release, and how many files it had" \
    [list [dict get $listing vmdkit] [dict get $listing tag] [dict get $listing commit] [dict get $listing release_files] [llength [dict get $listing files]]] \
    {0.1.0 v0.1.0 abc 10 7}
testkit same "a second trim takes nothing out" [::vmdgames::kit::trim $project] {kept 7 removed 0 release 10}

# what is wrong is said, and a trim that cannot be right does nothing
put game.tcl "package require vmdkit::a\nvmdkit a go\n# vmdkit d is not used\nvmdkit c go; ::vmdkit::c::go\n"
testkit same "code that names a package left out" [::vmdgames::kit::check $project] \
    [list "game.tcl:4 uses vmdkit::c, which the copy has not: name it in tools/kit_needs.txt, $::vmdgames::kit::again"]
put game.tcl "package require vmdkit::a\nvmdkit a go\n"
put tools/kit_needs.txt "vmdkit::a  the game\nlib/data/  what a reads\nvmdkit::c  the game, now\nlib/nothing.txt  a name mistaken\n"
testkit err "a package needed that was left out: the release is copied again" { ::vmdgames::kit::trim $project } "*lib/nothing.txt*lib/c.tcl (vmdkit::c) is needed and the copy has not got it*"
testkit same "and nothing was done" [there] $kept
put tools/kit_needs.txt "vmdkit::a  the game\nlib/data/  what a reads\n"
put vendor/vmdkit/lib/b.tcl "package require vmdkit\nproc mine {} {}\n"
testkit err "a copy that was edited is not trimmed" { ::vmdgames::kit::trim $project } "*vendor/vmdkit/lib/b.tcl was edited*"
put tools/kit_needs.txt "vmdkit::a\n"
testkit err "a line of kit_needs.txt says who uses it" { ::vmdgames::kit::needs $project } "tools/kit_needs.txt:1: *"
testkit same "which the check says too" [llength [::vmdgames::kit::check $project]] 1

# what was made is taken away: its files by name, then its folders, once empty
foreach rel $made { file delete -- [file join $project {*}[split $rel /]] }
foreach d {vendor/vmdkit/lib/data vendor/vmdkit/lib/deep vendor/vmdkit/lib vendor/vmdkit/tools vendor/vmdkit vendor tools .} {
    set dir [file normalize [file join $project {*}[split $d /]]]
    if {[file isdirectory $dir] && ![llength [::vmdgames::kit::_entries $dir]]} { file delete -- $dir }
}
testkit same "nothing is left in tests/out" [file exists $project] 0
testkit done -min 12
