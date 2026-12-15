# vmdkit::num — numbers read safely. A number is decimal and finite: 010
# is ten (Tcl 8.6 would read an octal eight, and refuse 08), and 0x1F,
# 0b1, 0o7, 1_000, nan, inf and 1e309 are text. A computed number is never
# asked as text (that gives it a second copy as text, kept with it).
# From the first VMDFlow (Table::isnum, _dec, _decimal, _blank, fmt;
# Catalog::decimal, whole), where these rules were found and tested.
# docs/modules/num.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9

namespace eval ::vmdkit::num {
    # a number this long may overflow even without an exponent
    variable long [string repeat ? 301]*
    namespace export {[a-z]*}
    namespace ensemble create
}

# Is v a decimal, finite number?
proc ::vmdkit::num::isnum {v} {
    # (a computed number: answered from the number, never from its text)
    switch -- [_pure $v] {
        double { return [expr {$v == $v && abs($v) != Inf}] }
        int { return 1 }
    }
    if {![string is double -strict $v]} {
        # (Tcl 8.6 refuses 08 and 09 as numbers: they are eight and nine)
        if {![string match {*[0-9]*} $v] || [string match {*[xXbBoOdD_]*} $v] || ![string is double -strict [set v [dec $v]]]} { return 0 }
    }
    if {[string match {*[xXbBoOnNdD_]*} $v]} { return 0 }
    variable long
    if {([string match {*[eE]*} $v] || [string match $long $v]) && ([catch {expr {abs(double([dec $v]))}} a] || $a == Inf)} { return 0 }
    return 1
}

# The number as expr must read it: spaces and leading zeros gone (010 is
# ten). A computed number is returned as it is. Not checked: for a value
# isnum accepted.
proc ::vmdkit::num::dec {v} {
    if {[_pure $v] ne ""} { return $v }
    set v [string trim $v]
    if {[regexp {^([-+]?)0+([0-9].*)$} $v -> s rest]} { return "$s$rest" }
    return $v
}

# A value read from text (a cell, a field): a number written with leading
# zeros made decimal, anything else unchanged.
proc ::vmdkit::num::fromtext {v} {
    if {[_pure $v] ne ""} { return $v }
    if {[regexp {^\s*[-+]?0[0-9]} $v] && [isnum $v]} { return [dec $v] }
    return $v
}

# Is v empty? A computed number is not, and is not made text to find out.
proc ::vmdkit::num::blank {v} {
    if {[_pure $v] ne ""} { return 0 }
    expr {$v eq ""}
}

# A number as written, checked: no sign "+", no leading zeros, the rest as
# given (1.50 stays 1.50). A VALUE error when v is not a decimal, finite
# number.
proc ::vmdkit::num::decimal {v} {
    if {[_pure $v] ne ""} {
        if {[isnum $v]} { return $v }
        ::vmdkit::fail {NUM VALUE} "vmdkit num decimal" "$v is not a finite number"
    }
    set t [string trim $v]
    if {![regexp {^([-+]?)([0-9]*)((?:\.[0-9]*)?(?:[eE][-+]?[0-9]+)?)$} $t -> sign int rest]
        || ($int eq "" && ![regexp {^\.[0-9]} $rest])} {
        ::vmdkit::fail {NUM VALUE} "vmdkit num decimal" "\"$v\" is not a decimal number"
    }
    set int [string trimleft $int 0]
    if {$int eq ""} { set int 0 }
    # (built as text: expr would rewrite 1. or 3e2)
    if {$sign eq "-"} { set out "-$int$rest" } else { set out "$int$rest" }
    if {[catch {expr {double($out)}} d] || $d != $d || abs($d) == Inf} {
        ::vmdkit::fail {NUM VALUE} "vmdkit num decimal" "\"$v\" is too large"
    }
    return $out
}

# A whole number, checked: written with digits only (and a sign), within
# -min and -max (by default ±2147483647, which every Tcl reads alike).
proc ::vmdkit::num::whole {v args} {
    set call "vmdkit num whole"
    set o [::vmdkit::opts NUM $call {-min -2147483647 -max 2147483647} $args]
    foreach k {-min -max} {
        if {![string is entier -strict [dict get $o $k]] || [string match {*[xXbBoO_]*} [dict get $o $k]]} {
            ::vmdkit::fail {NUM USAGE} $call "$k is a whole number, not \"[dict get $o $k]\""
        }
        dict set o $k [dec [dict get $o $k]]
    }
    set min [dict get $o -min]; set max [dict get $o -max]
    if {$min > $max} { ::vmdkit::fail {NUM USAGE} $call "-min $min is more than -max $max" }
    set pure [_pure $v]
    if {$pure eq "int"} {
        set d $v
    } elseif {$pure eq "double"} {
        ::vmdkit::fail {NUM VALUE} $call "$v is not a whole number"
    } else {
        set t [string trim $v]
        if {![regexp {^([-+]?)0*([0-9]+)$} $t -> sign digits]} { ::vmdkit::fail {NUM VALUE} $call "\"$v\" is not a whole number" }
        if {$sign eq "-" && $digits ne "0"} { set d "-$digits" } else { set d $digits }
    }
    if {$d < $min || $d > $max} { ::vmdkit::fail {NUM VALUE} $call "$d is outside $min to $max" }
    return $d
}

# A number for showing: 8 significant digits (-digits n); a whole number
# whole; anything else unchanged.
proc ::vmdkit::num::fmt {v args} {
    set digits 8
    if {[llength $args]} {
        set digits [dict get [::vmdkit::opts NUM "vmdkit num fmt" {-digits 8} $args] -digits]
        if {![string is integer -strict $digits] || $digits < 1 || $digits > 17} {
            ::vmdkit::fail {NUM USAGE} "vmdkit num fmt" "-digits is 1 to 17, not \"$digits\""
        }
    }
    switch -- [_pure $v] {
        int {
            # (a new value: the text the caller makes of it is not kept with v)
            return [expr {$v * 1}]
        }
        double {
            if {$v != $v || abs($v) == Inf} { return $v }
            return [format %.${digits}g $v]
        }
    }
    if {[string is entier -strict $v] && ![string match {*[xXbBoO_]*} $v]} { return [_sign [dec $v]] }
    if {[isnum $v]} { return [format %.${digits}g [dec $v]] }
    return $v
}

# A number in full, for storing: a whole number with all its digits,
# else the shortest text that reads back the same double. A VALUE error
# when v is not a decimal, finite number.
proc ::vmdkit::num::full {v} {
    switch -- [_pure $v] {
        int { return [expr {$v * 1}] }
        double {
            if {$v != $v || abs($v) == Inf} { ::vmdkit::fail {NUM VALUE} "vmdkit num full" "$v is not a finite number" }
            # (a new value: the text the caller makes of it is not kept with v)
            return [expr {$v * 1.0}]
        }
    }
    if {![isnum $v]} { ::vmdkit::fail {NUM VALUE} "vmdkit num full" "\"$v\" is not a finite number" }
    set d [dec $v]
    if {[string is entier -strict $d]} { return [_sign $d] }
    return [expr {double($d)}]
}

# What a value with no text form is: double, int (of any size), or ""
# (it has a text form, or is not a number). Asking costs no text. (Not
# "no string representation" alone: text held as a Unicode string, which
# regexp -inline, string range and others make, has none either, T-REP1.)
proc ::vmdkit::num::_pure {v} {
    set r [::tcl::unsupported::representation $v]
    if {![string match "*no string rep*" $r]} { return "" }
    if {[string match "value is a double *" $r]} { return double }
    if {[string match "value is a int *" $r] || [string match "value is a wideInt *" $r] || [string match "value is a bignum *" $r]} { return int }
    return ""
}

# A whole number's text without a sign "+" (and "-0" as 0).
proc ::vmdkit::num::_sign {d} {
    if {[string index $d 0] eq "+"} { set d [string range $d 1 end] }
    if {$d eq "-0"} { return 0 }
    return $d
}

# Are a and b alike: |a − b| ≤ atol + rtol·|b|, as numpy's isclose? Two
# values that are not numbers are alike when their text is the same (two
# empty cells, two nan); a number is never like a value that is not one.
proc ::vmdkit::num::isclose {a b args} {
    set rtol 1e-5; set atol 1e-8
    if {[llength $args]} {
        set o [::vmdkit::opts NUM "vmdkit num isclose" {-rtol 1e-5 -atol 1e-8} $args]
        foreach k {-rtol -atol} {
            set t [dict get $o $k]
            if {![isnum $t] || [dec $t] < 0} { ::vmdkit::fail {NUM USAGE} "vmdkit num isclose" "$k is a number of 0 or more, not \"$t\"" }
        }
        set rtol [dec [dict get $o -rtol]]; set atol [dec [dict get $o -atol]]
    }
    set an [isnum $a]; set bn [isnum $b]
    if {!$an || !$bn} {
        if {$an || $bn} { return 0 }
        return [expr {$a eq $b}]
    }
    set a [dec $a]; set b [dec $b]
    expr {abs($a - $b) <= $atol + $rtol * abs($b)}
}

package provide vmdkit::num 1.9.0
