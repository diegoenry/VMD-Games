# Drug Invaders' packages. The repository's pkgIndex.tcl reads this file, with the copy of
# VMDKit and the shared code the games need: put the repository on auto_path.

if {![package vsatisfies [package provide Tcl] 8.6-]} { return }

package ifneeded druginvaders 0.1.0 [list source -encoding utf-8 [file join $dir druginvaders.tcl]]

package ifneeded druginvaders::targets 0.1.0 [list source -encoding utf-8 [file join $dir lib targets.tcl]]
package ifneeded druginvaders::stages  0.1.0 [list source -encoding utf-8 [file join $dir lib stages.tcl]]
package ifneeded druginvaders::rules   0.1.0 [list source -encoding utf-8 [file join $dir lib rules.tcl]]
package ifneeded druginvaders::records 0.1.0 [list source -encoding utf-8 [file join $dir lib records.tcl]]
package ifneeded druginvaders::story   0.1.0 [list source -encoding utf-8 [file join $dir lib story.tcl]]
package ifneeded druginvaders::sound   0.1.0 [list source -encoding utf-8 [file join $dir lib sound.tcl]]
package ifneeded druginvaders::pad     0.1.0 [list source -encoding utf-8 [file join $dir lib pad.tcl]]
package ifneeded druginvaders::drive   0.1.0 [list source -encoding utf-8 [file join $dir lib drive.tcl]]
package ifneeded druginvaders::art     0.1.0 [list source -encoding utf-8 [file join $dir lib art.tcl]]
package ifneeded druginvaders::view    0.1.0 [list source -encoding utf-8 [file join $dir lib view.tcl]]
package ifneeded druginvaders::hud     0.1.0 [list source -encoding utf-8 [file join $dir lib hud.tcl]]
package ifneeded druginvaders::gui     0.1.0 [list source -encoding utf-8 [file join $dir lib gui.tcl]]
