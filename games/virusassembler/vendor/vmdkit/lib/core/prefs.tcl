# vmdkit::prefs — a plugin's preferences: a file of the kit's own folder
# (vmdkit files home: <home>/<Plugin>/prefs.txt), its keys described by a
# spec (vmdkit spec: each preference a parameter, with its kind, default
# and checks). The file is a name and a value a line, read as data, never
# evaluated: a name the spec has not (a newer version's) is left alone and
# kept when saving; a value the spec refuses (a file edited by hand) is left
# out, its default used, and the log says so. Written whole or not at all.
# From DihedralView's Prefs (which ran expr on each key's check: never
# here) and VMDFlow's home.tcl. docs/modules/prefs.md describes the
# commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::files 1.9
package require vmdkit::spec 1.9

namespace eval ::vmdkit::prefs {
    # a file larger than this is not read (it cannot be a plugin's
    # preferences)
    variable most 1048576
    namespace export {[a-z]*}
    namespace ensemble create
}

# The file of a plugin's preferences (not made by asking).
proc ::vmdkit::prefs::path {who} {
    _plugin "vmdkit prefs path" $who
    file join [::vmdkit::files::home] $who prefs.txt
}

# A plugin's preferences: every parameter of the spec, the file's value
# when the spec takes it, else its default. A name the spec has not, or a
# value it refuses, is left out and said in the log (vmdkit log).
proc ::vmdkit::prefs::values {who spec} {
    set call "vmdkit prefs values"
    _plugin $call $who
    _spec $call $spec
    lassign [_read $who $spec] values said
    foreach s $said {
        lassign $s level name why
        if {$name eq ""} {
            ::vmdkit::log $level "$who's preferences: $why"
        } else {
            ::vmdkit::log $level "$who's preferences: $name $why"
        }
    }
    return $values
}

# What values leaves out of a plugin's file, and why: a list of {name why}
# (name "" for a line that is not a name and a value).
proc ::vmdkit::prefs::problems {who spec} {
    set call "vmdkit prefs problems"
    _plugin $call $who
    _spec $call $spec
    lmap s [lindex [_read $who $spec] 1] { lrange $s 1 2 }
}

# Save preferences: values (name -> value, some of the spec's parameters)
# checked, then written with the others the file holds (those the spec
# takes, and those it has not, as they were). A value refused, or a name
# the spec has not, writes nothing. Returns the file.
proc ::vmdkit::prefs::save {who spec values} {
    set call "vmdkit prefs save"
    _plugin $call $who
    _spec $call $spec
    if {[catch {dict size $values}]} { ::vmdkit::fail {PREFS USAGE} $call "the values are a dict, name value …" }
    set names [::vmdkit::spec::params $spec]
    set kept [dict create]
    dict for {n v} $values {
        if {$n ni $names} {
            ::vmdkit::fail {PREFS USAGE} $call "$who's preferences have no \"$n\" (they are: [join $names {, }])"
        }
        lassign [_check $spec $n $v] ok nv why
        if {!$ok} { ::vmdkit::fail {PREFS VALUE} $call "[::vmdkit::spec::param $spec $n title] $why" }
        dict set kept $n $nv
    }
    _write $call $who $spec $kept {}
}

# Forget preferences (the names given, else every one of the spec's): the
# file keeps the others, those the spec has not among them. Returns the
# file.
proc ::vmdkit::prefs::forget {who spec {names ""}} {
    set call "vmdkit prefs forget"
    _plugin $call $who
    _spec $call $spec
    set all [::vmdkit::spec::params $spec]
    if {$names eq ""} { set names $all }
    foreach n $names {
        if {$n ni $all} { ::vmdkit::fail {PREFS USAGE} $call "$who's preferences have no \"$n\" (they are: [join $all {, }])" }
    }
    _write $call $who $spec {} $names
}

#---------------------------------------------------------------------------
# Inside
#---------------------------------------------------------------------------

proc ::vmdkit::prefs::_plugin {call p} {
    if {![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,63}$} $p]} {
        ::vmdkit::fail {PREFS USAGE} $call "a plugin's name is a letter, then letters, digits, _ . - (VMDFlow, DihedralView), not \"$p\""
    }
}
proc ::vmdkit::prefs::_spec {call s} {
    if {![::vmdkit::spec::is $s]} { ::vmdkit::fail {PREFS USAGE} $call "the preferences are described by a spec (vmdkit spec parse)" }
}

# A value checked as the spec checks it (its ends trimmed, but a text's):
# {1 value-as-kept ""} or {0 "" why}. An empty value is the default.
proc ::vmdkit::prefs::_check {spec n v} {
    if {[::vmdkit::spec::param $spec $n kind] ni {"text" selection}} { set v [string trim $v] }
    set why [::vmdkit::spec::why $spec $n $v]
    if {$why ne ""} { return [list 0 "" $why] }
    list 1 [::vmdkit::spec::normalize $spec $n $v] ""
}

# The file's lines as data: {name value line} each (a line not a name and a
# value: name "", value its number), comments and blank lines left out.
proc ::vmdkit::prefs::_lines {who} {
    variable most
    set f [path $who]
    if {![file isfile $f]} { return {} }
    if {[file size $f] > $most} {
        return [list [list "" 0 "is larger than [expr {$most / 1024}] kB: not read"]]
    }
    set text [::vmdkit::files::read_text $f]
    set out {}
    set i 0
    foreach line [split $text \n] {
        incr i
        set l [string trim $line]
        if {$l eq "" || [string index $l 0] eq "#"} continue
        if {![string is list $l] || [llength $l] != 2} {
            lappend out [list "" $i "line $i is not a name and a value"]
            continue
        }
        lappend out [list [lindex $l 0] [lindex $l 1] $l]
    }
    return $out
}

# {values said}: every parameter's value (the file's when right, else the
# default), and what was left out: {level name why} each.
proc ::vmdkit::prefs::_read {who spec} {
    set names [::vmdkit::spec::params $spec]
    set values [dict create]
    foreach n $names { dict set values $n [::vmdkit::spec::normalize $spec $n [::vmdkit::spec::param $spec $n default]] }
    set said {}
    set seen {}
    foreach e [_lines $who] {
        lassign $e n v
        if {$n eq ""} {
            if {$v == 0} { lappend said [list warning "" "the file [lindex $e 2]"] } else { lappend said [list warning "" [lindex $e 2]] }
            continue
        }
        if {$n ni $names} {
            lappend said [list info $n "is not one of them (a newer version's?): left alone"]
            continue
        }
        if {$n in $seen} { lappend said [list warning $n "is given twice: the last is taken"] }
        lappend seen $n
        lassign [_check $spec $n $v] ok nv why
        if {!$ok} {
            lappend said [list warning $n "\"$v\" $why: its default is used"]
            continue
        }
        dict set values $n $nv
    }
    list $values $said
}

# The file written again: the spec's names, in its order, with the values
# given or, when not given, the file's right ones (those forgotten left
# out); then the names the spec has not, as they were.
proc ::vmdkit::prefs::_write {call who spec given forgotten} {
    set names [::vmdkit::spec::params $spec]
    set old [dict create]
    set others {}
    foreach e [_lines $who] {
        lassign $e n v
        if {$n eq ""} continue
        if {$n ni $names} {
            if {[lsearch -exact -index 0 $others $n] < 0} { lappend others [list $n $v] }
            continue
        }
        lassign [_check $spec $n $v] ok nv
        if {$ok} { dict set old $n $nv }
    }
    set lines [list "# $who's preferences, a name and a value a line (vmdkit prefs: read as data, never run)"]
    foreach n $names {
        if {[dict exists $given $n]} {
            lappend lines [list $n [dict get $given $n]]
        } elseif {$n ni $forgotten && [dict exists $old $n]} {
            lappend lines [list $n [dict get $old $n]]
        }
    }
    foreach o $others { lappend lines $o }
    set f [path $who]
    if {[catch {file mkdir [file dirname $f]} err]} { ::vmdkit::fail {PREFS IO} $call "cannot make the folder [file dirname $f]: $err" }
    # (the kit's own folder: its file replaced, and left out of the
    # register of files written)
    if {[catch {::vmdkit::files::write_text $f "[join $lines \n]\n" -replace 1 -note 0} err opts]} {
        ::vmdkit::fail {PREFS IO} $call [regsub {^vmdkit files write_text: } $err ""]
    }
    return $f
}

package provide vmdkit::prefs 1.9.0
