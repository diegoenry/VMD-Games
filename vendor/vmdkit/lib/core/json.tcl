# vmdkit::json — JSON written by type, and read back strictly as data.
# Writing: each value is made by the command for its type (str, num, bool,
# null), then put in objects and arrays (obj, arr), so a string is never
# taken for a number. Reading (parse): RFC 8259 exactly, never evaluated;
# a name given twice, or text after the value, is an error.
# From the first VMDFlow (Json in extend.tcl and record.tcl).
# docs/modules/json.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9

namespace eval ::vmdkit::json {
    # how deep arrays and objects may nest when read (Tcl's own limit is
    # about a thousand nested calls)
    variable depth 200
    variable map {}
    # can this Tcl hold a character past U+FFFF as one (Tcl 9), or as a
    # pair of surrogates (Tcl 8.6, where format %c gives U+FFFD)?
    variable whole_chars [expr {[scan [format %c 0x1F600] %c] == 0x1F600}]
    namespace export {[a-z]*}
    namespace ensemble create
}

# the escapes of a JSON string: \\ \" and every control character
apply {{} {
    set m [list \\ \\\\ \" \\\" \n \\n \r \\r \t \\t \b \\b \f \\f]
    for {set c 0} {$c < 32} {incr c} {
        set ch [format %c $c]
        if {$ch ni {"\n" "\r" "\t" "\b" "\f"}} { lappend m $ch [format "\\u%04x" $c] }
    }
    set ::vmdkit::json::map $m
}}

# A string.
proc ::vmdkit::json::str {s} {
    variable map
    return "\"[string map $map $s]\""
}

# A number in full (the shortest text that reads back the same); null for
# no value (""), nan or inf. A VALUE error for text that is not a number.
proc ::vmdkit::json::num {v} {
    if {[::vmdkit::num::isnum $v]} { return [::vmdkit::num::full $v] }
    if {[::vmdkit::num::blank $v] || [string match -nocase {[-+]nan} $v] || [string tolower $v] in {nan inf -inf +inf infinity -infinity +infinity}} {
        return null
    }
    ::vmdkit::fail {JSON VALUE} "vmdkit json num" "\"$v\" is not a number"
}

# true or false, from any Tcl boolean (1, 0, yes, no, true, false, on, off).
proc ::vmdkit::json::bool {v} {
    if {![string is boolean -strict $v]} { ::vmdkit::fail {JSON VALUE} "vmdkit json bool" "\"$v\" is not a boolean" }
    if {$v} { return true }
    return false
}

proc ::vmdkit::json::null {} { return null }

# A string, or null when it is empty.
proc ::vmdkit::json::strnull {s} {
    if {$s eq ""} { return null }
    str $s
}

# An object from pairs of a name and a value already written as JSON.
proc ::vmdkit::json::obj {pairs} {
    if {[catch {llength $pairs} n] || $n % 2} {
        ::vmdkit::fail {JSON USAGE} "vmdkit json obj" "give pairs of a name and a JSON value"
    }
    set seen [dict create]
    set out {}
    foreach {k v} $pairs {
        if {[dict exists $seen $k]} { ::vmdkit::fail {JSON VALUE} "vmdkit json obj" "the name \"$k\" is given twice" }
        dict set seen $k 1
        lappend out "[str $k]: $v"
    }
    return "{[join $out {, }]}"
}

# An array of values already written as JSON.
proc ::vmdkit::json::arr {items} { return "\[[join $items {, }]\]" }

# An array of strings; an array of numbers (null for an empty cell).
proc ::vmdkit::json::strs {list} { arr [lmap x $list { str $x }] }
proc ::vmdkit::json::nums {list} { arr [lmap x $list { num $x }] }

#---------------------------------------------------------------------------
# Reading
#---------------------------------------------------------------------------

# The value of a JSON text: objects become dicts (in their order), arrays
# lists, strings their text, numbers as written, true and false 1 and 0,
# null "". A VALUE error, with the line and column, when the text is not
# JSON.
proc ::vmdkit::json::parse {text} {
    set i 0
    if {[catch {
        set v [_value $text i 0]
        _ws $text i
        if {$i < [string length $text]} { _bad $text $i "more text after the value" }
    } msg opts]} {
        if {[string match {VMDKIT JSON *} [dict get $opts -errorcode]]} { return -options $opts $msg }
        ::vmdkit::fail {JSON VALUE} "vmdkit json parse" "cannot read the text: $msg"
    }
    return $v
}

proc ::vmdkit::json::_bad {s i what} {
    set before [string range $s 0 [expr {$i - 1}]]
    set line [expr {[regexp -all {\n} $before] + 1}]
    set col [expr {$i - [string last \n $before]}]
    ::vmdkit::fail {JSON VALUE} "vmdkit json parse" "$what, at line $line, column $col"
}

proc ::vmdkit::json::_ws {s iv} {
    upvar 1 $iv i
    if {[regexp -start $i {\A[ \t\n\r]+} $s m]} { incr i [string length $m] }
}

proc ::vmdkit::json::_value {s iv level} {
    upvar 1 $iv i
    variable depth
    _ws $s i
    set c [string index $s $i]
    switch -- $c {
        "\{" {
            if {$level >= $depth} { _bad $s $i "arrays and objects nested more than $depth deep" }
            incr i
            set out [dict create]
            _ws $s i
            if {[string index $s $i] eq "\}"} { incr i; return $out }
            while 1 {
                _ws $s i
                if {[string index $s $i] ne "\""} { _bad $s $i "a name in double quotes expected" }
                set at $i
                set k [_string $s i]
                if {[dict exists $out $k]} { _bad $s $at "the name \"$k\" is given twice" }
                _ws $s i
                if {[string index $s $i] ne ":"} { _bad $s $i "\":\" expected" }
                incr i
                dict set out $k [_value $s i [expr {$level + 1}]]
                _ws $s i
                set c [string index $s $i]
                if {$c eq "\}"} { incr i; return $out }
                if {$c ne ","} { _bad $s $i "\",\" or \"\}\" expected" }
                incr i
            }
        }
        "\[" {
            if {$level >= $depth} { _bad $s $i "arrays and objects nested more than $depth deep" }
            incr i
            set out {}
            _ws $s i
            if {[string index $s $i] eq "\]"} { incr i; return $out }
            while 1 {
                lappend out [_value $s i [expr {$level + 1}]]
                _ws $s i
                set c [string index $s $i]
                if {$c eq "\]"} { incr i; return $out }
                if {$c ne ","} { _bad $s $i "\",\" or \"\]\" expected" }
                incr i
            }
        }
        "\"" { return [_string $s i] }
        default {
            foreach {w v} {true 1 false 0 null ""} {
                if {[string range $s $i [expr {$i + [string length $w] - 1}]] eq $w} { incr i [string length $w]; return $v }
            }
            if {[regexp -start $i {\A-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?} $s m] && $m ne ""} {
                incr i [string length $m]
                return $m
            }
            if {$i >= [string length $s]} { _bad $s $i "the text ends where a value was expected" }
            _bad $s $i "no JSON value"
        }
    }
}

proc ::vmdkit::json::_string {s iv} {
    upvar 1 $iv i
    set start $i
    incr i
    set out ""
    while 1 {
        if {![regexp -start $i {\A[^"\\\x00-\x1f]*} $s run]} { set run "" }
        append out $run
        incr i [string length $run]
        set c [string index $s $i]
        if {$c eq "\""} { incr i; return $out }
        if {$c eq ""} { _bad $s $start "a string not closed" }
        if {$c ne "\\"} { _bad $s $i "a control character in a string (write it as \\u00XX)" }
        set e [string index $s [expr {$i + 1}]]
        switch -- $e {
            \" { append out \" } \\ { append out \\ } / { append out / }
            b { append out \b } f { append out \f } n { append out \n } r { append out \r } t { append out \t }
            u {
                set h [string range $s [expr {$i + 2}] [expr {$i + 5}]]
                if {![regexp {^[0-9a-fA-F]{4}$} $h]} { _bad $s $i "a \\u escape without four hex digits" }
                scan $h %x cp
                incr i 4
                # (a pair of surrogates is one character: as this Tcl holds it)
                if {$cp >= 0xD800 && $cp <= 0xDBFF
                    && [regexp -start [expr {$i + 2}] {\A\\u([dD][c-fC-F][0-9a-fA-F]{2})} $s -> h2]} {
                    scan $h2 %x lo
                    variable whole_chars
                    if {$whole_chars} {
                        append out [format %c [expr {0x10000 + (($cp - 0xD800) << 10) + ($lo - 0xDC00)}]]
                    } else {
                        append out [format %c $cp][format %c $lo]
                    }
                    incr i 6
                } else {
                    append out [format %c $cp]
                }
            }
            default { _bad $s $i "a bad escape \\$e" }
        }
        incr i 2
    }
}

package provide vmdkit::json 1.9.0
