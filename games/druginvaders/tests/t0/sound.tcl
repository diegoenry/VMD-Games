# T0 · Every sound asked for is there, everything the rules say is heard, and nothing is played here.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin sound
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-dis-[pid]-[clock clicks]"]
package require vmdkit::files
package require druginvaders::rules
package require druginvaders::sound
set dir [file join $::plugintest::root sounds]
testkit same "a file for each sound, a sound for each file" [lsort [lmap f [glob -directory $dir -tails *.wav] { file rootname $f }]] [lsort [::druginvaders::sound::names]]
set played {}
set levels {}
proc ::druginvaders::sound::Play {name volume} { lappend ::played $name; lappend ::levels $volume }
proc ::druginvaders::sound::Say {line} {}
set st [::druginvaders::rules::fresh 0 1]
set words {fire right wrong bossright bosswrong graze hit lost dash blast full charge shoot beam dive twin slow virion capsule took announce mutate rage bossdown row enter clear won}
set said [regexp -all -inline -- {# Events:.*?\n\n} [vmdkit files read_text [file join $::plugintest::root lib rules.tcl]]]
testkit same "these are the rules' words" [lsort -unique [lmap {a b} [regexp -all -inline -- {\{([a-z]+)} $said] { set b }]] [lsort $words]
set silent {}
foreach w $words { set played {}; ::druginvaders::sound::heard [list $w 2 x] $st; if {![llength $played]} { lappend silent $w }; foreach p $played { if {$p ni [::druginvaders::sound::names]} { testkit check "$w plays $p, which is none" 0 } } }
testkit same "all are heard but these" $silent {shoot enter}
testkit same "the music has its layers" [lmap i {0 1 2 3 4 5 6 7 8} { ::druginvaders::sound::music_for $i; set ::druginvaders::sound::Layers }] {1 2 4 2 3 4 3 3 4}
testkit check "none is louder than it can be" {[tcl::mathfunc::max {*}$levels] <= 1.0}
testkit done -min 5
