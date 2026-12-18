# VirusAssembler's packages. The repository's pkgIndex.tcl reads this file, with the copy of
# VMDKit and the shared code the games need: put the repository on auto_path.

if {![package vsatisfies [package provide Tcl] 8.6-]} { return }

package ifneeded virusassembler 0.1.0 [list source -encoding utf-8 [file join $dir virusassembler.tcl]]
package ifneeded virusassembler::vec      0.1.0 [list source -encoding utf-8 [file join $dir lib vec.tcl]]
package ifneeded virusassembler::level    0.1.0 [list source -encoding utf-8 [file join $dir lib level.tcl]]
package ifneeded virusassembler::pieces   0.1.0 [list source -encoding utf-8 [file join $dir lib pieces.tcl]]
package ifneeded virusassembler::game     0.1.0 [list source -encoding utf-8 [file join $dir lib game.tcl]]
package ifneeded virusassembler::players  0.1.0 [list source -encoding utf-8 [file join $dir lib players.tcl]]
package ifneeded virusassembler::records  0.1.0 [list source -encoding utf-8 [file join $dir lib records.tcl]]
package ifneeded virusassembler::view     0.1.0 [list source -encoding utf-8 [file join $dir lib view.tcl]]
package ifneeded virusassembler::scene    0.1.0 [list source -encoding utf-8 [file join $dir lib scene.tcl]]
package ifneeded virusassembler::hud      0.1.0 [list source -encoding utf-8 [file join $dir lib hud.tcl]]
package ifneeded virusassembler::look     0.1.0 [list source -encoding utf-8 [file join $dir lib look.tcl]]
package ifneeded virusassembler::hotkeys  0.1.0 [list source -encoding utf-8 [file join $dir lib hotkeys.tcl]]
package ifneeded virusassembler::play     0.1.0 [list source -encoding utf-8 [file join $dir lib play.tcl]]
package ifneeded virusassembler::gui      0.1.0 [list source -encoding utf-8 [file join $dir lib gui.tcl]]
package ifneeded virusassembler::mature   0.1.0 [list source -encoding utf-8 [file join $dir lib mature.tcl]]
package ifneeded virusassembler::shell    0.1.0 [list source -encoding utf-8 [file join $dir lib shell.tcl]]
