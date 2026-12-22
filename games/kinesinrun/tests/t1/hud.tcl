# T1 · The screen drawn in VMD: each picture once, the panels again only when the places
# change, nothing left after it.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin hud_vmd
package require kinesinrun::rules
package require kinesinrun::hud
set c [::kinesinrun::course::circuit 0]
set p [::kinesinrun::course::path $c]
set st [::kinesinrun::rules::new $c]
proc status {state args} { dict merge $::st [dict create circuit $::c state $state next_up [::kinesinrun::rules::next_up $::st $::c] best "" medal none new_best 0 built 1.0 metre 0.0 sound on calm 0 waiting 0 cause ""] $args }
proc held {key} { set m [::kinesinrun::stage::id $key]; lmap i [graphics $m list] { graphics $m info $i } }
proc texts {} { lmap g [held hud] { if {[lindex $g 0] ne "text"} continue; lindex $g 2 } }
::kinesinrun::stage::on ""
::kinesinrun::hud::show
::kinesinrun::hud::route $c $p
::kinesinrun::hud::paint [status running] 0.0
lassign [display get size] w h
set want [lsort [lmap t [::kinesinrun::hud::words [status running banner ""] $w $h] { lindex $t 5 }]]
testkit same "every word is drawn, once" [lsort [texts]] $want
set n [llength [held hud]]
::kinesinrun::hud::paint [status running] 0.0
testkit same "drawn again, not twice" [llength [held hud]] $n
set m [::kinesinrun::stage::id hudback]
set back [graphics $m list]
for {set i 0} {$i < 20} {incr i} { ::kinesinrun::hud::paint [status running score $i s $i] 0.016 }
testkit same "the panels stay while the places do" [graphics $m list] $back
testkit same "both stand still" [lmap k {hud hudback} { molinfo [::kinesinrun::stage::id $k] get fixed }] {1 1}
# (more of them than VMD looks at when it draws: 20 shapes a disc)
testkit check "a picture is a few hundred shapes ($n)" {$n < 700}
::kinesinrun::hud::heard {leg 2}
::kinesinrun::hud::paint [status running] 0.016
testkit check "a new leg is said large" {[lsearch -glob [texts] "LEG 2*"] >= 0}
for {set i 0} {$i < 200} {incr i} { ::kinesinrun::hud::paint [status running] 0.016 }
testkit same "and goes" [lsearch -glob [texts] "LEG 2*"] -1
::kinesinrun::hud::paint [status paused] 0.016
testkit check "paused is said" {"PAUSED" in [texts]}
::kinesinrun::hud::paint [status result over lost cause wall s 280.0 fact ""] 0.016
testkit check "a lost run shows how far it got" {[lsearch -glob [texts] "50% of the way*"] >= 0}
::kinesinrun::hud::hide
testkit same "gone when hidden" [list [::kinesinrun::stage::has hud] [::kinesinrun::stage::has hudback]] {0 0}
::kinesinrun::stage::putback
testkit same "nothing left" [molinfo list] {}
testkit done -min 11
