# T1 · VMD's display taken for the game and given back, after a game and after an error half
# way, whatever this VMD knows. (The shared part's own test is Kinesin Run's, t1/stage.)

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin stage
package require odyssey::stage
proc display_now {} {
    set out {}
    foreach k {projection height distance nearclip farclip depthcue cuemode cuedensity cuestart cueend ambientocclusion shadows backgroundmode} {
        if {![catch {display get $k} v]} { lappend out $k $v }
    }
    for {set i 0} {$i < 33} {incr i} { lappend out rgb$i [colorinfo rgb $i] }
    foreach i {Background BackgroundTop BackgroundBot} { lappend out $i [colorinfo category Display $i] }
    lappend out axes [axes location] materials [material list] mols [molinfo list] top [molinfo top]
    foreach m [molinfo list] { lappend out drawn$m [molinfo $m get drawn] views$m [molinfo $m get {center_matrix rotate_matrix scale_matrix global_matrix}] }
    return $out
}
proc changed {a b} { set out {}; foreach {k v} $a { if {[dict get $b $k] ne $v} { lappend out $k } }; return $out }
set seen [mol new [file join $::plugintest::root structures 1MBN.pdb] waitfor all]
rotate y by 30
set before [display_now]
::odyssey::stage::begin
testkit check "the game changes the display" {[llength [changed $before [display_now]]] > 5}
::odyssey::stage::made x "Odyssey x"
::odyssey::stage::putback
testkit same "all of it is put back" [changed $before [display_now]] {}
rename ::axes ::real_axes
proc ::axes {args} { if {[lindex $args 1] eq "Off"} { error "no axes today" }; uplevel 1 [list ::real_axes {*}$args] }
testkit err "an error on the way is said" { ::odyssey::stage::begin } "*no axes today*"
rename ::axes {}
rename ::real_axes ::axes
testkit same "and leaves the display as it was" [changed $before [display_now]] {}

# where a point of a molecule is seen, by the matrices as VMD has them, is where put says:
# the place, seen from the view, and the point turned, first by the molecule's own matrix
# (VMD keeps no more of a center_matrix than its shift)
proc seen_at {m p} {
    lassign [molinfo $m get {center_matrix rotate_matrix scale_matrix global_matrix}] c r k g
    coordtrans $g [coordtrans $k [coordtrans $r [coordtrans $c $p]]]
}
::odyssey::stage::begin
set m [::odyssey::stage::made probe Probe]
set quarter {{0 -1 0 5} {1 0 0 -2} {0 0 1 3} {0 0 0 1}}
::odyssey::stage::look {eye {1 2 3} right {0 0 -1} up {0 1 0} back {1 0 0}}
set turn [::odyssey::stage::turn x 30]
::odyssey::stage::put $m {4 1 -7} $turn 0.5 {1 1 1} $quarter
foreach p {{0 0 0} {3 -1 2}} {
    lassign [coordtrans $quarter $p] a b c
    # turned about its middle, half as long, at its place, in the game's space …
    set at [lmap row $turn t {4 1 -7} { lassign $row u v w; expr {$t + 0.5 * ($u * ($a - 1) + $v * ($b - 1) + $w * ($c - 1))} }]
    # … and as the view has it (VMD's eye is at z 2)
    lassign $at x y z
    set want [list [expr {-($z - 3)}] [expr {$y - 2}] [expr {$x - 1 + 2}]]
    testkit check "the point $p is seen where it should be" {[veclength [vecsub [seen_at $m $p] $want]] < 1e-4}
}
# a heartbeat: the vessel is wider, about its axis, no longer
::odyssey::stage::look {eye {0 0 0} right {1 0 0} up {0 1 0} back {0 0 1}}
::odyssey::stage::put $m {0 0 0} {{1 0 0} {0 1 0} {0 0 1}} 1.0 {0 0 0} {{1.1 0 0 0} {0 1.1 0 0} {0 0 1 0} {0 0 0 1}}
testkit check "a wider vessel is seen wider" {[veclength [vecsub [seen_at $m {1 2 -3}] {1.1 2.2 -1}]] < 1e-4}
::odyssey::stage::putback
testkit done -min 7
