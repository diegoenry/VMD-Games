# kinesinrun::drive — the game's clock, its states and its keys. Each tick moves the game
# in steps of 1/120 s, sets the scene for a moment between two steps, and returns: VMD's
# own loop draws it (the arcade part clock, which says why).
#
# States: closed → title → running → (won) replay → result → title of the next …
#                     ↘ flyover ↗        ↘ (lost) result → running again
#
# What happens is told to the effects, the screen, the sound and whoever asked with on:
# a listener is a command called with {state <state>}, {tick}, or an event of the rules;
# {sound} when there is sound, or none any more.

package require Tcl 8.6-
package require vmdgames::hotkeys 0.1
package require vmdgames::arcade 0.1
foreach p {course rules track stage camera scene effects hud sound records} { package require kinesinrun::$p 0.1 }

namespace eval ::kinesinrun::drive {
    namespace export start stop press tick status on off calm sound
    variable HERE [file dirname [file dirname [file normalize [info script]]]]
    variable STEP $::kinesinrun::track::STEP
    variable FREEZE 0.08       ;# s the picture stands at a hit
    variable FLIGHT 6.0        ;# s of the first title; the later ones 2 s
    variable TOUR 13.0         ;# s of the flyover
    # the 3D window's keys taken while the game is open, and the command they run
    variable KEYS {Left Right Up Down a A d D w W j J m M s S f F p P v V n N c C Escape}
    variable KeyCommand ::kinesinrun::from_display
    variable Last 0            ;# the circuit played last
    variable S
    array set S {state closed}
}
::vmdgames::arcade::use clock ::kinesinrun::drive {
    TITLE "Kinesin Run"
    BACK {::kinesinrun::sound::stop ::kinesinrun::scene::clear ::kinesinrun::stage::putback {unset -nocomplain ::kinesinrun::drive::S(circuit)}}
    OFF {}
}
proc ::kinesinrun::drive::Calm {} { variable S; ::kinesinrun::effects::calm $S(calm) }

# An event of the rules: seen, written, heard, told. They only listen: none stops the run.
proc ::kinesinrun::drive::Happens {events {heard 1}} {
    variable S
    variable FREEZE
    foreach e $events {
        foreach cmd [list [list ::kinesinrun::effects::heard $e $S(st) $S(path)] [list ::kinesinrun::hud::heard $e] [list ::kinesinrun::sound::heard $e $S(st)]] {
            if {[catch $cmd err]} { ::vmdgames::arcade::say warning "Kinesin Run: [lindex $cmd 0] failed: $err" }
        }
        switch [lindex $e 0] {
            hit { if {!$S(calm)} { set S(freeze) $FREEZE } }
            lost { set S(cause) [lindex $e 1] }
            land { set S(squash) [expr {min(1.0, [lindex $e 1] / 13.0)}] }
        }
        if {$heard} { Tell {*}$e }
    }
}

# --- the states -----------------------------------------------------------------------------------

# The game opened at a circuit's title (0 to 5).
proc ::kinesinrun::drive::start {{n 0}} {
    variable S
    variable HERE
    variable FLIGHT
    variable KEYS
    variable KeyCommand
    variable Kept
    set c [::kinesinrun::course::circuit $n]
    if {$S(state) ne "closed"} { Title $c 2.0; return "" }
    array set S [list t 0.0 metre 0.0 last "" freeze 0.0 squash 0.0 flight $FLIGHT calm [::kinesinrun::records::choice calm 0]]
    if {[catch {
        ::kinesinrun::stage::on [file join $HERE art cytoplasm.jpg]
        ::kinesinrun::effects::reset
        Calm
        ::kinesinrun::effects::mols
        ::kinesinrun::hud::show
        if {[::vmdgames::hotkeys::able]} { set Kept [::vmdgames::hotkeys::take $KEYS $KeyCommand] }
        set ::kinesinrun::sound::Changed {::kinesinrun::drive::Tell sound}
        ::kinesinrun::sound::start
        Title $c $FLIGHT
    } err opts]} {
        GiveBack
        Tell state closed
        return -options $opts $err
    }
    Arm
    return ""
}

proc ::kinesinrun::drive::Title {c flight} {
    variable S
    variable Last
    set Last [dict get $c n]
    if {![info exists S(circuit)] || $S(circuit) ne $c || ![::kinesinrun::stage::has solid]} {
        set S(circuit) $c
        set S(path) [::kinesinrun::course::path $c]
        ::kinesinrun::scene::begin $c $S(path)
        ::kinesinrun::hud::route $c $S(path)
    }
    Fresh
    array set S [list flight $flight flown 0.0 waiting 0]
    ::kinesinrun::sound::leg 1
    To title
}

# The runner at the start line.
proc ::kinesinrun::drive::Fresh {} {
    variable S
    set st [::kinesinrun::rules::new $S(circuit)]
    array set S [list st $st was $st acc 0.0 freeze 0.0 squash 0.0 cause "" medal none new_best 0 track [::kinesinrun::track::new $st]]
    ::kinesinrun::effects::reset
    ::kinesinrun::camera::reset
}

proc ::kinesinrun::drive::Run {} {
    variable S
    Fresh
    if {$S(state) in {title flyover}} { ::kinesinrun::camera::tilted }
    set S(waiting) 0
    ::kinesinrun::sound::leg 1
    To running
    ::kinesinrun::hud::banner "LEG 1 / 4" 1.2
}

proc ::kinesinrun::drive::Ended {} {
    variable S
    set st $S(st)
    set S(medal) [::kinesinrun::rules::medal $st $S(circuit)]
    if {[dict get $st over] eq "won"} {
        set S(new_best) [::kinesinrun::records::add [dict get $S(circuit) n] [list score [dict get $st score] count [dict get $st count] medal $S(medal) life [dict get $st life]]]
        set S(end) $st
        foreach {S(at) S(to)} [::kinesinrun::track::moment $S(track)] break
        set S(from) $S(at)
        # (the last moments first: the fireworks of the delivery)
        set S(rest) 1.1
    } else { set S(rest) 0.7 }
    To [expr {[dict get $st over] eq "won" ? "replay" : "result"}]
}

proc ::kinesinrun::drive::Replay {} {
    variable S
    set S(rest) 0.0
    set S(st) [::kinesinrun::track::at $S(track) $S(circuit) $S(from)]
    set S(was) $S(st)
    set S(acc) 0.0
    ::kinesinrun::effects::reset
    ::kinesinrun::camera::reset
}
proc ::kinesinrun::drive::Result {} {
    variable S
    set S(st) $S(end)
    set S(was) $S(end)
    set S(rest) 0.0
    ::kinesinrun::sound::quiet
    To result
}

# --- keys -----------------------------------------------------------------------------------------

# A key by what it does: left right jump mega land boost go pause flyover sound calm.
proc ::kinesinrun::drive::press {key} {
    variable S
    variable FLIGHT
    if {$S(state) eq "closed"} { return "" }
    switch $key {
        sound { sound [::kinesinrun::sound::muted]; return "" }
        calm { calm [expr {!$S(calm)}]; return "" }
    }
    # (jumping or steering still, the player did not mean to leave what comes after the run)
    if {$key in {jump left right} && $S(state) in {replay result} && $S(since) < 0.6} { return "" }
    # J and Up go on wherever there is nothing to jump
    set go [expr {$key in {go jump}}]
    switch $S(state) {
        title - flyover {
            if {$go} {
                if {[::kinesinrun::scene::built] >= 1} { Run } else { set S(waiting) 1 }
            } elseif {$key in {left right}} { Choose $key } elseif {$key eq "flyover"} { Tour }
        }
        running {
            if {$key eq "pause"} {
                ::kinesinrun::sound::Play pause 0.5
                ::kinesinrun::sound::quiet
                To paused
            } elseif {$key in {left right jump mega land boost}} {
                foreach {S(st) events} [::kinesinrun::rules::press $S(st) $S(circuit) $key] break
                ::kinesinrun::track::key S(track) $key $events
                Happens $events
            }
        }
        paused {
            if {$go || $key eq "pause"} {
                ::kinesinrun::sound::leg [expr {[dict get $S(st) life] == 1 ? 1 : 1 + int([dict get $S(st) s] / [dict get $S(circuit) span])}]
                To running
            }
        }
        replay { if {$go} Result }
        result {
            if {$go} {
                if {[dict get $S(st) over] eq "won"} { Title [::kinesinrun::course::circuit [expr {([dict get $S(circuit) n] + 1) % 6}]] 2.0 } else Run
            } elseif {$key in {left right}} { Choose $key }
        }
    }
    return ""
}
proc ::kinesinrun::drive::Choose {key} {
    variable S
    Title [::kinesinrun::course::circuit [expr {([dict get $S(circuit) n] + ($key eq "left" ? 5 : 1)) % 6}]] 2.0
}
proc ::kinesinrun::drive::Tour {} {
    variable S
    foreach {w h} [display get size] break
    set S(box) [::kinesinrun::camera::bounds $S(path) [dict get $S(circuit) length] [expr {double(max(1, $w)) / max(1, $h)}]]
    set S(flown) 0.0
    set S(metre) 0.0
    To flyover
}

# --- the time -------------------------------------------------------------------------------------

proc ::kinesinrun::drive::Tick {dt} {
    variable S
    variable STEP
    variable TOUR
    set S(t) [expr {$S(t) + $dt}]
    set S(since) [expr {$S(since) + $dt}]
    set S(squash) [expr {$S(squash) * exp(-$dt / 0.07)}]
    ::kinesinrun::scene::work 8
    if {$S(waiting) && [::kinesinrun::scene::built] >= 1} Run
    set moving 0.0
    switch $S(state) {
        title { set S(flown) [expr {$S(flown) + $dt}] }
        flyover {
            set S(flown) [expr {$S(flown) + $dt}]
            if {$S(flown) >= $TOUR} { set S(flown) $S(flight); To title }
        }
        running {
            # a hit holds the picture for a moment: that time is not played
            set held [expr {min($S(freeze), $dt)}]
            set S(freeze) [expr {$S(freeze) - $held}]
            set moving [expr {$dt - $held}]
        }
        replay - result {
            if {$S(rest) > 0} {
                set S(rest) [expr {$S(rest) - $dt}]
                if {$S(rest) <= 0 && $S(state) eq "replay"} Replay
            } elseif {$S(state) eq "replay"} { set moving $dt }
        }
    }
    set S(acc) [expr {$S(acc) + $moving}]
    while {$S(acc) >= $STEP && $S(state) in {running replay}} {
        set S(acc) [expr {$S(acc) - $STEP}]
        set S(was) $S(st)
        if {$S(state) eq "running"} {
            foreach {S(st) events} [::kinesinrun::rules::step $S(st) $S(circuit) $STEP] break
            ::kinesinrun::track::stepped S(track) $S(st) $events
            if {[llength $events]} { Happens $events }
            if {[dict get $S(st) over] ne ""} { Ended; break }
            if {$S(freeze) > 0} { set S(acc) 0.0; break }
        } else {
            if {$S(at) >= $S(to)} { Result; break }
            foreach {S(st) events} [::kinesinrun::track::next $S(track) $S(circuit) $S(st) $S(at)] break
            incr S(at)
            if {[llength $events]} { Happens $events 0 }
        }
    }
    Draw $dt
}

# A state part of the way from one step to the next.
proc ::kinesinrun::drive::Between {a b part} {
    foreach k {s x y} { dict set b $k [expr {[dict get $a $k] + $part * ([dict get $b $k] - [dict get $a $k])}] }
    return $b
}

proc ::kinesinrun::drive::Draw {dt} {
    variable S
    variable STEP
    variable TOUR
    set shown $S(st)
    if {$S(state) in {running replay paused}} { set shown [Between $S(was) $S(st) [expr {min(1.0, $S(acc) / $STEP)}]] }
    if {$S(state) ne "paused"} { ::kinesinrun::effects::step $dt $shown $S(path) }
    set s [dict get $shown s]
    set fog {34 100}
    switch $S(state) {
        title { set pose [::kinesinrun::camera::flight $S(path) $S(flown) $S(flight)] }
        flyover {
            set pose [::kinesinrun::camera::tour $S(path) [dict get $S(circuit) length] $S(box) $S(flown) $TOUR]
            set S(metre) [dict get $pose metre]
            set s ""
            set fog {900 2400}
        }
        replay - result {
            if {$S(state) eq "replay" && $S(rest) <= 0} {
                set pose [::kinesinrun::camera::side $S(path) $shown [expr {double($S(at) - $S(from)) / max(1, $S(to) - $S(from))}]]
            } else { set pose [::kinesinrun::camera::chase $S(path) $shown $dt] }
        }
        paused { set pose [::kinesinrun::camera::chase $S(path) $shown 0.0] }
        default { set pose [::kinesinrun::camera::chase $S(path) $shown $dt] }
    }
    if {![info exists S(fog)] || $S(fog) ne $fog || $S(state) in {title flyover}} {
        set S(fog) $fog
        ::kinesinrun::stage::clips 0.05 [expr {$s eq "" ? 2400 : 130}]
        ::kinesinrun::stage::fog {*}$fog
    }
    ::kinesinrun::scene::show $s
    set seen $shown
    if {$S(state) eq "flyover"} {
        set from [expr {max(0.0, $S(metre) - 20)}]
        set seen [dict replace $shown s $from next [Ahead $from]]
    }
    ::kinesinrun::scene::objects $seen $S(circuit) $S(path) $S(t)
    ::kinesinrun::scene::runner $shown $S(circuit) $S(t) $S(squash)
    ::kinesinrun::effects::paint $pose
    ::kinesinrun::scene::look $pose [::kinesinrun::effects::mols]
    set flash 0.0
    if {$S(state) ne "paused"} { set flash [::kinesinrun::effects::flash] }
    ::kinesinrun::hud::paint [dict merge [status] [dict create s [dict get $shown s] x [dict get $shown x] y [dict get $shown y]]] $dt \
        $flash [::kinesinrun::effects::flash_hue]
}
# The first object after a metre.
proc ::kinesinrun::drive::Ahead {d} {
    variable S
    set i 0
    foreach e [dict get $S(circuit) events] { if {[lindex $e 0] >= $d} break; incr i }
    return $i
}

# --- what is so -----------------------------------------------------------------------------------

proc ::kinesinrun::drive::status {} {
    variable S
    if {$S(state) eq "closed"} { return {state closed} }
    set n [dict get $S(circuit) n]
    foreach {fact source} [::kinesinrun::course::fact $n] break
    set sound off
    if {[::kinesinrun::sound::state] in {off failed}} { set sound none } elseif {![::kinesinrun::sound::muted]} { set sound on }
    dict merge $S(st) [dict create state $S(state) circuit $S(circuit) fact "$fact ($source)" next_up [::kinesinrun::rules::next_up $S(st) $S(circuit)] \
        best [::kinesinrun::records::best $n] medal $S(medal) new_best $S(new_best) built [::kinesinrun::scene::built] \
        metre $S(metre) calm $S(calm) waiting $S(waiting) cause $S(cause) \
        sound $sound]
}

package provide kinesinrun::drive 0.1.0
