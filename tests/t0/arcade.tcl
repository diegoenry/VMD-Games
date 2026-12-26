# T0 · The shared parts of the games (shared/arcade): one body of code, placed in a game's
# own namespace, where its state is. Two games never see each other's.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin arcade
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-arcade-[pid]-[clock clicks]"]
package require vmdgames::arcade

testkit same "the parts" [::vmdgames::arcade::parts] {bits canvas clock keyboard loop pad records screen sound stage track view window}
testkit err "a part that is none" { ::vmdgames::arcade::use nothing ::one::x {} } "*no part \"nothing\"*"
testkit err "a setting left out is named" { ::vmdgames::arcade::use records ::one::records {TITLE One} } "*records needs FOLDER*"
testkit err "a setting it does not have is named" { ::vmdgames::arcade::use view ::one::camera {SIZE 3} } "*view has no setting SIZE*"

set fields {score int medal {none bronze gold} way {left right}}
foreach g {one two} {
    ::vmdgames::arcade::use records ::${g}::records [list TITLE $g FOLDER Arcade_$g FIELDS $fields]
    # (only ever a folder of the tests')
    set folder [file dirname [::${g}::records::path]]
    if {![string match [file join $::plugintest::out *] $folder]} { error "not in tests/out: $folder" }
}
testkit check "each game has its own file" {[::one::records::path] ne [::two::records::path]}
testkit same "a record kept" [::one::records::add 0 {score 10 medal bronze way left}] 1
testkit same "the other game knows nothing of it" [list [::one::records::best 0] [::two::records::best 0]] {{score 10 medal bronze way left} {}}
::vmdgames::arcade::use records ::one::records [list TITLE one FOLDER Arcade_one FIELDS $fields]
testkit same "placed again, it keeps its state" [::one::records::best 0] {score 10 medal bronze way left}
::one::records::forget_cache
testkit same "read again from the file" [::one::records::best 0] {score 10 medal bronze way left}
testkit same "a better medal wins over points" [list [::one::records::add 0 {score 5 medal gold way right}] [::one::records::add 0 {score 9 medal bronze way left}]] {1 0}
# a file with a word that is none is set aside
set ch [open [::one::records::path] w]; puts $ch {{"best":{"0":{"score":5,"medal":"gold","way":"up"}},"choices":{}}}; close $ch
::one::records::forget_cache
testkit same "a word that is none: no record" [::one::records::best 0] {}
testkit same "and the file is set aside" [llength [glob -nocomplain [::one::records::path].bad-*]] 1

::vmdgames::arcade::use view ::one::camera {}
set pose [::one::camera::Look {0 0 5} {0 0 0} {0 1 0}]
testkit same "a view along -z" [list [dict get $pose right] [dict get $pose up] [dict get $pose back]] {{1.0 0.0 0.0} {0.0 1.0 0.0} {0.0 0.0 1.0}}
testkit done -min 12
