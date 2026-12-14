# The reference fixtures (tests/fixtures/*.json), written by the website's own
# code (tools/reference_tracks.mjs), read for the suites: sourced after
# tests/setup.tcl.

package require vmdkit::json 1.9
package require vmdkit::files 1.9

namespace eval ::fptest {
    variable dir [file join $::plugintest::root tests fixtures]
    variable cache [dict create]
}

# A fixture file, parsed once per suite.
proc ::fptest::json {file} {
    variable dir
    variable cache
    if {![dict exists $cache $file]} {
        dict set cache $file [vmdkit json parse [vmdkit files read_text [file join $dir $file]]]
    }
    return [dict get $cache $file]
}

# The names of the track cases, sorted.
proc ::fptest::cases {} {
    variable dir
    set names {}
    foreach f [glob -nocomplain -directory $dir case_*.json] {
        lappend names [string range [file rootname [file tail $f]] 5 end]
    }
    return [lsort $names]
}

proc ::fptest::fixture {name} { return [json case_$name.json] }

# The largest absolute difference between two lists of numbers, or of
# lists of numbers (vectors), of the same shape.
proc ::fptest::maxdiff {a b} {
    if {[llength $a] != [llength $b]} {
        error "maxdiff: length [llength $a] is not [llength $b]"
    }
    set worst 0.0
    foreach x $a y $b {
        if {[llength $x] != [llength $y]} {
            error "maxdiff: inner length [llength $x] is not [llength $y]"
        }
        foreach p $x q $y {
            set d [expr {abs(double($p) - double($q))}]
            if {$d > $worst} { set worst $d }
        }
    }
    return $worst
}

# The structure dict the track builder takes, from a case's input: the
# website parser's chains, as foldpark::chain::read makes them in VMD.
proc ::fptest::structure {name} {
    set in [dict get [fixture $name] input]
    set chains {}
    foreach c [dict get $in chains] {
        set residues {}
        foreach r [dict get $c residues] {
            lappend residues [dict create \
                resName [dict get $r resName] resSeq [dict get $r resSeq] iCode [dict get $r iCode] \
                x [expr {double([dict get $r x])}] y [expr {double([dict get $r y])}] \
                z [expr {double([dict get $r z])}] ss [dict get $r ss] \
                bFactor [expr {double([dict get $r bFactor])}] index -1]
        }
        set id [dict get $c id]
        lappend chains [dict create id $id key [list chain $id] label "chain $id" \
            isNucleic [dict get $c isNucleic] isChromosome 0 residues $residues]
    }
    return [dict create center [lmap v [dict get $in center] {expr {double($v)}}] chains $chains]
}
