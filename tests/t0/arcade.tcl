# T0 · The shared parts of the games (shared/arcade): one body of code, placed in a game's
# own namespace, where its state is. Two games never see each other's.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin arcade
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-arcade-[pid]-[clock clicks]"]
package require vmdgames::arcade

testkit same "the parts" [::vmdgames::arcade::parts] {bits canvas clock command fx keyboard loop pad panel records screen sound stage track view window}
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
# --- what is asked for each picture: kept, and the same as reckoned anew
::vmdgames::arcade::use stage ::one::stage {NIGHT night GLOW OneGlow SURFACE OneSurface PALETTE {15 night {0 0 0} 17 red {1 0 0} 18 red {0 1 0}}}
testkit same "a colour by its name; of a name twice, the first; three that VMD has" [lmap n {night red black white silver} { ::one::stage::hue $n }] {15 17 16 8 6}
testkit err "a colour that is none" { ::one::stage::hue green } "*green*"
::vmdgames::arcade::use stage ::one::stage {NIGHT night GLOW OneGlow SURFACE OneSurface PALETTE {15 night {0 0 0} 21 green {0 1 0}}}
testkit same "placed again with another palette, the colours are the new ones" [list [::one::stage::hue green] [catch { ::one::stage::hue red }]] {21 1}

# (graphics, for this namespace only: what would be drawn)
::vmdgames::arcade::use screen ::one::hud {TITLE One}
namespace eval ::one::hud { proc graphics {args} { lappend ::drawn $args } }
set ::drawn {}
::one::hud::Disc 7 0.3 0.4 0.05 2
set first $::drawn
set ::drawn {}
::one::hud::Disc 7 0.3 0.4 0.05 2
testkit same "a disc is 16 triangles, the same when it is drawn again" \
    [list [llength $first] [expr {$first eq $::drawn}] [lsort -unique [lmap c $first { lrange $c 0 1 }]]] {16 1 {{7 triangle}}}
set worst 0.0
set i 0
foreach c $first {
    incr i
    set a [expr {$i * acos(-1) / 8}]
    foreach got [concat [lindex $c 2] [lindex $c 3]] want [concat [::one::hud::At 0.3 0.4 2] [::one::hud::At [expr {0.3 + 0.05 * cos($a)}] [expr {0.4 + 0.05 * sin($a)}] 2]] {
        set worst [expr {max($worst, abs($got - $want))}]
    }
}
testkit check "its corners are where they are reckoned, to 7 decimals ($worst)" {$worst <= 5e-8}
for {set i 0} {$i < 700} {incr i} { ::one::hud::Disc 7 [expr {0.001 * $i}] 0.4 0.05 2 }
testkit check "discs that move are not kept for ever ([array size ::one::hud::Round])" {[array size ::one::hud::Round] <= 300}
set wide [::one::hud::width "Score 12" 1]
for {set i 0} {$i < 700} {incr i} { ::one::hud::width "n $i" 1 }
testkit same "a text's width: the same after many others, twice as wide at size 2, not kept for ever" \
    [list [::one::hud::width "Score 12" 1] [expr {abs([::one::hud::width "Score 12" 2] - 2 * $wide) < 1e-12}] [expr {[array size ::one::hud::Wide] <= 500}]] [list $wide 1 1]

::vmdgames::arcade::use bits ::one::effects {TITLE One}
namespace eval ::one::effects {
    proc graphics {args} { lappend ::drawn $args }
    proc mols {} { list 1 2 }
}
::one::effects::reset
foreach hue {night night green night} glow {0 0 0 1} { ::one::effects::Bit {0 0 0} {1 0 0} 1.0 0.1 $hue $glow }
set ::drawn {}
::one::effects::paint $pose
testkit same "sparks: a colour is said when it is another, in each molecule" \
    [lmap c $::drawn { if {[lindex $c 1] ni {color sphere}} continue; lrange $c 0 1 }] {{1 color} {1 sphere} {1 sphere} {1 color} {1 sphere} {2 color} {2 sphere}}
# --- what the parts need of the computer, with nothing of VMDKit
set said {}
set was [::vmdgames::arcade::say_to [list apply {{level text} { lappend ::said [list $level $text] }}]]
::vmdgames::arcade::say warning "one thing"
testkit same "a line said is heard by who listens; the console was heard before" [list $said $was] {{{warning {one thing}}} {}}
::vmdgames::arcade::say_to [list error "a listener that fails"]
testkit same "a listener that fails does not stop the game" [catch { ::vmdgames::arcade::say info "said all the same" }] 0
::vmdgames::arcade::say_to ""
testkit same "the folder of the records is the one VMDKIT_HOME names" [::vmdgames::arcade::home] [file normalize $::env(VMDKIT_HOME)]
set kept $::env(VMDKIT_HOME)
unset ::env(VMDKIT_HOME)
testkit same "else .vmdkit at home" [file tail [::vmdgames::arcade::home]] .vmdkit
set ::env(VMDKIT_HOME) $kept
set f [file join $::plugintest::out "arcade-[pid].txt"]
::vmdgames::arcade::write_text $f "naïve → ok\n"
::vmdgames::arcade::write_text $f "naïve → again\n"
testkit same "a text written twice and read: the last, as UTF-8, and nothing left beside it" \
    [list [::vmdgames::arcade::read_text $f] [glob -nocomplain -directory [file dirname $f] ".arcade-[pid].txt*"]] [list "naïve → again\n" {}]
testkit err "a file that cannot be written says so" { ::vmdgames::arcade::write_text [file join $f nowhere x.txt] x } "*"
file delete $f

# the records' JSON
namespace eval ::one::records {
    set ::round [Read [Object [list a [Quoted "q\"u\\o\nte"] b 12 c [Object {}]]]]
    set ::bad [lmap t [list {{"a":[1]}} {{"a":true}} {{"a":"\u00e9"}} {{"a":1} x} {{"a" 1}} {"abc}] { catch { Read $t } }]
    set ::spaced [Read "{ \"best\" : { \"0\" : { \"score\" : 5 } } ,\n \"choices\" : { } }"]
}
testkit same "written and read again: a quote, a backslash, a new line, a number, an empty object" $::round [list a "q\"u\\o\nte" b 12 c {}]
testkit same "spaces and new lines are read through" $::spaced {best {0 {score 5}} choices {}}
testkit same "what is none of ours is refused: a list, true, \\u, more after the end, no colon, no end" $::bad {1 1 1 1 1 1}
# A game's command (part command): what every game has, and what is said when it is asked wrongly
namespace eval ::two { variable version 1.2.3 }
namespace eval ::two::drive {
    variable Open 0
    variable Sound 1
    variable Calm 0
    proc status {} { variable Open; dict create state [expr {$Open ? "playing" : "closed"}] }
    proc stop {} { variable Open 0 }
    proc sound {{on ""}} { variable Sound; if {$on ne ""} { set Sound $on }; return $Sound }
    proc calm {{on ""}} { variable Calm; if {$on ne ""} { set Calm $on }; return $Calm }
    proc gamepad {{on ""}} { return waiting }
}
::vmdgames::arcade::use command ::two {NAME twogame SUBCOMMANDS {version stop sound calm gamepad records play press} ACTIONS {left right} WORDS {action action play} KINDS 2 MENU {Two}}
proc ::two::cmd_play {args} { set n [Chosen level 2 1 $args]; set ::two::drive::Open 1; return $n }
proc ::two::cmd_press {args} { Named press $args }
twogame records clear
testkit same "the version, the choices as they are, no record yet" [list [twogame version] [twogame sound] [twogame calm] [twogame gamepad] [twogame records]] {1.2.3 on off waiting {}}
testkit same "a choice set is said back" [list [twogame sound off] [twogame sound] [twogame calm yes]] {off off on}
testkit err "a choice that is neither on nor off" { twogame sound loud } "twogame sound: on or off, not \"loud\""
testkit err "a word too many is usage" { twogame version now } "wrong # args: should be \"twogame version\""
catch { twogame press left } err opts
testkit same "a key with no game open: a state, and how to open one" [list $err [dict get $opts -errorcode]] {{twogame press: no game is open (twogame play)} {TWOGAME STATE}}
catch { twogame press up } err opts
testkit same "a key the game has not: its keys" [list $err [dict get $opts -errorcode]] {{twogame press: no action "up": left, right} {TWOGAME VALUE}}
testkit same "play: the last kind without a number, else the one asked, from 0" [list [twogame play] [twogame play 1]] {1 0}
testkit err "play: a kind there is not" { twogame play 3 } "twogame play: there is no level 3: 1 to 2"
testkit same "open, a key is taken; stopped, the game is closed" [list [twogame press left] [twogame stop] [dict get [::two::drive::status] state]] {left {} closed}
testkit err "records: clear only" { twogame records wipe } "twogame records: clear, not \"wipe\""
testkit err "a subcommand it has not" { twogame fly } "*unknown or ambiguous subcommand \"fly\"*"
::two::records::add 1 {score 7 medal none way left}
testkit same "the records, by kind from 1" [twogame records] {2 {score 7 medal none way left}}
twogame records clear

# What flies about on a canvas (part fx): by the view's clock, drawn by the view's Pic and Word
namespace eval ::two::view {
    variable T 0.0
    variable Drawn {}
    proc Pic {key layer x y name} { variable Drawn; lappend Drawn [list pic $x $y $name] }
    proc Word {key layer x y text size colour} { variable Drawn; lappend Drawn [list word $x $y $text] }
    proc Other {what key x y u f} { variable Drawn; lappend Drawn [list $what $x $y [format %.3f $u]] }
    proc seen {t} { variable T $t; variable Drawn {}; Effects 10 0; banners; return $Drawn }
}
::vmdgames::arcade::use fx ::two::view {FX {burst 0.5 rise 1.0 lift 40 fade 10 banner 300 below 20}}
namespace eval ::two::view {
    Burst 100 50 spark
    Rise 200 80 +5 #ffffff
    variable Fx
    lappend Fx [list dust 0.0 2.0 5 5]
}
testkit same "sparks, a rising word and the game's own, where they are now" [::two::view::seen 0.25] {{pic 110 50 spark3} {word 210 70.0 +5} {dust 15 5 0.125}}
testkit same "what is over is forgotten" [list [::two::view::seen 1.5] [llength $::two::view::Fx]] {{{dust 15 5 0.750}} 1}
::two::view::banner "Level 2" "go" 1.0
testkit same "words in the middle while they last" [list [llength [::two::view::seen 2.4]] [llength [::two::view::seen 2.6]]] {3 0}
set ::two::drive::Calm 0
::two::view::Kick 4
::two::view::Kick 2
::two::view::Calmer 0.1
testkit same "a shake is the strongest kick, and dies down" $::two::view::Shake 3.0
::two::view::Still
set ::two::drive::Calm 1
::two::view::Kick 4
testkit same "calm, nothing shakes" [list $::two::view::Shake [::two::view::Shift]] {0.0 {0.0 0.0}}
testkit done -min 46
