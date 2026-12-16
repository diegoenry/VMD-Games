# The package index of RaceTrack. The copy of VMDKit it carries is declared
# below by VMDKit's tools/vendor.tcl, so that Tcl knows the copy's
# packages before it loads any.

if {![package vsatisfies [package provide Tcl] 8.6-]} { return }

package ifneeded racetrack 0.1.0 [list source -encoding utf-8 [file join $dir racetrack.tcl]]

package ifneeded racetrack::fp::vec   0.1.0 [list source -encoding utf-8 [file join $dir lib fp vec.tcl]]
package ifneeded racetrack::fp::curve 0.1.0 [list source -encoding utf-8 [file join $dir lib fp curve.tcl]]
package ifneeded racetrack::fp::carts 0.1.0 [list source -encoding utf-8 [file join $dir lib fp carts.tcl]]
package ifneeded racetrack::fp::chain 0.1.0 [list source -encoding utf-8 [file join $dir lib fp chain.tcl]]
package ifneeded racetrack::circuit  0.1.0 [list source -encoding utf-8 [file join $dir lib circuit.tcl]]
package ifneeded racetrack::car      0.1.0 [list source -encoding utf-8 [file join $dir lib car.tcl]]
package ifneeded racetrack::driver   0.1.0 [list source -encoding utf-8 [file join $dir lib driver.tcl]]
package ifneeded racetrack::race     0.1.0 [list source -encoding utf-8 [file join $dir lib race.tcl]]
package ifneeded racetrack::way      0.1.0 [list source -encoding utf-8 [file join $dir lib way.tcl]]
package ifneeded racetrack::stage    0.1.0 [list source -encoding utf-8 [file join $dir lib stage.tcl]]
package ifneeded racetrack::features 0.1.0 [list source -encoding utf-8 [file join $dir lib features.tcl]]
package ifneeded racetrack::physics  0.1.0 [list source -encoding utf-8 [file join $dir lib physics.tcl]]
package ifneeded racetrack::keys     0.1.0 [list source -encoding utf-8 [file join $dir lib keys.tcl]]
package ifneeded racetrack::source   0.1.0 [list source -encoding utf-8 [file join $dir lib source.tcl]]
package ifneeded racetrack::road     0.1.0 [list source -encoding utf-8 [file join $dir lib road.tcl]]
package ifneeded racetrack::drive    0.1.0 [list source -encoding utf-8 [file join $dir lib drive.tcl]]
package ifneeded racetrack::gui      0.1.0 [list source -encoding utf-8 [file join $dir lib gui.tcl]]

# >>> VMDKit: the copy in vendor/vmdkit, declared by VMDKit's tools/vendor.tcl (run it again; do not edit)
::apply {{dir} { source -encoding utf-8 [file join $dir pkgIndex.tcl] }} [file join $dir vendor vmdkit]
# <<< VMDKit
