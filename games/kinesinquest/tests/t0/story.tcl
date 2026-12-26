# T0 · The words have their sources; every picture and every sound asked for is there.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin story
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-kqs-[pid]-[clock clicks]"]
package require vmdkit::files
package require kinesinquest::story
package require kinesinquest::rules
package require kinesinquest::sound
proc kept_in {args} { vmdkit files read_text [file join $::plugintest::root {*}$args] }
set facts [kept_in docs facts.md]
testkit same "each fact told is in docs/facts.md, word for word" [lmap f [concat {*}[lmap n {0 1 2 3} { ::kinesinquest::story::facts $n }]] { if {[string first "| $f |" $facts] >= 0} continue; set f }] {}
testkit same "nor is one in a note that is not" [lmap n [::kinesinquest::story::notes] { set f [lindex [::kinesinquest::story::note $n] 2]; if {[string first "| $f |" $facts] >= 0} continue; set f }] {}
testkit same "no sign keeps a key unnamed" [lmap {c r s} [concat {*}[lmap n {0 1 2 3} { ::kinesinquest::story::signs $n }]] { set all {}; foreach u {keys pad} { append all [::kinesinquest::story::worded $s $u] }; if {[string first < $all] < 0} continue; set s }] {}

# the pictures the drawing asks for, by its own code
source [file join $::plugintest::root art index.tcl]
set need {nerve sac3 sac_icon snare_open snare_near snare_shut snare_icon boss_shut boss_glow boss_open boss_hit barrel frag0 frag1 taxol linkers loop tau_down dash_l dash_r atp hidden hidden_off tau spring spring_up station cargo check check_on synapse lyso lyso_on acid ride shot bubble crust ring vesicle vesicle_off medal_gold medal_silver medal_bronze dark pale}
foreach s {s b t g} { foreach p {run0 run1 run2 run3 run4 run5 stand jump duck crawl0 crawl1} { foreach w {l r} { lappend need ${s}_${p}_$w } }; for {set i 0} {$i < 16} {incr i} { lappend need ${s}_loop$i } }
foreach i {0 1 2 3} { foreach w {l r} { lappend need dynein${i}_$w great${i}_$w }; lappend need dust$i }
foreach n {1 2 4 8} { lappend need floor$n }
foreach n {1 2 4} { lappend need actin$n }
foreach c {gold blue red green} { foreach i {0 1 2 3 4 5} { lappend need $c$i } }
foreach j {0 1} { foreach i {0 1 2} { lappend need far$j$i } }
foreach z {0.75 1 1.25 1.5} { testkit same "size $z: every picture, and none that is not asked for" [lsort [dict keys $at($z)]] [lsort $need] }

testkit same "every note has its picture" [lmap n [::kinesinquest::story::notes] { set p [lindex [::kinesinquest::story::note $n] 0]; if {$p in $need} continue; set p }] {}

# the sounds: the rules' events, from the list at the top of lib/rules.tcl
regexp {# Events: (.*?)\n\n} [kept_in lib rules.tcl] - said
set events [lsort -unique [lmap {- e} [regexp -all -inline {\{([a-z]+)} $said] { set e }]]
testkit same "every event has a sound" [lmap e $events { if {[dict exists $::kinesinquest::sound::SOUNDS $e]} continue; set e }] {}
set given [lsort -unique [lmap {- a b c} [regexp -all -inline {lappend ev (?:\[list )?(\w+)|return \{(\w+)\}()} [kept_in lib rules.tcl]] { set e $a$b }]]
testkit same "the list is what the rules say" $given $events
set files [lsort [lmap f [glob -directory [file join $::plugintest::root sounds] -tails *.wav] { file rootname $f }]]
testkit same "a file for each sound, a sound for each file" $files [lsort -unique [concat leap music1 music2 music3 music4 [lmap {- s} $::kinesinquest::sound::SOUNDS { lindex $s 0 }]]]
testkit done -min 11
