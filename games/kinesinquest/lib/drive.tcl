# kinesinquest::drive — a game from its title to its result: the keys and the controller, and
# which screen is on (no Tk here); its clock is the arcade part loop. What shows it listens
# (on): events are
#   state <state>             another screen, or the same one changed
#   frame <seconds> <events>  a picture is due; what the rules said happened since the last
#   sound | pad               these changed
#
# States: closed title play paused ending clear over. ending: the last moments of a level.

package require Tcl 8.6-
package require vmdkit
package require vmdgames::arcade 0.1
package require kinesinquest::rules 0.1
package require kinesinquest::records 0.1
package require kinesinquest::sound 0.1
package require kinesinquest::pad 0.1

::vmdgames::arcade::use loop ::kinesinquest::drive {TITLE "Kinesin Quest"}

namespace eval ::kinesinquest::drive {
    namespace export on off start stop press release stick status state run sound calm gamepad keyed lost_focus
    variable NAMES {left right jump duck boost shoot put go back pause sound calm}
    variable State closed
    variable St {}             ;# the run
    variable Level 0           ;# the one chosen
    variable Down {}           ;# keys held
    variable Stick 0.0         ;# the controller's, left to right
    variable Low 0             ;# and held down
    variable Now {}            ;# keys just pressed, not yet seen by the rules
    variable Owed 0.0          ;# time not stepped yet
    variable Still 0.0         ;# seconds the rules stand still (a hit)
    variable Since 0.0         ;# seconds in this state
    variable Record 0          ;# this run is the best of its level
    variable PadWas 0
    variable Used keys         ;# what was used last: keys or pad
    variable GUARD 0.35        ;# seconds in which a card takes no key: it came up under a busy thumb
}

proc ::kinesinquest::drive::Go {state} {
    variable State
    variable Since
    if {$state ne $State} { set Since 0.0 }
    set State $state
    Tell state $state
}

# --- open and closed -----------------------------------------------------------------------------

# The title; the game opened when it was not.
proc ::kinesinquest::drive::start {} {
    variable State
    set opened [expr {$State eq "closed"}]
    Clean
    variable St {}
    # (one can be played by its number before it is open)
    variable Level [expr {min($Level, [levels] - 1)}]
    if {$opened} {
        ::kinesinquest::sound::start
        set ::kinesinquest::sound::Changed {::kinesinquest::drive::Tell sound}
        set ::kinesinquest::pad::Changed ::kinesinquest::drive::PadIs
        set ::kinesinquest::pad::Event ::kinesinquest::drive::PadSays
        ::kinesinquest::pad::start
        PadIs [::kinesinquest::pad::state]
    }
    ::kinesinquest::sound::music_for ""
    Go title
    Again
}

proc ::kinesinquest::drive::stop {} {
    variable State
    Rest
    # (the controller may have been asked for with no game open)
    ::kinesinquest::pad::stop
    Alone 0
    if {$State eq "closed"} return
    ::kinesinquest::sound::stop
    Clean
    variable St {}
    Go closed
}

# Nothing is pending and no button held. A direction still held stays: a stick at its stop
# says nothing new.
proc ::kinesinquest::drive::Clean {} {
    variable Down
    foreach k {jump shoot put} { dict unset Down $k }
    variable Now {}
    variable Owed 0.0
    variable Still 0.0
}

# --- the game moved on by dt seconds ----------------------------------------------------------------

proc ::kinesinquest::drive::run {dt} {
    foreach name {State St Owed Still Since Now} { variable $name }
    set Since [expr {$Since + $dt}]
    set all {}
    if {$State eq "play"} {
        set wait [expr {min($Still, $dt)}]
        set Still [expr {$Still - $wait}]
        set Owed [expr {min(0.085, $Owed + $dt - $wait)}]
        while {$Owed >= $::kinesinquest::rules::DT && [dict get $St mode] in {play dead}} {
            set Owed [expr {$Owed - $::kinesinquest::rules::DT}]
            set in [Input]
            set Now {}
            lappend all {*}[::kinesinquest::rules::step St $in]
        }
        foreach e $all { Felt $e }
        if {[dict get $St mode] in {won over}} {
            if {[dict get $St mode] eq "won"} Keep
            Go ending
        }
    } elseif {$State eq "ending" && $Since > [dict get {won 1.6 over 0.3} [dict get $St mode]]} { Go [dict get {won clear over over} [dict get $St mode]] }
    Tell frame $dt $all
}

proc ::kinesinquest::drive::Input {} {
    variable Down
    variable Stick
    variable Low
    variable Now
    set mx [expr {$Stick + [dict exists $Down right] - [dict exists $Down left]}]
    dict create mx $mx jump [dict exists $Down jump] hop [expr {"jump" in $Now}] shoot [expr {"shoot" in $Now}] put [expr {"put" in $Now}] \
        duck [expr {$Low || [dict exists $Down duck]}] boost [dict exists $Down boost]
}

# What an event does to the ears and the hands.
proc ::kinesinquest::drive::Felt {e} {
    variable St
    variable Still
    ::kinesinquest::sound::heard $e $St
    if {[calm]} return
    switch [lindex $e 0] {
        loose - short { set Still 0.08; ::kinesinquest::pad::rumble 0.9 0.25 }
        die { set Still 0.12; ::kinesinquest::pad::rumble 1.0 0.4 }
        bosshit { set Still 0.06; ::kinesinquest::pad::rumble 0.7 0.15 }
        bossdead { set Still 0.15; ::kinesinquest::pad::rumble 1.0 0.9 }
        crumble { ::kinesinquest::pad::rumble 0.6 0.8 }
        stomp - down { set Still 0.04; ::kinesinquest::pad::rumble 0.4 0.08 }
        crust { ::kinesinquest::pad::rumble 0.4 0.08 }
        loop { ::kinesinquest::pad::rumble 0.5 0.6 }
        grab - legs { ::kinesinquest::pad::rumble 0.3 0.12 }
    }
}

proc ::kinesinquest::drive::Keep {} {
    variable St
    variable Record
    set r [::kinesinquest::rules::result $St]
    set Record [::kinesinquest::records::add [dict get $St level] [dict create {*}[concat {*}[lmap k {score medal found seconds} { list $k [dict get $r $k] }]]]]
}

# --- keys -----------------------------------------------------------------------------------------------

# A key or a button goes down, by what it does.
proc ::kinesinquest::drive::press {name} {
    foreach v {NAMES State Down Now Since GUARD} { variable $v }
    if {$name ni $NAMES} { error "no key \"$name\": [join $NAMES {, }]" }
    if {$State eq "closed"} return
    if {$name eq "sound"} { sound [expr {![sound]}]; return }
    if {$name eq "calm"} { calm [expr {![calm]}]; return }
    if {$name in {left right jump duck boost shoot put}} { dict set Down $name 1 }
    switch $State {
        play { if {$name eq "pause"} { Halt } elseif {$name in {jump shoot put}} { lappend Now $name } }
        title { if {$name in {go jump}} { Begin } elseif {$name in {left right}} { Choose [lindex {-1 1} [expr {$name eq "right"}]] } }
        paused {
            if {$name in {go pause} || ($name eq "jump" && $Since >= $GUARD)} { Clean; Go play }
            if {$name eq "back"} { start }
        }
        clear - over {
            if {$Since < $GUARD} return
            if {$name in {go jump}} { Onward } elseif {$name eq "shoot"} { Begin } elseif {$name eq "back"} { start }
        }
    }
}
proc ::kinesinquest::drive::release {name} { variable Down; dict unset Down $name }

# The stick, each way from -1 to 1, y down. (Near the middle it is not quite still; pointed
# more down than along it ducks, and still says which way to crawl.)
proc ::kinesinquest::drive::stick {x y} {
    variable Stick
    variable Low [expr {$y > 0.55 && $y > 0.8 * abs($x)}]
    # (at the title it chooses, once for each push)
    variable State
    set was [expr {abs($Stick) > 0.5}]
    set by [expr {min(1.0, max(0.0, (abs($x) - 0.2) / 0.6))}]
    set Stick [expr {(($x > 0) - ($x < 0)) * $by}]
    if {$State eq "title" && !$was && abs($Stick) > 0.5} { Choose [lindex {-1 1} [expr {$Stick > 0}]] }
}

# The levels that can be chosen: the first, and each one after a level that was finished.
proc ::kinesinquest::drive::levels {} {
    set n 1
    while {$n < [llength [::kinesinquest::level::names]] && [::kinesinquest::records::best [expr {$n - 1}]] ne ""} { incr n }
    return $n
}
proc ::kinesinquest::drive::Choose {by} {
    variable Level
    set to [expr {max(0, min([levels] - 1, $Level + $by))}]
    if {$to == $Level} return
    set Level $to
    ::kinesinquest::sound::heard menu ""
    Tell state title
}
# After a level the next one; after the last, or out of lives, the same again.
proc ::kinesinquest::drive::Onward {} {
    variable State
    variable Level
    if {$State eq "clear" && $Level + 1 < [llength [::kinesinquest::level::names]]} { incr Level }
    Begin
}
# A level, whether or not it was reached.
proc ::kinesinquest::drive::play_level {n} { variable Level $n; Begin }

proc ::kinesinquest::drive::Begin {} {
    variable Level
    variable St [::kinesinquest::rules::fresh $Level]
    variable Record 0
    Clean
    ::kinesinquest::sound::heard begin $St
    ::kinesinquest::sound::music_for $St
    Go play
}
proc ::kinesinquest::drive::Halt {} { variable St; ::kinesinquest::sound::heard pause $St; Clean; Go paused }

# A key of the keyboard, down or up.
proc ::kinesinquest::drive::keyed {name down} {
    variable Used keys
    if {$down} { press $name } else { release $name }
}

# The keyboard is another window's: no key is held, and play waits, unless it is played with
# the controller.
proc ::kinesinquest::drive::lost_focus {} {
    variable State
    variable Used
    if {$Used eq "pad"} return
    variable Down {}
    if {$State eq "play"} { Halt }
}

# --- the controller ----------------------------------------------------------------------------------------

proc ::kinesinquest::drive::PadIs {state} {
    variable State
    variable PadWas
    if {$PadWas && $state ne "connected" && $State eq "play"} { Halt }
    set PadWas [expr {$state eq "connected"}]
    if {$PadWas} { Alone 1 }
    variable Used [lindex {keys pad} $PadWas]
    if {!$PadWas} { variable Stick 0.0; variable Low 0; variable Down {} }
    Tell pad
}

# What the controller says: stick x y | down button | up button.
proc ::kinesinquest::drive::PadSays {what args} {
    variable Used
    if {$what eq "stick"} {
        if {hypot([lindex $args 0], [lindex $args 1]) > 0.35} { set Used pad }
        stick {*}$args
        return
    }
    set Used pad
    set does [dict get {A jump B put X shoot Y shoot LB boost RB boost LT boost RT boost MENU pause VIEW back LEFT left RIGHT right UP jump DOWN duck} [lindex $args 0]]
    # (Menu begins and goes on, too)
    if {$does eq "pause" && [state] ni {play paused}} { set does go }
    if {$what eq "down"} { press $does } else { release $does }
}

# --- choices, and where the game is -----------------------------------------------------------------------------

proc ::kinesinquest::drive::sound {{on ""}} {
    if {$on ne ""} { ::kinesinquest::sound::mute [expr {!$on}]; Tell sound }
    expr {![::kinesinquest::sound::muted]}
}
proc ::kinesinquest::drive::calm {{on ""}} {
    if {$on ne ""} { ::kinesinquest::records::choose calm [expr {!!$on}]; Tell sound }
    ::kinesinquest::records::choice calm 0
}
proc ::kinesinquest::drive::gamepad {{on ""}} {
    if {$on ne ""} { if {$on} { ::kinesinquest::pad::start } else { ::kinesinquest::pad::stop } }
    ::kinesinquest::pad::state
}
proc ::kinesinquest::drive::state {} { variable State; return $State }

proc ::kinesinquest::drive::status {} {
    variable State
    variable St
    set out [dict create state $State sound [sound] calm [calm] gamepad [gamepad]]
    if {$St ne ""} {
        foreach k {level lives atp big legs} { dict set out $k [dict get $St $k] }
        dict set out result [::kinesinquest::rules::result $St]
    }
    return $out
}

package provide kinesinquest::drive 0.1.0
