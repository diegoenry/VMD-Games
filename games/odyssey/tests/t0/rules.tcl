# T0 · Odyssey's rules: every command has its section in docs/commands.md, and every
# section a command; its version is said alike everywhere. (The copy of VMDKit and the
# lint are the repository's: tests/t0/rules.tcl.)

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require vmdkit::lint
package require odyssey
testkit begin rules
set root $::plugintest::root
set page [file join $root docs commands.md]
testkit same "every command has its section in docs/commands.md, and every section a command" [vmdkit lint pages ::odyssey $page odyssey] {}
set index [vmdkit files read_text [file join $root pkgIndex.tcl]]
set changelog [vmdkit files read_text [file join $root CHANGELOG.md]]
set indexed ""
regexp {package ifneeded odyssey (\S+) } $index -> indexed
set v [package provide odyssey]
testkit same "its version is the same in odyssey.tcl, pkgIndex.tcl and the changelog" [list [odyssey version] $indexed [expr {[string first "\n## $v " $changelog] >= 0}]] [list $v $v 1]
testkit done -min 2
