# Kinesin Run's packages. The repository's pkgIndex.tcl reads this file, with the copy of
# VMDKit and the shared code the games need: put the repository on auto_path.

if {![package vsatisfies [package provide Tcl] 8.6-]} { return }

package ifneeded kinesinrun 0.1.0 [list source -encoding utf-8 [file join $dir kinesinrun.tcl]]

package ifneeded kinesinrun::course  0.1.0 [list source -encoding utf-8 [file join $dir lib course.tcl]]
package ifneeded kinesinrun::rules   0.1.0 [list source -encoding utf-8 [file join $dir lib rules.tcl]]
package ifneeded kinesinrun::stage   0.1.0 [list source -encoding utf-8 [file join $dir lib stage.tcl]]
package ifneeded kinesinrun::camera  0.1.0 [list source -encoding utf-8 [file join $dir lib camera.tcl]]
package ifneeded kinesinrun::scene   0.1.0 [list source -encoding utf-8 [file join $dir lib scene.tcl]]
package ifneeded kinesinrun::effects 0.1.0 [list source -encoding utf-8 [file join $dir lib effects.tcl]]
package ifneeded kinesinrun::hud     0.1.0 [list source -encoding utf-8 [file join $dir lib hud.tcl]]
package ifneeded kinesinrun::records 0.1.0 [list source -encoding utf-8 [file join $dir lib records.tcl]]
package ifneeded kinesinrun::sound   0.1.0 [list source -encoding utf-8 [file join $dir lib sound.tcl]]
package ifneeded kinesinrun::drive   0.1.0 [list source -encoding utf-8 [file join $dir lib drive.tcl]]
package ifneeded kinesinrun::gui     0.1.0 [list source -encoding utf-8 [file join $dir lib gui.tcl]]
package ifneeded kinesinrun::track   0.1.0 [list source -encoding utf-8 [file join $dir lib track.tcl]]
