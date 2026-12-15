# racetrack::drive — the drive: the car's physics stepped on a timer, the
# camera of every loaded molecule set from the driver's pose, and what the
# drive set (the views, the projection, the clips) put back exactly when it
# stops. (After FoldPark's lib/player.tcl: its View, SavedDisplay and Beat
# are ported here.)
#
# States: idle (no stage), ready (built), driving, paused, stopped (the
# user's view back, the car where it was).

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require racetrack::fp::vec 0.1
package require racetrack::stage 0.1
package require racetrack::features 0.1
package require racetrack::physics 0.1
package require racetrack::road 0.1

namespace eval ::racetrack::drive {
    variable HOST RaceTrack
    # 0: no timer, ticks driven by hand (the tests)
    variable Timer 1
    variable PERIOD 16
    variable SCALE 0.18          ;# the view's scale (FoldPark's)
    variable NEARCLIP 0.035
    variable FARCLIP 60          ;# reaches 550 m of road at SCALE
    variable CAMERAS {chase cockpit overview}
    variable CHASE_BACK 7.0
    variable CHASE_UP 2.8
    variable CHASE_AHEAD 6.0
    variable CHASE_TIME 0.15     ;# s: the chase camera's lag
    variable EYE_UP 1.15         ;# m: the driver's eye above the road
    variable EYE_AHEAD 10.0
    variable KEEP 5              ;# runs kept

    variable Stage ""            ;# racetrack's State: {mol stage placement f stretches disp gates …}
    variable State idle
    variable Car ""
    variable CarName comet
    variable Camera chase
    variable Held {}
    variable Clock 0.0           ;# s driven, for the sway
    variable Samples [dict create] ;# the flexible stretches' samples, stretch k → {{i r x} …}
    variable Now {}              ;# the sway this tick: sample → m (the stretches near the car)
    variable Saved ""
    variable Chase ""
    variable After ""
    variable Last ""
    variable Runs {}
    variable Best ""
    variable Listening ""
    variable Listeners [dict create]
    variable NextListener 0
}

# --- the stage ----------------------------------------------------------------------------------

# Take a stage built (racetrack's State). A drive going on stops first.
proc ::racetrack::drive::take {built} {
    variable Stage
    variable Now
    variable Samples
    variable Runs
    variable Best
    variable Listening
    variable Clock
    stop
    set Stage $built
    set Now {}
    # the flexible stretches' samples, stretch by stretch ({i r x}, as features::StretchSamples)
    set Samples [dict create]
    set k 0
    set of [dict create]
    foreach st [dict get $built stretches] {
        lassign $st a b
        for {set r $a} {$r <= $b} {incr r} { dict set of $r $k }
        incr k
    }
    foreach q [::racetrack::features::StretchSamples [dict get $built stage] [dict get $built f]] {
        set r [lindex $q 1]
        if {[dict exists $of $r]} { dict lappend Samples [dict get $of $r] $q }
    }
    set Runs {}
    set Best ""
    set Clock 0.0
    NewCar
    if {$Listening eq ""} { set Listening [vmdkit vmd listen ::racetrack::drive::Heard] }
    SetState ready
    return ""
}

# Forget the stage (racetrack clear).
proc ::racetrack::drive::forget {} {
    variable Stage
    variable Car
    variable Listening
    variable Runs
    variable Best
    stop
    set Stage ""
    set Car ""
    set Runs {}
    set Best ""
    if {$Listening ne ""} {
        vmdkit vmd unlisten $Listening
        set Listening ""
    }
    SetState idle
    return ""
}

proc ::racetrack::drive::NewCar {} {
    variable Stage
    variable Car
    variable Chase
    set gates [lmap g [dict get $Stage gates] { dict set g state open }]
    set Car [::racetrack::physics::new [dict get $Stage stage] $gates]
    set Chase ""
    set k 0
    foreach g $gates { ::racetrack::road::gate $k $g; incr k }
}

# VMD's molecules changed: the source or the road gone ends the drive and
# clears the stage.
proc ::racetrack::drive::Heard {what} {
    variable Stage
    if {$Stage eq ""} return
    set loaded [molinfo list]
    if {[dict get $Stage mol] ni $loaded || [dict get $Stage road] ni $loaded} {
        forget
        ::racetrack::road::clear
        catch {::racetrack::Forget}
    }
}

proc ::racetrack::drive::Need {call} {
    variable Stage
    if {$Stage eq ""} {
        return -code error -errorcode {RACETRACK STATE} "racetrack $call: no stage: build a stage first (racetrack build)"
    }
}

# --- the drive ----------------------------------------------------------------------------------

# Start driving, or go on.
proc ::racetrack::drive::start {} {
    variable State
    variable Saved
    variable Camera
    variable CarName
    Need drive
    if {$State eq "driving"} return
    EndFoldPark
    if {$Saved eq ""} {
        set Saved [dict create views [vmdkit vmd views [molinfo list]] projection [display get projection] \
            nearclip [display get nearclip] farclip [display get farclip]]
    }
    if {$Camera ne "overview"} { DriveDisplay }
    ::racetrack::road::car $CarName
    SetState driving
    Apply 0
    Begin
    return ""
}

# A FoldPark ride going on ends first: both move every molecule's view.
proc ::racetrack::drive::EndFoldPark {} {
    if {[info commands ::foldpark] eq ""} return
    if {[catch {dict get [::foldpark status] state} st]} return
    if {$st in {riding paused}} { catch {::foldpark overview} }
}

proc ::racetrack::drive::halt {} {
    variable State
    if {$State ne "driving"} return
    End
    SetState paused
    return ""
}

# The user's view back; the car stays where it is.
proc ::racetrack::drive::stop {} {
    variable State
    variable Saved
    variable Chase
    End
    if {$Saved ne ""} {
        ::racetrack::road::hide
        SavedDisplay
        set Saved ""
    }
    set Chase ""
    if {$State in {driving paused}} { SetState stopped }
    return ""
}

# The car back on the starting grid, stopped, for a new run.
proc ::racetrack::drive::reset {} {
    variable State
    Need reset
    NewCar
    if {$State in {driving paused}} { Apply 0 }
    Tell reset
    return ""
}

# --- the tick -----------------------------------------------------------------------------------

# One tick of dt s: the car, the sway, the gates, the camera.
proc ::racetrack::drive::step {dt} {
    variable Stage
    variable Now
    variable Car
    variable State
    variable Clock
    variable Held
    if {$Stage eq "" || $State ne "driving"} return
    set input [dict create throttle [expr {"throttle" in $Held}] brake [expr {"brake" in $Held}] \
        steer [expr {("right" in $Held) - ("left" in $Held)}]]
    set Car [::racetrack::physics::step $Car $input [dict get $Stage stage] $dt ::racetrack::drive::Grip]
    set Clock [expr {$Clock + min($dt, 0.05)}]
    foreach e [dict get $Car events] {
        switch -- [lindex $e 0] {
            gate {
                set k [lsearch -exact [lmap g [dict get $Car gates] {dict get $g label}] [lindex $e 1]]
                ::racetrack::road::gate $k [lindex [dict get $Car gates] $k]
            }
            finish { Record [lindex $e 1] }
        }
    }
    if {[llength [dict get $Stage stretches]]} {
        # (the sway of the stretches near the car only, once a tick)
        set s [dict get $Car s]
        set Now [Sway [::racetrack::road::near $s]]
        ::racetrack::road::redraw_flex $Now $s
    }
    Apply $dt
    Tell tick
    return ""
}

# The sway now of stretches ks (as racetrack::road::near gives them): a dict sample → m.
proc ::racetrack::drive::Sway {ks} {
    variable Stage
    variable Clock
    variable Samples
    set samples {}
    foreach k $ks { if {[dict exists $Samples $k]} { lappend samples {*}[dict get $Samples $k] } }
    if {![llength $samples]} { return {} }
    ::racetrack::features::sway [dict get $Stage stage] [dict get $Stage f] $Clock [dict get $Stage disp] $samples
}

# The grip left at s (the physics' callback).
proc ::racetrack::drive::Grip {s} {
    variable Stage
    set st [dict get $Stage stage]
    set r [lindex [dict get $st res] [::racetrack::stage::Sample $st $s]]
    if {$r < 0} { return 1.0 }
    ::racetrack::features::grip [lindex [dict get $Stage f] $r]
}

proc ::racetrack::drive::Record {t} {
    variable Runs
    variable Best
    variable KEEP
    set Runs [lrange [concat [list $t] $Runs] 0 [expr {$KEEP - 1}]]
    if {$Best eq "" || $t < $Best} { set Best $t }
    Tell finish
}

# --- the camera ---------------------------------------------------------------------------------

proc ::racetrack::drive::DriveDisplay {} {
    variable NEARCLIP
    variable FARCLIP
    display projection Perspective
    display nearclip set $NEARCLIP
    display farclip set $FARCLIP
}

# The views, projection and clips as they were before the drive. A molecule
# loaded during the drive gets the road's saved view (else the source's).
proc ::racetrack::drive::SavedDisplay {} {
    variable Saved
    variable Stage
    set views [dict get $Saved views]
    set like ""
    if {$Stage ne ""} {
        foreach m [list [dict get $Stage road] [dict get $Stage mol]] {
            if {[dict exists $views $m]} { set like [dict get $views $m]; break }
        }
    }
    foreach m [molinfo list] {
        if {![dict exists $views $m] && $like ne ""} { dict set views $m $like }
    }
    vmdkit vmd set_views $views
    display projection [dict get $Saved projection]
    display nearclip set [dict get $Saved nearclip]
    display farclip set [dict get $Saved farclip]
}

# Every loaded molecule seen from a pose {eye right up back} (Å, unit
# vectors). (FoldPark's player View.)
proc ::racetrack::drive::View {pose} {
    variable SCALE
    lassign [dict get $pose eye] x y z
    set center [list [list 1 0 0 [expr {-$x}]] [list 0 1 0 [expr {-$y}]] [list 0 0 1 [expr {-$z}]] {0 0 0 1}]
    set rotate [list [concat [dict get $pose right] 0] [concat [dict get $pose up] 0] \
        [concat [dict get $pose back] 0] {0 0 0 1}]
    set scale [list [list $SCALE 0 0 0] [list 0 $SCALE 0 0] [list 0 0 $SCALE 0] {0 0 0 1}]
    set global {{1 0 0 0} {0 1 0 0} {0 0 1 2} {0 0 0 1}}
    set views [dict create]
    foreach m [molinfo list] { dict set views $m [list $center $rotate $scale $global] }
    vmdkit vmd set_views $views
}

# The car's frame: {position right up forward} in Å and unit vectors.
proc ::racetrack::drive::Frame {} {
    variable Stage
    variable Now
    variable Car
    set st [dict get $Stage stage]
    set pl [dict get $Stage placement]
    lassign $pl - ex ey ez
    set s [dict get $Car s]
    set at [::racetrack::stage::at $st $s]
    set th [dict get $at th]
    set d [dict get $Car d]
    set z [dict get $Car z]
    if {![dict get $Car air] && [llength [dict get $Stage stretches]]} {
        set sw $Now
        set i [::racetrack::stage::Sample $st $s]
        if {[dict exists $sw $i]} { set z [expr {$z + [dict get $sw $i]}] }
    }
    set slope [expr {[::racetrack::stage::height $st [expr {$s + 0.5}]] - [::racetrack::stage::height $st [expr {$s - 0.5}]]}]
    if {[dict get $Car air]} { set slope 0.0 }
    set pos [::racetrack::stage::to_world $pl [list [expr {[dict get $at x] + $d * sin($th)}] [expr {[dict get $at y] - $d * cos($th)}] $z]]
    set fw [::racetrack::fp::vec::norm [list [expr {cos($th)}] [expr {sin($th)}] $slope]]
    set rt [list [expr {sin($th)}] [expr {-cos($th)}] 0.0]
    set upl [::racetrack::fp::vec::norm [::racetrack::fp::vec::cross $rt $fw]]
    set W {{v} {upvar ex ex ey ey ez ez; lassign $v a b c
        ::racetrack::fp::vec::add [::racetrack::fp::vec::add [::racetrack::fp::vec::mul $ex $a] [::racetrack::fp::vec::mul $ey $b]] [::racetrack::fp::vec::mul $ez $c]}}
    dict create position $pos right [apply $W $rt] up [apply $W $upl] forward [apply $W $fw]
}

# A camera pose looking from eye to target (Å), up the stage's up.
proc ::racetrack::drive::Look {eye target up} {
    set back [::racetrack::fp::vec::norm [::racetrack::fp::vec::sub $eye $target]]
    set right [::racetrack::fp::vec::norm [::racetrack::fp::vec::cross $up $back]]
    set u [::racetrack::fp::vec::cross $back $right]
    dict create eye $eye right $right up $u back $back
}

# The camera and the car where the car is.
proc ::racetrack::drive::Apply {dt} {
    variable Stage
    variable Saved
    variable Camera
    variable Chase
    variable CHASE_BACK
    variable CHASE_UP
    variable CHASE_AHEAD
    variable CHASE_TIME
    variable EYE_UP
    variable EYE_AHEAD
    if {$Saved eq "" || $Stage eq ""} return
    set S $::racetrack::stage::SCALE
    set f [Frame]
    set ez [lindex [dict get $Stage placement] 3]
    set pos [dict get $f position]
    set fw [dict get $f forward]
    switch -- $Camera {
        chase {
            set eye [::racetrack::fp::vec::addscaled [::racetrack::fp::vec::addscaled $pos $fw [expr {-$CHASE_BACK / $S}]] $ez [expr {$CHASE_UP / $S}]]
            set target [::racetrack::fp::vec::addscaled $pos $fw [expr {$CHASE_AHEAD / $S}]]
            if {$Chase ne "" && $dt > 0} {
                set g [expr {1 - exp(-$dt / $CHASE_TIME)}]
                set eye [::racetrack::fp::vec::lerp [dict get $Chase eye] $eye $g]
                set target [::racetrack::fp::vec::lerp [dict get $Chase target] $target $g]
            }
            set Chase [dict create eye $eye target $target]
            View [Look $eye $target $ez]
        }
        cockpit {
            set eye [::racetrack::fp::vec::addscaled $pos [dict get $f up] [expr {$EYE_UP / $S}]]
            set target [::racetrack::fp::vec::addscaled $eye $fw [expr {$EYE_AHEAD / $S}]]
            View [Look $eye $target [dict get $f up]]
        }
    }
    ::racetrack::road::seat $f [expr {1.0 / $S}]
    display update
}

# The camera: chase, cockpit or overview (the user's own view).
proc ::racetrack::drive::camera {{mode ""}} {
    variable Camera
    variable CAMERAS
    variable Saved
    variable Chase
    if {$mode eq ""} { return $Camera }
    if {$mode ni $CAMERAS} {
        return -code error -errorcode {RACETRACK VALUE} "racetrack camera \"$mode\": one of [join $CAMERAS {, }]"
    }
    if {$mode eq $Camera} { return $Camera }
    set was $Camera
    set Camera $mode
    set Chase ""
    if {$Saved ne ""} {
        if {$mode eq "overview"} {
            SavedDisplay
            Apply 0
        } elseif {$was eq "overview"} {
            set Saved [dict replace $Saved views [vmdkit vmd views [molinfo list]] projection [display get projection] \
                nearclip [display get nearclip] farclip [display get farclip]]
            DriveDisplay
            Apply 0
        } else {
            Apply 0
        }
    }
    Tell camera
    return $Camera
}

# The car: one of FoldPark's five.
proc ::racetrack::drive::car {{name ""}} {
    variable CarName
    variable Saved
    if {$name eq ""} { return $CarName }
    if {$name ni [::racetrack::fp::carts::names]} {
        return -code error -errorcode {RACETRACK VALUE} "racetrack car \"$name\": one of [join [::racetrack::fp::carts::names] {, }]"
    }
    set CarName $name
    if {$Saved ne ""} { ::racetrack::road::car $name; Apply 0 }
    Tell car
    return $CarName
}

# The driving actions held: with an action and on|off, set; returns those held.
proc ::racetrack::drive::input {{action ""} {on ""}} {
    variable Held
    if {$action eq ""} { return [lsort $Held] }
    if {$action ni {throttle brake left right}} {
        return -code error -errorcode {RACETRACK VALUE} "racetrack input \"$action\": one of throttle, brake, left, right"
    }
    if {![string is boolean -strict $on]} {
        return -code error -errorcode {RACETRACK VALUE} "racetrack input $action \"$on\": on or off"
    }
    set i [lsearch -exact $Held $action]
    if {[string is true $on] && $i < 0} { lappend Held $action }
    if {![string is true $on] && $i >= 0} { set Held [lreplace $Held $i $i] }
    lsort $Held
}

# Every action set at once (the window's keys): a list of actions.
proc ::racetrack::drive::hold {actions} {
    variable Held
    set Held [lsort -unique [lmap a $actions { if {$a ni {throttle brake left right}} continue; set a }]]
}

proc ::racetrack::drive::runs {} {
    variable Runs
    variable Best
    dict create last $Runs best $Best
}

proc ::racetrack::drive::status {} {
    variable State
    variable Car
    variable Camera
    variable CarName
    variable Stage
    variable Best
    set out [dict create state $State camera $Camera car $CarName]
    if {$Car ne ""} {
        dict set out s [dict get $Car s]
        dict set out d [dict get $Car d]
        dict set out v [dict get $Car v]
        dict set out time [::racetrack::physics::run_time $Car]
        dict set out finished [dict get $Car finished]
    } else {
        dict set out s 0.0; dict set out d 0.0; dict set out v 0.0; dict set out time 0.0; dict set out finished 0
    }
    dict set out best $Best
    if {$Stage ne ""} {
        dict set out flex [dict get $Stage flex]
        dict set out mutations [dict get $Stage mutations]
        dict set out length [dict get $Stage stage length]
    } else {
        dict set out flex ""; dict set out mutations {}; dict set out length 0.0
    }
    return $out
}

# For the tests: the car at s (m), stopped or at v.
proc ::racetrack::drive::set_car {s {v 0.0}} {
    variable Car
    variable Stage
    set Car [dict replace $Car s [expr {double($s)}] v [expr {double($v)}] \
        z [::racetrack::stage::height [dict get $Stage stage] $s] started 1]
}

# --- the timer ----------------------------------------------------------------------------------

proc ::racetrack::drive::Begin {} {
    variable Timer
    variable After
    variable Last
    variable PERIOD
    if {!$Timer || $After ne ""} return
    set Last [clock milliseconds]
    set After [after $PERIOD ::racetrack::drive::Beat]
}

proc ::racetrack::drive::End {} {
    variable After
    if {$After ne ""} {
        after cancel $After
        set After ""
    }
}

proc ::racetrack::drive::Beat {} {
    variable After
    variable Last
    variable PERIOD
    variable State
    set After ""
    set now [clock milliseconds]
    set dt [expr {min(0.1, max(0.0, ($now - $Last) / 1000.0))}]
    set Last $now
    if {[catch {step $dt} err]} {
        vmdkit log error "RaceTrack: the drive stopped: $err"
        End
        catch {stop}
        return
    }
    if {$State eq "driving" && $After eq ""} {
        set After [after $PERIOD ::racetrack::drive::Beat]
    }
}

# --- listeners ----------------------------------------------------------------------------------

# Call cmd with an event (tick, state, camera, car, finish, reset) and the
# status; returns a token.
proc ::racetrack::drive::on {cmd} {
    variable Listeners
    variable NextListener
    set token rtl[incr NextListener]
    dict set Listeners $token $cmd
    return $token
}

proc ::racetrack::drive::off {token} {
    variable Listeners
    set was [dict exists $Listeners $token]
    dict unset Listeners $token
    return $was
}

proc ::racetrack::drive::Tell {event} {
    variable Listeners
    if {[dict size $Listeners] == 0} return
    set st [status]
    dict for {token cmd} $Listeners {
        if {[catch {{*}$cmd $event $st} err]} {
            vmdkit log error "RaceTrack: a listener failed: $err"
        }
    }
}

proc ::racetrack::drive::SetState {state} {
    variable State
    if {$state eq $State} return
    set State $state
    Tell state
}

package provide racetrack::drive 0.1.0
