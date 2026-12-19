# FoldPark's packages. The repository's pkgIndex.tcl reads this file, with the copy of
# VMDKit and the shared code the games need: put the repository on auto_path.

if {![package vsatisfies [package provide Tcl] 8.6-]} { return }

package ifneeded foldpark 0.1.0 [list source -encoding utf-8 [file join $dir foldpark.tcl]]
package ifneeded foldpark::chromosome 0.1.0 [list source -encoding utf-8 [file join $dir lib chromosome.tcl]]
package ifneeded foldpark::track      0.1.0 [list source -encoding utf-8 [file join $dir lib track.tcl]]
package ifneeded foldpark::ride       0.1.0 [list source -encoding utf-8 [file join $dir lib ride.tcl]]
package ifneeded foldpark::colors     0.1.0 [list source -encoding utf-8 [file join $dir lib colors.tcl]]
package ifneeded foldpark::landscape  0.1.0 [list source -encoding utf-8 [file join $dir lib landscape.tcl]]
package ifneeded foldpark::scene      0.1.0 [list source -encoding utf-8 [file join $dir lib scene.tcl]]
package ifneeded foldpark::scenery    0.1.0 [list source -encoding utf-8 [file join $dir lib scenery.tcl]]
package ifneeded foldpark::player     0.1.0 [list source -encoding utf-8 [file join $dir lib player.tcl]]
package ifneeded foldpark::contacts   0.1.0 [list source -encoding utf-8 [file join $dir lib contacts.tcl]]
package ifneeded foldpark::tour       0.1.0 [list source -encoding utf-8 [file join $dir lib tour.tcl]]
package ifneeded foldpark::guide      0.1.0 [list source -encoding utf-8 [file join $dir lib guide.tcl]]
package ifneeded foldpark::gui        0.1.0 [list source -encoding utf-8 [file join $dir lib gui.tcl]]
package ifneeded foldpark::contactview 0.1.0 [list source -encoding utf-8 [file join $dir lib contactview.tcl]]
