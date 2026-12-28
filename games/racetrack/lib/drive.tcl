# racetrack::drive — a race driven in VMD: the lights, the car stepped on a
# timer, the camera of every loaded molecule set from the driver's pose, and
# what the race set (the views, the projection, the clips) put back exactly when
# it stops. (After FoldPark's lib/player.tcl: its View, SavedDisplay and Beat
# are ported here.)
#
# States: idle (no circuit), ready (built), lights (waiting for them), racing,
# paused, finished (the car rolling to a stop).

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require vmdkit::job
package require foldpark::kit 0.1
package require foldpark::vec 0.1
package require racetrack::circuit 0.2
package require racetrack::features 0.2
package require racetrack::car 0.2
package require racetrack::driver 0.2
package require racetrack::race 0.2
package require racetrack::road 0.2
package require racetrack::sky 0.2
package require racetrack::hud 0.2
package require racetrack::hotkeys 0.2

namespace eval ::racetrack::drive {
    variable HOST RaceTrack
    # 0: no timer, ticks driven by hand (the tests)
    variable Timer 1
    variable PERIOD 16
    variable SCALE 0.18          ;# the view's scale (FoldPark's)
    variable NEARCLIP 0.035
    variable FARCLIP 90          ;# reaches 825 m of road at SCALE
    variable CAMERAS {chase cockpit overview}
    variable ACTIONS {throttle brake left right boost}
    variable CHASE_BACK 7.0
    variable CHASE_UP 2.8
    variable CHASE_AHEAD 6.0
    variable CHASE_TIME 0.15     ;# s: the chase camera's lag
    variable CHASE_JUMP 15.0     ;# m: farther behind than this, the car was put back: no lag
    variable EYE_UP 1.15         ;# m: the driver's eye above the road
    variable EYE_AHEAD 10.0

    variable Built ""            ;# racetrack's State: {mol circuit placement residues f stretches disp laps …}
    variable State idle
    variable Before racing       ;# the state a pause came from
    variable Wait 0.0            ;# s to the start, at the lights
    variable Car ""
    variable CarName comet
    variable Camera chase
    variable Held {}
    variable Clock 0.0           ;# s driven, for the sway
    variable Now {}              ;# the sway this tick: metre → m (the soft road near the car)
    variable Swayed ""           ;# what the soft road was last drawn for: {runs phase}
    variable Places {}           ;# each segment's name: helix 1, strand 2, loop …
    variable Residue 0           ;# the last residue driven over
    # the rivals: their races worked out in jobs of this host; this circuit's
    # record; the one chosen; the ghost's race, its place now, and where in it
    # the car is
    variable RIVALS_HOST RaceTrackRivals
    variable RivalsJob ""
    variable Record {}
    variable Choice auto
    variable Ghost {}
    variable GhostName ""
    variable GhostSpot ""
    variable GhostAt 0
    variable Trace {}            ;# the player's race so far, ten places a second
    variable Result {}           ;# the last race finished: {t lap medal new}
    variable Saved ""
    variable Chase ""
    variable After ""
    variable Last ""
    variable Listening ""
    variable Listeners [dict create]
    variable NextListener 0
}

# --- the circuit --------------------------------------------------------------------------------

# Take a circuit built (racetrack's State). A race going on stops first.
proc ::racetrack::drive::take {built} {
    variable Built
    variable Listening
    variable Clock
    variable Places
    stop
    set Built $built
    set Places [PlaceNames [dict get $built circuit]]
    set Clock 0.0
    NewCar
    if {$Listening eq ""} { set Listening [vmdkit vmd listen ::racetrack::drive::Heard] }
    SetState ready
    StartRivals
    return ""
}

# Forget the circuit (racetrack clear).
proc ::racetrack::drive::forget {} {
    variable Built
    variable Car
    variable Listening
    variable Record
    stop
    StopRivals
    set Built ""
    set Car ""
    set Record {}
    if {$Listening ne ""} {
        vmdkit vmd unlisten $Listening
        set Listening ""
    }
    SetState idle
    return ""
}

proc ::racetrack::drive::NewCar {} {
    variable Built
    variable Car
    variable Chase
    variable Now
    variable Residue
    variable Trace
    variable Result
    variable GhostSpot
    variable Swayed
    set Car [::racetrack::car::new [dict get $Built laps]]
    set Chase ""
    set Now {}
    set Swayed ""
    set Residue 0
    set Trace {}
    set Result {}
    set GhostSpot ""
}

# VMD's molecules changed: the source or the road gone ends the race and
# clears the circuit.
proc ::racetrack::drive::Heard {what} {
    variable Built
    if {$Built eq ""} return
    set loaded [molinfo list]
    if {[dict get $Built mol] ni $loaded || [dict get $Built road] ni $loaded} {
        forget
        ::racetrack::road::clear
        catch {::racetrack::Forget}
    }
}

proc ::racetrack::drive::Need {call} {
    variable Built
    if {$Built eq ""} {
        return -code error -errorcode {RACETRACK STATE} "racetrack $call: no circuit: build one first (racetrack build)"
    }
}

# --- the rivals ---------------------------------------------------------------------------------

# The rivals' races of this circuit, those its record does not have, worked out
# one after the other in the background, the one wanted first first.
proc ::racetrack::drive::StartRivals {} {
    variable Built
    variable Record
    variable RIVALS_HOST
    variable RivalsJob
    StopRivals
    set id [dict get $Built id]
    set Record [::racetrack::race::read_record $id]
    if {![dict exists $Record rivals]} { dict set Record rivals [dict create] }
    foreach {k v} [list name [lindex [molinfo [dict get $Built mol] get name] 0] chain [dict get $Built label] \
        mutations [join [dict get $Built mutations]]] { dict set Record $k $v }
    set wanted [lmap who $::racetrack::driver::RIVALS { if {[dict exists $Record rivals $who]} { continue }; set who }]
    if {![llength $wanted]} return
    # (short slices: a race may be going on meanwhile)
    set RivalsJob [vmdkit job start [list ::racetrack::drive::RivalsWork $id [dict get $Built circuit] [dict get $Built laps] $wanted] \
        -host $RIVALS_HOST -label "RaceTrack's rivals" -slice 8 -done ::racetrack::drive::RivalsDone]
}

# (this job, not its host's: the next one may be there already)
proc ::racetrack::drive::StopRivals {} {
    variable RivalsJob
    if {$RivalsJob ne ""} { catch {vmdkit job cancel $RivalsJob} }
    set RivalsJob ""
}

proc ::racetrack::drive::RivalsWork {id c laps names} {
    foreach who $names {
        set r [::racetrack::driver::race $c $who $laps {vmdkit job tick}]
        RivalCame $id $who [dict create t [dict get $r t] trace [dict get $r trace]]
    }
}

proc ::racetrack::drive::RivalsDone {status} {
    if {[dict get $status state] eq "failed"} { vmdkit log warning "RaceTrack: the rivals stay away: [dict get $status error]" }
}

# A rival's race worked out: into the record, when the circuit is still the one.
proc ::racetrack::drive::RivalCame {id who race} {
    variable Built
    variable Record
    variable State
    if {$Built eq "" || [dict get $Built id] ne $id} return
    dict set Record rivals $who $race
    if {[dict exists $Record best]} {
        dict set Record medal [::racetrack::race::medal [dict get $Record best] [::racetrack::race::times $Record]]
    }
    ::racetrack::race::keep_record $id $Record
    if {$State eq "lights"} { PickGhost }
    Tell rivals
}

# Who is to be raced now, "" for nobody.
proc ::racetrack::drive::Target {} {
    variable Record
    variable Choice
    set best ""
    if {[dict exists $Record best]} { set best [dict get $Record best] }
    ::racetrack::race::target $best [::racetrack::race::times $Record] $Choice
}

# The ghost of the one to be raced, its car made (or gone).
proc ::racetrack::drive::PickGhost {} {
    variable Record
    variable Ghost
    variable GhostName
    variable GhostAt
    variable CarName
    set GhostName [Target]
    set GhostAt 0
    switch -- $GhostName {
        "" { set Ghost {} }
        best { set Ghost [dict get $Record trace] }
        default { set Ghost [dict get $Record rivals $GhostName trace] }
    }
    if {[llength $Ghost]} { ::racetrack::road::ghost $CarName } else { ::racetrack::road::gone ghost }
}

# The rival to race: auto, a rival's name, best (your own best race) or off.
proc ::racetrack::drive::rival {{name ""}} {
    variable Choice
    variable Record
    variable Saved
    variable Built
    if {$name eq ""} { return $Choice }
    set all [concat auto $::racetrack::driver::RIVALS best off]
    if {$name ni $all} {
        return -code error -errorcode {RACETRACK VALUE} "racetrack rival \"$name\": one of [join $all {, }]"
    }
    if {$Built ne ""} {
        if {$name eq "best" && ![dict exists $Record best]} {
            return -code error -errorcode {RACETRACK STATE} "racetrack rival best: there is no race of yours on this circuit yet"
        }
        if {$name in $::racetrack::driver::RIVALS && ![dict exists $Record rivals $name]} {
            return -code error -errorcode {RACETRACK STATE} "racetrack rival $name: their race is still being worked out"
        }
    }
    set Choice $name
    if {$Saved ne ""} { PickGhost; Apply 0 }
    Tell rival
    return $Choice
}

# This circuit's records: {best lap medal rivals}, rivals name → s.
proc ::racetrack::drive::records {{what ""}} {
    variable Record
    variable Built
    variable Choice
    Need records
    if {$what ni {"" clear}} {
        return -code error -errorcode {RACETRACK VALUE} "racetrack records \"$what\": clear, or nothing"
    }
    if {$what eq "clear"} {
        ::racetrack::race::forget_record [dict get $Built id]
        set Record [dict remove $Record best lap trace medal]
        if {$Choice eq "best"} { set Choice auto }
        Tell rival
    }
    dict merge {best "" lap "" medal none} [dict filter $Record key best lap medal] [list rivals [::racetrack::race::times $Record]]
}

# What the car has to show for it, at the finish.
proc ::racetrack::drive::Finish {} {
    variable Built
    variable Car
    variable Record
    variable Trace
    variable Result
    set marks [dict get $Car marks]
    set t [lindex $marks end]
    set lap Inf
    set from 0.0
    foreach m $marks { set lap [expr {min($lap, $m - $from)}]; set from $m }
    lappend Trace [dict values [::racetrack::car::spot $Car [dict get $Built circuit]]]
    lassign [::racetrack::race::improve $Record [dict create t $t lap $lap trace $Trace]] Record new
    set Result [dict create t $t lap $lap medal [::racetrack::race::medal $t [::racetrack::race::times $Record]] new $new]
    ::racetrack::race::keep_record [dict get $Built id] $Record
}

# The seconds to the ghost, − when ahead of it: how long ago (or how soon) it
# was where the car is. "" when there is none.
proc ::racetrack::drive::Gap {} {
    variable Ghost
    variable GhostAt
    variable Car
    variable Built
    if {![llength $Ghost] || $Built eq ""} { return "" }
    set s [dict get [::racetrack::car::spot $Car [dict get $Built circuit]] s]
    set last [expr {[llength $Ghost] - 1}]
    while {$GhostAt < $last && [lindex $Ghost $GhostAt 0] < $s} { incr GhostAt }
    while {$GhostAt > 0 && [lindex $Ghost $GhostAt-1 0] >= $s} { incr GhostAt -1 }
    set there $GhostAt
    if {$GhostAt > 0} {
        set a [lindex $Ghost $GhostAt-1 0]; set b [lindex $Ghost $GhostAt 0]
        if {$b > $a} { set there [expr {$GhostAt - 1 + min(1.0, ($s - $a) / double($b - $a))}] }
    }
    expr {[dict get $Car clock] / 60.0 - $there / 10.0}
}

# What each segment of a circuit is called.
proc ::racetrack::drive::PlaceNames {c} {
    set count [dict create H 0 E 0]
    lmap s [dict get $c segs] {
        set t [lindex $s 0]
        switch -- $t {
            H { dict incr count H; set name "helix [dict get $count H]" }
            E { dict incr count E; set name "strand [dict get $count E]" }
            L { set name loop; if {[lindex $s 3] < 0} { set name start } }
            G { set name gap }
            default { set name start }
        }
        set name
    }
}

# --- the race -----------------------------------------------------------------------------------

# Start a race, at the lights; or go on with a paused one.
proc ::racetrack::drive::start {} {
    variable State
    variable Before
    Need drive
    switch -- $State {
        lights - racing { return "" }
        paused {
            SetState $Before
            Begin
            return ""
        }
    }
    Lights
}

# A new race from the lights.
proc ::racetrack::drive::reset {} {
    variable State
    Need reset
    Lights
    Tell reset
    return ""
}

# To the lights. When that fails, VMD's display and keys are the user's again.
proc ::racetrack::drive::Lights {} {
    if {[catch {ToLights} err opts]} {
        catch {stop}
        return -options $opts $err
    }
    return ""
}

proc ::racetrack::drive::ToLights {} {
    variable Built
    variable Saved
    variable Camera
    variable CarName
    variable Wait
    variable State
    End
    EndFoldPark
    if {$Saved eq ""} {
        set Saved [dict create views [vmdkit vmd views [molinfo list]] projection [display get projection] \
            nearclip [display get nearclip] farclip [display get farclip]]
        if {$Camera ne "overview"} { DriveDisplay }
        if {[::racetrack::hotkeys::able]} { ::racetrack::hotkeys::take ::racetrack::from_display }
    }
    ::racetrack::road::car $CarName
    ::racetrack::road::pickups_shown [dict get $Built circuit] {}
    NewCar
    PickGhost
    set Wait $::racetrack::race::LIGHTS
    SetState lights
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
    variable Before
    if {$State ni {lights racing finished}} { return "" }
    End
    set Before $State
    SetState paused
    return ""
}

# The race over: the user's view back, what only a race needs gone.
proc ::racetrack::drive::stop {} {
    variable State
    variable Saved
    variable Built
    variable Camera
    End
    if {$Saved ne ""} {
        ::racetrack::hotkeys::put_back
        # (with the overview camera the display is the user's already, turned as
        # they like)
        if {$Camera ne "overview"} { SavedDisplay }
        set Saved ""
        ::racetrack::road::drive_only
    }
    if {$Built ne ""} {
        NewCar
        SetState ready
    }
    return ""
}

# --- the tick -----------------------------------------------------------------------------------

# dt s of a race: the lights or the car, the sway, the pickups, the camera.
proc ::racetrack::drive::step {dt} {
    variable Built
    variable Now
    variable Car
    variable State
    variable Clock
    variable Wait
    variable Trace
    variable Swayed
    if {$Built eq "" || $State ni {lights racing finished}} { return "" }
    set c [dict get $Built circuit]
    set go $dt
    if {$State eq "lights"} {
        set Wait [expr {$Wait - $dt}]
        set go 0.0
        if {$Wait <= 1e-9} {
            set go [expr {-$Wait}]
            SetState racing
        }
    }
    if {$go > 0} {
        set Car [::racetrack::car::advance $Car [Pedals] $c $go]
        # (its race kept as a rival's is: ten places a second)
        while {$State ne "finished" && [llength $Trace] <= [dict get $Car clock] / 6} {
            lappend Trace [dict values [::racetrack::car::spot $Car $c]]
        }
        foreach e [dict get $Car events] {
            switch -- [lindex $e 0] {
                pickup { ::racetrack::road::pickups_shown $c [dict get $Car taken] }
                lap {
                    ::racetrack::road::pickups_shown $c [dict get $Car taken]
                    if {[lindex $e 1] == [dict get $Car laps] - 1} { ::racetrack::hud::say "LAST LAP" }
                }
                fell { ::racetrack::hud::say "FELL: TOO SLOW" 2 }
                fence { ::racetrack::hud::say "INTO THE FENCE" 1.5 }
                finish {
                    Finish
                    SetState finished
                    Tell finish
                }
            }
        }
    }
    set Clock [expr {$Clock + min($dt, 0.05)}]
    if {[dict size [dict get $Built samples]]} {
        # (the soft road near the car only, once a tick; and not when it would be
        # drawn as it is: none of it near, or a trajectory still on the same frame)
        set s [dict get $Car s]
        set ks [::racetrack::road::near $s]
        set for [list $ks ""]
        if {[llength $ks]} { lset for 1 [::racetrack::features::sway_phase $Clock [dict get $Built disp]] }
        if {$for ne $Swayed} {
            set Now [Sway $ks]
            ::racetrack::road::sway_road $Now $s
            set Swayed $for
        }
    }
    Apply $dt
    Tell tick
    return ""
}

# The pedals and the wheel as they are held. (Boost pulls without the throttle too.)
proc ::racetrack::drive::Pedals {} {
    variable Held
    set boost [expr {"boost" in $Held}]
    dict create throttle [expr {$boost || "throttle" in $Held}] brake [expr {"brake" in $Held}] \
        steer [expr {("left" in $Held) - ("right" in $Held)}] boost $boost
}

# The sway now of soft runs ks (as racetrack::road::near gives them).
proc ::racetrack::drive::Sway {ks} {
    variable Built
    variable Clock
    set samples {}
    foreach k $ks { lappend samples {*}[dict get $Built samples $k] }
    if {![llength $samples]} { return {} }
    ::racetrack::features::sway [dict get $Built f] $Clock [dict get $Built disp] $samples
}

# --- the camera ---------------------------------------------------------------------------------

proc ::racetrack::drive::DriveDisplay {} {
    variable NEARCLIP
    variable FARCLIP
    display projection Perspective
    display nearclip set $NEARCLIP
    display farclip set $FARCLIP
    ::racetrack::sky::on
    variable Built
    ::racetrack::hud::show [dict get $Built circuit] [dict get $Built residues]
}

# The views, projection and clips as they were before the race. A molecule
# loaded during it gets the road's saved view (else the source's).
proc ::racetrack::drive::SavedDisplay {} {
    variable Saved
    variable Built
    ::racetrack::hud::hide
    set views [dict get $Saved views]
    set like ""
    if {$Built ne ""} {
        foreach m [list [dict get $Built road] [dict get $Built mol]] {
            if {[dict exists $views $m]} { set like [dict get $views $m]; break }
        }
    }
    foreach m [molinfo list] {
        if {![dict exists $views $m] && $like ne ""} { dict set views $m $like }
    }
    vmdkit vmd set_views $views
    ::racetrack::sky::put_back
    display projection [dict get $Saved projection]
    display nearclip set [dict get $Saved nearclip]
    display farclip set [dict get $Saved farclip]
}

# Every loaded molecule seen from a pose {eye right up back} (Å, unit
# vectors), but the HUD's and those in but (the cars, seated after it). Returns
# the view {center rotate scale global}. (FoldPark's player View.)
proc ::racetrack::drive::View {pose {but {}}} {
    variable SCALE
    foreach {x y z} [dict get $pose eye] break
    set center [list [list 1 0 0 [expr {-$x}]] [list 0 1 0 [expr {-$y}]] [list 0 0 1 [expr {-$z}]] {0 0 0 1}]
    set rotate [list [concat [dict get $pose right] 0] [concat [dict get $pose up] 0] \
        [concat [dict get $pose back] 0] {0 0 0 1}]
    set scale [list [list $SCALE 0 0 0] [list 0 $SCALE 0 0] [list 0 0 $SCALE 0] {0 0 0 1}]
    set global {{1 0 0 0} {0 1 0 0} {0 0 1 2} {0 0 0 1}}
    set view [list $center $rotate $scale $global]
    set but [concat $but [::racetrack::hud::mols]]
    # (VMD's own command, as vmdkit vmd set_views calls it: these molecules are
    # there, and its check of each takes longer than the setting)
    foreach m [molinfo list] {
        if {$m ni $but} { molinfo $m set {center_matrix rotate_matrix scale_matrix global_matrix} $view }
    }
    return $view
}

# A place on the circuit {s phi d z} in VMD's space: {position right up
# forward}, Å and unit vectors; on soft road, as high as it sways.
proc ::racetrack::drive::Framed {spot} {
    variable Built
    variable Now
    set c [dict get $Built circuit]
    set pl [dict get $Built placement]
    set s [dict get $spot s]
    foreach {pos fw up left} [::racetrack::circuit::frame_at $c $s [dict get $spot phi]] break
    set z [dict get $spot z]
    set i [expr {int($s) % [dict get $c n]}]
    if {[dict exists $Now $i]} { set z [expr {$z + [dict get $Now $i]}] }
    set pos [::foldpark::vec::addscaled [::foldpark::vec::addscaled $pos $left [dict get $spot d]] $up $z]
    dict create position [::racetrack::circuit::to_world $pl $pos] \
        right [::foldpark::vec::mul [::racetrack::circuit::direction $pl $left] -1.0] \
        up [::racetrack::circuit::direction $pl $up] forward [::racetrack::circuit::direction $pl $fw]
}

# A camera pose looking from eye to target (Å), up the road's up.
proc ::racetrack::drive::Look {eye target up} {
    set back [::foldpark::vec::norm [::foldpark::vec::sub $eye $target]]
    set right [::foldpark::vec::norm [::foldpark::vec::cross $up $back]]
    set u [::foldpark::vec::cross $back $right]
    dict create eye $eye right $right up $u back $back
}

# Where a camera is for a car on circuit c: {eye target up}, m, in the
# circuit's space. The chase camera keeps 7 m behind along the road, round loops
# too, and follows with a little lag what it was dt s ago (was); the cockpit's
# is the driver's eye.
proc ::racetrack::drive::pose {mode c car {was ""} {dt 0}} {
    variable CHASE_BACK
    variable CHASE_UP
    variable CHASE_AHEAD
    variable CHASE_TIME
    variable CHASE_JUMP
    variable EYE_UP
    variable EYE_AHEAD
    set spot [::racetrack::car::spot $car $c]
    set s [dict get $spot s]; set phi [dict get $spot phi]
    set d [dict get $spot d]; set z [dict get $spot z]
    if {[dict get $car down] > 0} { set z 0.0 }
    foreach {pos fw up left} [::racetrack::circuit::frame_at $c $s $phi] break
    if {$mode eq "cockpit"} {
        set eye [::foldpark::vec::addscaled [::foldpark::vec::addscaled $pos $left $d] $up [expr {$z + $EYE_UP}]]
        return [dict create eye $eye target [::foldpark::vec::addscaled $eye $fw $EYE_AHEAD] up $up]
    }
    foreach {what m h} [list eye [expr {-$CHASE_BACK}] $CHASE_UP target $CHASE_AHEAD 0.0] {
        foreach {ws wphi} [::racetrack::circuit::ahead $c $s $phi $m] break
        foreach {p - u l} [::racetrack::circuit::frame_at $c $ws $wphi] break
        set $what [::foldpark::vec::addscaled [::foldpark::vec::addscaled $p $l $d] $u [expr {$h + $z}]]
    }
    if {$was ne "" && $dt > 0 && [::foldpark::vec::dist $eye [dict get $was eye]] < $CHASE_JUMP} {
        set g [expr {1 - exp(-$dt / $CHASE_TIME)}]
        set eye [::foldpark::vec::lerp [dict get $was eye] $eye $g]
        set target [::foldpark::vec::lerp [dict get $was target] $target $g]
        set up [::foldpark::vec::norm [::foldpark::vec::lerp [dict get $was up] $up $g]]
    }
    dict create eye $eye target $target up $up
}

# The camera, the car and the ball on the protein where the car is.
proc ::racetrack::drive::Apply {dt} {
    variable Built
    variable Saved
    variable Camera
    variable Chase
    variable Car
    variable Residue
    variable Ghost
    variable GhostSpot
    variable Clock
    if {$Saved eq "" || $Built eq ""} return
    set c [dict get $Built circuit]
    set spot [::racetrack::car::spot $Car $c]
    set r [lindex [dict get $c res] [expr {int([dict get $spot s]) % [dict get $c n]}]]
    if {$r >= 0} { set Residue $r }
    ::racetrack::road::marker [dict get $Built mol] [dict get [lindex [dict get $Built residues] $Residue] index]
    # the road's view: the one set here, or the user's (overview), read once. The
    # cars are seen through it from their own places: seat_at sets their views,
    # View leaves them (with no road they are not seated, and View sets them)
    set road [::racetrack::road::mol_of road]
    set view ""
    if {$Camera ne "overview"} {
        set Chase [pose $Camera $c $Car $Chase $dt]
        set pl [dict get $Built placement]
        set seated {}
        if {$road ne ""} {
            set seated [list [::racetrack::road::mol_of car]]
            if {[llength $Ghost]} { lappend seated [::racetrack::road::mol_of ghost] }
        }
        set view [View [Look [::racetrack::circuit::to_world $pl [dict get $Chase eye]] [::racetrack::circuit::to_world $pl [dict get $Chase target]] \
            [::racetrack::circuit::direction $pl [dict get $Chase up]]] $seated]
        if {$road eq ""} { set view "" }
    } elseif {$road ne ""} {
        set view [::racetrack::road::road_view]
    }
    set size [expr {1.0 / $::racetrack::circuit::SCALE}]
    ::racetrack::road::seat_at car [Framed $spot] $size $view
    if {[llength $Ghost]} {
        set GhostSpot [::racetrack::race::at $Ghost [expr {[dict get $Car clock] / 60.0}]]
        ::racetrack::road::seat_at ghost [Framed $GhostSpot] $size $view
    }
    if {$Camera ne "overview"} { ::racetrack::hud::refresh [status] $GhostSpot $Clock }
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
        } elseif {$was eq "overview"} {
            set Saved [dict replace $Saved views [vmdkit vmd views [molinfo list]] projection [display get projection] \
                nearclip [display get nearclip] farclip [display get farclip]]
            DriveDisplay
        }
        Apply 0
    }
    Tell camera
    return $Camera
}

# The car: one of FoldPark's five.
proc ::racetrack::drive::car {{name ""}} {
    variable CarName
    variable Saved
    if {$name eq ""} { return $CarName }
    if {$name ni [::foldpark::carts::names]} {
        return -code error -errorcode {RACETRACK VALUE} "racetrack car \"$name\": one of [join [::foldpark::carts::names] {, }]"
    }
    set CarName $name
    if {$Saved ne ""} { ::racetrack::road::car $name; Apply 0 }
    Tell car
    return $CarName
}

# The driving actions held: with an action and on|off, set; returns those held.
proc ::racetrack::drive::input {{action ""} {on ""}} {
    variable Held
    variable ACTIONS
    if {$action eq ""} { return [lsort $Held] }
    if {$action ni $ACTIONS} {
        return -code error -errorcode {RACETRACK VALUE} "racetrack input \"$action\": one of [join $ACTIONS {, }]"
    }
    if {![string is boolean -strict $on]} {
        return -code error -errorcode {RACETRACK VALUE} "racetrack input $action \"$on\": on or off"
    }
    set i [lsearch -exact $Held $action]
    if {[string is true $on] && $i < 0} { lappend Held $action }
    if {![string is true $on] && $i >= 0} { set Held [lreplace $Held $i $i] }
    lsort $Held
}

# Where the race is. time is the race's, negative at the lights.
proc ::racetrack::drive::status {} {
    variable State
    variable Before
    variable Car
    variable Camera
    variable CarName
    variable Built
    variable Wait
    variable Record
    variable Result
    variable Saved
    variable GhostName
    set out [dict create state $State lap 0 laps 0 s 0.0 d 0.0 v 0.0 time 0.0 lap_time 0.0 best "" medal none rival "" gap "" result {} \
        charge 0.0 residue "" element "" camera $Camera car $CarName flex "" mutations {} length 0 loops 0 jumps 0]
    if {$Built eq ""} { return $out }
    set c [dict get $Built circuit]
    set spot [::racetrack::car::spot $Car $c]
    set marks [dict get $Car marks]
    set at $State
    if {$State eq "paused"} { set at $Before }
    set time [expr {[dict get $Car clock] / 60.0}]
    set lap 0
    switch -- $at {
        lights { set time [expr {-$Wait}] }
        racing { set lap [expr {[dict get $Car lap] + 1}] }
        finished { set time [lindex $marks end]; set lap [dict get $Car laps] }
    }
    set since 0.0
    if {[llength $marks]} { set since [lindex $marks end] }
    foreach {residue element} [Where [dict get $spot s]] break
    foreach k {best medal} { if {[dict exists $Record $k]} { dict set out $k [dict get $Record $k] } }
    # (the one raced now, else the one to be raced next)
    if {$Saved ne "" && $State ne "finished"} {
        dict set out rival $GhostName
        dict set out gap [Gap]
    } else {
        dict set out rival [Target]
    }
    dict set out result $Result
    dict replace $out lap $lap laps [dict get $Car laps] s [dict get $spot s] d [dict get $spot d] v [dict get $Car v] \
        time $time lap_time [expr {max(0.0, $time - $since)}] charge [dict get $Car charge] residue $residue element $element \
        flex [dict get $Built flex] mutations [dict get $Built mutations] length [dict get $c n] \
        loops [llength [lsearch -all -index 0 [dict get $c stands] loop]] jumps [llength [lsearch -all -index 0 [dict get $c stands] jump]]
}

# The residue at s and the element it is in: {Lys 27} {helix 1}; "" and start
# off the chain.
proc ::racetrack::drive::Where {s} {
    variable Built
    variable Places
    set c [dict get $Built circuit]
    set i [expr {int($s) % [dict get $c n]}]
    set element [lindex $Places [::racetrack::circuit::SegmentAt [dict get $c B] $i]]
    set r [lindex [dict get $c res] $i]
    if {$r < 0} { return [list "" $element] }
    set q [lindex [dict get $Built residues] $r]
    list "[string totitle [dict get $q name]] [dict get $q num][dict get $q ins]" $element
}

# For the tests: the car at s (m), at v, d across; the laps before it done.
proc ::racetrack::drive::set_car {s {v 0.0} {d 0.0}} {
    variable Car
    variable Built
    set Car [dict replace $Car s [expr {double($s)}] v [expr {double($v)}] d [expr {double($d)}] w 0.0 loop "" air "" down 0 \
        lap [expr {max([dict get $Car lap], int($s / [dict get $Built circuit n]))}]]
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
    variable After ""
    variable Last
    variable PERIOD
    variable State
    set dt [::foldpark::kit::since Last]
    # (the source deleted, and VMD's news of it still to come)
    Heard tick
    if {[catch {step $dt} err]} {
        vmdkit log error "RaceTrack: the race stopped: $err"
        End
        catch {stop}
        return
    }
    if {$State in {lights racing finished} && $After eq ""} {
        set After [after $PERIOD ::racetrack::drive::Beat]
    }
}

# --- listeners ----------------------------------------------------------------------------------

# Call cmd with an event (tick, state, camera, car, rival, rivals, finish,
# reset) and the status; returns a token.
# (on, off and Told: the listeners, as FoldPark and RaceTrack keep them)
::foldpark::kit::listeners ::racetrack::drive rtl {RaceTrack: a listener}

proc ::racetrack::drive::Tell {event} {
    variable Listeners
    if {[dict size $Listeners] == 0} return
    set st [status]
    Told $event $st
}

proc ::racetrack::drive::SetState {state} {
    variable State
    if {$state eq $State} return
    set State $state
    Tell state
}

package provide racetrack::drive 0.2.0
