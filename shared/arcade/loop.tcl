# arcade part loop — the clock of a game in a window of its own, who listens to it, and VMD's
# use of the controller while it is played. Placed in the game's drive, which adds run dt,
# stop, and State ("closed" when there is no game). (A game in VMD's 3D window has clock.)
#
# Settings: TITLE.

::vmdgames::arcade::first {Timer "" Last 0 Auto 1 Tokens {} Ids 0 Taken 0}
# (Auto 0: tests move the game themselves. Taken: VMD's own use of the controller is off)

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
    if {![catch { ::gamepad [lindex {on off} $on] } err]} { set Taken $on } else { vmdkit log warning "$TITLE: VMD's own use of the controller: $err" }
}
