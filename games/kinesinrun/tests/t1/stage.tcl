# T1 · The stage: what the game changes of VMD's display, and that all of it comes back:
# after a game, after an error half way, on a VMD without the new effects.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin stage
package require kinesinrun::stage
set image [file join $::plugintest::root art cytoplasm.jpg]

proc display_now {} {
    set out {}
    foreach k {projection height distance nearclip farclip depthcue cuemode cuedensity cuestart cueend antialias ambientocclusion
        shadows backgroundgradient backgroundmode backgroundimage backgroundyaw backgroundrotation backgroundfit} {
        if {![catch {display get $k} v]} { lappend out $k $v }
    }
    foreach i {Background BackgroundTop BackgroundBot} { lappend out $i [colorinfo category Display $i] }
    for {set i 0} {$i < 33} {incr i} { lappend out rgb$i [colorinfo rgb $i] }
    for {set i 0} {$i < 4} {incr i} { lappend out light$i [list [light $i status] [light $i pos]] }
    lappend out axes [axes location] materials [material list] mols [molinfo list] top [molinfo top]
    foreach m [molinfo list] { lappend out drawn$m [molinfo $m get drawn] views$m [molinfo $m get {center_matrix rotate_matrix scale_matrix global_matrix}] }
    return $out
}
proc changed {a b} { set out {}; foreach {k v} $a { if {[dict get $b $k] ne $v} { lappend out $k } }; return $out }

set seen [mol new [file join $::plugintest::repo tests data 1UBQ.pdb] waitfor all]
if {$seen < 0} { set seen [mol new] }
set hidden [mol new]
mol off $hidden
mol top $seen
rotate y by 30
display cuedensity 0.41
light 2 on
color Display Background 12
set before [display_now]

::kinesinrun::stage::on $image
testkit check "the game changes the display" {[llength [changed $before [display_now]]] > 5}
testkit same "the user's molecules are out of sight" [list [molinfo $seen get drawn] [molinfo $hidden get drawn]] {0 0}
set m [::kinesinrun::stage::made track "Kinesin Run track"]
testkit same "a molecule of the game's, once" [list [::kinesinrun::stage::made track "Kinesin Run track"] [::kinesinrun::stage::mine]] [list $m $m]
testkit same "its molecules are there" [::kinesinrun::stage::intact] 1
testkit same "the user's top molecule stays" [molinfo top] $seen
::kinesinrun::stage::on $image
::kinesinrun::stage::putback
testkit same "all of it is put back" [changed $before [display_now]] {}
::kinesinrun::stage::putback
testkit same "putting back twice does nothing" [changed $before [display_now]] {}

::kinesinrun::stage::on $image
set m [::kinesinrun::stage::made track "Kinesin Run track"]
mol delete $m
testkit same "a molecule deleted by the user is noticed" [::kinesinrun::stage::intact] 0
mol delete $hidden
::kinesinrun::stage::putback
testkit same "a molecule gone meanwhile stops nothing" [list [molinfo list] [molinfo $seen get drawn]] [list $seen 1]
set before [display_now]

# an error half way through
rename ::axes ::real_axes
proc ::axes {args} { if {[lindex $args 1] eq "Off"} { error "no axes today" }; uplevel 1 [list ::real_axes {*}$args] }
testkit err "an error on the way is said" { ::kinesinrun::stage::on $image } "*no axes today*"
rename ::axes {}
rename ::real_axes ::axes
testkit same "and leaves the display as it was" [changed $before [display_now]] {}

# an older VMD: the new commands refused
rename ::material ::real_material
proc ::material {args} { if {"emission" in $args} { error "bad property" }; uplevel 1 [list ::real_material {*}$args] }
rename ::display ::real_display
proc ::display {args} {
    foreach w {backgroundmode backgroundimage backgroundrotation backgroundyaw ambientocclusion shadows} { if {$w in $args} { error "unknown $w" } }
    uplevel 1 [list ::real_display {*}$args]
}
set failed [catch { ::kinesinrun::stage::on $image } err]
testkit same "an older VMD plays without them" [list $failed [lmap w {glow panorama ao shadows} { ::kinesinrun::stage::can $w }]] {0 {0 0 0 0}}
::kinesinrun::stage::putback
rename ::material {}; rename ::real_material ::material
rename ::display {}; rename ::real_display ::display
testkit same "and gets its display back" [changed $before [display_now]] {}

if {![catch {display get backgroundmode}]} {
    ::kinesinrun::stage::on $image
    testkit same "this VMD has them all" [lmap w {glow panorama ao shadows} { ::kinesinrun::stage::can $w }] {1 1 1 1}
    ::kinesinrun::stage::putback
    ::kinesinrun::stage::on /no/such/picture.jpg
    testkit same "a picture that is not there is done without" [::kinesinrun::stage::can panorama] 0
    ::kinesinrun::stage::putback
    testkit same "and again nothing is left" [changed $before [display_now]] {}
} else { testkit skip "pictures as backgrounds" "this VMD has none" }
testkit done -min 13
