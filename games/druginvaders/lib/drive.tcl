# druginvaders::drive — a game from its title to its result: the clock, the keys and the
# controller, and which screen is on (no Tk here). What shows it listens (on): events are
#   state <state>          another screen, or the same one changed
#   frame <seconds> <events>  a picture is due; what the rules said happened since the last
#   sound | pad            these changed
#
# States: closed title brief play paused ending clear over result. ending: the last second of
# a stage, before its card.

package require Tcl 8.6-
package require vmdkit
package require druginvaders::rules 0.1
package require druginvaders::records 0.1
package require druginvaders::sound 0.1
package require druginvaders::pad 0.1

namespace eval ::druginvaders::drive {
    namespace export on off start stop press release stick status state run sound calm keyed lost_focus
    variable NAMES {left right up down X Y A B dodge blast go start back pause sound calm}
    variable State closed
    variable Level 0           ;# the one played last
    variable St {}             ;# the run
    variable Down {}           ;# keys held
    variable Stick {0.0 0.0}
    variable Leaned 0          ;# the stick, in a menu, is over to a side already
    variable Dodge 0
    variable Blast 0
    variable Cursor 0          ;# the drug pointed at, before a stage
    variable Timer ""
    variable Last 0
    variable Owed 0.0          ;# time not stepped yet
    variable Still 0.0         ;# seconds the rules stand still (a hit)
    variable Since 0.0         ;# seconds in this state
    variable Next ""           ;# the state after ending
    variable Record 0          ;# this run is the best of its level
    variable Tokens {}
    variable Ids 0
    variable Auto 1            ;# (tests move the clock themselves)
    variable PadWas 0
    variable Taken 0           ;# VMD's own use of the controller is off while we play
    variable Used keys         ;# what was used last: keys or pad
    variable GUARD 0.35        ;# seconds in which a card takes no key: it came up under a busy thumb
}

# --- who listens ------------------------------------------------------------------------------

proc ::druginvaders::drive::on {command} { variable Tokens; variable Ids; dict set Tokens [incr Ids] $command; return $Ids }
proc ::druginvaders::drive::off {token} { variable Tokens; dict unset Tokens $token }
proc ::druginvaders::drive::Tell {args} { variable Tokens; foreach {t c} $Tokens { if {[dict exists $Tokens $t]} { uplevel #0 [list {*}$c {*}$args] } } }

proc ::druginvaders::drive::Go {state} {
    variable State
    variable Since
    if {$state ne $State} { set Since 0.0 }
    set State $state
    Tell state $state
}

# --- open and closed -----------------------------------------------------------------------------

proc ::druginvaders::drive::start {{level ""}} {
    variable State
    variable Level
    variable St
    if {$level ne ""} { set Level $level }
    set opened [expr {$State eq "closed"}]
    Clean
    set St {}
    if {$opened} {
        ::druginvaders::sound::start
        set ::druginvaders::sound::Changed {::druginvaders::drive::Tell sound}
        set ::druginvaders::pad::Changed ::druginvaders::drive::PadIs
        set ::druginvaders::pad::Event ::druginvaders::drive::PadSays
        ::druginvaders::pad::start
        PadIs [::druginvaders::pad::state]
    }
    ::druginvaders::sound::leg 1
    Go title
    Again
}

proc ::druginvaders::drive::stop {} {
    variable State
    variable Timer
    variable St
    if {$Timer ne ""} { after cancel $Timer; set Timer "" }
    # (the controller may have been asked for with no game open)
    ::druginvaders::pad::stop
    Alone 0
    if {$State eq "closed"} return
    ::druginvaders::sound::stop
    Clean
    set St {}
    Go closed
}

# Nothing is pending and no button held. A direction still held stays: a stick at its stop
# says nothing new.
proc ::druginvaders::drive::Clean {} {
    variable Down
    foreach k {X Y A B} { dict unset Down $k }
    variable Dodge 0
    variable Blast 0
    variable Owed 0.0
    variable Still 0.0
}

# --- the clock ---------------------------------------------------------------------------------------

proc ::druginvaders::drive::Again {} {
    variable Timer
    variable Auto
    variable Last
    if {!$Auto || $Timer ne ""} return
    set Last [clock microseconds]
    set Timer [after 16 ::druginvaders::drive::Tick]
}

# A picture every 16 ms. After each, what is idle is done first: Tk draws then (never
# update, T-TK4).
proc ::druginvaders::drive::Tick {} {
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
    set Timer [after $left { set ::druginvaders::drive::Timer [after idle { set ::druginvaders::drive::Timer [after 0 ::druginvaders::drive::Tick] }] }]
}

# The game moved on by dt seconds.
proc ::druginvaders::drive::run {dt} {
    variable State
    variable St
    variable Owed
    variable Still
    variable Since
    variable Dodge
    variable Blast
    variable Next
    set Since [expr {$Since + $dt}]
    set all {}
    if {$State eq "play"} {
        set wait [expr {min($Still, $dt)}]
        set Still [expr {$Still - $wait}]
        set Owed [expr {min(0.085, $Owed + $dt - $wait)}]
        while {$Owed >= $::druginvaders::rules::DT && [dict get $St mode] eq "play"} {
            set Owed [expr {$Owed - $::druginvaders::rules::DT}]
            set ev [::druginvaders::rules::step St [Input]]
            set Dodge 0
            set Blast 0
            lappend all {*}$ev
        }
        foreach e $all { Felt $e }
        if {[dict get $St mode] ne "play"} {
            set Next [dict get {clear clear over over won result} [dict get $St mode]]
            if {$Next in {over result}} { Keep }
            Go ending
        }
    } elseif {$State eq "ending" && $Since > 1.5} { Go $Next }
    Tell frame $dt $all
}

# What an event does to the hands and the ears.
proc ::druginvaders::drive::Felt {e} {
    variable St
    variable Still
    ::druginvaders::sound::heard $e $St
    if {[calm]} return
    switch [lindex $e 0] {
        hit { set Still 0.07; ::druginvaders::pad::rumble 0.9 0.28 }
        mutate { set Still 0.12; ::druginvaders::pad::rumble 0.7 0.5 }
        blast { ::druginvaders::pad::rumble 0.6 0.35 }
        bossdown { set Still 0.15; ::druginvaders::pad::rumble 1.0 0.8 }
        wrong { ::druginvaders::pad::rumble 0.25 0.06 }
    }
}

proc ::druginvaders::drive::Input {} {
    variable Down
    variable Stick
    variable Dodge
    variable Blast
    lassign $Stick mx my
    foreach {k x y} {left -1 0 right 1 0 up 0 -1 down 0 1} { if {[dict exists $Down $k]} { set mx [expr {$mx + $x}]; set my [expr {$my + $y}] } }
    set fire {}
    foreach k [dict keys $Down] { if {$k in {X Y A B}} { lappend fire $k } }
    dict create mx $mx my $my fire $fire dodge $Dodge blast $Blast
}

proc ::druginvaders::drive::Keep {} {
    variable St
    variable Record
    set r [::druginvaders::rules::result $St]
    set Record 0
    if {[dict get $r score] > 0} {
        set one {}
        foreach k {score medal share stage} { dict set one $k [dict get $r $k] }
        set Record [::druginvaders::records::add [dict get $St level] $one]
    }
}

# --- keys -----------------------------------------------------------------------------------------------

# Are the drugs for the player to load? (Not a Cadet's, nor before a boss.)
proc ::druginvaders::drive::choosing {} {
    variable State
    variable St
    expr {$State eq "brief" && [dict get $St level] > 0 && ![dict exists $St plan boss]}
}

# A key or a button goes down, by what it does.
proc ::druginvaders::drive::press {name} {
    variable NAMES
    variable State
    variable Down
    variable St
    variable Level
    variable Cursor
    variable Since
    variable Dodge
    variable Blast
    if {$name ni $NAMES} { error "no key \"$name\": [join $NAMES {, }]" }
    if {$State eq "closed"} return
    if {$name eq "sound"} { sound [expr {![sound]}]; return }
    if {$name eq "calm"} { calm [expr {![calm]}]; return }
    variable GUARD
    if {$name in {left right up down X Y A B}} { dict unset Down $name; dict set Down $name 1 }
    switch $State {
        play {
            if {$name eq "dodge"} { set Dodge 1 }
            if {$name eq "blast"} { set Blast 1 }
            if {$name in {pause start}} { Halt }
        }
        title {
            if {$name in {left right}} { set Level [expr {($Level + ($name eq "right" ? 1 : 2)) % 3}]; ::druginvaders::sound::heard menu {}; Go title }
            if {$name in {go start A}} { NewRun }
        }
        brief {
            if {$Since < $GUARD} return
            if {[choosing]} {
                set known [::druginvaders::stages::known [dict get $St stage]]
                set n [llength $known]
                if {$name in {left right}} { set Cursor [expr {($Cursor + [lindex [list [expr {$n - 1}] 1] [expr {$name eq "right"}]]) % $n}]; ::druginvaders::sound::heard menu {}; Go brief }
                if {$name in {X Y A B}} { ::druginvaders::rules::put St $name [lindex $known $Cursor]; ::druginvaders::sound::heard load {}; Go brief }
                if {$name in {go start}} Begin
            } elseif {$name in {go start A}} Begin
            if {$name eq "back"} { start }
        }
        paused {
            # (B is a fire button: it does not end a run)
            if {$name in {go start pause back} || $Since >= $GUARD} {
                if {$name in {go start pause A}} { Clean; Go play }
                if {$name eq "back"} { start }
            }
        }
        clear - over - result {
            if {$Since < $GUARD} return
            if {$name in {go start A}} {
                switch $State {
                    clear { ::druginvaders::rules::go St; Brief }
                    over { ::druginvaders::rules::again St; Brief }
                    result { start }
                }
            } elseif {$name in {back B} && $State ne "clear"} { start }
        }
    }
}

proc ::druginvaders::drive::release {name} { variable Down; dict unset Down $name }

# The stick, each way from -1 to 1 (y down).
proc ::druginvaders::drive::stick {x y} {
    variable Stick
    variable State
    variable Leaned
    # (near the middle it is not quite still)
    set long [expr {hypot($x, $y)}]
    if {$long < 0.18} { set Stick {0.0 0.0} } else {
        set k [expr {min(1.0, ($long - 0.18) / 0.74) / $long}]
        set Stick [list [expr {$x * $k}] [expr {$y * $k}]]
    }
    if {abs($x) < 0.35} { set Leaned 0 } elseif {abs($x) > 0.6 && !$Leaned} {
        set Leaned 1
        if {$State in {title brief}} { press [lindex {left right} [expr {$x > 0}]]; release left; release right }
    }
}

proc ::druginvaders::drive::NewRun {} {
    variable Level
    variable St
    set St [::druginvaders::rules::fresh $Level [expr {[clock microseconds] % 1000000007}]]
    Brief
}
proc ::druginvaders::drive::Brief {} {
    variable Cursor 0
    variable St
    ::druginvaders::sound::music_for [dict get $St stage]
    Go brief
}
proc ::druginvaders::drive::Begin {} {
    variable St
    Clean
    ::druginvaders::rules::go St
    ::druginvaders::sound::heard begin $St
    Go play
}
proc ::druginvaders::drive::Halt {} { ::druginvaders::sound::heard pause {}; Clean; Go paused }

# A key of the keyboard, down or up.
proc ::druginvaders::drive::keyed {name down} {
    variable Used keys
    if {$down} { press $name } else { release $name }
}

# The keyboard is another window's: no key is held, and play waits, unless it is played with
# the controller.
proc ::druginvaders::drive::lost_focus {} {
    variable State
    variable Used
    if {$Used eq "pad"} return
    variable Down {}
    if {$State eq "play"} { Halt }
}

# --- the controller ----------------------------------------------------------------------------------------

# The controller for the game alone (1), or given back. VMD 2.1 turns and hides the user's
# molecules with the same one, from when it starts. (It does not say whether it was off: it
# is on again afterwards, as VMD starts.)
proc ::druginvaders::drive::Alone {on} {
    variable Taken
    if {$on == $Taken} return
    if {$on && ([catch { ::gamepad status } is] || ![string match "*built 1*" $is])} return
    if {![catch { ::gamepad [lindex {on off} $on] } err]} { set Taken $on } else { vmdkit log warning "Drug Invaders: VMD's own use of the controller: $err" }
}

proc ::druginvaders::drive::PadIs {state} {
    variable State
    variable PadWas
    if {$PadWas && $state ne "connected" && $State eq "play"} { Halt }
    set PadWas [expr {$state eq "connected"}]
    if {$PadWas} { Alone 1 }
    variable Used [lindex {keys pad} $PadWas]
    if {!$PadWas} { variable Stick {0.0 0.0}; variable Down {} }
    Tell pad
}

# What the controller says: stick x y | down button | up button.
proc ::druginvaders::drive::PadSays {what args} {
    variable Used
    if {$what eq "stick"} {
        if {hypot([lindex $args 0], [lindex $args 1]) > 0.35} { set Used pad }
        stick {*}$args
        return
    }
    set Used pad
    set does [dict get {X X Y Y A A B B LB dodge RB dodge LT blast RT blast MENU start VIEW back LEFT left RIGHT right UP up DOWN down} [lindex $args 0]]
    if {$what eq "down"} { press $does } else { release $does }
}

# --- choices, and where the game is -----------------------------------------------------------------------------

proc ::druginvaders::drive::sound {{on ""}} {
    if {$on ne ""} { ::druginvaders::sound::mute [expr {!$on}]; Tell sound }
    expr {![::druginvaders::sound::muted]}
}
proc ::druginvaders::drive::calm {{on ""}} {
    if {$on ne ""} { ::druginvaders::records::choose calm [expr {!!$on}]; Tell sound }
    ::druginvaders::records::choice calm 0
}
proc ::druginvaders::drive::gamepad {{on ""}} {
    if {$on ne ""} { if {$on} { ::druginvaders::pad::start } else { ::druginvaders::pad::stop } }
    ::druginvaders::pad::state
}
proc ::druginvaders::drive::state {} { variable State; return $State }

proc ::druginvaders::drive::status {} {
    variable State
    variable St
    variable Level
    set out [dict create state $State level $Level sound [sound] calm [calm] gamepad [gamepad]]
    if {$St ne ""} {
        foreach k {stage hearts score mult blast slots} { dict set out $k [dict get $St $k] }
        dict set out result [::druginvaders::rules::result $St]
    }
    return $out
}

package provide druginvaders::drive 0.1.0
