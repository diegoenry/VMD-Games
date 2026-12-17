# T1 · the HUD in VMD: in its corners whatever the window's shape, its words on
# panels, the net as the game is, still while the shell turns.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixture.tcl]
package require virusassembler::hud
package require virusassembler::scene
package require virusassembler::players
package require vmdkit::json
testkit begin hud
set H ::virusassembler::hud
set G ::virusassembler::game
set P ::virusassembler::players
proc shapes {} { concat {*}[lmap m [${::H}::mols] { lmap i [graphics $m list] { graphics $m info $i } }] }
proc texts {} { lmap s [shapes] { if {[lindex $s 0] ne "text"} continue; lindex $s 2 } }
proc points {} { concat {*}[lmap s [shapes] { switch -- [lindex $s 0] { triangle { lrange $s 1 3 } line { lrange $s 1 2 } sphere - text { lrange $s 1 1 } default { continue } } }] }
proc colour {name} { lindex [graphics [lindex [${::H}::mols] 0] info 0] 1 }

set l [vatest::level 1QGT]
set g [${G}::start $l clock 6]
for {set k 0} {$k < 9} {incr k} { set g [${G}::tick $g 6]; set g [${G}::dock $g {*}[${P}::choose $g anywhere]] }
lassign [${P}::choose $g best] site spin
${H}::show $l
testkit same "hud: two molecules" [llength [${H}::mols]] 2
set now 0.0
foreach shape {{1100 700 6 -2} {600 900 6 -2} {1600 500 6 -2} {1100 700 4 -1}} {
    lassign $shape w h dh dd
    set ${H}::Window [list $w $h]; display height $dh; display distance $dd
    ${H}::refresh $g $site $spin [set now [expr {$now + 1}]] -best 151.5 -state playing
    ${H}::say "a message as long as they get" 5
    ${H}::refresh $g $site $spin [set now [expr {$now + 1}]] -best 151.5 -state playing
    lassign [dict values [${H}::layout $w $h $dh $dd]] hw hh
    set out 0; set right -9; set left 9
    foreach p [points] { lassign $p x y; if {abs($x) > $hw || abs($y) > $hh} { incr out }; set right [expr {max($right, $x)}]; set left [expr {min($left, $x)}] }
    # the words' far ends too, on a panel each
    set letter [expr {$::virusassembler::hud::LETTER * $hh}]
    set boxes {}; set k -1; set all [shapes]
    foreach s $all { if {[lindex $s 0] eq "triangle"} { lappend boxes [lrange $s 1 3] } }
    set off {}
    foreach s $all {
        if {[lindex $s 0] ne "text"} continue
        lassign [lindex $s 1] x y
        set end [expr {$x + [string length [lindex $s 2]] * $letter * [dict get [lrange $s 3 end] size]}]
        if {$end > $hw} { incr out }
        if {[string match "a message*" [lindex $s 2]]} continue
        set on 0
        foreach b $boxes {
            set xs [lsort -real [lmap p $b {lindex $p 0}]]; set ys [lsort -real [lmap p $b {lindex $p 1}]]
            if {$x >= [lindex $xs 0] && $end <= [lindex $xs end] && $y >= [lindex $ys 0] && $y <= [lindex $ys end]} { set on 1; break }
        }
        if {!$on} { lappend off [lindex $s 2] }
    }
    testkit same "hud_corners: $shape: nothing off the screen" $out 0
    testkit same "hud_panels: $shape: every word on a panel" $off {}
    testkit check "hud_corners: $shape: in both its corners" {$right > 0.9 * $hw && $left < -0.9 * $hw}
}
set ${H}::Window ""; display height 6; display distance -2
${H}::refresh $g $site $spin [set now [expr {$now + 10}]] -best 151.5 -state playing
set said [texts]
testkit check "hud_text: the level, the time, what is built" {"HEPATITIS B CORE" in $said && [${H}::clock_words [${G}::score $g]] in $said && "[expr {42 - [dict size [dict get $g free]]}]/42" in $said}
testkit check "hud_text: the place under the cursor" {[lindex [${H}::place_words $g $site $spin] 0] in $said}

testkit check "hud_text: the keys are not said for ever" {![llength [lsearch -all $said "*dock*"]]}
set first [${G}::start $l clock 6]
${H}::refresh $first 0 0 [set now [expr {$now + 10}]] -state playing
testkit check "hud_text: but at first: the key that docks in both windows" {[llength [lsearch -all [texts] "*F dock*"]] == 1 && ![llength [lsearch -all [texts] "*Space*"]]}
${H}::refresh $g $site $spin [set now [expr {$now + 10}]] -best 151.5 -state playing
testkit same "hud_words: bonds about to fall" [${H}::bonds_words 6 0 3] "6 bonds, 3 about to fall: will tremble"

# small: what they cover of the screen, and letters that can still be read
set ${H}::Window {1200 800}
${H}::refresh $g $site $spin [set now [expr {$now + 10}]] -best 151.5 -state playing
proc covered {} {
    lassign $::virusassembler::hud::L hw hh k
    set sum 0.0
    foreach b [::virusassembler::hud::Places] { if {$b eq ""} continue; lassign $b x0 y0 x1 y1; set sum [expr {$sum + ($x1 - $x0) * ($y1 - $y0)}] }
    expr {100 * $sum / (4 * $hw * $hh)}
}
testkit check "hud_small: the panels cover [format %.1f [covered]]% of the screen (they covered 29)" {[covered] < 7.5}
set least [tcl::mathfunc::min {*}[lmap s [shapes] { if {[lindex $s 0] ne "text"} continue; dict get [lrange $s 3 end] size }]]
testkit check "hud_small: no letter smaller than half VMD's own" {$least >= 0.49}
set ${H}::Window ""
${H}::refresh $g $site $spin [set now [expr {$now + 10}]] -best 151.5 -state playing

# the net: as many cells of each colour as the game has
proc cells {shade} {
    set n 0; set on 0
    foreach s [lmap i [graphics [lindex [${::H}::mols] 1] list] { graphics [lindex [${::H}::mols] 1] info $i }] {
        if {[lindex $s 0] eq "color"} { set on [expr {[lindex $s 1] in $shade}] }
        if {$on && [lindex $s 0] eq "triangle"} { incr n }
    }
    return $n
}
set trembling [concat {*}[lmap id [dict keys [dict get $g weak]] {dict get $g pieces $id}]]
set want(five) 0; set want(six) 0; set want(weak) 0
foreach c [dict keys [dict get $g shell]] {
    set r [lindex [dict get $l ring] $c]
    if {$c in $trembling} { incr want(weak) [expr {$r - 2}] } elseif {$r == 5} { incr want(five) 3 } else { incr want(six) 4 }
}
testkit same "hud_net: orange, blue and, trembling, yellow" [list [cells {17}] [cells {18}] [cells {yellow 4}]] [list $want(five) $want(six) $want(weak)]

# the gauge
testkit same "hud_gauge: the loose protein in words" [expr {"[expr {int([${G}::loose $g])}] loose" in $said}] 1
# calm: pieces, no gauge
set c [${G}::calm $g]
${H}::refresh $c $site $spin [set now [expr {$now + 10}]] -best "" -state playing
testkit check "hud_text: calm: pieces, not time, and no gauge" {"9 pieces" in [texts] && ![llength [lsearch -all [texts] "* loose"]]}
# the end
set e $c
while {[dict get $e over] eq ""} { set e [${G}::dock $e {*}[${P}::choose $e best]] }
${H}::refresh $e 0 0 [set now [expr {$now + 10}]] -best 18 -state closed -new {best medal}
set said [texts]
testkit check "hud_card: the shell closed" {"HEPATITIS B CORE" in $said && "42 capsomers, 240 chains, T = 4" in $said && "[${G}::score $e] pieces" in $said && "your best" in $said}
set t [${G}::start $l clock 6]; while {[dict get $t over] eq ""} { set t [${G}::tick $t 5] }
${H}::refresh $t 0 0 [set now [expr {$now + 10}]] -best "" -state lost
testkit check "hud_card: lost, and why" {"THE PROTEIN CLUMPED" in [texts]}
# a shell that grows up says so
set l4 [vatest::level 3E8K]; set e4 [${G}::start $l4 calm 1]; while {[dict get $e4 over] eq ""} { set e4 [${G}::dock $e4 {*}[${P}::choose $e4 best]] }
${H}::show $l4; ${H}::refresh $e4 0 0 [set now [expr {$now + 10}]] -state closed
testkit check "hud_card: what HK97 becomes" {"and it grows into the HK97 head" in [texts]}
${H}::show $l
${H}::refresh $g $site $spin [set now [expr {$now + 10}]] -best "" -state paused
testkit check "hud_card: paused" {"PAUSED" in [texts]}

# still
set m [lmap x [${H}::mols] {vmdkit vmd views $x}]
rotate y by 30; scale by 1.5; translate by 0.2 0 0
testkit same "hud_still: whatever the mouse does" [lmap x [${H}::mols] {vmdkit vmd views $x}] $m
# quick
set us [lindex [time { ${H}::refresh [set g [${G}::tick $g 0.001]] $site $spin [set now [expr {$now + 0.2}]] -best "" -state playing } 50] 0]
testkit note [format "hud_time: %.0f µs when only the time changes" $us]
testkit check "hud_time: 2 ms or less" {$us <= 2000}
${H}::hide
testkit same "hud_hide: gone" [${H}::mols] {}
testkit done -min 30
