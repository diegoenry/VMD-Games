# Put a copy of one release of VMDKit into a plugin, or check the copy a
# plugin carries (decision 0002, docs/plugins.md).
#
#   tclsh8.6 tools/vendor.tcl copy <plugin> ?-tag v0.5.0?
#   tclsh8.6 tools/vendor.tcl check <plugin>
#
# copy: the release's files as its tag's commit holds them (git archive),
# unchanged, in <plugin>/vendor/vmdkit, with VENDOR.json (the release, the
# tag's commit, every file's SHA-256), declared in <plugin>/pkgIndex.tcl.
# The tag is this kit's version (vmdkit.tcl) unless -tag says another. A
# copy there before is replaced whole, when it is still the release it says
# it is; anything else there is refused.
#
# check: what is wrong with the copy, a line each; nothing when it is the
# release, unchanged and declared.
#
# Both end with a RESULT line, and exit 1 when something is wrong. The kit
# is VMDKIT_ROOT, else the folder above this file's: run it from the kit's
# repository (a copy inside a plugin has no tags).

namespace eval ::vendor_tool {
    variable root ""
    if {[info exists ::env(VMDKIT_ROOT)] && $::env(VMDKIT_ROOT) ne ""} {
        set root [file normalize $::env(VMDKIT_ROOT)]
    } else {
        set root [file dirname [file dirname [file normalize [info script]]]]
    }
}

proc ::vendor_tool::main {argv} {
    variable root
    set ::auto_path [linsert $::auto_path 0 $root]
    package require vmdkit::vendor
    set usage "tclsh8.6 tools/vendor.tcl copy <plugin> ?-tag vX.Y.Z? | check <plugin>"
    lassign $argv what plugin
    if {$what ni {copy check} || $plugin eq ""} { puts stderr "vendor: $usage"; return 2 }
    if {$what eq "check"} {
        if {[llength $argv] != 2} { puts stderr "vendor: $usage"; return 2 }
        set problems [vmdkit vendor check $plugin]
        foreach p $problems { puts "PROBLEM $p" }
        set about ""
        if {![catch {vmdkit vendor about $plugin} a]} { set about " vmdkit=[dict get $a vmdkit] tag=[dict get $a tag]" }
        puts "RESULT vendor=[file normalize $plugin]$about problems=[llength $problems]"
        return [expr {[llength $problems] > 0}]
    }
    set o [dict create -tag v[vmdkit version]]
    foreach {k v} [lrange $argv 2 end] {
        if {![dict exists $o $k] || $v eq ""} { puts stderr "vendor: $usage"; return 2 }
        dict set o $k $v
    }
    if {[catch {vmdkit vendor copy $root [dict get $o -tag] $plugin} r]} {
        puts stderr "vendor: $r"
        puts "RESULT vendor=[file normalize $plugin] problems=1"
        return 1
    }
    puts "VMDKit [dict get $r vmdkit] ([dict get $r tag], commit [string range [dict get $r commit] 0 11]): [dict get $r files] files in [dict get $r copy]"
    puts "declared in [dict get $r index]"
    puts "RESULT vendor=[file normalize $plugin] vmdkit=[dict get $r vmdkit] tag=[dict get $r tag] problems=0"
    return 0
}

exit [::vendor_tool::main $::argv]
