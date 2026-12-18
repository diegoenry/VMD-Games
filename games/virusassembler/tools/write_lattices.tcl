# The lattices the design's prototype reads, written from the game's levels:
#   tclsh8.6 tools/write_lattices.tcl docs/superpowers/specs/2026-12-16-capsid/lattices
# (the repository's folder: tools, the game, games, the repository)
lappend ::auto_path [file normalize [file join [file dirname [file normalize [info script]]] .. .. ..]]
package require virusassembler::level
set folder [lindex $argv 0]
file mkdir $folder
foreach f [::virusassembler::level::shipped] {
    set l [::virusassembler::level::load_level $f]
    set ch [open [file join $folder [dict get $l entry].txt] w]
    set i 0
    foreach c [dict get $l centre] nb [dict get $l nb] { puts $ch "cap [incr i] $c nb [lmap j $nb {expr {$j + 1}}]" }
    close $ch
}
