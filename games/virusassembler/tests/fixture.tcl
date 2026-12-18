# The prototype's games recorded by tools/record_prototype.py, and the levels by entry.
namespace eval ::vatest { variable ENTRIES {3DKT 1CWP 1QGT 3E8K 3J3Y} }
proc ::vatest::recorded {entry} {
    set ch [open [file join $::plugintest::root tests fixtures $entry.json]]
    try { return [vmdkit json parse [read $ch]] } finally { close $ch }
}
proc ::vatest::level {entry} {
    variable ENTRIES
    ::virusassembler::level::load_level [lindex [::virusassembler::level::shipped] [lsearch -exact $ENTRIES $entry]]
}
# {free shell} of a level as a game begins
proc ::vatest::sets {l} {
    set free [dict create]; set shell [dict create]
    foreach c [dict get $l open] { dict set free $c 1 }
    foreach c [dict get $l body] { dict set shell $c 1 }
    list $free $shell
}
