# RaceTrack's packages. The repository's pkgIndex.tcl reads this file, with the copy of
# VMDKit and the shared code the games need: put the repository on auto_path.

if {![package vsatisfies [package provide Tcl] 8.6-]} { return }

package ifneeded racetrack 0.2.0 [list source -encoding utf-8 [file join $dir racetrack.tcl]]

package ifneeded racetrack::circuit  0.2.0 [list source -encoding utf-8 [file join $dir lib circuit.tcl]]
package ifneeded racetrack::car      0.2.0 [list source -encoding utf-8 [file join $dir lib car.tcl]]
package ifneeded racetrack::driver   0.2.0 [list source -encoding utf-8 [file join $dir lib driver.tcl]]
package ifneeded racetrack::race     0.2.0 [list source -encoding utf-8 [file join $dir lib race.tcl]]
package ifneeded racetrack::features 0.2.0 [list source -encoding utf-8 [file join $dir lib features.tcl]]
package ifneeded racetrack::sky      0.2.0 [list source -encoding utf-8 [file join $dir lib sky.tcl]]
package ifneeded racetrack::hud      0.2.0 [list source -encoding utf-8 [file join $dir lib hud.tcl]]
package ifneeded racetrack::hotkeys  0.2.0 [list source -encoding utf-8 [file join $dir lib hotkeys.tcl]]
package ifneeded racetrack::keys     0.2.0 [list source -encoding utf-8 [file join $dir lib keys.tcl]]
package ifneeded racetrack::source   0.2.0 [list source -encoding utf-8 [file join $dir lib source.tcl]]
package ifneeded racetrack::road     0.2.0 [list source -encoding utf-8 [file join $dir lib road.tcl]]
package ifneeded racetrack::drive    0.2.0 [list source -encoding utf-8 [file join $dir lib drive.tcl]]
package ifneeded racetrack::gui      0.2.0 [list source -encoding utf-8 [file join $dir lib gui.tcl]]
