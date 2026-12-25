# virusassembler::gui — the game's window: which level and how, the buttons, what was
# won, and a page about the shell. It plays through virusassembler's commands and hears
# virusassembler::play. Never update (T-TK4).
#
# The keys are the 3D window's (virusassembler::hotkeys) and the space bar. A held arrow
# or turn goes on; the others act once, however the system repeats a held key (Aqua
# presses again; X11 releases and presses again at once). Without a game they are the
# window's own, so that it can be used from the keyboard.

package require Tcl 8.6-
package require Tk
package require vmdkit
foreach ::virusassembler::_p {theme fonts tip window} { package require vmdkit::$::virusassembler::_p 1.0 }
unset ::virusassembler::_p
package require virusassembler::play 0.1

namespace eval ::virusassembler::gui {
    variable w .virusassembler
    # widgets: level mode play calm undo hint again stop page keys; values under v,<name>
    variable S
    array set S {}
    variable MODES {calm Calm clock "Against the clock"}
    variable Chosen {1 Calm}   ;# the level's number and the mode, kept when it closes
    variable Token ""
    variable Down [dict create] ;# the keys held: keysym → until when, ms
    variable UNHEARD 700        ;# ms: a key of the 3D window counts as held so long
    variable Up [dict create]   ;# keysym → ms it was let go
    variable REPEAT 30          ;# ms: let go and pressed again within this, it was held
    variable GAMES {In life there are no outlines to fill. A shell grows as its pieces meet, and many beginnings come to nothing. Of these five shells only HK97 is known to be built from ready-made rings; the others grow from smaller pieces, mostly pairs of chains.

A bond here is a neighbour, counted and not measured. That a compact edge holds and a ragged one comes apart is true; the number 1.5 is the game's.}
}

proc ::virusassembler::gui::show {} {
    variable w
    if {![winfo exists $w]} { Make }
    wm deiconify $w
    raise $w
    return $w
}

# The keyboard to this window, when it is open, for a key pressed in VMD's 3D window:
# if it is held, the rest of it comes here, and is no new press.
proc ::virusassembler::gui::take_keyboard {keysym} {
    variable w
    variable Down
    variable UNHEARD
    if {![winfo exists $w]} { return }
    focus -force $w
    dict set Down $keysym [expr {[clock milliseconds] + $UNHEARD}]
}

proc ::virusassembler::gui::Make {} {
    variable w
    variable S
    variable MODES
    variable Chosen
    variable Token
    variable Down
    variable Up
    array unset S
    set Down [dict create]; set Up [dict create]
    vmdkit theme init Va
    vmdkit window make $w -title "Virus Assembler" -prefix Va -layout {main status} -minmain {560 420} -ondestroy ::virusassembler::gui::Destroyed
    set main [vmdkit window part $w main]
    set levels [virusassembler levels]

    set f [ttk::labelframe $main.game -text Game -padding 6]
    ttk::label $f.llevel -text Level
    set S(level) [ttk::combobox $f.level -state readonly -width 30 -values [lmap l $levels {string cat "[dict get $l number] " [dict get $l name]}] \
        -textvariable ::virusassembler::gui::S(v,level)]
    $S(level) current [expr {[lindex $Chosen 0] - 1}]
    bind $S(level) <<ComboboxSelected>> ::virusassembler::gui::Page
    set S(mode) [ttk::combobox $f.mode -state readonly -width 16 -values [dict values $MODES] -textvariable ::virusassembler::gui::S(v,mode)]
    set S(v,mode) [lindex $Chosen 1]
    vmdkit tip add $S(mode) "Against the clock, protein keeps arriving; more than 20 loose capsomers clump. Calm, nothing hurries, and undo and hints are there."
    set S(play) [ttk::button $f.play -text "Play ▶" -command ::virusassembler::gui::Play]
    set S(calm) [ttk::button $f.calm -text Calm -command {::virusassembler::gui::Do calm}]
    vmdkit tip add $S(calm) "From the clock to calm, for good: the shell stays as it is"
    set S(undo) [ttk::button $f.undo -text Undo -command {::virusassembler::gui::Do undo}]
    set S(hint) [ttk::button $f.hint -text Hint -command {::virusassembler::gui::Do hint}]
    vmdkit tip add $S(hint) "Shows a good place, for the price of a piece"
    set S(again) [ttk::button $f.again -text "Start again" -command {::virusassembler::gui::Do restart}]
    vmdkit tip add $S(again) "The same deal from the beginning"
    set S(stop) [ttk::button $f.stop -text Stop -command {::virusassembler::gui::Do stop}]
    grid $f.llevel $f.level - - $f.mode - -sticky w -padx 3 -pady 2
    grid $f.play $f.calm $f.undo $f.hint $f.again $f.stop -sticky ew -padx 3 -pady 2
    grid columnconfigure $f {0 1 2 3 4 5} -weight 1

    set b [ttk::labelframe $main.board -text Won -padding 6]
    set c 0
    foreach t {Shell Capsomers "Against the clock" Calm} { ttk::label $b.h$c -text $t -font VaUIBold; grid $b.h$c -row 0 -column $c -sticky w -padx 6; incr c }
    foreach l $levels {
        set n [dict get $l number]
        ttk::label $b.n$n -text [dict get $l name]
        ttk::label $b.c$n -text [dict get $l capsomers]
        foreach mode {clock calm} { set S(v,$mode,$n) –; ttk::label $b.$mode$n -textvariable ::virusassembler::gui::S(v,$mode,$n) -width 18 }
        grid $b.n$n $b.c$n $b.clock$n $b.calm$n -sticky w -padx 6 -pady 1
    }
    grid columnconfigure $b 0 -weight 1

    set p [ttk::labelframe $main.about -text "About the shell" -padding 6]
    set S(page) [text $p.t -width 70 -height 13 -wrap word -relief flat -borderwidth 0 -font VaUI -takefocus 0 -yscrollcommand [list $p.y set]]
    ttk::scrollbar $p.y -orient vertical -command [list $p.t yview]
    $S(page) tag configure head -font VaUIBold -spacing1 6
    grid $p.t $p.y -sticky nsew
    grid columnconfigure $p 0 -weight 1
    grid rowconfigure $p 0 -weight 1

    set S(keys) [ttk::label $main.keys -text "← → ↑ ↓ or A D W S the place · Q E turn · Space or F dock · T calm · Z undo · H hint\nP pause · R start again · Esc stop\nHere, and during a game in the 3D window, where F docks, not Space"]
    grid $main.game -row 0 -column 0 -sticky ew -padx 6 -pady {6 3}
    grid $main.board -row 1 -column 0 -sticky ew -padx 6 -pady 3
    grid $main.about -row 2 -column 0 -sticky nsew -padx 6 -pady 3
    grid $main.keys -row 3 -column 0 -sticky w -padx 8 -pady {3 6}
    grid columnconfigure $main 0 -weight 1
    grid rowconfigure $main 2 -weight 1

    bind VirusAssemblerKeys <KeyPress> {::virusassembler::gui::KeyDown %K}
    bind VirusAssemblerKeys <KeyRelease> {::virusassembler::gui::KeyUp %K}
    # (with Control or Command it is another key: ⌘H is no hint)
    set others Control
    if {[tk windowingsystem] eq "aqua"} { lappend others Command Option } else { lappend others Alt }
    foreach m $others { bind VirusAssemblerKeys <$m-KeyPress> {# not the game's} }
    foreach x [Descendants $w] { bindtags $x [linsert [bindtags $x] 0 VirusAssemblerKeys] }
    # (a key let go elsewhere is not heard: nothing is held when the keyboard goes)
    bind $w <FocusOut> {if {"%W" eq $::virusassembler::gui::w && "%d" ne "NotifyInferior"} { set ::virusassembler::gui::Down [dict create] }}
    set Token [::virusassembler::play::on ::virusassembler::gui::Heard]
    vmdkit window fit $w
    Page
    Board
    Heard state
}

proc ::virusassembler::gui::Descendants {top} {
    set out [list $top]
    foreach child [winfo children $top] { lappend out {*}[Descendants $child] }
    return $out
}

# Closed: the game over, VMD as it was, what was chosen kept.
proc ::virusassembler::gui::Destroyed {top} {
    variable S
    variable Token
    variable Chosen
    if {[info exists S(v,level)]} { set Chosen [list [Number] $S(v,mode)] }
    if {$Token ne ""} { ::virusassembler::play::off $Token; set Token "" }
    catch {virusassembler stop}
    array unset S
}

proc ::virusassembler::gui::Number {} { variable S; lindex [split $S(v,level)] 0 }

proc ::virusassembler::gui::Status {text} { variable w; if {[winfo exists $w]} { vmdkit window status $w $text } }

# A command of the game's; what it refuses is said on the status line.
proc ::virusassembler::gui::Do {args} {
    if {[catch {virusassembler {*}$args} err]} { Status $err; return 0 }
    return 1
}

proc ::virusassembler::gui::Play {} {
    variable S
    variable MODES
    variable w
    switch -- [dict get [virusassembler status] state] {
        playing { Do pause; return }
        paused { Do resume; return }
    }
    set mode calm
    dict for {k v} $MODES { if {$v eq $S(v,mode)} { set mode $k } }
    Status "Opening [string range $S(v,level) 2 end]…"
    # (seen before the work begins)
    update idletasks
    if {[Do play [Number] -mode $mode]} { focus $w }
}

# --- what is going on -------------------------------------------------------------------------------------

proc ::virusassembler::gui::Heard {event} {
    variable w
    variable S
    variable MODES
    if {![winfo exists $w] || ![info exists S(play)]} { return }
    if {$event eq "records"} { Board; return }
    set st [virusassembler status]
    set state [dict get $st state]; set mode [dict get $st mode]
    set undo 0
    if {$mode eq "calm"} { set undo [expr {[llength [dict get $::virusassembler::play::G undo]] > 0}] }
    foreach {b on} [list play 1 calm [expr {$state eq "playing" && $mode eq "clock"}] undo [expr {$state eq "playing" && $undo}] \
        hint [expr {$state eq "playing" && $mode eq "calm"}] again [expr {$state ne ""}] stop [expr {$state ne ""}]] {
        if {$on} { $S($b) state !disabled } else { $S($b) state disabled }
    }
    if {$state eq "playing"} { $S(play) configure -text "Pause ❚❚" } else { $S(play) configure -text "Play ▶" }
    if {$event ne "state"} { return }
    if {$state ne ""} {
        # (a game begun from the console: the menus say what is played)
        foreach v [$S(level) cget -values] { if {[string range $v 2 end] eq [dict get $st level] && $v ne $S(v,level)} { set S(v,level) $v; Page } }
        set S(v,mode) [dict get $MODES $mode]
    }
    switch -- $state {
        playing { Status "[dict get $st level], [string tolower [dict get $MODES $mode]]." }
        paused { Status "Paused." }
        closed {
            Board
            Status "Closed in [::virusassembler::hud::score_words $mode [dict get $st score]]: a [dict get $st medal] medal."
        }
        lost { Status "Lost: more than $::virusassembler::game::CLUMP loose capsomers clumped. With T the clock can be left in time." }
        default { Status "Choose a shell and Play." }
    }
}

proc ::virusassembler::gui::Board {} {
    variable S
    foreach l [virusassembler levels] {
        foreach mode {clock calm} {
            set r [dict get $l $mode]
            set said –
            if {[dict get $r best] ne ""} { set said "[::virusassembler::hud::score_words $mode [dict get $r best]] [dict get $r medal]" }
            set S(v,$mode,[dict get $l number]) $said
        }
    }
}

proc ::virusassembler::gui::Page {} {
    variable S
    variable GAMES
    set l [::virusassembler::Level [::virusassembler::Find [Number]]]
    set t $S(page)
    $t configure -state normal
    $t delete 1.0 end
    $t insert end [dict get $l name] head "\n[dict get $l about]\n"
    $t insert end "PDB entry [dict get $l entry]: [dict get $l paper].\n"
    if {[dict exists $l then]} { $t insert end "It grows into [dict get $l then entry]: [dict get $l then paper].\n" }
    $t insert end "What is the game's, not nature's" head "\n$GAMES"
    $t configure -state disabled
}

# --- the keys -------------------------------------------------------------------------------------------------

proc ::virusassembler::gui::KeyDown {keysym} {
    variable Down
    variable Up
    variable REPEAT
    set what [lindex [::virusassembler::hotkeys::action $keysym] 0]
    if {$what eq "" || [dict get [virusassembler status] state] eq ""} { return }
    set press $keysym
    # (a letter as it is held: let go with Shift down, f comes back as F)
    if {[string length $keysym] == 1} { set keysym [string tolower $keysym] }
    set now [clock milliseconds]
    set held [expr {([dict exists $Down $keysym] && $now < [dict get $Down $keysym]) || ([dict exists $Up $keysym] && $now - [dict get $Up $keysym] < $REPEAT)}]
    dict set Down $keysym Inf
    dict unset Up $keysym
    if {!$held || $what in {move turn}} { ::virusassembler::play::press $press }
    return -code break
}

proc ::virusassembler::gui::KeyUp {keysym} {
    variable Down
    variable Up
    if {[string length $keysym] == 1} { set keysym [string tolower $keysym] }
    if {[dict exists $Down $keysym]} {
        dict unset Down $keysym
        dict set Up $keysym [clock milliseconds]
    }
}

package provide virusassembler::gui 0.1.0
