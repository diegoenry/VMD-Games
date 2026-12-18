# VMDKit's compiled accelerator (decision 0023): build it for this
# computer and this Tcl, say where it stands, or remove the libraries no
# longer loaded.
#
#   tclsh8.6 tools/native.tcl build ?-cc cc? ?-config tclConfig.sh? ?-out folder? ?-flags {…}?
#   tclsh8.6 tools/native.tcl status
#   tclsh8.6 tools/native.tcl clean ?-all 1?
#
# The library is built for the Tcl that runs this script: tclsh8.6 builds
# the one VMD 2.1a1 loads (Tcl 8.6, against the kit's copy of its headers:
# a C compiler is all it needs), tclsh9.0 the one Tcl 9 loads (against the
# computer's Tcl 9 headers). It goes to VMDKIT_HOME/native (else
# ~/.vmdkit/native), never into the kit's folder. In VMD, `vmdkit native
# build`, `status` and `clean` do the same. Each ends with a RESULT line;
# build exits 1 when the library was not built or does not load, and 3
# when this computer has no compiler or no headers for this Tcl (nothing
# was tried: a caller may skip).

namespace eval ::native_tool {
    variable root ""
    if {[info exists ::env(VMDKIT_ROOT)] && $::env(VMDKIT_ROOT) ne ""} {
        set root [file normalize $::env(VMDKIT_ROOT)]
    } else {
        set root [file dirname [file dirname [file normalize [info script]]]]
    }
}

proc ::native_tool::main {argv} {
    variable root
    set ::auto_path [linsert $::auto_path 0 $root]
    package require vmdkit::native
    set usage "tclsh8.6 tools/native.tcl build ?-cc cc? ?-config tclConfig.sh? ?-out folder? ?-flags {…}? | status | clean ?-all 1?"
    set what [lindex $argv 0]
    set rest [lrange $argv 1 end]
    switch -- $what {
        build {
            if {[catch {vmdkit native build {*}$rest} r opts]} {
                set code [dict get $opts -errorcode]
                puts "RESULT FAIL $r"
                if {[lrange $code 0 2] eq {VMDKIT NATIVE VALUE}} { return 3 }
                return 1
            }
            set s [vmdkit native status]
            puts "built $r"
            if {[dict get $s state] eq "on"} {
                puts "RESULT PASS built and loaded, Tcl [info patchlevel]: [file tail $r]"
                return 0
            }
            puts "RESULT FAIL built, not loaded: [dict get $s why]"
            return 1
        }
        status {
            if {[llength $rest]} { puts stderr "native: $usage"; return 2 }
            set s [vmdkit native status]
            foreach k {state kind why library name folder info twins tcl} { puts [format "%-8s %s" $k: [dict get $s $k]] }
            puts "RESULT [dict get $s state]"
            return 0
        }
        clean {
            if {[catch {vmdkit native clean {*}$rest} r]} { puts "RESULT FAIL $r"; return 1 }
            foreach f $r { puts "removed $f" }
            puts "RESULT PASS [llength $r] removed"
            return 0
        }
        default { puts stderr "native: $usage"; return 2 }
    }
}
exit [::native_tool::main $argv]
