# virusassembler — Build a virus shell from its own pieces, against the clock or calmly.
# Built on VMDKit (the repository's vendor/vmdkit); docs/commands.md describes the commands.

package require Tcl 8.6-
package require vmdkit
# The releases of VMDKit VirusAssembler takes (docs/decisions/0001): another
# plugin may have loaded another copy first, and need says so.
vmdkit need VirusAssembler 1.9

package require vmdkit::vmd
package require virusassembler::level 0.1
package require virusassembler::game 0.1
package require virusassembler::records 0.1
package require virusassembler::play 0.1

namespace eval ::virusassembler {
    variable version 0.1.0
    variable SUBCOMMANDS {levels play calm pause resume restart stop move site turn dock undo hint status records gui clear version}
    # the level files read, by path: {stamp level}, read again when the file is another
    variable Read [dict create]
    namespace ensemble create -command ::virusassembler \
        -map [dict create {*}[concat {*}[lmap c $SUBCOMMANDS {list $c ::virusassembler::cmd_$c}]]]
}

proc ::virusassembler::Usage {text} { return -code error -errorcode {VIRUSASSEMBLER USAGE} "wrong # args: should be \"virusassembler $text\"" }
proc ::virusassembler::NoArgs {name args} { if {[llength $args]} { Usage $name } }

# A level's file read, once as long as it stays as it is.
proc ::virusassembler::Level {file} {
    variable Read
    set stamp ""
    catch {set stamp [vmdkit files stamp $file]}
    if {![dict exists $Read $file] || [lindex [dict get $Read $file] 0] ne $stamp} {
        dict set Read $file [list $stamp [::virusassembler::level::load_level $file]]
    }
    lindex [dict get $Read $file] 1
}

# The file a level is called by: its number, its entry, its name or how that begins, or
# a file.
proc ::virusassembler::Find {name} {
    set files [::virusassembler::level::shipped]
    if {[string is integer -strict $name] && $name >= 1 && $name <= [llength $files]} { return [lindex $files [expr {$name - 1}]] }
    if {[file isfile $name]} { return [file normalize $name] }
    if {$name ne ""} {
        foreach f $files { if {[string equal -nocase $name [dict get [Level $f] entry]]} { return $f } }
        foreach f $files { if {[string equal -nocase -length [string length $name] $name [dict get [Level $f] name]]} { return $f } }
    }
    return -code error -errorcode {VIRUSASSEMBLER VALUE} "there is no level \"$name\": 1 to [llength $files], [join [lmap f $files {dict get [Level $f] entry}] {, }], or a level file"
}

proc ::virusassembler::cmd_version {args} { variable version; NoArgs version {*}$args; return $version }

# The levels that come with the game, and what was won on them.
proc ::virusassembler::cmd_levels {args} {
    NoArgs levels {*}$args
    set n 0
    lmap f [::virusassembler::level::shipped] {
        set l [Level $f]
        dict merge [dict create number [incr n] name [dict get $l name] T [dict get $l T] entry [dict get $l entry] \
            capsomers [llength [dict get $l open]] par [dict get $l par]] [::virusassembler::records::fetch [dict get $l sha]]
    }
}

proc ::virusassembler::cmd_play {args} {
    set usage "play ?level? ?-mode clock|calm?"
    set name 1; set mode calm
    if {[llength $args] % 2} { set args [lassign $args name] }
    foreach {k v} $args {
        if {$k ne "-mode"} { Usage $usage }
        if {$v ni {clock calm}} { return -code error -errorcode {VIRUSASSEMBLER VALUE} "virusassembler play -mode \"$v\": one of clock, calm" }
        set mode $v
    }
    ::virusassembler::play::begin [Level [Find $name]] $mode
}

proc ::virusassembler::cmd_stop {args} { NoArgs stop {*}$args; ::virusassembler::play::stop }
proc ::virusassembler::cmd_clear {args} { NoArgs clear {*}$args; ::virusassembler::play::stop }
proc ::virusassembler::cmd_pause {args} { NoArgs pause {*}$args; ::virusassembler::play::halt }
proc ::virusassembler::cmd_resume {args} { NoArgs resume {*}$args; ::virusassembler::play::go_on }
proc ::virusassembler::cmd_restart {args} { NoArgs restart {*}$args; ::virusassembler::play::again }
foreach ::virusassembler::_c {calm dock undo hint} {
    proc ::virusassembler::cmd_$::virusassembler::_c {args} [string map [list @ $::virusassembler::_c] { NoArgs @ {*}$args; ::virusassembler::play::act @ }]
}
unset ::virusassembler::_c
proc ::virusassembler::cmd_move {args} {
    if {[llength $args] != 1} { Usage "move left|right|up|down" }
    ::virusassembler::play::act move [lindex $args 0]
}
proc ::virusassembler::cmd_site {args} {
    if {[llength $args] != 1} { Usage "site n" }
    ::virusassembler::play::act site [lindex $args 0]
}
proc ::virusassembler::cmd_turn {args} {
    if {[llength $args] > 1} { Usage "turn ?steps?" }
    ::virusassembler::play::act turn [lindex [concat $args 1] 0]
}
proc ::virusassembler::cmd_status {args} { NoArgs status {*}$args; ::virusassembler::play::status }

# What was won on each level; clear forgets it.
proc ::virusassembler::cmd_records {args} {
    if {[llength $args] > 1} { Usage "records ?clear?" }
    set what [lindex $args 0]
    if {$what eq "clear"} {
        ::virusassembler::records::forget_all
        ::virusassembler::play::forgot
        return ""
    }
    if {$what ne ""} { return -code error -errorcode {VIRUSASSEMBLER VALUE} "virusassembler records \"$what\": clear, or nothing" }
    set out {}
    foreach f [::virusassembler::level::shipped] { set l [Level $f]; lappend out [dict create name [dict get $l name] {*}[::virusassembler::records::fetch [dict get $l sha]]] }
    return $out
}

proc ::virusassembler::cmd_gui {args} {
    NoArgs gui {*}$args
    package require virusassembler::gui 0.1
    ::virusassembler::gui::show
}

# A key pressed in VMD's 3D window during a game. The game's window, when it is open,
# has the keyboard from then on, so that the space bar docks too.
proc ::virusassembler::from_display {keysym} {
    if {[info commands ::virusassembler::gui::take_keyboard] ne ""} { ::virusassembler::gui::take_keyboard $keysym }
    ::virusassembler::play::press_display $keysym
}

package provide virusassembler 0.1.0

# In VMD: Extensions › Visualization › Virus Assembler. (After the package is provided:
# VMD requires it again when it makes the entry.)
if {[info commands ::vmd_install_extension] ne "" && [info commands ::tk] ne ""} {
    catch {::vmd_install_extension virusassembler ::virusassembler::cmd_gui "Visualization/Virus Assembler"}
}
