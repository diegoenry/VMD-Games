# Kinesin Quest's packages. The repository's pkgIndex.tcl reads this file, with the copy of
# VMDKit and the shared code the games need: put the repository on auto_path.

if {![package vsatisfies [package provide Tcl] 8.6-]} { return }

package ifneeded kinesinquest 0.1.0 [list source -encoding utf-8 [file join $dir kinesinquest.tcl]]

package ifneeded kinesinquest::level   0.1.0 [list source -encoding utf-8 [file join $dir lib level.tcl]]
package ifneeded kinesinquest::rules   0.1.0 [list source -encoding utf-8 [file join $dir lib rules.tcl]]
package ifneeded kinesinquest::story   0.1.0 [list source -encoding utf-8 [file join $dir lib story.tcl]]
package ifneeded kinesinquest::records 0.1.0 [list source -encoding utf-8 [file join $dir lib records.tcl]]
package ifneeded kinesinquest::sound   0.1.0 [list source -encoding utf-8 [file join $dir lib sound.tcl]]
package ifneeded kinesinquest::pad     0.1.0 [list source -encoding utf-8 [file join $dir lib pad.tcl]]
package ifneeded kinesinquest::drive   0.1.0 [list source -encoding utf-8 [file join $dir lib drive.tcl]]
package ifneeded kinesinquest::canvas  0.1.0 [list source -encoding utf-8 [file join $dir lib canvas.tcl]]
package ifneeded kinesinquest::view    0.1.0 [list source -encoding utf-8 [file join $dir lib view.tcl]]
package ifneeded kinesinquest::hud     0.1.0 [list source -encoding utf-8 [file join $dir lib hud.tcl]]
package ifneeded kinesinquest::gui     0.1.0 [list source -encoding utf-8 [file join $dir lib gui.tcl]]
