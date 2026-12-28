# arcade part clock — the drive of a game in VMD's 3D window: its time and who listens to
# it, which state it is in, its end, and its choices. Placed in the game's drive. Each tick
# moves the game, sets the scene and returns: VMD's own loop draws it. (A tick must not call
# "display update": VMD serves timers in a loop that never ends when a tick lasts longer than
# the timer, and its renderer gives up.) The game adds Tick dt, Calm (the choice S(calm)
# told to what shows the game), and S(state), S(last). It wants the game's stage, sound and
# records.
#
# Settings: TITLE; BACK, the commands that give back what the game took, in their order
# (VMD's keys are given back first, by the part); OFF, those that end what may go on with no
# game open.

::vmdgames::arcade::first {Timer 1 After "" Paced 0 Listeners {} Tokens 0 Kept ""}
# (Kept: VMD's keys as they were, for vmdgames::hotkeys)
# (Timer 0: tick is called by hand, in tests. Paced: ticks that had to wait here, VMD not
# drawing.)

proc on {cmd} {
    variable Listeners
    variable Tokens
    dict set Listeners [incr Tokens] $cmd
    return $Tokens
}

proc off {token} { variable Listeners; dict unset Listeners $token }

proc Tell {args} {
    variable Listeners
    variable TITLE
    foreach {token cmd} $Listeners {
        if {![dict exists $Listeners $token]} continue
        if {[catch { uplevel #0 [list {*}$cmd {*}$args] } err]} {
            ::vmdgames::arcade::say warning "$TITLE: a listener failed and is no longer called: $err"
            dict unset Listeners $token
        }
    }
}

proc Arm {{ms 1}} {
    variable Timer
    variable After
    if {!$Timer} return
    set After [after $ms [namespace current]::Beat]
}

proc Beat {} {
    variable S
    variable Paced
    variable After
    set After ""
    set now [clock milliseconds]
    # VMD draws once between two ticks and waits for the screen. When nothing makes it
    # wait (its window is covered), the clock is kept to about 60 ticks a second here.
    set since 16
    if {$S(last) ne ""} { set since [expr {$now - $S(last)}] }
    if {$since >= 0 && $since < 8} { incr Paced; Arm [expr {16 - $since}]; return }
    tick $now
    if {$S(state) ne "closed"} Arm
}

# The game at a time, ms. After a gap (the computer slept, VMD was busy) it goes on where
# it was: a tick is at most 0.1 s of the game.
proc tick {now} {
    variable S
    variable TITLE
    if {$S(state) eq "closed"} return
    if {![@GAME@::stage::intact]} { stop; return }
    set dt [expr {$S(last) eq "" ? 0.0 : max(0.0, min(0.1, ($now - $S(last)) / 1000.0))}]
    set S(last) $now
    if {[catch { Tick $dt } err opts]} {
        ::vmdgames::arcade::say error "$TITLE stopped: $err"
        stop
        return
    }
    if {$S(state) ne "closed"} { Tell tick }
}

# --- the states, and the end ---------------------------------------------------------------------

proc To {state} {
    variable S
    set S(state) $state
    set S(since) 0.0
    Tell state $state
}

# The game closed, VMD as it was found. (Also after the user deleted its molecules.)
proc stop {} {
    variable S
    variable OFF
    foreach cmd $OFF { {*}$cmd }
    if {$S(state) eq "closed"} return
    GiveBack
    Tell state closed
    return ""
}

# All that was taken given back, whatever of it was: also after a start that failed.
proc GiveBack {} {
    variable S
    variable After
    variable Kept
    variable BACK
    variable TITLE
    set S(state) closed
    if {$After ne ""} { after cancel $After; set After "" }
    set keys $Kept
    set Kept ""
    foreach cmd [list [list ::vmdgames::hotkeys::put_back $keys] {*}$BACK] {
        if {[catch $cmd err]} { ::vmdgames::arcade::say error "$TITLE: $cmd: $err" }
    }
}

# --- choices: on (1) or off (0), kept for the next time; without a value, which it is ------------

proc sound {{on ""}} {
    variable S
    if {$on ne ""} { @GAME@::sound::mute [expr {!$on}]; Tell state $S(state) }
    expr {![@GAME@::sound::muted]}
}
proc calm {{on ""}} {
    variable S
    if {$on ne ""} {
        @GAME@::records::choose calm [expr {!!$on}]
        set S(calm) [expr {!!$on}]
        Calm
        Tell state $S(state)
    }
    @GAME@::records::choice calm 0
}
