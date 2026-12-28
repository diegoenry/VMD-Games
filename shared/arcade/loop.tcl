# arcade part loop — the drive of a game in a window of its own: its clock, who listens to
# it, which screen is on, its choices, the keyboard's and the controller's part in it, and
# VMD's use of the controller while it is played. Placed in the game's drive, which adds
#   run dt             the game moved on
#   press name         a key or button down, by what it does; stick x y
#   Does button        what a button of the controller does
#   Clean, Halt        nothing pending and no button held; play stopped where it is
# and the variables St (the run, {} for none) and Down (what is held). It wants the game's
# sound, pad and records. (A game in VMD's 3D window has clock.)
#
# Settings: TITLE.

::vmdgames::arcade::first {Timer "" Last 0 Auto 1 Tokens {} Ids 0 Taken 0 State closed Since 0.0 PadWas 0 Used keys}
# (Auto 0: tests move the game themselves. Taken: VMD's own use of the controller is off.
# State: closed when there is no game; Since: seconds in it. Used: what was used last, keys
# or pad)

# --- who listens, and the clock -----------------------------------------------------------------

proc on {command} { variable Tokens; variable Ids; dict set Tokens [incr Ids] $command; return $Ids }
proc off {token} { variable Tokens; dict unset Tokens $token }
proc Tell {args} { variable Tokens; foreach {t c} $Tokens { if {[dict exists $Tokens $t]} { uplevel #0 [list {*}$c {*}$args] } } }

proc Again {} {
    variable Timer
    variable Auto
    variable Last
    if {!$Auto || $Timer ne ""} return
    set Last [clock microseconds]
    set Timer [after 16 [namespace current]::Tick]
}

proc Rest {} { variable Timer; if {$Timer ne ""} { after cancel $Timer; set Timer "" } }

# A picture every 16 ms. After each, what is idle is done first: Tk draws then (never
# update, T-TK4).
proc Tick {} {
    variable Timer
    variable Last
    variable State
    set Timer ""
    if {$State eq "closed"} return
    set now [clock microseconds]
    set dt [expr {max(0.0, min(0.1, ($now - $Last) / 1e6))}]
    set Last $now
    if {[catch { run $dt } err opts]} { stop; return -options $opts $err }
    if {$State eq "closed" || $Timer ne ""} return
    set left [expr {max(1, 15 - ([clock microseconds] - $now) / 1000)}]
    set Timer [after $left [list [namespace current]::Drawn]]
}
proc Drawn {} { variable Timer; set Timer [after idle [list [namespace current]::Next]] }
proc Next {} { variable Timer; set Timer [after 0 [list [namespace current]::Tick]] }

# The controller for the game alone (1), or given back. VMD 2.1 turns and hides the user's
# molecules with the same one, from when it starts. (It does not say whether it was off: it
# is on again afterwards, as VMD starts.)
proc Alone {on} {
    variable Taken
    variable TITLE
    if {$on == $Taken} return
    if {$on && ([catch { ::gamepad status } is] || ![string match "*built 1*" $is])} return
    if {![catch { ::gamepad [lindex {on off} $on] } err]} { set Taken $on } else { ::vmdgames::arcade::say warning "$TITLE: VMD's own use of the controller: $err" }
}

# --- open and closed, and which screen is on ------------------------------------------------------

proc Go {state} {
    variable State
    variable Since
    if {$state ne $State} { set Since 0.0 }
    set State $state
    Tell state $state
}
proc state {} { variable State; return $State }

# The game was closed and is opened: its sound and its controller. (For the game's start.)
proc Opened {} {
    set me [namespace current]
    @GAME@::sound::start
    set @GAME@::sound::Changed [list ${me}::Tell sound]
    set @GAME@::pad::Changed ${me}::PadIs
    set @GAME@::pad::Event ${me}::PadSays
    @GAME@::pad::start
    PadIs [@GAME@::pad::state]
}

proc stop {} {
    variable State
    variable St
    Rest
    # (the controller may have been asked for with no game open)
    @GAME@::pad::stop
    Alone 0
    if {$State eq "closed"} return
    @GAME@::sound::stop
    Clean
    set St {}
    Go closed
}

# --- the keyboard and the controller ---------------------------------------------------------------

# A key of the keyboard, down or up.
proc keyed {name down} {
    variable Used keys
    if {$down} { press $name } else { release $name }
}

proc release {name} { variable Down; dict unset Down $name }

# The keyboard is another window's: no key is held, and play waits, unless it is played with
# the controller.
proc lost_focus {} {
    variable State
    variable Used
    if {$Used eq "pad"} return
    variable Down {}
    if {$State eq "play"} { Halt }
}

proc PadIs {state} {
    variable State
    variable PadWas
    if {$PadWas && $state ne "connected" && $State eq "play"} { Halt }
    set PadWas [expr {$state eq "connected"}]
    if {$PadWas} { Alone 1 }
    variable Used [lindex {keys pad} $PadWas]
    if {!$PadWas} { stick 0 0; variable Down {} }
    Tell pad
}

# Was the controller used last? And words for it, or for the keyboard.
proc pad_used {} { variable Used; expr {$Used eq "pad"} }
proc by {pad keys} { variable Used; if {$Used eq "pad"} { return $pad }; return $keys }

# What the controller says: stick x y | down button | up button.
proc PadSays {what args} {
    variable Used
    if {$what eq "stick"} {
        if {hypot([lindex $args 0], [lindex $args 1]) > 0.35} { set Used pad }
        stick {*}$args
        return
    }
    set Used pad
    set does [Does [lindex $args 0]]
    if {$what eq "down"} { press $does } else { release $does }
}

# --- choices -------------------------------------------------------------------------------------

proc sound {{on ""}} {
    if {$on ne ""} { @GAME@::sound::mute [expr {!$on}]; Tell sound }
    expr {![@GAME@::sound::muted]}
}
proc calm {{on ""}} {
    if {$on ne ""} { @GAME@::records::choose calm [expr {!!$on}]; Tell sound }
    @GAME@::records::choice calm 0
}
proc gamepad {{on ""}} {
    if {$on ne ""} { if {$on} { @GAME@::pad::start } else { @GAME@::pad::stop } }
    @GAME@::pad::state
}
