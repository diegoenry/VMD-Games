# T0 · The words: each protein and each boss has its own, and every one has its source; the pictures are all there.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin story
package require vmdkit::files
package require druginvaders::story
namespace import ::druginvaders::targets::*
set S ::druginvaders::story
set facts [vmdkit files read_text [file join $::plugintest::root docs facts.md]]
proc sourced {text} { expr {[string first $text $::facts] >= 0} }
testkit same "what each protein does is in docs/facts.md, word for word" [lmap k [kinds] { if {[sourced [${S}::does $k]]} continue; set k }] {}
testkit same "and what became of each boss" [lmap k [bosses] { if {[sourced [${S}::life $k]]} continue; set k }] {}
testkit same "each fights in some way" [lmap k [kinds] { if {[${S}::fights $k] ne ""} continue; set k }] {}
testkit same "each entry shown is named there" [lmap k [kinds] { if {[sourced [of $k pdb]]} continue; set k }] {}
testkit same "three levels" [lmap n {0 1 2} { ${S}::level $n }] {Cadet Pilot Ace}

# the pictures: every name the game can ask for, at every size
source [file join $::plugintest::root art index.tcl]
set need {ship_l ship ship_r ship_l_w ship_w ship_r_w fire0 fire1 fire2 shield phosphate dart half peptide adenosine virion heart heart_off medal_gold medal_silver medal_bronze dark pale}
foreach k [kinds] { foreach p {p w c} { lappend need ${p}_$k } }
foreach k [bosses] { foreach m {{} m} { foreach h {{} _w _c} { lappend need boss_$k$m$h } } }
foreach d [drugs] { lappend need d_$d i_$d k_$d; foreach b {X Y A B} { lappend need s_${b}_$d } }
foreach b {X Y A B} { lappend need b_$b b_${b}_on }
foreach c {gold blue red green} { foreach i {0 1 2 3 4 5} { lappend need $c$i } }
foreach i {0 1 2 3} { lappend need clink$i }
proc size_of {f} { set ch [open $f rb]; set h [read $ch 24]; close $ch; binary scan $h @16II w h; list $w $h }
foreach z {0.75 1 1.25 1.5} {
    testkit same "size $z: every picture there, and none that is not asked for" [lsort [dict keys $at($z)]] [lsort $need]
    set sizes [dict create]
    foreach f [glob -directory [file join $::plugintest::root art $z] *.png] { dict set sizes [file rootname [file tail $f]] [size_of $f] }
    testkit same "size $z: each within its strip" [lmap {n r} $at($z) { lassign $r s x y a b; lassign [dict get $sizes $s] w h; if {$x + $a <= $w && $y + $b <= $h} continue; set n }] {}
    testkit same "size $z: what is behind fills the field" [size_of [file join $::plugintest::root art $z back.png]] [list [expr {int(1280 * $z)}] [expr {int(720 * $z)}]]
}
testkit done -min 17
