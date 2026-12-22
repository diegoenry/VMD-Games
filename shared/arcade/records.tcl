# arcade part records — the best run of each kind (a number: a circuit, a difficulty), and the
# player's choices (sound, calm), in <the kit's folder>/<FOLDER>/records.json. A file that
# cannot be read is set aside, never deleted; when nothing can be written the game goes on
# without.
#
# Settings: TITLE; FOLDER, also the name the files are written by; FIELDS {name kind …}, a
# kind being int or the list of words allowed. Of the words of medal, a later one is better.

package require vmdkit::files
package require vmdkit::json
namespace export best add clear choice choose path forget_cache
# (Unsaved 1 when the last write failed: what is known here is then in no file. Kept: {best
# {n record …} choices {name value …}}, "" when not read yet)
::vmdgames::arcade::first {Unsaved 0 Kept ""}

proc path {} { variable FOLDER; file join [vmdkit files home] $FOLDER records.json }

# (for tests: read it anew)
proc forget_cache {} { variable Kept; variable Unsaved; set Kept ""; set Unsaved 0 }

proc All {} {
    variable Kept
    variable TITLE
    if {$Kept ne ""} { return $Kept }
    set Kept {best {} choices {}}
    set f [path]
    if {![file isfile $f]} { return $Kept }
    if {[catch { Checked [vmdkit json parse [vmdkit files read_text $f]] } got]} {
        set aside $f.bad-[clock seconds]
        set n 0
        while {[file exists $aside]} { set aside $f.bad-[clock seconds]-[incr n] }
        if {[catch { file rename $f $aside }]} { set aside $f }
        vmdkit log warning "$TITLE: the records could not be read, and are set aside: $aside"
    } else { set Kept $got }
    return $Kept
}

# The file read again before it is written: another VMD may have the game open too.
proc Again {} {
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
proc Better {run was} {
    variable FIELDS
    if {$was eq ""} { return 1 }
    set medals [dict get $FIELDS medal]
    set by [expr {[lsearch $medals [dict get $run medal]] - [lsearch $medals [dict get $was medal]]}]
    expr {$by > 0 || ($by == 0 && [dict get $run score] > [dict get $was score])}
}

# What a file says, when it is one of ours. A choice that is none is left out: the records
# are not lost for it.
proc Checked {d} {
    variable FIELDS
    set best {}
    foreach {n r} [dict get $d best] {
        if {![string is integer -strict $n]} { error "no number: $n" }
        set one {}
        foreach {k kind} $FIELDS {
            set v [dict get $r $k]
            if {$kind eq "int" ? ![string is integer -strict $v] : $v ni $kind} { error "$k cannot be $v" }
            dict set one $k $v
        }
        dict set best $n $one
    }
    set choices {}
    foreach name {sound calm} {
        if {[dict exists $d choices $name] && [dict get $d choices $name] in {0 1}} { dict set choices $name [dict get $d choices $name] }
    }
    dict create best $best choices $choices
}

proc Write {} {
    variable Kept
    variable TITLE
    variable FOLDER
    variable FIELDS
    variable Unsaved
    set Unsaved 0
    set best {}
    foreach {n r} [dict get $Kept best] {
        set one {}
        foreach {k v} $r { lappend one $k [vmdkit json [expr {[dict get $FIELDS $k] eq "int" ? "num" : "str"}] $v] }
        lappend best $n [vmdkit json obj $one]
    }
    set choices {}
    foreach {k v} [dict get $Kept choices] { lappend choices $k [vmdkit json str $v] }
    set text [vmdkit json obj [list best [vmdkit json obj $best] choices [vmdkit json obj $choices]]]
    if {[catch {
        file mkdir [file dirname [path]]
        vmdkit files write_text [path] $text\n -by $FOLDER -replace 1
    } err]} { set Unsaved 1; vmdkit log warning "$TITLE: the records could not be written: $err" }
}

# The best run of kind n: its FIELDS, "" when there is none.
proc best {n} {
    set all [dict get [All] best]
    if {[dict exists $all $n]} { return [dict get $all $n] }
    return ""
}

# A run kept; 1 when it is the best: a better medal, or as good a one and more points.
proc add {n run} {
    variable Kept
    Again
    if {![Better $run [best $n]]} { return 0 }
    dict set Kept best $n $run
    Write
    return 1
}

proc clear {} { variable Kept; Again; dict set Kept best {}; Write }

proc choice {name default} {
    set c [dict get [All] choices]
    if {[dict exists $c $name]} { return [dict get $c $name] }
    return $default
}

proc choose {name value} { variable Kept; Again; dict set Kept choices $name $value; Write }
