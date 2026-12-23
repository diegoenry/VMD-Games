# odyssey::drive — the game's clock, its states and its keys. Each tick moves the game in
# steps of 1/120 s, sets the scene for a moment between two steps, and returns: VMD's own
# loop draws it (the arcade part clock, which says why).
#
# States: closed → title → flight → card → flight … → (home) replay → result → title
#                    flight ⇄ paused      flight → scene (Kite is found) → flight
#         title, flight, paused, card or result → lab → back (a flight is paused meanwhile)
#
# What happens is told to the effects, the screen, the sound and whoever asked with on: a
# listener is a command called with {state <state>}, {tick}, or an event of the rescue; also
# {pad <state>} for the controller; shrink, grow and noair, for the way into the red cell,
# out of it, or not into it; {sound} when there is sound, or none any more.

package require Tcl 8.6-
package require vmdkit
vmdkit need Odyssey 1.9
package require vmdgames::hotkeys 0.1
package require vmdgames::arcade 0.1
foreach p {rescue track stage camera world lab effects hud story sound records pad} { package require odyssey::$p 0.1 }

namespace eval ::odyssey::drive {
    namespace export start stop press tick status on off calm sound gamepad
    variable STEP $::odyssey::track::STEP
    variable FREEZE 0.08       ;# s the picture stands at a hit
    variable SCENE 4.0         ;# s of the scene in which Kite is found
    variable AGAIN 0.45        ;# s a card stands before a key can pass it: it was meant for the flight
    variable SLOW 0.026        ;# s a picture: from here on the crowd is thinned
    # the 3D window's keys taken while the game is open, and the command they run
    variable KEYS {Left Right Up Down d D f F b B g G p P i I n N c C 1 2 3 Escape}
    variable KeyCommand ::odyssey::from_display
    variable Kept ""
    variable Last 1            ;# the difficulty flown last
    variable Told 0            ;# facts told so far
    variable Pads off          ;# the controller's state, as it was said last
    variable S
    array set S {state closed}
}
::vmdgames::arcade::use clock ::odyssey::drive {TITLE Odyssey}

# Events of the rescue: seen, written, heard, told. They only listen: none stops the game.
# shown 0: they are the replay's, whose music is Kite's to the end.
proc ::odyssey::drive::Happens {events {shown 1}} {
    variable S
    variable FREEZE
    foreach e $events {
        set st [dict get $S(run) st]
        set inside [expr {[::odyssey::world::part $st] >= 0.5}]
        set music $st
        if {!$shown} { dict set music towing 1 }
        foreach cmd [list [list ::odyssey::effects::heard $e $st $inside] [list ::odyssey::hud::heard $e $st] [list ::odyssey::sound::heard $e $music]] {
            if {!$shown && [string match ::odyssey::hud* $cmd]} continue
            if {[catch $cmd err]} { vmdkit log warning "Odyssey: [lindex $cmd 0] failed: $err" }
        }
        switch [lindex $e 0] {
            took { ::odyssey::world::took $st [lindex $e 2] }
            decoy { ::odyssey::world::took $st [lindex $e 1] }
            hit { if {!$S(calm)} { set S(freeze) $FREEZE } }
        }
        if {!$shown} continue
        switch [lindex $e 0] {
            begins { Leg }
            took { if {[lindex $e 1] eq "kite"} { To scene } }
            fork { if {[dict get $st course] == 2 && ![dict get $st made]} { Happens noair } }
            again { set S(pace) 0.0; To card }
            leg { if {[dict get $S(run) at] eq "card"} { To card } }
            home { Home }
        }
        Tell {*}$e
        if {$S(state) eq "closed"} return
    }
}

# --- the states -----------------------------------------------------------------------------------

proc ::odyssey::drive::To {state} {
    variable S
    set S(state) $state
    set S(since) 0.0
    Tell state $state
}

# The game opened at its title, at a difficulty (0 1 2); the seed says how the legs are laid.
proc ::odyssey::drive::start {{level ""} {seed ""}} {
    variable S
    variable Kept
    variable KEYS
    variable KeyCommand
    variable Last
    if {$level eq ""} { set level $Last }
    if {$S(state) ne "closed"} {
        if {$S(state) eq "lab"} Leave
        Title $level $seed
        return ""
    }
    array set S [list t 0.0 last "" freeze 0.0 veil 1.0 calm [::odyssey::records::choice calm 0] slow {} fact 0 lost 0]
    if {[catch {
        ::odyssey::stage::begin
        ::odyssey::effects::reset
        Calm
        ::odyssey::effects::mols
        ::odyssey::hud::begin
        ::odyssey::world::begin
        if {[::vmdgames::hotkeys::able]} { set Kept [::vmdgames::hotkeys::take $KEYS $KeyCommand] }
        set ::odyssey::sound::Changed {::odyssey::drive::Tell sound}
        ::odyssey::sound::start
        Title $level $seed
    } err opts]} {
        GiveBack
        Tell state closed
        return -options $opts $err
    }
    Arm
    return ""
}

# The title is the practice: a stretch of the vessel with nothing in it.
proc ::odyssey::drive::Title {level seed} {
    variable S
    variable Last
    set Last $level
    if {$seed eq ""} { set seed [::odyssey::rescue::deal] }
    set run [::odyssey::rescue::new $level $seed]
    set S(seed) $seed
    dict set run st events {}
    dict set run st length 1e9
    array set S [list run $run waiting 0 tracks {} medal none new_best 0 lost 0]
    Fresh
    ::odyssey::sound::leg 1
    To title
}
proc ::odyssey::drive::Practice {run} {
    foreach {k v} {lives 3 crashes 0 guard 0 over "" reason "" air 30.0} { dict set run st $k $v }
    return $run
}

# What is shown begins anew with the state of now.
proc ::odyssey::drive::Fresh {} {
    variable S
    array set S [list was [dict get $S(run) st] acc 0.0 freeze 0.0 coast 0.0 pace 1.0 part [::odyssey::world::part [dict get $S(run) st]]]
    ::odyssey::world::fresh
    ::odyssey::effects::reset
    ::odyssey::camera::reset
}

proc ::odyssey::drive::Go {} {
    variable S
    set S(waiting) 0
    set S(tracks) {}
    lassign [::odyssey::rescue::Begin [::odyssey::rescue::new [dict get $S(run) level] $S(seed)]] S(run) said
    Happens $said
}

# A leg begins. Of the tracks the last two legs' are kept, one flown again only as it was
# flown last.
proc ::odyssey::drive::Leg {} {
    variable S
    set i [dict get $S(run) index]
    set S(tracks) [dict filter $S(tracks) script {n t} { expr {$n == $i - 1} }]
    dict set S(tracks) $i [::odyssey::track::new $S(run)]
    Fresh
    # (the haze opens on it)
    set S(veil) 0.12
    ::odyssey::sound::leg [::odyssey::sound::layers $i [dict get $S(run) st towing]]
    To flight
}

proc ::odyssey::drive::Home {} {
    variable S
    variable Told
    set run $S(run)
    set S(medal) [::odyssey::rescue::medal $run]
    set S(new_best) [::odyssey::records::add [dict get $run level] [list score [dict get $run bank] medal $S(medal) route [dict get $run branch] retries [dict get $run retries]]]
    set S(end) $run
    set S(fact) $Told
    incr Told
    set tracks [dict values $S(tracks)]
    lassign [::odyssey::track::best $tracks] which S(at) S(to)
    set S(from) $S(at)
    set S(track) [lindex $tracks $which]
    # (both ships in the vessel first)
    set S(rest) 2.2
    To replay
}
proc ::odyssey::drive::Replay {} {
    variable S
    set S(rest) 0.0
    set S(run) [::odyssey::track::at $S(track) {} $S(from)]
    Fresh
    ::odyssey::world::passed [dict get $S(run) st]
    set S(veil) 0.12
}
proc ::odyssey::drive::Result {} {
    variable S
    set S(run) $S(end)
    Fresh
    ::odyssey::world::passed [dict get $S(run) st]
    set S(rest) 0.0
    To result
}

# The game closed, VMD as it was found. (Also after the user deleted its molecules.)
proc ::odyssey::drive::stop {} {
    variable S
    ::odyssey::pad::stop
    if {$S(state) eq "closed"} return
    GiveBack
    Tell state closed
    return ""
}
# All that was taken given back, whatever of it was: also after a start that failed.
proc ::odyssey::drive::GiveBack {} {
    variable S
    variable After
    variable Kept
    set S(state) closed
    if {$After ne ""} { after cancel $After; set After "" }
    set keys $Kept
    set Kept ""
    foreach cmd [list [list ::vmdgames::hotkeys::put_back $keys] ::odyssey::pad::stop ::odyssey::sound::stop ::odyssey::world::clear ::odyssey::stage::putback] {
        if {[catch $cmd err]} { vmdkit log error "Odyssey: $cmd: $err" }
    }
}

# --- keys -----------------------------------------------------------------------------------------

# A key by what it does: left right up down act faster slower focus, go, pause, 1 2 3,
# lab, sound, calm.
proc ::odyssey::drive::press {key} {
    variable S
    variable AGAIN
    if {$S(state) eq "closed"} { return "" }
    switch $key {
        sound { sound [::odyssey::sound::muted]; return "" }
        calm { calm [expr {!$S(calm)}]; return "" }
    }
    set go [expr {$key in {go act}}]
    if {$S(state) eq "lab"} {
        if {$key in {go lab pause}} { Leave } else { ::odyssey::lab::press $key }
        return ""
    }
    if {$key eq "lab"} { Enter; return "" }
    # (what was meant for the flight passes nothing that comes after it)
    if {$S(state) in {scene card replay result} && $S(since) < $AGAIN} { return "" }
    switch $S(state) {
        title {
            if {$go} {
                if {[::odyssey::world::built] >= 1} { Go } else { set S(waiting) 1; Tell state title }
            } elseif {$key in {1 2 3}} { Title [expr {$key - 1}] $S(seed) } elseif {$key in {left right up down faster slower}} { Steer $key }
        }
        flight {
            if {$key eq "pause"} {
                ::odyssey::sound::Play pause 0.5
                ::odyssey::sound::quiet
                To paused
            } elseif {$key ni {1 2 3}} { Steer $key }
        }
        paused {
            if {$go || $key eq "pause"} {
                set S(lost) 0
                ::odyssey::sound::leg [::odyssey::sound::layers [dict get $S(run) index] [dict get $S(run) st towing]]
                To flight
            }
        }
        scene { if {$key ne "pause"} { To flight } }
        card {
            if {$go} {
                lassign [::odyssey::rescue::press $S(run) go] S(run) said
                Happens $said
            }
        }
        replay { if {$go} Result }
        result { if {$go} { Title [dict get $S(run) level] "" } elseif {$key in {1 2 3}} { Title [expr {$key - 1}] "" } }
    }
    return ""
}
proc ::odyssey::drive::Steer {key} {
    variable S
    lassign [::odyssey::rescue::press $S(run) $key] S(run) said
    if {$S(state) eq "flight"} { Tracked key $key $said }
    Happens $said
}
# Written down for the replay: a key, or a step.
proc ::odyssey::drive::Tracked {what args} {
    variable S
    set i [dict get $S(run) index]
    dict update S(tracks) $i t {
        if {$what eq "key"} { ::odyssey::track::key t [lindex $args 0] [::odyssey::track::told [lindex $args 1]] } \
            else { ::odyssey::track::stepped t $S(run) [::odyssey::track::told [lindex $args 0]] }
    }
}

# The lab, once all is built, and back to where it was entered from.
proc ::odyssey::drive::Enter {} {
    variable S
    if {$S(state) ni {title flight paused card result} || [::odyssey::world::built] < 1} return
    set S(back) $S(state)
    if {$S(state) eq "flight"} { ::odyssey::sound::quiet; set S(back) paused }
    ::odyssey::lab::enter
    ::odyssey::world::away
    To lab
}
proc ::odyssey::drive::Leave {} {
    variable S
    ::odyssey::lab::leave
    ::odyssey::world::again
    To $S(back)
}

# The controller: on (1) or off (0); without a value, its state.
proc ::odyssey::drive::gamepad {{on ""}} {
    if {$on ne ""} {
        set ::odyssey::pad::Press ::odyssey::drive::press
        set ::odyssey::pad::Changed ::odyssey::drive::Pad
        if {$on} ::odyssey::pad::start else ::odyssey::pad::stop
    }
    ::odyssey::pad::state
}
proc ::odyssey::drive::Pad {state} {
    variable S
    variable Pads
    if {$state ne "connected"} ::odyssey::pad::let_go
    if {$S(state) in {flight scene} && $Pads eq "connected"} {
        if {$S(state) eq "scene"} { To flight }
        press pause
        set S(lost) 1
    }
    set Pads $state
    Tell pad $state
}

# Sound, calm: on (1) or off (0), kept for the next time; without a value, which it is.
proc ::odyssey::drive::sound {{on ""}} {
    variable S
    if {$on ne ""} { ::odyssey::sound::mute [expr {!$on}]; Tell state $S(state) }
    expr {![::odyssey::sound::muted]}
}
proc ::odyssey::drive::calm {{on ""}} {
    variable S
    if {$on ne ""} {
        ::odyssey::records::choose calm [expr {!!$on}]
        set S(calm) [expr {!!$on}]
        Calm
        Tell state $S(state)
    }
    ::odyssey::records::choice calm 0
}
proc ::odyssey::drive::Calm {} { variable S; ::odyssey::effects::calm $S(calm); ::odyssey::world::calm $S(calm) }

# --- the time -------------------------------------------------------------------------------------

proc ::odyssey::drive::Tick {dt} {
    variable S
    variable STEP
    variable SCENE
    set S(t) [expr {$S(t) + $dt}]
    set S(since) [expr {$S(since) + $dt}]
    set S(veil) [expr {min(1.0, $S(veil) + $dt / 0.7)}]
    ::odyssey::world::work 8
    if {$S(waiting) && [::odyssey::world::built] >= 1} Go
    Watch $dt
    set moving 0.0
    switch $S(state) {
        title { set moving $dt }
        flight {
            # a hit holds the picture for a moment: that time is not played
            set held [expr {min($S(freeze), $dt)}]
            set S(freeze) [expr {$S(freeze) - $held}]
            set moving [expr {$dt - $held}]
        }
        scene { if {$S(since) >= $SCENE} { To flight } }
        card - result { Coast $dt }
        replay {
            if {$S(rest) > 0} {
                Coast $dt
                set S(rest) [expr {$S(rest) - $dt}]
                if {$S(rest) <= 0} Replay
            } else { set moving $dt }
        }
    }
    set S(acc) [expr {$S(acc) + $moving}]
    while {$S(acc) >= $STEP && $S(state) in {title flight replay}} {
        set S(acc) [expr {$S(acc) - $STEP}]
        set S(was) [dict get $S(run) st]
        switch $S(state) {
            title {
                lassign [::odyssey::rescue::step $S(run) $STEP] S(run) said
                set S(run) [Practice $S(run)]
            }
            flight {
                lassign [::odyssey::rescue::step $S(run) $STEP] S(run) said
                Tracked step $said
                Passage
                if {[llength $said]} { Happens $said }
                if {$S(freeze) > 0} { set S(acc) 0.0; break }
            }
            replay {
                if {$S(at) >= $S(to)} { Result; break }
                lassign [::odyssey::track::next $S(track) {} $S(run) $S(at)] S(run) said
                incr S(at)
                # (its end, the card and the way home were told already)
                Happens [lmap e $said { if {[lindex $e 0] in {leg home done begins again beat airlow}} continue; set e }] 0
            }
        }
    }
    if {$S(state) eq "lab"} {
        ::odyssey::lab::step $dt
        ::odyssey::lab::show
        ::odyssey::hud::paint [status] $dt
        return
    }
    ::odyssey::sound::dimmed [expr {$S(state) eq "flight" && [dict get $S(run) focus] > 0}]
    Draw $dt
}

# After a leg Finch flies on behind the card; after a lost one the view stands.
proc ::odyssey::drive::Coast {dt} {
    variable S
    set S(coast) [expr {$S(coast) + $dt * $S(pace) * 3.4}]
    dict set S(run) st seconds [expr {[dict get $S(run) st seconds] + $dt}]
    dict set S(run) st throttle 1.0
    set S(was) [dict get $S(run) st]
}

# The way into the cell, or out of it, begins: said once.
proc ::odyssey::drive::Passage {} {
    variable S
    set st [dict get $S(run) st]
    set part [::odyssey::world::part $st]
    if {$S(part) == 0 && $part > 0 && [dict get $st course] == 2} { Happens shrink }
    if {$S(part) == 1 && $part < 1 && [dict get $st course] == 6} { Happens grow }
    set S(part) $part
}

# The pictures timed: when half of the last 50 took long, inside the crowd, its second layer
# goes. (0.1 s is no picture's time but a gap, or a window that is not in view.)
proc ::odyssey::drive::Watch {dt} {
    variable S
    variable SLOW
    if {$S(state) ne "flight" || $::odyssey::cell::Thin || $dt >= 0.099 || [::odyssey::world::part [dict get $S(run) st]] < 1} { set S(slow) {}; return }
    lappend S(slow) $dt
    if {[llength $S(slow)] < 50} return
    if {[lindex [lsort -real $S(slow)] 25] > $SLOW} {
        set ::odyssey::cell::Thin 1
        vmdkit log info "Odyssey: the pictures take long here, so the crowd is shown thinner"
    }
    set S(slow) {}
}

# A state part of the way from one step to the next.
proc ::odyssey::drive::Between {a b part} {
    foreach k {s x y seconds} { dict set b $k [expr {[dict get $a $k] + $part * ([dict get $b $k] - [dict get $a $k])}] }
    return $b
}

proc ::odyssey::drive::Draw {dt} {
    variable S
    variable STEP
    set run $S(run)
    set shown [dict get $run st]
    if {$S(state) in {title flight replay paused scene}} { set shown [Between $S(was) $shown [expr {min(1.0, $S(acc) / $STEP)}]] }
    if {$S(coast) > 0} { dict set shown s [expr {[dict get $shown s] + $S(coast)}] }
    set playing [expr {$S(state) eq "replay" && $S(rest) <= 0}]
    set part [::odyssey::world::part $shown]
    if {$S(state) ne "paused"} {
        # how much rushes by: a boost, the way in, the way out
        set swift [expr {max(0.0, [dict get $shown throttle] - 1.15) + ($part > 0 && $part < 1)}]
        set focus [expr {$S(state) eq "flight" && [dict get $run focus] > 0}]
        ::odyssey::effects::step $dt $shown [expr {min(1.0, $swift) * ($S(state) in {flight title} || $playing)}] $focus
        ::odyssey::stage::cool $focus
        ::odyssey::world::pass $dt
    }
    ::odyssey::camera::fast [expr {[dict get $shown throttle] > 1.15 || ($part > 0 && $part < 1)}]
    set back 8.0
    if {$playing} {
        set pose [::odyssey::camera::ahead $shown [expr {double($S(at) - $S(from)) / max(1, $S(to) - $S(from))}]]
        set back 40.0
    } elseif {$S(state) eq "scene" && !$S(calm)} {
        variable SCENE
        set pose [::odyssey::camera::round $shown [expr {$S(since) / $SCENE}]]
        set back 30.0
    } else { set pose [::odyssey::camera::chase $shown [expr {$dt * ($S(state) ne "paused")}]] }
    if {$S(state) eq "title"} {
        # (lower, so that Finch is seen over the words: the arrows can be tried here)
        dict set pose eye [lmap e [dict get $pose eye] u [dict get $pose up] { expr {$e - 1.05 * $u} }]
    }
    ::odyssey::world::veil $S(veil)
    ::odyssey::world::show $shown $pose $S(t) $back
    ::odyssey::effects::paint $pose
    foreach m [::odyssey::effects::mols] { ::odyssey::stage::put $m {0 0 0} }
    set flash 0.0
    if {$S(state) ne "paused"} { set flash [::odyssey::effects::flash] }
    ::odyssey::hud::paint [status] $dt $flash [::odyssey::effects::flash_hue]
}

# --- what is so -----------------------------------------------------------------------------------

proc ::odyssey::drive::status {} {
    variable S
    if {$S(state) eq "closed"} { return {state closed} }
    set sound off
    if {[::odyssey::sound::state] in {off failed}} { set sound none } elseif {![::odyssey::sound::muted]} { set sound on }
    lassign [::odyssey::story::fact $S(fact)] fact source
    set run $S(run)
    dict merge [dict get $run st] [dict remove $run st] [dict create state $S(state) inside [expr {[::odyssey::world::part [dict get $run st]] >= 0.5}] \
        scene $S(since) best [::odyssey::records::best [dict get $run level]] medal $S(medal) new_best $S(new_best) \
        built [::odyssey::world::built] calm $S(calm) waiting $S(waiting) sound $sound gamepad [::odyssey::pad::state] lost $S(lost) lab [::odyssey::lab::status] fact "$fact ($source)"]
}

package provide odyssey::drive 0.1.0
