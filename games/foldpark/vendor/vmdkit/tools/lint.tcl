# VMDKit's rules for plugins, read in a project's files: a plugin, VMDFlow,
# or the kit itself (docs/plugins.md; vmdkit lint rules lists them).
#
#   tclsh8.6 tools/lint.tcl <folder> ?-allow lint.allow?
#   tclsh8.6 tools/lint.tcl -rules
#
# It reads only: nothing is written, nothing run. A finding that was looked
# at and is not a problem goes into the project's lint.allow, a line each:
# a rule, a file pattern, the reason
#
#     update  tests/t2/old.tcl  the suite runs in tclsh only, never in VMD
#
# It is then counted as allowed, with its reason. A line that allows
# nothing any more is a finding. The tool ends with a RESULT line, and
# exits 1 when a finding is not allowed. The kit is VMDKIT_ROOT, else the
# folder above this file's (a plugin runs the one in vendor/vmdkit/tools).

namespace eval ::lint_tool {
    variable root ""
    if {[info exists ::env(VMDKIT_ROOT)] && $::env(VMDKIT_ROOT) ne ""} {
        set root [file normalize $::env(VMDKIT_ROOT)]
    } else {
        set root [file dirname [file dirname [file normalize [info script]]]]
    }
}

proc ::lint_tool::main {argv} {
    variable root
    set ::auto_path [linsert $::auto_path 0 $root]
    package require vmdkit::lint
    set usage "tclsh8.6 tools/lint.tcl <folder> ?-allow lint.allow? | -rules"
    if {$argv eq "-rules"} {
        dict for {rule what} [vmdkit lint rules] { puts [format "%-10s %s" $rule $what] }
        return 0
    }
    set folder [lindex $argv 0]
    if {$folder eq "" || [string index $folder 0] eq "-" || [llength $argv] % 2 != 1} { puts stderr "lint: $usage"; return 2 }
    if {[catch {vmdkit lint project $folder {*}[lrange $argv 1 end]} found]} { puts stderr "lint: $found"; return 2 }
    set shown 0; set allowed 0
    foreach f $found {
        if {[dict get $f allowed] ne ""} { incr allowed; continue }
        incr shown
        set where [dict get $f file]
        if {[dict get $f line] > 0} { append where :[dict get $f line] }
        puts [format "%-9s %s: %s" [dict get $f rule] $where [dict get $f says]]
        if {[dict get $f text] ne ""} { puts [format "%-9s   %s" "" [dict get $f text]] }
    }
    if {$allowed} { puts "allowed by lint.allow: $allowed" }
    puts "RESULT lint=[file normalize $folder] findings=$shown allowed=$allowed"
    return [expr {$shown > 0}]
}

exit [::lint_tool::main $::argv]
