# What every suite starts with: the repository's folder first on auto_path (with the
# games, the shared code and the copy of VMDKit its pkgIndex.tcl declares), VMDKit's
# folder of its own (VMDKIT_HOME) inside tests/out, never the user's ~/.vmdkit, and
# the harness. A game's suite comes here through the game's tests/setup.tcl, which
# sets ::plugintest::root to the game's folder; for the repository's own suites it is
# the repository. A suite also runs alone: tclsh8.6 games/racetrack/tests/t0/rules.tcl

namespace eval ::plugintest {
    # the repository, and the folder the suite is of
    variable repo [file dirname [file dirname [file normalize [info script]]]]
    variable root
    if {![info exists root]} { set root $repo }
    variable name repo
    if {$root ne $repo} { set name [file tail $root] }
    variable out [file join $repo tests out $name]
    file mkdir $out
    set ::env(VMDKIT_HOME) [file join $out home]
    if {![info exists ::env(VMDKIT_OUT)] || $::env(VMDKIT_OUT) eq ""} { set ::env(VMDKIT_OUT) $out }
    set ::auto_path [linsert $::auto_path 0 $repo]
}
package require vmdkit::testkit
interp alias {} testkit {} ::vmdkit::testkit

# Time given to the event loop, never update (VMDKit's trap T-TK4).
proc ::plugintest::settle {{ms 40}} {
    if {[info commands ::tk] ne ""} { update idletasks }
    after $ms [list set ::plugintest::settled 1]
    vwait ::plugintest::settled
}
