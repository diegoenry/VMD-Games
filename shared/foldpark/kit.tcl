# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::kit — what FoldPark and RaceTrack do alike around VMDKit: its errors said as the
# game's own, a molecule found by what the user wrote, a build run as a job with its
# progress in the toolbar, and a timer's step. (Plain Tcl and VMDKit; nothing of the
# website's.)

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require vmdkit::spec

namespace eval ::foldpark::kit {}

# A kit error from a check, raised as the game's: {GAME KIND}, the same words. The script
# runs where the caller's caller is: a game's Rethrow {script} is
#   uplevel 1 [list ::foldpark::kit::as RACETRACK $script]
proc ::foldpark::kit::as {game script} {
    try {
        uplevel 1 $script
    } trap {VMDKIT} {msg opts} {
        set kind [lindex [dict get $opts -errorcode] 2]
        if {$kind ni {USAGE VALUE STATE}} { set kind VALUE }
        return -code error -errorcode [list $game $kind] $msg
    }
}

# The molecule a spec names: top, a number, or a name as VMD gives it, spaces and all (the
# kit's lookup compares the name braced); else the kit's lookup, its errors the game's and
# named by the game's call.
proc ::foldpark::kit::molid {game spec call} {
    if {[string trim $spec] ni {"" top} && ![string is integer -strict [string trim $spec]]} {
        foreach x [molinfo list] {
            if {[lindex [molinfo $x get name] 0] eq $spec} { return $x }
        }
    }
    try {
        as $game { set m [vmdkit vmd molid $spec] }
    } trap [list $game] {msg opts} {
        return -options $opts [string map [list "vmdkit vmd molid:" "$call:"] $msg]
    }
    return $m
}

# A game's build run as a job of the kit's, from its window: its progress in the toolbar tb,
# and said (a command) called at its end with "" when it is built, else with what to say.
# ns is the game's namespace (its BUILD, Rethrow and Build), command its name.
proc ::foldpark::kit::build {ns command host argv tb said} {
    package require vmdkit::job
    package require vmdkit::toolbar
    vmdkit toolbar progress $tb busy -text "Building…"
    vmdkit job start [list ::foldpark::kit::BuildWork $ns $command $argv] -host $host -label "$host build" \
        -progress [list ::foldpark::kit::BuildProgress $tb] -done [list ::foldpark::kit::Built $tb $said]
}
proc ::foldpark::kit::BuildWork {ns command argv} {
    set P [${ns}::Rethrow [list vmdkit spec values [set ${ns}::BUILD] $argv -call "$command build"]]
    ${ns}::Build $P {vmdkit job tick}
}
proc ::foldpark::kit::BuildProgress {tb done total} {
    if {![winfo exists $tb] || $total <= 0} return
    vmdkit toolbar progress $tb [expr {double($done) / $total}] -text "Building…"
}
proc ::foldpark::kit::Built {tb said status} {
    if {[winfo exists $tb]} { vmdkit toolbar progress $tb "" -text "" }
    set text ""
    switch -- [dict get $status state] {
        done {}
        stopped { set text "Build stopped." }
        default {
            set text [dict get $status error]
            if {$text eq ""} { set text "The build failed." }
        }
    }
    {*}$said $text
}

# Those who listen to a namespace of a game: on (a command; gives a token), off (a token;
# 1 when it was listening) and Told (what is said: each listener is called with it, and one
# that fails is said in the console, as who's). The namespace has Listeners, a dict, and
# NextListener, 0.
proc ::foldpark::kit::listeners {ns prefix who} {
    proc ${ns}::on {cmd} [string map [list @P@ $prefix] {
        variable Listeners
        variable NextListener
        set token @P@[incr NextListener]
        dict set Listeners $token $cmd
        return $token
    }]
    proc ${ns}::off {token} {
        variable Listeners
        set was [dict exists $Listeners $token]
        dict unset Listeners $token
        return $was
    }
    proc ${ns}::Told {args} [string map [list @WHO@ [list [list $who]]] {
        variable Listeners
        dict for {token cmd} $Listeners {
            if {[catch {{*}$cmd {*}$args} err]} { vmdkit log error "[lindex @WHO@ 0] failed: $err" }
        }
    }]
}

# A timer's step: the seconds since its last, 0.1 at most, the time of the last (the
# caller's variable, ms) being now from here on.
proc ::foldpark::kit::since {lastVar} {
    upvar 1 $lastVar last
    set now [clock milliseconds]
    set dt [expr {min(0.1, max(0.0, ($now - $last) / 1000.0))}]
    set last $now
    return $dt
}

package provide foldpark::kit 0.1.0
