# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::player — the ride: the cart's physics stepped on a timer, the
# camera of every loaded molecule set from the rider's pose as the website's
# VMD exporter sets it, and everything set for the ride (the views, the
# projection, the clips) put back exactly on leaving it.
#
# States: idle (no track), built (a track, not boarded), riding, paused.
# Listeners (on) are called with an event, tick, seek, state, camera, load or stop, and the
# status.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require foldpark::kit 0.1
package require foldpark::track 0.1
package require foldpark::ride 0.1
package require foldpark::scene 0.1
package require foldpark::tour 0.1

namespace eval ::foldpark::player {
    variable HOST FoldPark
    # 0: no timer, ticks driven by hand (the tests)
    variable Timer 1
    variable PERIOD 30
    # paused: the watch on the rails' view (Watch), every WATCH ms
    variable WATCH 250
    variable Watching ""
    variable SCALE 0.18
    variable NEARCLIP 0.035
    variable FARCLIP 60
    variable CAMERAS {cockpit chase overview}

    variable Track ""
    variable Frames ""
    variable Src ""
    variable TrackMol ""
    variable State idle
    variable Phys {u 0}
    variable Camera cockpit
    variable Speed 0.65
    variable Cruise 0
    # the website's car (foldpark::carts)
    variable Car comet
    # how far the scenery reaches from the park's centre (Å): the ride's far clip reaches it
    variable Reach 0.0
    # what boarding changed, to put back: {views … projection … nearclip … farclip …}
    variable Saved ""
    variable Chase ""
    # the place before the last step, for the guided tour
    variable PrevU 0.0
    # the track's sample asked for last, {u sample} (sample_at)
    variable Sampled ""
    variable After ""
    variable Last ""
    variable Listeners [dict create]
    variable NextListener 0
    variable Listening ""
}

# --- the track --------------------------------------------------------------------------------

# Take a track to ride, of molecule srcMol. A ride going on is left first
# (overview), so the view saved before it is the one put back.
proc ::foldpark::player::load_track {track srcMol {frames ""}} {
    variable HOST
    variable Track
    variable Frames
    variable Src
    variable TrackMol
    variable Phys
    variable Chase
    variable Listening
    variable PrevU
    overview
    set Track $track
    variable Sampled ""
    # (frames: the seat's, when they are worked out already)
    if {$frames eq ""} { set frames [::foldpark::ride::seat_frames $track] }
    set Frames $frames
    set Src $srcMol
    set TrackMol [vmdkit vmd owned foldpark/track -host $HOST]
    set Phys {u 0}
    set PrevU 0.0
    set Chase ""
    if {$Listening eq ""} { set Listening [vmdkit vmd listen ::foldpark::player::Heard] }
    SetState built
    Tell load
    return ""
}

# Leave the ride and forget the track.
proc ::foldpark::player::unload_track {} {
    variable Track
    variable Frames
    variable Src
    variable TrackMol
    variable Listening
    overview
    set Track ""
    variable Sampled ""
    set Frames ""
    set Src ""
    set TrackMol ""
    if {$Listening ne ""} {
        vmdkit vmd unlisten $Listening
        set Listening ""
    }
    SetState idle
    Tell stop
    return ""
}

# VMD's molecules changed: the source or a FoldPark molecule gone ends it all.
proc ::foldpark::player::Heard {what} {
    if {[Gone]} { Clear }
}

proc ::foldpark::player::Gone {} {
    variable HOST
    variable Track
    variable Src
    variable TrackMol
    if {$Track eq ""} { return 0 }
    set loaded [molinfo list]
    if {$Src ni $loaded} { return 1 }
    if {$TrackMol ne "" && $TrackMol ni $loaded} { return 1 }
    return 0
}

proc ::foldpark::player::Clear {} {
    unload_track
    ::foldpark::scene::clear
}

# --- the ride ---------------------------------------------------------------------------------

proc ::foldpark::player::NeedTrack {call} {
    variable Track
    if {$Track eq ""} {
        return -code error -errorcode {FOLDPARK STATE} "$call: no track is loaded: build one first"
    }
}

# Board: keep the views and the display as they are, set the ride's, ride.
proc ::foldpark::player::board {} {
    variable State
    variable Saved
    NeedTrack board
    if {$Saved eq ""} {
        set Saved [dict create views [::foldpark::scene::views] projection [display get projection] \
            nearclip [display get nearclip] farclip [display get farclip]]
    }
    # (in the overview camera the user's own view and display stay)
    variable Camera
    if {$Camera ne "overview"} { RideDisplay }
    SetState riding
    Apply 0
    Start
    return ""
}

proc ::foldpark::player::pause_ride {} {
    variable State
    if {$State ne "riding"} return
    Stop
    SetState paused
    return ""
}

proc ::foldpark::player::resume {} {
    variable State
    variable Track
    variable Phys
    variable Chase
    if {$State eq "paused"} {
        # at the end of an open track: from the start again (the website's rewind)
        if {![dict get $Track closeLoop] && [dict get $Phys u] >= 0.998} {
            set Phys {u 0}
            set Chase ""
            Apply 0
        }
        SetState riding
        Start
    } elseif {$State eq "built"} {
        board
    }
    return ""
}

# Back to the start of the track, riding.
proc ::foldpark::player::restart {} {
    variable State
    variable Phys
    variable Chase
    NeedTrack restart
    set Phys {u 0}
    set Chase ""
    if {$State eq "built"} {
        board
    } else {
        SetState riding
        Apply 0
        Start
    }
    return ""
}

# A molecule opened during a ride, in a view of its own: that view is the one
# it has when the ride is left; until then it is seen from the ride.
proc ::foldpark::player::joined {m} {
    variable Saved
    if {$Saved eq ""} return
    dict for {id view} [::foldpark::scene::views] { if {$id == $m} { dict set Saved views $m $view } }
    Apply 0
}

# Leave the ride: the timer off, the cart erased, the views, the projection
# and the clips as they were before boarding.
proc ::foldpark::player::overview {} {
    variable State
    variable Saved
    variable Chase
    Stop
    if {$Saved ne ""} {
        ::foldpark::scene::hide
        SavedDisplay
        set Saved ""
        set Chase ""
        display update
    }
    if {$State in {riding paused}} { SetState built }
    return ""
}

# The cart moved to u (a share of the track), paused there.
proc ::foldpark::player::seek_to {u} {
    variable State
    variable Phys
    variable Chase
    variable Track
    NeedTrack seek
    if {![Finite $u]} {
        return -code error -errorcode {FOLDPARK VALUE} "seek \"$u\": must be a number from 0 to 1"
    }
    set u [expr {double($u)}]
    if {[dict get $Track closeLoop]} {
        set u [expr {fmod(fmod($u, 1) + 1, 1)}]
    } else {
        set u [expr {min(1.0, max(0.0, $u))}]
    }
    set Phys [dict create u $u]
    variable PrevU $u
    set Chase ""
    if {$State eq "riding"} {
        Stop
        SetState paused
    }
    Apply 0
    Tell seek
    return ""
}

# The rider's speed multiplier, 0.2 to 3.5 (the website's slider).
proc ::foldpark::player::speed {x} {
    variable Speed
    if {![Finite $x] || $x < 0.2 || $x > 3.5} {
        return -code error -errorcode {FOLDPARK VALUE} "speed \"$x\": must be a number from 0.2 to 3.5"
    }
    set Speed [expr {double($x)}]
    return ""
}

# The website's Cruise: the cart at its cruise speed throughout, without
# gravity, lifts or the bends' limits (on: 1, off: 0). With no value, the
# current one. Tells "cruise" to the listeners when it is set.
proc ::foldpark::player::cruise {{on ""}} {
    variable Cruise
    if {$on eq ""} { return $Cruise }
    if {![string is boolean -strict $on]} {
        return -code error -errorcode {FOLDPARK VALUE} "cruise \"$on\": must be 1 or 0"
    }
    set Cruise [expr {$on ? 1 : 0}]
    Tell cruise
    return $Cruise
}

# The camera: cockpit (the rider's seat), chase (behind the cart) or
# overview (the view before boarding, the cart drawn).
proc ::foldpark::player::camera {mode} {
    variable CAMERAS
    variable Camera
    variable Saved
    variable Chase
    if {$mode ni $CAMERAS} {
        return -code error -errorcode {FOLDPARK VALUE} "camera \"$mode\": must be one of [join $CAMERAS {, }]"
    }
    set Camera $mode
    set Chase ""
    if {$Saved ne ""} {
        if {$mode eq "overview"} { SavedDisplay } else { RideDisplay }
        Apply 0
    }
    Tell camera
    return ""
}

# One step of the ride, dt seconds: the cart's physics when riding, then
# the camera and the cart. Returns the status.
proc ::foldpark::player::tick {dt} {
    Tick $dt
    status
}

# The step itself, for the timer, which has no use for the status.
proc ::foldpark::player::Tick {dt} {
    variable State
    variable Track
    variable Phys
    variable Speed
    variable Cruise
    if {$Track eq ""} return
    if {[Gone]} {
        Clear
        return
    }
    if {$State ne "riding"} return
    variable PrevU [dict get $Phys u]
    set dt [expr {min(0.1, max(0.0, double($dt)))}]
    if {$dt > 0} {
        set r [::foldpark::ride::step $Track $Phys $dt $Speed [expr {$Cruise ? "constant" : "physics"}] \
            [sample_at $PrevU]]
        set Phys [dict get $r state]
        if {[dict get $r reachedEnd]} {
            Stop
            SetState paused
        }
    }
    Apply $dt
    Tell tick
}

# The track's sample at u (track::sample), kept for the place asked for
# last: a tick asks for the cart's place for the physics, the camera, the
# car, the status and the windows.
proc ::foldpark::player::sample_at {u} {
    variable Track
    variable Sampled
    if {[llength $Sampled] && [lindex $Sampled 0] eq $u} { return [lindex $Sampled 1] }
    set s [::foldpark::track::sample $Track $u]
    set Sampled [list $u $s]
    return $s
}

# Whether x is a finite number (not NaN, Inf or too big for a double).
proc ::foldpark::player::Finite {x} {
    if {![string is double -strict $x]} { return 0 }
    if {[catch {expr {abs(double($x)) < Inf}} ok]} { return 0 }
    return $ok
}

# Where the ride is: {state u v camera speed resIdx label}.
proc ::foldpark::player::status {} {
    variable State
    variable Track
    variable Phys
    variable Camera
    variable Speed
    variable Cruise
    set u [dict get $Phys u]
    set v 0.0
    if {[dict exists $Phys v]} { set v [dict get $Phys v] }
    set resIdx ""
    set label ""
    if {$Track ne ""} {
        set meta [dict get [sample_at $u] meta]
        set resIdx [dict get $meta resIdx]
        if {[dict get $meta isLift]} {
            set label "Scenic return"
        } else {
            set label [::foldpark::tour::residue_label [dict get $Track chain] [lindex [dict get $Track residues] $resIdx]]
        }
    }
    variable PrevU
    variable Car
    dict create state $State u $u prevU $PrevU v $v camera $Camera speed $Speed cruise $Cruise resIdx $resIdx label $label \
        cart $Car
}

# The car (comet, pulse, nova, skylark or orbit); with a name, that car from
# now on, shown at once when riding. Returns the car.
proc ::foldpark::player::car {{name ""}} {
    variable Car
    variable Saved
    if {$name eq ""} { return $Car }
    ::foldpark::carts::title $name
    set Car $name
    if {$Saved ne ""} {
        Apply 0
        Tell state
    }
    return $Car
}

# Both cars where the ride is, at the world's size (the website's cars
# beside its cameras: the seat where the cockpit sits, the chase camera
# behind the second car; the plugin's rails, the exporter's, are wider than
# the website's, so the wheels ride inside them); the second car the
# website's 2.85 behind, hidden on an open track until the lead car has
# left it room (u > 0.8·du).
proc ::foldpark::player::Cars {u} {
    variable Track
    variable Car
    variable State
    set f [expr {[::foldpark::track::unit $Track] / $::foldpark::track::WORLD_SCALE}]
    set gap $::foldpark::ride::TRAIL
    # (riding, the next tick seats them again: the scene need not keep the views for its watch)
    set seen [expr {$State ne "riding"}]
    ::foldpark::scene::cars $Car
    ::foldpark::scene::seat_car lead [::foldpark::ride::cart_frame $Track $u [sample_at $u]] $f $seen
    set du [expr {$gap / max(10.0, [dict get $Track totalLength])}]
    set closed [dict get $Track closeLoop]
    if {!$closed && $u <= 0.8 * $du} {
        ::foldpark::scene::hide second
        return
    }
    set ut [expr {$u - $du}]
    if {$closed} { set ut [expr {$ut - floor($ut)}] } else { set ut [expr {max(0.0, $ut)}] }
    ::foldpark::scene::seat_car second [::foldpark::ride::cart_frame $Track $ut] $f $seen
}

# The track being ridden, "" when none.
proc ::foldpark::player::track {} { variable Track; return $Track }

# The molecule whose chain is ridden, "" when none.
proc ::foldpark::player::source_mol {} { variable Src; return $Src }

# How far the scenery reaches from the park's centre, in Å (0: none): the
# ride's far clip reaches it, at once when riding. With no value, the
# current one.
proc ::foldpark::player::reach {{r ""}} {
    variable Reach
    variable Saved
    variable Camera
    if {$r eq ""} { return $Reach }
    if {![string is double -strict $r] || $r < 0} {
        return -code error -errorcode {FOLDPARK VALUE} "reach \"$r\": must be a number of Å, 0 or more"
    }
    set Reach [expr {double($r)}]
    if {$Saved ne "" && $Camera ne "overview"} { display farclip set [FarClip] }
    return $Reach
}

# The ride's far clip: FARCLIP, or 1.1 × the scenery's reach as the rider sees it.
proc ::foldpark::player::FarClip {} {
    variable FARCLIP
    variable SCALE
    variable Reach
    expr {max($FARCLIP, 1.1 * $SCALE * $Reach)}
}

# --- the camera -------------------------------------------------------------------------------

proc ::foldpark::player::RideDisplay {} {
    variable NEARCLIP
    display projection Perspective
    display nearclip set $NEARCLIP
    display farclip set [FarClip]
}

proc ::foldpark::player::SavedDisplay {} {
    variable Saved
    variable Src
    variable HOST
    variable TrackMol
    set views [dict get $Saved views]
    # a molecule loaded during the ride is given the source's view; one of
    # FoldPark's (the scenery chosen, the rails made) the track's, which
    # differs when the user fixed the source and turned the rest
    set own [dict values [vmdkit vmd owned_all -host $HOST]]
    foreach m [molinfo list] {
        if {[dict exists $views $m]} continue
        if {$m in $own && $TrackMol ne "" && [dict exists $views $TrackMol]} {
            dict set views $m [dict get $views $TrackMol]
        } elseif {[dict exists $views $Src]} {
            dict set views $m [dict get $views $Src]
        }
    }
    ::foldpark::scene::set_views $views
    display projection [dict get $Saved projection]
    display nearclip set [dict get $Saved nearclip]
    display farclip set [dict get $Saved farclip]
}

# Every loaded molecule seen from a pose: the exporter's matrices, SCALE to
# the ride's Å.
proc ::foldpark::player::View {pose} {
    variable SCALE
    variable Track
    set k [expr {$SCALE / [::foldpark::track::unit $Track]}]
    foreach {x y z} [dict get $pose eye] break
    set center [list [list 1 0 0 [expr {-$x}]] [list 0 1 0 [expr {-$y}]] [list 0 0 1 [expr {-$z}]] {0 0 0 1}]
    set rotate [list [concat [dict get $pose right] 0] [concat [dict get $pose up] 0] \
        [concat [dict get $pose back] 0] {0 0 0 1}]
    set scale [list [list $k 0 0 0] [list 0 $k 0 0] [list 0 0 $k 0] {0 0 0 1}]
    set global {{1 0 0 0} {0 1 0 0} {0 0 1 2} {0 0 0 1}}
    ::foldpark::scene::set_view [list $center $rotate $scale $global]
}

# The camera and the cart where the ride is.
proc ::foldpark::player::Apply {dt} {
    variable Track
    variable Frames
    variable Phys
    variable Camera
    variable Chase
    variable Saved
    if {$Saved eq ""} return
    set u [dict get $Phys u]
    switch -- $Camera {
        cockpit {
            View [::foldpark::ride::cockpit_pose $Track $Frames $u [sample_at $u]]
            Cars $u
        }
        chase {
            set Chase [::foldpark::ride::chase_pose $Track $Frames $u $Chase $dt [sample_at $u]]
            View $Chase
            Cars $u
        }
        overview {
            Cars $u
        }
    }
    display update
}

# --- the timer --------------------------------------------------------------------------------

proc ::foldpark::player::Start {} {
    variable Timer
    variable After
    variable Last
    variable PERIOD
    if {!$Timer || $After ne ""} return
    set Last [clock milliseconds]
    set After [after $PERIOD ::foldpark::player::Beat]
}

proc ::foldpark::player::Stop {} {
    variable After
    variable Watching
    if {$After ne ""} {
        after cancel $After
        set After ""
    }
    if {$Watching ne ""} {
        after cancel $Watching
        set Watching ""
    }
}

# Paused, nothing ticks: when the track's view changes without the player
# (display resetview, the = key), the cars are seated in it again. Started
# whenever the ride pauses; looks again every WATCH ms while paused (with
# the timer). A failure is logged, and it stops looking.
proc ::foldpark::player::Watch {} {
    variable State
    variable Phys
    variable Timer
    variable WATCH
    variable Watching
    if {$Watching ne ""} { after cancel $Watching }
    set Watching ""
    if {$State ne "paused"} return
    if {[catch {
        if {[::foldpark::scene::moved]} { Cars [dict get $Phys u] }
    } err]} {
        vmdkit log error "FoldPark: the paused cars could not be seated: $err"
        return
    }
    if {$Timer} { set Watching [after $WATCH ::foldpark::player::Watch] }
}

proc ::foldpark::player::Beat {} {
    variable After ""
    variable Last
    variable PERIOD
    variable State
    if {[catch {Tick [::foldpark::kit::since Last]} err]} {
        vmdkit log error "FoldPark: the ride stopped: $err"
        Stop
        catch {overview}
        return
    }
    if {$State eq "riding" && $After eq ""} {
        set After [after $PERIOD ::foldpark::player::Beat]
    }
}

# --- listeners --------------------------------------------------------------------------------

# Call cmd with an event (tick, seek, state, camera, load, stop) and the status; returns a token.
# (on, off and Told: the listeners, as FoldPark and RaceTrack keep them)
::foldpark::kit::listeners ::foldpark::player fpl {FoldPark: a ride listener}

proc ::foldpark::player::Tell {event} {
    variable Listeners
    if {[dict size $Listeners] == 0} return
    set st [status]
    Told $event $st
}

proc ::foldpark::player::SetState {state} {
    variable State
    if {$state eq $State} return
    set State $state
    Tell state
    # paused however (pause, a seek, an open track's end): the watch
    if {$state eq "paused"} { Watch }
}

package provide foldpark::player 0.1.0
