# The package index of VMDKit. Every package of a release has the kit's
# version (tests/t0/layers.tcl checks it). Tcl reads this file before it
# loads the first package it does not know, so a copy of the kit inside a
# plugin is known before any package loads.

if {![package vsatisfies [package provide Tcl] 8.6-]} { return }
# A copy whose base is not the one loaded declares nothing: Tcl would take
# a package of the kit not loaded yet from the highest copy declared,
# beside the base of another (T-PKG1: a plugin added to VMD after another
# had loaded the kit). Then the base and every package come from one copy.
if {[package provide vmdkit] ni {"" 1.9.0}} { return }

package ifneeded vmdkit          1.9.0 [list source -encoding utf-8 [file join $dir vmdkit.tcl]]
package ifneeded vmdkit::num     1.9.0 [list source -encoding utf-8 [file join $dir lib core num.tcl]]
package ifneeded vmdkit::json    1.9.0 [list source -encoding utf-8 [file join $dir lib core json.tcl]]
package ifneeded vmdkit::files   1.9.0 [list source -encoding utf-8 [file join $dir lib core files.tcl]]
package ifneeded vmdkit::linalg  1.9.0 [list source -encoding utf-8 [file join $dir lib core linalg.tcl]]
package ifneeded vmdkit::table   1.9.0 [list source -encoding utf-8 [file join $dir lib core table.tcl]]
package ifneeded vmdkit::stats   1.9.0 [list source -encoding utf-8 [file join $dir lib core stats.tcl]]
package ifneeded vmdkit::features 1.9.0 [list source -encoding utf-8 [file join $dir lib core features.tcl]]
package ifneeded vmdkit::network 1.9.0 [list source -encoding utf-8 [file join $dir lib core network.tcl]]
package ifneeded vmdkit::maps    1.9.0 [list source -encoding utf-8 [file join $dir lib core maps.tcl]]
package ifneeded vmdkit::plan    1.9.0 [list source -encoding utf-8 [file join $dir lib core plan.tcl]]
package ifneeded vmdkit::smd     1.9.0 [list source -encoding utf-8 [file join $dir lib core smd.tcl]]
package ifneeded vmdkit::palettes 1.9.0 [list source -encoding utf-8 [file join $dir lib core palettes.tcl]]
package ifneeded vmdkit::spec    1.9.0 [list source -encoding utf-8 [file join $dir lib core spec.tcl]]
package ifneeded vmdkit::record  1.9.0 [list source -encoding utf-8 [file join $dir lib core record.tcl]]
package ifneeded vmdkit::job     1.9.0 [list source -encoding utf-8 [file join $dir lib core job.tcl]]
package ifneeded vmdkit::prefs   1.9.0 [list source -encoding utf-8 [file join $dir lib core prefs.tcl]]
package ifneeded vmdkit::movie   1.9.0 [list source -encoding utf-8 [file join $dir lib core movie.tcl]]
package ifneeded vmdkit::clusters 1.9.0 [list source -encoding utf-8 [file join $dir lib core clusters.tcl]]
package ifneeded vmdkit::native  1.9.0 [list source -encoding utf-8 [file join $dir lib core native.tcl]]
package ifneeded vmdkit::ops     1.9.0 [list source -encoding utf-8 [file join $dir lib core ops.tcl]]
package ifneeded vmdkit::png     1.9.0 [list source -encoding utf-8 [file join $dir lib core png.tcl]]
package ifneeded vmdkit::vmd     1.9.0 [list source -encoding utf-8 [file join $dir lib vmd vmd.tcl]]
package ifneeded vmdkit::node    1.9.0 [list source -encoding utf-8 [file join $dir lib vmd node.tcl]]
package ifneeded vmdkit::dihedrals 1.9.0 [list source -encoding utf-8 [file join $dir lib vmd dihedrals.tcl]]
package ifneeded vmdkit::membrane 1.9.0 [list source -encoding utf-8 [file join $dir lib vmd membrane.tcl]]
package ifneeded vmdkit::diffusion 1.9.0 [list source -encoding utf-8 [file join $dir lib vmd diffusion.tcl]]
package ifneeded vmdkit::aggregates 1.9.0 [list source -encoding utf-8 [file join $dir lib vmd aggregates.tcl]]
package ifneeded vmdkit::ui      1.9.0 [list source -encoding utf-8 [file join $dir lib ui ui.tcl]]
package ifneeded vmdkit::fonts   1.9.0 [list source -encoding utf-8 [file join $dir lib ui fonts.tcl]]
package ifneeded vmdkit::icons   1.9.0 [list source -encoding utf-8 [file join $dir lib ui icons.tcl]]
package ifneeded vmdkit::theme   1.9.0 [list source -encoding utf-8 [file join $dir lib ui theme.tcl]]
package ifneeded vmdkit::tip     1.9.0 [list source -encoding utf-8 [file join $dir lib ui tip.tcl]]
package ifneeded vmdkit::plot    1.9.0 [list source -encoding utf-8 [file join $dir lib ui plot.tcl]]
package ifneeded vmdkit::form    1.9.0 [list source -encoding utf-8 [file join $dir lib ui form.tcl]]
package ifneeded vmdkit::molpick 1.9.0 [list source -encoding utf-8 [file join $dir lib ui molpick.tcl]]
package ifneeded vmdkit::framefield 1.9.0 [list source -encoding utf-8 [file join $dir lib ui framefield.tcl]]
package ifneeded vmdkit::snapshot 1.9.0 [list source -encoding utf-8 [file join $dir lib ui snapshot.tcl]]
package ifneeded vmdkit::figure  1.9.0 [list source -encoding utf-8 [file join $dir lib ui figure.tcl]]
package ifneeded vmdkit::tableview 1.9.0 [list source -encoding utf-8 [file join $dir lib ui tableview.tcl]]
package ifneeded vmdkit::problems 1.9.0 [list source -encoding utf-8 [file join $dir lib ui problems.tcl]]
package ifneeded vmdkit::logview 1.9.0 [list source -encoding utf-8 [file join $dir lib ui logview.tcl]]
package ifneeded vmdkit::toolbar 1.9.0 [list source -encoding utf-8 [file join $dir lib ui toolbar.tcl]]
package ifneeded vmdkit::window  1.9.0 [list source -encoding utf-8 [file join $dir lib ui window.tcl]]
package ifneeded vmdkit::testkit 1.9.0 [list source -encoding utf-8 [file join $dir lib testkit testkit.tcl]]
package ifneeded vmdkit::sandbox 1.9.0 [list source -encoding utf-8 [file join $dir lib testkit sandbox.tcl]]
package ifneeded vmdkit::stubs   1.9.0 [list source -encoding utf-8 [file join $dir lib testkit stubs.tcl]]
package ifneeded vmdkit::lint    1.9.0 [list source -encoding utf-8 [file join $dir lib testkit lint.tcl]]
package ifneeded vmdkit::nodetest 1.9.0 [list source -encoding utf-8 [file join $dir lib testkit nodetest.tcl]]
package ifneeded vmdkit::vendor  1.9.0 [list source -encoding utf-8 [file join $dir lib testkit vendor.tcl]]

# Code from others, unchanged, under its own name (vendor/, THIRD_PARTY.md).
package ifneeded sha256 1.0.6 [list source -encoding utf-8 [file join $dir vendor tcllib sha256.tcl]]
