# The code more than one game uses.

if {![package vsatisfies [package provide Tcl] 8.6-]} { return }

package ifneeded foldpark::vec    0.1.0 [list source -encoding utf-8 [file join $dir foldpark vec.tcl]]
package ifneeded foldpark::curve  0.1.0 [list source -encoding utf-8 [file join $dir foldpark curve.tcl]]
package ifneeded foldpark::carts  0.1.0 [list source -encoding utf-8 [file join $dir foldpark carts.tcl]]
package ifneeded foldpark::chain  0.1.0 [list source -encoding utf-8 [file join $dir foldpark chain.tcl]]
package ifneeded foldpark::kit    0.1.0 [list source -encoding utf-8 [file join $dir foldpark kit.tcl]]
package ifneeded vmdgames::vec    0.1.0 [list source -encoding utf-8 [file join $dir vec.tcl]]
package ifneeded vmdgames::hotkeys 0.1.0 [list source -encoding utf-8 [file join $dir hotkeys.tcl]]
package ifneeded vmdgames::arcade 0.1.0 [list source -encoding utf-8 [file join $dir arcade.tcl]]
