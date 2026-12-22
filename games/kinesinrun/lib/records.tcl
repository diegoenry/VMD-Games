# kinesinrun::records — the best run of each circuit, and the player's choices (sound,
# calm), in <the kit's folder>/KinesinRun/records.json. A file that cannot be read is set
# aside, never deleted; when nothing can be written the game goes on without.

package require Tcl 8.6-
package require vmdkit
vmdkit need KinesinRun 1.9
package require vmdkit::files
package require vmdkit::json

namespace eval ::kinesinrun::records {
    namespace export best add clear choice choose path forget_cache
    variable MEDALS {none bronze silver gold}
    # 1 when the last write failed: what is known here is then in no file
    variable Unsaved 0
    variable Kept ""           ;# {best {n record …} choices {name value …}}, "" when not read yet
}

proc ::kinesinrun::records::path {} { file join [vmdkit files home] KinesinRun records.json }
# (for tests: read it anew)
proc ::kinesinrun::records::forget_cache {} { variable Kept; variable Unsaved; set Kept ""; set Unsaved 0 }

proc ::kinesinrun::records::All {} {
    variable Kept
    if {$Kept ne ""} { return $Kept }
    set Kept {best {} choices {}}
    set f [path]
    if {![file isfile $f]} { return $Kept }
    if {[catch { Checked [vmdkit json parse [vmdkit files read_text $f]] } got]} {
        set aside $f.bad-[clock seconds]
        set n 0
        while {[file exists $aside]} { set aside $f.bad-[clock seconds]-[incr n] }
        if {[catch { file rename $f $aside }]} { set aside $f }
        vmdkit log warning "Kinesin Run: the records could not be read, and are set aside: $aside"
    } else { set Kept $got }
    return $Kept
}

# The file read again before it is written: another VMD may have the game open too.
proc ::kinesinrun::records::Again {} {
    variable Kept
    variable Unsaved
    set mine [All]
    set Kept ""
    set Kept [All]
    if {!$Unsaved} return
    foreach {n r} [dict get $mine best] { if {[Better $r [best $n]]} { dict set Kept best $n $r } }
    dict set Kept choices [dict merge [dict get $Kept choices] [dict get $mine choices]]
}

# Is a run better than another ("" for none)? A better medal, or as good a one and more points.
proc ::kinesinrun::records::Better {run was} {
    variable MEDALS
    if {$was eq ""} { return 1 }
    set by [expr {[lsearch $MEDALS [dict get $run medal]] - [lsearch $MEDALS [dict get $was medal]]}]
    expr {$by > 0 || ($by == 0 && [dict get $run score] > [dict get $was score])}
}

# What a file says, when it is one of ours. A choice that is none is left out: the records
# are not lost for it.
proc ::kinesinrun::records::Checked {d} {
    variable MEDALS
    set best {}
    foreach {n r} [dict get $d best] {
        if {![string is integer -strict $n]} { error "no circuit $n" }
        foreach k {score count life} { if {![string is integer -strict [dict get $r $k]]} { error "no number: $k" } }
        if {[dict get $r medal] ni $MEDALS} { error "no medal" }
        dict set best $n [dict create score [dict get $r score] count [dict get $r count] medal [dict get $r medal] life [dict get $r life]]
    }
    set choices {}
    foreach name {sound calm} {
        if {[dict exists $d choices $name] && [dict get $d choices $name] in {0 1}} { dict set choices $name [dict get $d choices $name] }
    }
    dict create best $best choices $choices
}

proc ::kinesinrun::records::Write {} {
    variable Kept
    variable Unsaved
    set Unsaved 0
    set best {}
    foreach {n r} [dict get $Kept best] {
        set one {}
        foreach {k v} $r { if {$k eq "medal"} { lappend one $k [vmdkit json str $v] } else { lappend one $k [vmdkit json num $v] } }
        lappend best $n [vmdkit json obj $one]
    }
    set choices {}
    foreach {k v} [dict get $Kept choices] { lappend choices $k [vmdkit json str $v] }
    set text [vmdkit json obj [list best [vmdkit json obj $best] choices [vmdkit json obj $choices]]]
    if {[catch {
        file mkdir [file dirname [path]]
        vmdkit files write_text [path] $text\n -by KinesinRun -replace 1
    } err]} { set Unsaved 1; vmdkit log warning "Kinesin Run: the records could not be written: $err" }
}

# The best run of circuit n: {score count medal life}, "" when it was never delivered.
proc ::kinesinrun::records::best {n} {
    set all [dict get [All] best]
    if {[dict exists $all $n]} { return [dict get $all $n] }
    return ""
}

# A run delivered; 1 when it is the best: a better medal, or as good a one and more points.
proc ::kinesinrun::records::add {n run} {
    variable Kept
    Again
    if {![Better $run [best $n]]} { return 0 }
    dict set Kept best $n $run
    Write
    return 1
}
proc ::kinesinrun::records::clear {} { variable Kept; Again; dict set Kept best {}; Write }

proc ::kinesinrun::records::choice {name default} {
    set c [dict get [All] choices]
    if {[dict exists $c $name]} { return [dict get $c $name] }
    return $default
}
proc ::kinesinrun::records::choose {name value} { variable Kept; Again; dict set Kept choices $name $value; Write }

package provide kinesinrun::records 0.1.0
