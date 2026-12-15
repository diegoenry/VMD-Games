# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::guide — the guided tour, as the website's guidedRide.js runs it:
# a stop is visited paused (wide, in the overview camera, at the first,
# contact and last stops; from the chase camera otherwise), Ride ▶ rides on
# to the next stop and it is visited when the cart reaches it, Skip goes
# there at once, a contact stop's partner can be jumped to and back.
#
# It drives the player (pause_ride, seek_to, camera, resume, board) and the
# scene's pair line, and hears the player's ticks (player::on).

package require Tcl 8.6-
package require vmdkit
package require foldpark::track 0.1
package require foldpark::tour 0.1
package require foldpark::scene 0.1
package require foldpark::player 0.1

namespace eval ::foldpark::guide {
    variable Stops {}
    variable Index 0
    variable Partner 0
    variable Target -1
    variable Active 0
    variable Heard ""
    variable Listeners [dict create]
    variable NextListener 0
}

# Where the tour is: {active index count partner target stop}.
proc ::foldpark::guide::state {} {
    variable Stops
    variable Index
    variable Partner
    variable Target
    variable Active
    set stop ""
    if {$Active} { set stop [lindex $Stops $Index] }
    dict create active $Active index $Index count [llength $Stops] partner $Partner target $Target stop $stop
}

# Start the tour at stop number (from 1), on its partner when partner is 1.
proc ::foldpark::guide::start {{number 1} {partner 0}} {
    variable Stops
    variable Active
    variable Heard
    set track [::foldpark::player::track]
    if {$track eq ""} {
        return -code error -errorcode {FOLDPARK STATE} "foldpark tour: no track is built: run foldpark build first"
    }
    if {![string is integer -strict $number]} {
        return -code error -errorcode {FOLDPARK USAGE} "foldpark tour start \"$number\": the stop's number, from 1"
    }
    if {![string is boolean -strict $partner]} {
        return -code error -errorcode {FOLDPARK USAGE} "foldpark tour start $number \"$partner\": the partner, 1 or 0"
    }
    set Stops [::foldpark::tour::stops $track]
    if {[llength $Stops] < 2} {
        end
        ::foldpark::player::resume
        return ""
    }
    set Active 1
    if {$Heard eq ""} { set Heard [::foldpark::player::on ::foldpark::guide::Heard] }
    if {[dict get [::foldpark::player::status] state] eq "built"} { ::foldpark::player::board }
    set i [expr {$number - 1}]
    if {$i < 0 || $i >= [llength $Stops]} { set i 0 }
    visit $i [expr {$partner && [dict get [lindex $Stops $i] partnerU] ne ""}]
    return ""
}

# A residue's guide atom (Å) at the place u of the track.
proc ::foldpark::guide::Point {track u} {
    set r [lindex [dict get $track residues] [dict get [::foldpark::track::sample $track $u] meta resIdx]]
    list [dict get $r x] [dict get $r y] [dict get $r z]
}

# Visit stop i (from 0), on its partner when other is 1.
proc ::foldpark::guide::visit {i {other 0}} {
    variable Stops
    variable Index
    variable Partner
    variable Target
    if {$i < 0 || $i >= [llength $Stops]} return
    set stop [lindex $Stops $i]
    set camera [dict get [::foldpark::player::status] camera]
    set switchingPair [expr {$Index == $i && $Partner != $other && $camera eq "overview"}]
    set Index $i
    set Partner $other
    set Target -1
    ::foldpark::player::pause_ride
    set last [expr {$i == [llength $Stops] - 1}]
    set hasPair [expr {[dict get $stop partnerU] ne ""}]
    if {$hasPair} {
        set track [::foldpark::player::track]
        set a [Point $track [dict get $stop u]]
        set b [Point $track [dict get $stop partnerU]]
        if {$other} {
            ::foldpark::scene::pair $b $a
        } else {
            ::foldpark::scene::pair $a $b
        }
    } else {
        ::foldpark::scene::pair ""
    }
    if {!$switchingPair} {
        if {$i == 0 || $hasPair || $last} {
            ::foldpark::player::camera overview
        } else {
            ::foldpark::player::camera chase
        }
    }
    if {$other} {
        ::foldpark::player::seek_to [dict get $stop partnerU]
    } else {
        ::foldpark::player::seek_to [dict get $stop u]
    }
    Tell
    return ""
}

proc ::foldpark::guide::next {} { variable Index; visit [expr {$Index + 1}] }
proc ::foldpark::guide::back {} { variable Index; visit [expr {$Index - 1}] }

# Ride ▶: ride on to the next stop (after the last, the tour ends and the
# ride goes on).
proc ::foldpark::guide::travel {} {
    variable Stops
    variable Index
    variable Partner
    variable Target
    if {[llength $Stops] == 0} return
    # already on the way (paused since): go on toward the same stop, as the
    # website's setPlaying(true) does
    if {$Target >= 0} {
        ::foldpark::player::resume
        return ""
    }
    if {$Partner} { ::foldpark::player::seek_to [dict get [lindex $Stops $Index] u] }
    set Target [expr {$Index + 1}]
    if {$Target >= [llength $Stops]} {
        end
        ::foldpark::player::resume
        return ""
    }
    ::foldpark::scene::pair ""
    if {[dict get [::foldpark::player::status] camera] eq "overview"} { ::foldpark::player::camera chase }
    ::foldpark::player::resume
    Tell
    return ""
}

# While riding to a stop: go there at once.
proc ::foldpark::guide::skip {} {
    variable Target
    if {$Target >= 0} { visit $Target }
    return ""
}

# Jump to the contact stop's partner, or back.
proc ::foldpark::guide::pair {} {
    variable Index
    variable Partner
    visit $Index [expr {!$Partner}]
}

# End the tour: the pair line erased, the player no longer heard.
proc ::foldpark::guide::end {} {
    variable Stops
    variable Index
    variable Partner
    variable Target
    variable Active
    variable Heard
    set was $Active
    set Stops {}
    set Index 0
    set Partner 0
    set Target -1
    set Active 0
    if {$Heard ne ""} {
        ::foldpark::player::off $Heard
        set Heard ""
    }
    ::foldpark::scene::pair ""
    if {$was} { Tell }
    return ""
}

# After a tick that moved the cart from prevU: the stop ridden to is
# visited once reached (or once the cart went round). 1 when it was.
proc ::foldpark::guide::advance {prevU} {
    variable Stops
    variable Target
    if {$Target < 0} { return 0 }
    set u [dict get [::foldpark::player::status] u]
    if {$u >= [dict get [lindex $Stops $Target] u] || $u < $prevU} {
        visit $Target
        return 1
    }
    return 0
}

# The player's events: each tick may reach the stop ridden to; the track
# forgotten ends the tour.
proc ::foldpark::guide::Heard {event status} {
    switch -- $event {
        tick { advance [dict get $status prevU] }
        stop { end }
    }
}

# Call cmd with the tour's state whenever it changes; returns a token.
proc ::foldpark::guide::on {cmd} {
    variable Listeners
    variable NextListener
    set token fpg[incr NextListener]
    dict set Listeners $token $cmd
    return $token
}

proc ::foldpark::guide::off {token} {
    variable Listeners
    set was [dict exists $Listeners $token]
    dict unset Listeners $token
    return $was
}

proc ::foldpark::guide::Tell {} {
    variable Listeners
    if {[dict size $Listeners] == 0} return
    set st [state]
    dict for {token cmd} $Listeners {
        if {[catch {{*}$cmd $st} err]} { vmdkit log error "FoldPark: a tour listener failed: $err" }
    }
}

package provide foldpark::guide 0.1.0
