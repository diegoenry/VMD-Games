# Odyssey's packages. The repository's pkgIndex.tcl reads this file, with the copy of VMDKit
# and the shared code the games need: put the repository on auto_path.

if {![package vsatisfies [package provide Tcl] 8.6-]} { return }

package ifneeded odyssey 0.1.0 [list source -encoding utf-8 [file join $dir odyssey.tcl]]

package ifneeded odyssey::legs     0.1.0 [list source -encoding utf-8 [file join $dir lib legs.tcl]]
package ifneeded odyssey::rules    0.1.0 [list source -encoding utf-8 [file join $dir lib rules.tcl]]
package ifneeded odyssey::rescue   0.1.0 [list source -encoding utf-8 [file join $dir lib rescue.tcl]]
package ifneeded odyssey::camera   0.1.0 [list source -encoding utf-8 [file join $dir lib camera.tcl]]
package ifneeded odyssey::stage    0.1.0 [list source -encoding utf-8 [file join $dir lib stage.tcl]]
package ifneeded odyssey::vessel   0.1.0 [list source -encoding utf-8 [file join $dir lib vessel.tcl]]
package ifneeded odyssey::cell     0.1.0 [list source -encoding utf-8 [file join $dir lib cell.tcl]]
package ifneeded odyssey::craft    0.1.0 [list source -encoding utf-8 [file join $dir lib craft.tcl]]
package ifneeded odyssey::world    0.1.0 [list source -encoding utf-8 [file join $dir lib world.tcl]]
package ifneeded odyssey::track    0.1.0 [list source -encoding utf-8 [file join $dir lib track.tcl]]
package ifneeded odyssey::records  0.1.0 [list source -encoding utf-8 [file join $dir lib records.tcl]]
package ifneeded odyssey::story    0.1.0 [list source -encoding utf-8 [file join $dir lib story.tcl]]
package ifneeded odyssey::effects  0.1.0 [list source -encoding utf-8 [file join $dir lib effects.tcl]]
package ifneeded odyssey::hud      0.1.0 [list source -encoding utf-8 [file join $dir lib hud.tcl]]
package ifneeded odyssey::sound    0.1.0 [list source -encoding utf-8 [file join $dir lib sound.tcl]]
package ifneeded odyssey::drive    0.1.0 [list source -encoding utf-8 [file join $dir lib drive.tcl]]
package ifneeded odyssey::lab      0.1.0 [list source -encoding utf-8 [file join $dir lib lab.tcl]]
package ifneeded odyssey::pad      0.1.0 [list source -encoding utf-8 [file join $dir lib pad.tcl]]
package ifneeded odyssey::gui      0.1.0 [list source -encoding utf-8 [file join $dir lib gui.tcl]]
