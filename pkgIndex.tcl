# The package index of FoldPark. The copy of VMDKit it carries is declared
# below by VMDKit's tools/vendor.tcl, so that Tcl knows the copy's
# packages before it loads any.

if {![package vsatisfies [package provide Tcl] 8.6-]} { return }

package ifneeded foldpark 0.1.0 [list source -encoding utf-8 [file join $dir foldpark.tcl]]
package ifneeded foldpark::vec        0.1.0 [list source -encoding utf-8 [file join $dir lib vec.tcl]]
package ifneeded foldpark::curve      0.1.0 [list source -encoding utf-8 [file join $dir lib curve.tcl]]
package ifneeded foldpark::track      0.1.0 [list source -encoding utf-8 [file join $dir lib track.tcl]]
package ifneeded foldpark::ride       0.1.0 [list source -encoding utf-8 [file join $dir lib ride.tcl]]
package ifneeded foldpark::chain      0.1.0 [list source -encoding utf-8 [file join $dir lib chain.tcl]]
package ifneeded foldpark::colors     0.1.0 [list source -encoding utf-8 [file join $dir lib colors.tcl]]
package ifneeded foldpark::landscape  0.1.0 [list source -encoding utf-8 [file join $dir lib landscape.tcl]]
package ifneeded foldpark::carts      0.1.0 [list source -encoding utf-8 [file join $dir lib carts.tcl]]
package ifneeded foldpark::scene      0.1.0 [list source -encoding utf-8 [file join $dir lib scene.tcl]]
package ifneeded foldpark::scenery    0.1.0 [list source -encoding utf-8 [file join $dir lib scenery.tcl]]
package ifneeded foldpark::player     0.1.0 [list source -encoding utf-8 [file join $dir lib player.tcl]]
package ifneeded foldpark::contacts   0.1.0 [list source -encoding utf-8 [file join $dir lib contacts.tcl]]
package ifneeded foldpark::tour       0.1.0 [list source -encoding utf-8 [file join $dir lib tour.tcl]]
package ifneeded foldpark::guide      0.1.0 [list source -encoding utf-8 [file join $dir lib guide.tcl]]
package ifneeded foldpark::gui        0.1.0 [list source -encoding utf-8 [file join $dir lib gui.tcl]]
package ifneeded foldpark::contactview 0.1.0 [list source -encoding utf-8 [file join $dir lib contactview.tcl]]

# >>> VMDKit: the copy in vendor/vmdkit, declared by VMDKit's tools/vendor.tcl (run it again; do not edit)
::apply {{dir} { source -encoding utf-8 [file join $dir pkgIndex.tcl] }} [file join $dir vendor vmdkit]
# <<< VMDKit
