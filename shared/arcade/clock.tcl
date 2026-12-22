# arcade part clock — a game's time and who listens to it, placed in its drive. Each tick
# moves the game, sets the scene and returns: VMD's own loop draws it. (A tick must not call
# "display update": VMD serves timers in a loop that never ends when a tick lasts longer than
# the timer, and its renderer gives up.) The game adds Tick dt, stop, and S(state), S(last).

::vmdgames::arcade::first {Timer 1 After "" Paced 0 Listeners {} Tokens 0}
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
            vmdkit log warning "$TITLE: a listener failed and is no longer called: $err"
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
        vmdkit log error "$TITLE stopped: $err"
        stop
        return
    }
    if {$S(state) ne "closed"} { Tell tick }
}
