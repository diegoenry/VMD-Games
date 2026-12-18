# The package index of VirusAssembler. The copy of VMDKit it carries is declared
# below by VMDKit's tools/vendor.tcl, so that Tcl knows the copy's
# packages before it loads any.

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

# >>> VMDKit: the copy in vendor/vmdkit, declared by VMDKit's tools/vendor.tcl (run it again; do not edit)
::apply {{dir} { source -encoding utf-8 [file join $dir pkgIndex.tcl] }} [file join $dir vendor vmdkit]
# <<< VMDKit
