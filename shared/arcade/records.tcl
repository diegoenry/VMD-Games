# arcade part records — the best run of each kind (a number: a circuit, a difficulty), and the
# player's choices (sound, calm), in <vmdgames::arcade::home>/<FOLDER>/records.json. A file
# that cannot be read is set aside, never deleted; when nothing can be written the game goes
# on without. The file is JSON: objects of objects of words and whole numbers, read and
# written here.
#
# Settings: TITLE; FOLDER; FIELDS {name kind …}, a
# kind being int or the list of words allowed. Of the words of medal, a later one is better.

namespace export best add clear choice choose path forget_cache
# (Unsaved 1 when the last write failed: what is known here is then in no file. Kept: {best
# {n record …} choices {name value …}}, "" when not read yet)
::vmdgames::arcade::first {Unsaved 0 Kept ""}

proc path {} { variable FOLDER; file join [::vmdgames::arcade::home] $FOLDER records.json }

# (for tests: read it anew)
proc forget_cache {} { variable Kept; variable Unsaved; set Kept ""; set Unsaved 0 }

proc All {} {
    variable Kept
    variable TITLE
    if {$Kept ne ""} { return $Kept }
    set Kept {best {} choices {}}
    set f [path]
    if {![file isfile $f]} { return $Kept }
    if {[catch { Checked [Read [::vmdgames::arcade::read_text $f]] } got]} {
        set aside $f.bad-[clock seconds]
        set n 0
        while {[file exists $aside]} { set aside $f.bad-[clock seconds]-[incr n] }
        if {[catch { file rename $f $aside }]} { set aside $f }
        ::vmdgames::arcade::say warning "$TITLE: the records could not be read, and are set aside: $aside"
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
        # (a whole number as it is, a word quoted)
        foreach {k v} $r { if {[dict get $FIELDS $k] eq "int"} { lappend one $k $v } else { lappend one $k [Quoted $v] } }
        lappend best $n [Object $one]
    }
    set choices {}
    foreach {k v} [dict get $Kept choices] { lappend choices $k [Quoted $v] }
    set text [Object [list best [Object $best] choices [Object $choices]]]
    if {[catch {
        file mkdir [file dirname [path]]
        ::vmdgames::arcade::write_text [path] $text\n
    } err]} { set Unsaved 1; ::vmdgames::arcade::say warning "$TITLE: the records could not be written: $err" }
}

# --- JSON, as much of it as the file has -------------------------------------------------------

# A word as JSON's string.
proc Quoted {word} {
    set out [string map [list \\ \\\\ \" \\\" \n \\n \r \\r \t \\t] $word]
    # (what is left of the control characters)
    regsub -all {[\u0000-\u001f]} $out {} out
    return "\"$out\""
}

# {name value …}, the values JSON already, as JSON's object.
proc Object {pairs} {
    set parts {}
    foreach {k v} $pairs { lappend parts "[Quoted $k]:$v" }
    return "{[join $parts ,]}"
}

# A JSON text as Tcl has it: an object a dict, a string or a number its value. Anything
# else (a list, true, null) is none of ours, and an error.
proc Read {text} {
    set at 0
    set value [Value $text at]
    if {[string trim [string range $text $at end]] ne ""} { error "more after the end" }
    return $value
}

proc Value {text atVar} {
    upvar 1 $atVar at
    regexp -start $at -indices {\A\s*} $text gap
    set at [expr {[lindex $gap 1] + 1}]
    switch -glob -- [string index $text $at] {
        \{ {
            incr at
            set d [dict create]
            if {[regexp -start $at -indices {\A\s*\}} $text end]} { set at [expr {[lindex $end 1] + 1}]; return $d }
            while 1 {
                set k [Value $text at]
                if {![regexp -start $at -indices {\A\s*:} $text colon]} { error "no : after $k" }
                set at [expr {[lindex $colon 1] + 1}]
                dict set d $k [Value $text at]
                if {![regexp -start $at -indices {\A\s*([,\}])} $text end mark]} { error "no , or \} after $k" }
                set at [expr {[lindex $end 1] + 1}]
                if {[string index $text [lindex $mark 0]] eq "\}"} { return $d }
            }
        }
        \" {
            if {![regexp -start $at -indices {\A"((?:[^"\\]|\\.)*)"} $text all inner]} { error "a string without its end" }
            set at [expr {[lindex $all 1] + 1}]
            set word [string range $text {*}$inner]
            # (\u and the like are none of ours)
            regsub -all {\\["\\/nrt]} $word {} rest
            if {[string first \\ $rest] >= 0} { error "a string with a \\ that is none of \\\" \\\\ \\/ \\n \\r \\t" }
            return [string map [list \\\" \" \\\\ \\ \\/ / \\n \n \\r \r \\t \t] $word]
        }
        default {
            if {![regexp -start $at -indices {\A-?[0-9]+(\.[0-9]+)?([eE][-+]?[0-9]+)?} $text all]} { error "neither an object, a string nor a number at $at" }
            set at [expr {[lindex $all 1] + 1}]
            return [string range $text {*}$all]
        }
    }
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
