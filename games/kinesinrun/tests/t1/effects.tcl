# T1 · The effects drawn in VMD: in two molecules of the game's, emptied each time.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin effects_vmd
package require kinesinrun::rules
package require kinesinrun::effects
set c [::kinesinrun::course::circuit 0]
set p [::kinesinrun::course::path $c]
set st [dict replace [::kinesinrun::rules::new $c] s 40.0]
proc balls {} { set n 0; foreach m [::kinesinrun::effects::mols] { foreach i [graphics $m list] { if {[lindex [graphics $m info $i] 0] eq "sphere"} { incr n } } }; return $n }
::kinesinrun::stage::on ""
::kinesinrun::effects::reset
::kinesinrun::camera::reset
foreach e {{smash wall 0} {pickup gold 0 0 100}} { ::kinesinrun::effects::heard $e $st $p }
::kinesinrun::effects::step 0.05 $st $p
set pose [::kinesinrun::camera::chase $p $st 0]
::kinesinrun::effects::paint $pose
testkit same "as many as there are" [balls] [llength [::kinesinrun::effects::shapes $pose]]
::kinesinrun::effects::paint $pose
testkit same "drawn again, not twice" [balls] [llength [::kinesinrun::effects::shapes $pose]]
::kinesinrun::effects::reset
::kinesinrun::effects::paint $pose
testkit same "and none when there are none" [balls] 0
::kinesinrun::stage::putback
testkit same "nothing left" [molinfo list] {}
testkit done -min 4
