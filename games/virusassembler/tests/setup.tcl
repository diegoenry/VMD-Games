# What every suite starts with: VirusAssembler's folder first on auto_path (with
# the copy of VMDKit its pkgIndex.tcl declares), VMDKit's folder of its own
# (VMDKIT_HOME) inside tests/out, never the user's ~/.vmdkit, and the
# harness. A suite also runs alone: tclsh8.6 tests/t0/rules.tcl
#
# The folder: PLUGIN_ROOT (VMD's -e gives a script no [info script]), else
# the folder above this file's.

namespace eval ::plugintest {
    variable root
    if {[info exists ::env(PLUGIN_ROOT)] && $::env(PLUGIN_ROOT) ne ""} {
        set root [file normalize $::env(PLUGIN_ROOT)]
    } else {
        set root [file dirname [file dirname [file normalize [info script]]]]
    }
    variable out [file join $root tests out]
    file mkdir $out
    set ::env(VMDKIT_HOME) [file join $out home]
    if {![info exists ::env(VMDKIT_OUT)] || $::env(VMDKIT_OUT) eq ""} { set ::env(VMDKIT_OUT) $out }
    set ::auto_path [linsert $::auto_path 0 $root]
}
package require vmdkit::testkit
interp alias {} testkit {} ::vmdkit::testkit

# Time given to the event loop, never update (VMDKit's trap T-TK4).
proc ::plugintest::settle {{ms 40}} {
    if {[info commands ::tk] ne ""} { update idletasks }
    after $ms [list set ::plugintest::settled 1]
    vwait ::plugintest::settled
}
