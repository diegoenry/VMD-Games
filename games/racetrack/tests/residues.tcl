# The tests' residues from a PDB file in tests/data, without VMD: one dict a
# residue {name num ins xyz ss b}, as RaceTrack's source gives them in VMD.
# The structure comes from the file's HELIX and SHEET records, else from
# the copied chain reader's geometric estimate.

package require racetrack::fp::chain 0.1

namespace eval ::rtest {
    variable AA {ALA ARG ASN ASP CYS GLN GLU GLY HIS ILE LEU LYS MET PHE PRO SER THR TRP TYR VAL}
}

proc ::rtest::residues {file {chain ""}} {
    variable AA
    set ch [open [file join $::plugintest::root tests data $file] r]
    set lines [split [read $ch] \n]
    close $ch
    set out {}
    set seen [dict create]
    set ranges {}
    foreach l $lines {
        set rec [string range $l 0 5]
        if {$rec eq "HELIX "} {
            lappend ranges [list HELIX [string index $l 19] [string trim [string range $l 21 24]] [string trim [string range $l 33 36]]]
        } elseif {$rec eq "SHEET "} {
            lappend ranges [list SHEET [string index $l 21] [string trim [string range $l 22 25]] [string trim [string range $l 33 36]]]
        } elseif {$rec eq "ATOM  " && [string trim [string range $l 12 15]] eq "CA" && [string index $l 16] in {" " A}} {
            set c [string index $l 21]
            if {$chain eq ""} { set chain $c }
            if {$c ne $chain} { continue }
            set name [string range $l 17 19]
            if {$name ni $AA} { continue }
            set num [string trim [string range $l 22 25]]
            set ins [string trim [string index $l 26]]
            if {[dict exists $seen $num,$ins]} { continue }
            dict set seen $num,$ins 1
            scan [string trimleft $num] %d num
            set xyz [list [string trim [string range $l 30 37]] [string trim [string range $l 38 45]] [string trim [string range $l 46 53]]]
            lappend out [dict create name $name num $num ins $ins xyz [lmap v $xyz {expr {double($v)}}] ss LOOP b [expr {double([string trim [string range $l 60 65]])}]]
        }
    }
    set mine [lsearch -all -inline -index 1 $ranges $chain]
    if {[llength $mine]} {
        set out [lmap r $out {
            foreach rg $mine {
                lassign $rg kind - a b
                scan $a %d a; scan $b %d b
                if {[dict get $r num] >= $a && [dict get $r num] <= $b} { dict set r ss $kind }
            }
            set r
        }]
    } else {
        set geo [::racetrack::fp::chain::geometric_ss [lmap r $out {
            lassign [dict get $r xyz] x y z
            dict create x $x y $y z $z
        }] 0]
        set i 0
        set out [lmap r $out { dict set r ss [lindex $geo $i]; incr i; set r }]
    }
    return $out
}
