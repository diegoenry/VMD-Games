# virusassembler::play — a game in time: what moves on the screen, the clock, the
# keys; VMD's display and keys lent for it and given back however it ends.
#
# The state of the game (virusassembler::game) changes at once; the screen follows. What
# has to be seen one after the other waits in a queue (Moves): the piece slides home,
# what fell flies off, the closed shell turns. The eye goes its own way meanwhile.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require virusassembler::game 0.1
package require virusassembler::players 0.1
package require virusassembler::records 0.1
package require virusassembler::view 0.1
package require virusassembler::scene 0.1
package require virusassembler::hud 0.1
package require virusassembler::mature 0.1
package require virusassembler::look 0.1
package require virusassembler::hotkeys 0.1

namespace eval ::virusassembler::play {
    variable PERIOD 20         ;# ms between two steps
    variable Timer 1           ;# 0: stepped by hand (the tests)
    variable SLIDE 0.25        ;# s: a piece goes home,
    variable FLY 0.6           ;# what fell goes away,
    variable LOOK 0.3          ;# the eye goes to another site,
    variable CLOSE 4.0         ;# the closed shell turns once,
    variable GROW 3.5          ;# and one that can grows
    variable SHAKE 0.007       ;# radians either way, what trembles
    variable DRIFT 0.06        ;# radians a second, the loose protein

    variable G ""              ;# the game, "" when none is played
    variable State ""          ;# playing paused closed lost, or ""
    variable Site 0
    variable Spin 0
    variable Moves {}          ;# {what t …}: the first is going on
    variable Eye ""            ;# {t long turn0 turn1 pivot0 pivot1 scale0 scale1 shift0 shift1}:
                               ;# the eye on its way; turn1 "": whatever turns it meanwhile
    variable Want ""           ;# the turn the eye goes to or has come to
    variable Stale 0           ;# the piece in hand is to be drawn when the queue is empty
    variable Records ""
    variable Best ""           ;# the best score before this game, in its mode
    variable New {}            ;# what this game bettered
    variable Clock 0.0         ;# s since the game began, pauses and all
    variable Heard [dict create] ;# the 3D window's keys: when each came last, ms
    variable HELD 500          ;# ms: the same key again within this is a held one
    variable Last 0
    variable After ""
    variable Listeners [dict create]
    variable Token 0
    variable THEIRS {
        ::racetrack::drive::start ::racetrack::drive::reset
        ::foldpark::player::board ::foldpark::player::resume ::foldpark::player::restart ::foldpark::player::seek_to
        ::foldpark::guide::start
    }
    variable Watched {}
}

proc ::virusassembler::play::Refuse {text} { return -code error -errorcode {VIRUSASSEMBLER STATE} $text }
proc ::virusassembler::play::Need {{call ""}} {
    variable G
    if {$G eq ""} { Refuse "there is no game: virusassembler play" }
}

# --- listeners ----------------------------------------------------------------------------------------

# Hear what happens: command is called with game (something changed) or state.
proc ::virusassembler::play::on {command} {
    variable Listeners
    variable Token
    dict set Listeners [incr Token] $command
    return $Token
}
proc ::virusassembler::play::off {token} { variable Listeners; dict unset Listeners $token; return "" }
proc ::virusassembler::play::Say_to {event} {
    variable Listeners
    dict for {token command} $Listeners {
        if {[catch {uplevel #0 [concat $command [list $event]]} err]} { vmdkit log error "Virus Assembler: a listener failed: $err" }
    }
}
proc ::virusassembler::play::SetState {state} {
    variable State
    if {$State eq $state} { return }
    set State $state
    Say_to state
}

# --- beginning and ending -------------------------------------------------------------------------------

# Play a level (as level::load_level gives it), clock or calm.
proc ::virusassembler::play::begin {level mode {seed ""} {progress ""}} {
    variable G
    variable Site
    variable Spin
    variable Moves
    variable Eye
    variable Want
    variable Stale
    variable Records
    variable New
    variable Clock
    stop
    if {$seed eq ""} { set seed [::virusassembler::pieces::seed] }
    set game [::virusassembler::game::start $level $mode $seed]
    Others
    if {[catch {
        ::virusassembler::look::lend
        ::virusassembler::scene::open_level $level $progress
        ::virusassembler::hud::show $level
        if {[::virusassembler::hotkeys::able]} { ::virusassembler::hotkeys::take ::virusassembler::from_display }
        set G $game
        set Records [::virusassembler::records::fetch [dict get $level sha]]
        set Moves {}; set Eye ""; set Want ""; set Stale 0; set Clock 0.0; set New {}
        set Site [lindex [::virusassembler::game::stands $G] 0]; set Spin 0
        Fresh
        Look 1
        SetState playing
        Watch 1
        step 0.0
        variable Last
        set Last [clock milliseconds]
        Begin
    } err opts]} {
        catch {stop}
        return -options $opts $err
    }
    Say_to game
    return ""
}

# The other games of the house move VMD's camera too: theirs end first.
proc ::virusassembler::play::Others {} {
    if {[info commands ::racetrack] ne "" && ![catch {dict get [::racetrack status] state} st] && $st in {lights racing paused finished}} { catch {::racetrack stop} }
    if {[info commands ::foldpark] ne "" && ![catch {dict get [::foldpark status] state} st] && $st in {riding paused}} { catch {::foldpark overview} }
}

# And one of theirs begun in the middle of this one ends it first, while VMD is still
# as this game has it. Their own procedures are watched as long as it lasts, the ones
# everything goes through that takes the camera: commands, windows and tours.
proc ::virusassembler::play::Watch {on} {
    variable THEIRS
    variable Watched
    foreach p $THEIRS {
        if {$on == ($p in $Watched) || [info procs $p] eq ""} { continue }
        if {$on} {
            trace add execution $p enter ::virusassembler::play::Theirs
            lappend Watched $p
        } else {
            trace remove execution $p enter ::virusassembler::play::Theirs
        }
    }
    if {!$on} { set Watched {} }
}
proc ::virusassembler::play::Theirs {call op} { stop }

# A game closed, its last piece still on its way: it is won, whatever comes now.
proc ::virusassembler::play::Won {} {
    variable G
    variable State
    if {$G ne "" && $State eq "playing" && [dict get $G over] eq "closed"} { Settle }
}

# The game over, VMD as it was.
proc ::virusassembler::play::stop {} {
    if {[catch {Won} err]} { vmdkit log error "Virus Assembler: the last game: $err" }
    variable G
    variable Moves
    variable Eye
    End
    Watch 0
    set was $G
    set G ""; set Moves {}; set Eye ""
    ::virusassembler::mature::drop
    catch {::virusassembler::hud::hide}
    ::virusassembler::scene::shut
    ::virusassembler::look::give_back
    ::virusassembler::hotkeys::put_back
    SetState ""
    if {$was ne ""} { Say_to game }
    return ""
}

# The screen and the cursor for a game that has just changed as a whole.
proc ::virusassembler::play::Fresh {} {
    variable G
    variable Best
    variable Records
    variable Moves
    variable State
    set Moves {}
    set Best [dict get $Records [dict get $G mode] best]
    ::virusassembler::scene::sync $G
    Hand
}

proc ::virusassembler::play::halt {} {
    variable State
    variable G
    Need
    if {$State ne "playing"} { Refuse [lindex {"this game is over" "the game is paused already"} [expr {$State eq "paused"}]] }
    Settle
    # (that may have closed the shell)
    if {$State ne "playing"} { Draw; return "" }
    SetState paused
    # (the clock stands, so the shell is not to be studied meanwhile)
    if {[dict get $G mode] eq "clock"} { ::virusassembler::scene::hide_shell 1 }
    Draw
    return ""
}
proc ::virusassembler::play::go_on {} {
    variable State
    Need
    if {$State ne "paused"} { Refuse "the game is not paused" }
    ::virusassembler::scene::hide_shell 0
    SetState playing
    Draw
    return ""
}
proc ::virusassembler::play::again {} {
    variable G
    variable New
    variable Records
    variable Site
    Need
    Won
    ::virusassembler::scene::hide_shell 0
    set G [::virusassembler::game::again $G]
    set Records [::virusassembler::records::fetch [dict get $G level sha]]
    set New {}
    set Site [lindex [::virusassembler::game::stands $G] 0]
    SetState playing
    ::virusassembler::mature::away
    Fresh
    Look
    Draw
    Say_to game
    return ""
}

# --- doing ------------------------------------------------------------------------------------------------

# One action of the player: move left|right|up|down, site n, turn ±1, dock, calm, undo, hint.
proc ::virusassembler::play::act {what {arg ""}} {
    variable G
    variable State
    variable Site
    variable Spin
    variable Want
    Need
    if {$State eq "paused"} { Refuse "the game is paused" }
    switch -- $what {
        move - site - turn {
            if {$State ne "playing" || [dict get $G over] ne ""} { Refuse "this game is over: start again, or another" }
            set level [dict get $G level]
            set ring [lindex [dict get $G piece joins] 0 0]
            if {$what eq "turn"} {
                if {$arg eq ""} { set arg 1 }
                if {![string is integer -strict $arg]} { return -code error -errorcode {VIRUSASSEMBLER VALUE} "turn it by a whole number of steps, not \"$arg\"" }
                set Spin [expr {($Spin + $arg) % $ring}]
            } else {
                set stands [::virusassembler::game::stands $G]
                if {$what eq "move"} {
                    set to [::virusassembler::view::step $level $stands $Site $Want $arg]
                } elseif {$arg in $stands} {
                    set to $arg
                } else {
                    return -code error -errorcode {VIRUSASSEMBLER VALUE} "the piece cannot stand at site \"$arg\": one of $stands"
                }
                set Spin [::virusassembler::view::kept_spin $level $Site $Spin $to $ring]
                set Site $to
                Look
            }
            Hand
        }
        dock {
            Settle
            set G [::virusassembler::game::dock $G $Site $Spin]
            Docked
        }
        undo {
            Settle
            set G [::virusassembler::game::undo $G]
            Fresh
            Nearest
        }
        hint {
            Settle
            set G [::virusassembler::game::hint $G]
            lassign [dict get $G hinted] Site Spin
            Hand
            Look
        }
        calm {
            set G [::virusassembler::game::calm $G]
            variable Records
            variable Best
            set Best [dict get $Records calm best]
            ::virusassembler::scene::loose 0
            ::virusassembler::hud::say "calm: no clock, all the protein is there"
        }
        default { return -code error -errorcode {VIRUSASSEMBLER VALUE} "no action \"$what\"" }
    }
    Draw
    Say_to game
    return ""
}

# A key pressed, in either window. What cannot be done is said on the screen.
proc ::virusassembler::play::press {keysym} {
    variable G
    variable State
    variable Moves
    if {$G eq ""} { return }
    lassign [::virusassembler::hotkeys::action $keysym] what arg
    switch -- $what {
        "" { return }
        stop { stop; return }
        again { again; return }
        pause {
            if {$State eq "playing"} { halt } elseif {$State eq "paused"} { go_on }
            return
        }
    }
    if {$State ne "playing" || [dict get $G over] ne ""} { return }
    # (one docking at a time, however often the key comes)
    if {$what eq "dock" && [llength $Moves]} { return }
    if {$what eq "calm" && [dict get $G mode] eq "calm"} { return }
    if {[catch {act $what $arg} err opts]} {
        if {[lindex [dict get $opts -errorcode] 0] ne "VIRUSASSEMBLER"} { return -options $opts $err }
        ::virusassembler::hud::say $err 2
        Draw
    }
}

# A key of VMD's 3D window. VMD does not say whether it is held: the same key again
# and again is, and only the cursor and the turn go on with it.
proc ::virusassembler::play::press_display {keysym} {
    variable Heard
    variable HELD
    set now [clock milliseconds]
    set held [expr {[dict exists $Heard $keysym] && $now - [dict get $Heard $keysym] < $HELD}]
    dict set Heard $keysym $now
    if {$held && [lindex [::virusassembler::hotkeys::action $keysym] 0] ni {move turn}} { return }
    press $keysym
}

# The piece in hand and the cursor drawn, at once or when the queue is empty.
proc ::virusassembler::play::Hand {} {
    variable G
    variable State
    variable Site
    variable Spin
    variable Moves
    variable Stale
    if {[dict get $G over] ne ""} {
        ::virusassembler::scene::no_piece
        ::virusassembler::scene::cursor "" 0 0
        return
    }
    if {[llength $Moves]} { set Stale 1; return }
    set Stale 0
    ::virusassembler::scene::piece $G $Site $Spin
    ::virusassembler::scene::cursor $G $Site $Spin
}

# The cursor to the nearest site the piece now in hand may stand on.
proc ::virusassembler::play::Nearest {} {
    variable G
    variable Site
    variable Spin
    if {[dict get $G over] ne ""} { return }
    set centres [dict get $G level centre]
    set ring [lindex [dict get $G piece joins] 0 0]
    set at [lindex $centres $Site]
    set best ""; set least Inf
    foreach s [::virusassembler::game::stands $G] {
        set d [::virusassembler::vec::dist $at [lindex $centres $s]]
        if {$d < $least} { set least $d; set best $s }
    }
    set Spin [::virusassembler::view::kept_spin [dict get $G level] $Site $Spin $best $ring]
    set Site $best
    Hand
    Look
}

# --- after a docking ----------------------------------------------------------------------------------------

proc ::virusassembler::play::Docked {} {
    variable G
    variable Moves
    variable SLIDE
    variable FLY
    variable CLOSE
    variable GROW
    set docked {}; set fell {}
    foreach n [::virusassembler::game::news $G] {
        switch -- [lindex $n 0] {
            docked { set docked [lindex $n 1] }
            fell { lappend fell [lindex $n 1] }
            swapped { ::virusassembler::hud::say "the next piece no longer fits: another instead" }
        }
    }
    set gone [concat {*}$fell]
    set Moves [list [list slide 0.0 $SLIDE $docked]]
    if {[llength $gone]} {
        lappend Moves [list fly 0.0 $FLY $gone]
        set many "a piece fell off"
        if {[llength $fell] > 1} { set many "[llength $fell] pieces fell off" }
        if {[dict get $G mode] eq "clock"} { append many ": +[expr {$::virusassembler::game::FELL * [llength $fell]}] s" }
        ::virusassembler::hud::say $many
    }
    ::virusassembler::mature::prepare [dict get $G level]
    if {[dict get $G over] eq "closed"} {
        lappend Moves [list close 0.0 $CLOSE {}]
        if {[dict exists $G level then]} { lappend Moves [list grow 0.0 $GROW {}] }
    }
    if {[dict get $G over] eq ""} { Nearest }
}

# A movement of the queue is over.
proc ::virusassembler::play::Over {move} {
    variable G
    variable Moves
    variable Stale
    lassign $move what - - sites
    switch -- $what {
        slide {
            # the piece is the shell's now; what is still to fall stays apart
            set fly ""
            foreach m $Moves { if {[lindex $m 0] eq "fly"} { set fly [lindex $m 3] } }
            if {$fly eq ""} {
                ::virusassembler::scene::sync $G
            } else {
                set steady {}
                foreach c [dict keys [dict get $G shell]] { if {$c in [dict get $G level open] && $c ni $fly} { lappend steady $c } }
                ::virusassembler::scene::put $steady shell
                ::virusassembler::scene::put $fly weak
            }
            if {[dict get $G over] eq "closed"} { Closed } elseif {$fly ne ""} { ::virusassembler::scene::no_piece }
        }
        fly { ::virusassembler::scene::sync $G }
    }
    if {![llength $Moves] && $Stale} { Hand }
}

# Everything that moves arrives at once.
proc ::virusassembler::play::Settle {} {
    variable Moves
    while {[llength $Moves]} {
        set Moves [lassign $Moves move]
        Over $move
    }
}

# The last gap is filled: the score, the medal, the record.
proc ::virusassembler::play::Closed {} {
    variable G
    variable Records
    variable New
    variable Eye
    ::virusassembler::scene::no_piece
    ::virusassembler::scene::cursor "" 0 0
    # the eye goes back, to see it whole over the card
    lassign [::virusassembler::scene::seen] R pivot scale shift
    lassign [::virusassembler::scene::whole] far up
    set Eye [list 0.0 0.8 $R "" $pivot {0.0 0.0 0.0} $scale $far $shift $up]
    set mode [dict get $G mode]
    set score [::virusassembler::game::score $G]
    set medal [::virusassembler::game::medal [dict get $G level] $mode $score]
    lassign [::virusassembler::records::improve $Records $mode $score $medal [dict get $G n]] Records New
    ::virusassembler::records::keep [dict get $G level sha] $Records [dict get $G level name]
    SetState closed
}

# --- time -----------------------------------------------------------------------------------------------------

# The eye to the cursor's site, on its way or there at once, and the whole view back as
# it is: whatever the mouse did to it.
proc ::virusassembler::play::Look {{now 0}} {
    variable G
    variable Site
    variable Eye
    variable Want
    variable LOOK
    set level [dict get $G level]
    set from $Want
    if {$from eq ""} { set from $::virusassembler::vec::SAME }
    set Want [::virusassembler::view::turned $from $level $Site]
    set pivot [::virusassembler::view::pivot $level $Site]
    if {$now} {
        set Eye ""
        ::virusassembler::scene::look_from $Want $pivot
        return
    }
    lassign [::virusassembler::scene::seen] R at scale shift
    set Eye [list 0.0 $LOOK $R $Want $at $pivot $scale [::virusassembler::scene::full_scale] $shift $::virusassembler::scene::SHIFT]
}

# dt seconds go by.
proc ::virusassembler::play::step {dt} {
    variable G
    variable State
    variable Site
    variable Moves
    variable Eye
    variable Clock
    variable SHAKE
    variable DRIFT
    if {$G eq ""} { return }
    set Clock [expr {$Clock + $dt}]
    # (the others may have been loaded just now)
    Watch 1
    if {$State eq "paused"} { Draw 0; return }
    if {$::virusassembler::scene::Disturbed} {
        # the user loaded a molecule, and VMD turned everything to show it
        set ::virusassembler::scene::Disturbed 0
        ::virusassembler::hud::still
        if {$State eq "playing"} { Look 1 }
    }
    if {$State eq "playing" && $dt > 0} {
        set G [::virusassembler::game::tick $G $dt]
        foreach n [::virusassembler::game::news $G] {
            switch -- [lindex $n 0] {
                offer { ::virusassembler::hud::say "too much loose protein: T for calm" 5 }
                lost {
                    Settle
                    Hand
                    SetState lost
                    Say_to game
                }
            }
        }
        if {[dict get $G mode] eq "clock" && [dict get $G over] ne "closed"} { ::virusassembler::scene::loose [::virusassembler::game::loose $G] }
    }
    # (nothing on its way, nothing trembling, nothing drifting: nothing to draw)
    set moves [expr {$Eye ne "" || [llength $Moves] || [dict size [dict get $G weak]] || $::virusassembler::scene::Beads > 0 || $dt == 0}]
    # the eye
    if {$Eye ne ""} {
        # (no lassign in what every step does: VMD's is a script procedure, and slow)
        foreach {t long A B p q s0 s1 h0 h1} $Eye break
        set t [expr {$t + $dt}]
        set u [Ease [expr {$t / $long}]]
        if {$B eq ""} { set R [lindex [::virusassembler::scene::seen] 0] } else { set R [::virusassembler::view::between $A $B $u] }
        ::virusassembler::scene::look_from $R [::virusassembler::vec::addscaled $p [::virusassembler::vec::sub $q $p] $u] \
            [expr {$s0 + $u * ($s1 - $s0)}] [::virusassembler::vec::addscaled $h0 [::virusassembler::vec::sub $h1 $h0] $u]
        if {$u >= 1} { set Eye "" } else { lset Eye 0 $t }
    }
    # the queue
    # (what cannot be worked out is not waited for)
    if {[lindex $Moves 0 0] eq "grow" && ![::virusassembler::mature::is_ready] && ![::virusassembler::mature::is_coming]} { set Moves [lrange $Moves 1 end] }
    set spacing [dict get $G level spacing]
    set out $spacing; set fly 0.0
    if {[llength $Moves]} {
        foreach {what t long} [lindex $Moves 0] break
        set t0 $t
        # (it grows when that is worked out)
        if {$what ne "grow" || [::virusassembler::mature::is_ready]} { set t [expr {$t + $dt}] }
        set u [expr {min(1.0, $t / $long)}]
        switch -- $what {
            slide { set out [expr {$spacing * (1 - [Ease $u])}] }
            fly { set fly [expr {0.9 * $u * $u}] }
            grow { if {$t > 0} { ::virusassembler::mature::show [Ease $u] } }
            close { ::virusassembler::scene::spin [expr {2 * acos(-1) * (min($t, $long) - $t0) / $long}] }
        }
        if {$t >= $long} {
            set move [lindex $Moves 0]; set Moves [lrange $Moves 1 end]
            Over $move
            if {$what eq "slide"} { set out $spacing }
            set fly 0.0
        } else {
            lset Moves 0 1 $t
        }
    }
    if {!$moves} { Draw 0; return }
    ::virusassembler::scene::follow -out $out -shake [expr {$SHAKE * sin(34 * $Clock)}] -fly $fly -drift [expr {$DRIFT * $Clock}]
    Draw
}

proc ::virusassembler::play::Ease {u} { set u [expr {max(0.0, min(1.0, $u))}]; expr {$u * $u * (3 - 2 * $u)} }

# The words, and the picture; with 0, only when the words changed.
proc ::virusassembler::play::Draw {{all 1}} {
    variable G
    if {$G eq ""} { return }
    variable State
    variable Site
    variable Spin
    variable Best
    variable New
    variable Clock
    # (closed, and the last piece still on its way)
    set state $State
    if {$state eq "playing" && [dict get $G over] ne ""} { set state settling }
    variable Moves
    set wait [expr {[lindex $Moves 0 0] eq "grow" && ![::virusassembler::mature::is_ready]}]
    set drew [::virusassembler::hud::refresh $G $Site $Spin $Clock -best $Best -state $state -new $New -wait $wait]
    if {$all || $drew} { display update }
}

# The next step, PERIOD ms after the last one began.
proc ::virusassembler::play::Begin {} {
    variable Timer
    variable PERIOD
    variable After
    variable Last
    if {$Timer && $After eq ""} {
        set After [after [expr {max(2, min($PERIOD, $PERIOD - ([clock milliseconds] - $Last)))}] ::virusassembler::play::Beat]
    }
}
proc ::virusassembler::play::End {} {
    variable After
    if {$After ne ""} { after cancel $After; set After "" }
}

proc ::virusassembler::play::Beat {} {
    variable G
    variable Last
    variable After
    set After ""
    if {$G eq ""} { return }
    set now [clock milliseconds]
    set dt [expr {min(0.1, max(0.0, ($now - $Last) / 1000.0))}]
    set Last $now
    # a molecule of the game's deleted by hand: the game cannot go on
    if {[llength [::virusassembler::scene::mols]] < 5 || [llength [::virusassembler::hud::mols]] < 2} {
        vmdkit log info "Virus Assembler: the game is over: one of its molecules was deleted"
        stop
        return
    }
    if {[catch {step $dt} err]} {
        vmdkit log error "Virus Assembler: the game stopped: $err"
        catch {stop}
        return
    }
    Begin
}

# The records were cleared: this game has nothing to better any more.
proc ::virusassembler::play::forgot {} {
    variable G
    variable Records
    variable Best
    if {$G ne ""} {
        set Records [::virusassembler::records::fetch [dict get $G level sha]]
        set Best [dict get $Records [dict get $G mode] best]
        Draw
    }
    Say_to records
}

# --- what is going on ---------------------------------------------------------------------------------------------

proc ::virusassembler::play::status {} {
    variable G
    variable State
    variable Site
    variable Spin
    variable Best
    set out [dict create level "" entry "" mode "" state $State time 0.0 pieces 0 hints 0 fell 0 loose 0 left 0 \
        site "" spin "" fits 0 holds 0 bonds 0 par "" score "" medal none best ""]
    if {$G eq ""} { return $out }
    set level [dict get $G level]
    set here {fits 0 holds 0 bonds 0}
    if {[dict get $G over] eq ""} { set here [::virusassembler::game::here $G $Site $Spin] }
    set medal none
    set score [::virusassembler::game::score $G]
    if {[dict get $G over] eq "closed"} { set medal [::virusassembler::game::medal $level [dict get $G mode] $score] }
    dict replace $out level [dict get $level name] entry [dict get $level entry] mode [dict get $G mode] time [dict get $G t] \
        pieces [dict get $G n] hints [dict get $G hints] fell [dict get $G fell] loose [::virusassembler::game::loose $G] \
        left [::virusassembler::game::left $G] site $Site spin $Spin fits [dict get $here fits] holds [dict get $here holds] \
        bonds [dict get $here bonds] par [dict get $level par] score $score medal $medal best $Best
}

package provide virusassembler::play 0.1.0
