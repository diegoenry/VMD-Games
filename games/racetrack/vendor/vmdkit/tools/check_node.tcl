# Check nodes: the node contract (V0) and their own tests (V1 to V3), as
# docs/nodes.md says.
#
#   vmd -dispdev text -startup /dev/null -e tools/check_node.tcl -args [options] folder … < /dev/null
#   tclsh8.6 tools/check_node.tcl [options] folder …     (a node of tables only)
#
# Options, before the folders:
#   -page write     first write the part of README.md made from the folder
#   -sample write   first write the outputs the sample gives
#                   (sample/expected/*.csv): the reviewed act of saying what
#                   the sample should give
#   -write 1        then write the node's validation.json: what was checked,
#                   the levels reached, the versions, every file's SHA-256
#   -levels V0,V1   only these levels
#
# The kit is VMDKIT_ROOT, else the folder above this file's (VMD's -e gives
# a script no [info script]: run it from the kit's folder, or set
# VMDKIT_ROOT). It ends with a RESULT line and a verdict file, as the kit's
# suites do: VMDKIT_VERDICT, else check_node.verdict in VMDKIT_OUT, else in
# the kit's own folder (VMDKIT_HOME, ~/.vmdkit).

namespace eval ::check_node {
    variable root ""
    if {[info exists ::env(VMDKIT_ROOT)] && $::env(VMDKIT_ROOT) ne ""} {
        set root [file normalize $::env(VMDKIT_ROOT)]
    } elseif {[info script] ne ""} {
        set root [file dirname [file dirname [file normalize [info script]]]]
    } elseif {[file exists [file join [pwd] vmdkit.tcl]]} {
        set root [pwd]
    }
    variable args {}
    if {[info exists ::argv]} { set args $::argv }
}

proc ::check_node::main {} {
    variable root; variable args
    if {$root eq "" || ![file exists [file join $root vmdkit.tcl]]} {
        error "the kit is not found: set VMDKIT_ROOT, or run this from the kit's folder"
    }
    set ::auto_path [linsert $::auto_path 0 $root]
    package require vmdkit::nodetest
    # (a VMD started with the user's ~/.vmdrc may have loaded a plugin's
    # copy of the kit first: the node would be checked with that, T-VMD21)
    if {[file normalize [vmdkit root]] ne [file normalize $root]} {
        error "VMD loaded VMDKit from [vmdkit root], not $root (a plugin in its startup file?): start VMD with -startup /dev/null"
    }
    interp alias {} testkit {} ::vmdkit::testkit
    interp alias {} nodetest {} ::vmdkit::nodetest
    set o [dict create -page "" -sample "" -write 0 -levels V0,V1,V2,V3]
    set folders {}
    for {set i 0} {$i < [llength $args]} {incr i} {
        set a [lindex $args $i]
        if {[dict exists $o $a]} {
            dict set o $a [lindex $args [incr i]]
        } elseif {[string index $a 0] eq "-"} {
            error "no option $a: the options are [join [dict keys $o] {, }]"
        } else {
            lappend folders $a
        }
    }
    if {![llength $folders]} { error "give a node's folder: tools/check_node.tcl [join [dict keys $o] { … }] … folder" }
    foreach k {-page -sample} {
        if {[dict get $o $k] ni {"" write}} { error "$k takes write, not \"[dict get $o $k]\"" }
    }
    set levels [split [dict get $o -levels] ,]
    if {![info exists ::env(VMDKIT_OUT)] || $::env(VMDKIT_OUT) eq ""} {
        set out [file join [vmdkit files home] check_node]
        file mkdir $out
        set ::env(VMDKIT_OUT) $out
    }
    testkit begin check_node
    foreach f $folders {
        if {[dict get $o -sample] eq "write"} {
            foreach w [nodetest write_sample $f] { testkit note "wrote $w" }
        }
        if {[dict get $o -page] eq "write"} { testkit note "wrote [nodetest write_page $f]" }
        set r [nodetest check $f -levels $levels]
        nodetest report $r
        foreach line [nodetest summary $r] { testkit note $line }
        if {[string is true -strict [dict get $o -write]]} { testkit note "wrote [nodetest write_validation $f $r]" }
    }
    testkit done -min 1
}

if {[catch {::check_node::main} err]} {
    puts "FAIL check_node: $err"
    if {[info commands ::vmdkit::testkit::done] ne "" && $::vmdkit::testkit::suite ne ""} {
        catch {::vmdkit::testkit::check "check_node: $err" 0}
        catch {::vmdkit::testkit::done}
    }
}
if {[info commands ::vmdinfo] ne ""} { quit }
# (in tclsh, the exit code says it too)
if {[info commands ::vmdkit::testkit::counts] eq "" || [dict get [::vmdkit::testkit::counts] fail] > 0} { exit 1 }
