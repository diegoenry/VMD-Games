# T1 · The screen and the sparks drawn in VMD: each picture once, the panels again only
# when the places change, nothing left after it.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin hud_vmd
package require odyssey::rescue
package require odyssey::hud
package require odyssey::effects
set run [::odyssey::rescue::new 1 5]
proc status {state args} { dict merge [dict get $::run st] [dict remove $::run st] [dict create state $state inside 0 scene 0.0 best "" medal none new_best 0 built 1.0 calm 0 waiting 0 sound on fact "A fact (its source)"] $args }
proc held {key} { set m [::odyssey::stage::id $key]; lmap i [graphics $m list] { graphics $m info $i } }
proc texts {} { lmap g [held hud] { if {[lindex $g 0] ne "text"} continue; lindex $g 2 } }
::odyssey::stage::begin
::odyssey::hud::show
::odyssey::hud::paint [status flight] 0.0
lassign [display get size] w h
testkit same "every word is drawn, once" [lsort [texts]] [lsort [lmap t [::odyssey::hud::words [status flight banner ""] $w $h] { lindex $t 5 }]]
set n [llength [held hud]]
::odyssey::hud::paint [status flight] 0.0
testkit same "drawn again, not twice" [llength [held hud]] $n
# (VMD centres every molecule anew when one is loaded, and the worlds are built after this)
set I {{1 0 0 0} {0 1 0 0} {0 0 1 0} {0 0 0 1}}
foreach key {hud hudback} { molinfo [::odyssey::stage::id $key] set center_matrix [list {{1 0 0 -14} {0 1 0 -21} {0 0 1 -8} {0 0 0 1}}] }
::odyssey::hud::paint [status flight] 0.0
testkit same "it stands before the eye, whatever VMD centred meanwhile" [lmap key {hud hudback} { lindex [molinfo [::odyssey::stage::id $key] get center_matrix] 0 }] [list $I $I]
set m [::odyssey::stage::id hudback]
set back [graphics $m list]
for {set i 0} {$i < 20} {incr i} { ::odyssey::hud::paint [status flight points $i s [expr {$i / 10.0}]] 0.016 }
testkit same "the panels stay while the places do" [graphics $m list] $back
testkit check "a picture is a few hundred shapes ($n)" {$n < 500}
::odyssey::hud::heard {begins 1} [status flight]
::odyssey::hud::paint [status flight] 0.016
testkit check "a leg is said large" {[lsearch -glob [texts] "LEG 2: *"] >= 0}
for {set i 0} {$i < 200} {incr i} { ::odyssey::hud::paint [status flight] 0.016 }
testkit same "and goes" [lsearch -glob [texts] "LEG 2: *"] -1
::odyssey::hud::heard {missed kite 5} [status flight]
::odyssey::hud::paint [status flight] 0.016
testkit check "Kite missed is said" {[lsearch [texts] "KITE MISSED"] >= 0}
for {set i 0} {$i < 200} {incr i} { ::odyssey::hud::paint [status flight] 0.016 }
::odyssey::hud::heard {nope closer} [status flight]
::odyssey::hud::paint [status flight s 1.0] 0.016
testkit check "a D for nothing is answered" {[lsearch [texts] [::odyssey::story::nope closer]] >= 0}
foreach {state args} {title {} paused {} scene {} replay {} result {medal gold} card {at card last {points 1 gold 1 air 2 made 2 quota 2 why {} restored 0}} card {at retry last {points 0 gold 0 air 0 made 0 quota 2 why air restored 0}}} {
    testkit same "$state is drawn" [catch { ::odyssey::hud::paint [status $state {*}$args] 0.016 } err] 0
}
set st [status flight s 8.0]
::odyssey::effects::reset
::odyssey::effects::mols
::odyssey::effects::heard {hit cell 0} $st
::odyssey::effects::step 0.05 $st
set pose [::odyssey::camera::chase $st 0]
proc balls {} { set n 0; foreach m [::odyssey::effects::mols] { foreach i [graphics $m list] { if {[lindex [graphics $m info $i] 0] eq "sphere"} { incr n } } }; return $n }
::odyssey::effects::paint $pose
::odyssey::effects::paint $pose
testkit same "the sparks, once" [balls] [llength [::odyssey::effects::shapes $pose]]
::odyssey::hud::hide
::odyssey::stage::putback
testkit same "nothing left" [molinfo list] {}
testkit done -min 18
