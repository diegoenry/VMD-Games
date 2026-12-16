# racetrack::gui — RaceTrack's window: build a stage, drive it with the
# keys, and the run board. It acts through racetrack's commands; it listens
# to the drive (racetrack::drive::on) and follows its camera and car when
# the console changes them. Never update (T-TK4).
#
# The keys: ↑/W throttle, ↓/S brake, ←→/A D steer, held as racetrack::keys
# says (a repeat's release and press 30 ms apart is still held), Space boosts;
# a poll every 16 ms gives the held keys to racetrack input. P pauses or goes
# on, C the next camera, M the maps, R a new race, Esc stops. They work in this
# window and, during a race, in VMD's 3D window, whose first key gives this one
# the keyboard (from_display).

package require Tcl 8.6-
package require Tk
package require vmdkit
foreach ::racetrack::_p {theme fonts tip toolbar window molpick job vmd} {
    package require vmdkit::$::racetrack::_p 1.0
}
unset ::racetrack::_p
package require racetrack::keys 0.1
package require racetrack::drive 0.1

namespace eval ::racetrack::gui {
    variable w .racetrack
    # widgets: mol piece flex mutations color build drive reset stop camera car
    # run last best speed used tb; values under v,<name>
    variable S
    array set S {}
    variable Keys ""
    # the actions the keys held at the last push
    variable Pushed {}
    # the command keys (P C M R Escape) down: keysym → the ms it counts as down
    # until, and released: keysym → ms
    variable Down [dict create]
    variable Up [dict create]
    variable Poll ""
    variable POLL 16
    variable REPEAT 30
    # ms: a key of the 3D window is let go after this, unless it repeats here
    variable UNHEARD 700
    variable Token ""
    variable Busy 0
    # the build settings as the window last had them (kept when it closes)
    variable Kept {flex Auto mutations "" color Structure}
    variable FLEX {auto Auto bfactor B-factor plddt pLDDT trajectory Trajectory none None}
    variable COLORS {ss Structure flex Flexibility}
    variable CAMERAS {chase Chase cockpit Cockpit overview Overview}
}

# The window, made when missing; returns its path.
proc ::racetrack::gui::show {} {
    variable w
    if {![winfo exists $w]} { Make }
    wm deiconify $w
    raise $w
    return $w
}

proc ::racetrack::gui::Make {} {
    variable w
    variable S
    variable Keys
    variable Token
    variable Pushed
    array unset S
    set Keys [::racetrack::keys::new]
    set Pushed {}
    vmdkit theme init Rt
    vmdkit window make $w -title RaceTrack -prefix Rt -layout {toolbar main status} -minmain {440 120} \
        -ondestroy ::racetrack::gui::Destroyed
    set tb [vmdkit toolbar make [vmdkit window part $w toolbar].tb -prefix Rt]
    pack $tb -fill x
    set S(tb) $tb
    vmdkit toolbar ring $tb -tip "Building the circuit"
    set main [vmdkit window part $w main]
    StagePart $main.stage
    DrivePart $main.drive
    BoardPart $main.board
    ttk::label $main.keys -text "↑ W throttle · ↓ S brake · ← → A D steer · Space boost\nP pause · C camera · M maps · R new race · Esc stop, here and in the 3D window during a race"
    grid $main.stage -row 0 -column 0 -sticky ew -padx 6 -pady {6 3}
    grid $main.drive -row 1 -column 0 -sticky ew -padx 6 -pady 3
    grid $main.board -row 2 -column 0 -sticky ew -padx 6 -pady 3
    grid $main.keys -row 3 -column 0 -sticky w -padx 8 -pady {3 6}
    grid columnconfigure $main 0 -weight 1
    # the keys: a bind tag ahead of every widget's but the mutations' entry
    # (typing there is not driving)
    bind RaceTrackKeys <KeyPress> {::racetrack::gui::KeyDown %K}
    bind RaceTrackKeys <KeyRelease> {::racetrack::gui::KeyUp %K}
    foreach widget [Descendants $w] {
        if {$widget eq $S(mutations)} continue
        bindtags $widget [linsert [bindtags $widget] 0 RaceTrackKeys]
    }
    bind $w <FocusOut> {::racetrack::gui::FocusOut %W %d}
    set Token [::racetrack::drive::on ::racetrack::gui::Heard]
    trace add variable ::racetrack::drive::Camera write ::racetrack::gui::CameraShown
    trace add variable ::racetrack::drive::CarName write ::racetrack::gui::CarShown
    vmdkit window fit $w
    FillPieces [vmdkit molpick get $S(mol)]
    Board [racetrack status]
    Buttons
    StartPoll
    if {[dict get [racetrack status] state] eq "idle"} {
        vmdkit window status $w "Choose a molecule and a chain, then Build."
    } else {
        vmdkit window status $w "A circuit is built. Race!"
    }
}

proc ::racetrack::gui::Descendants {top} {
    set out [list $top]
    foreach child [winfo children $top] { lappend out {*}[Descendants $child] }
    return $out
}

# Closed: the drive stopped (the views as before it), the keys let go, the
# build stopped, the stage kept, the build settings kept.
proc ::racetrack::gui::Destroyed {top} {
    variable S
    variable Token
    variable Busy
    variable Kept
    variable Poll
    variable Keys
    foreach k [dict keys $Kept] {
        if {[info exists S(v,$k)]} { dict set Kept $k $S(v,$k) }
    }
    if {$Poll ne ""} { after cancel $Poll; set Poll "" }
    set Busy 0
    if {$Token ne ""} { catch {::racetrack::drive::off $Token}; set Token "" }
    trace remove variable ::racetrack::drive::Camera write ::racetrack::gui::CameraShown
    trace remove variable ::racetrack::drive::CarName write ::racetrack::gui::CarShown
    catch {vmdkit job stop -host RaceTrack}
    set Keys [::racetrack::keys::new]
    catch {Push}
    catch {racetrack stop}
    array unset S
}

proc ::racetrack::gui::Status {text} {
    variable w
    if {[winfo exists $w]} { vmdkit window status $w $text }
}

# A command of racetrack's; its error goes to the status line.
proc ::racetrack::gui::Do {args} {
    if {[catch {racetrack {*}$args} err]} { Status $err; return 0 }
    return 1
}

# --- Stage --------------------------------------------------------------------------------------

proc ::racetrack::gui::StagePart {f} {
    variable S
    variable Kept
    variable FLEX
    variable COLORS
    ttk::labelframe $f -text Circuit -padding 6
    dict for {k v} $Kept { set S(v,$k) $v }
    ttk::label $f.lmol -text Molecule
    set S(mol) [vmdkit molpick make $f.mol -prefix Rt -top 0 -width 16 -command ::racetrack::gui::FillPieces]
    ttk::label $f.lpiece -text Chain
    set S(v,piece) ""
    set S(piece) [ttk::combobox $f.piece -state readonly -width 14 -textvariable ::racetrack::gui::S(v,piece)]
    ttk::label $f.lflex -text Flexibility
    set S(flex) [ttk::combobox $f.flex -state readonly -width 12 -values [dict values $FLEX] \
        -textvariable ::racetrack::gui::S(v,flex)]
    ttk::label $f.lcolor -text Colour
    set S(color) [ttk::combobox $f.color -state readonly -width 12 -values [dict values $COLORS] \
        -textvariable ::racetrack::gui::S(v,color)]
    ttk::label $f.lmut -text Mutations
    set S(mutations) [ttk::entry $f.mut -width 24 -textvariable ::racetrack::gui::S(v,mutations)]
    vmdkit tip add $S(mutations) "Made to the chain before it is raced, like K48R A28V"
    set S(build) [ttk::button $f.build -text Build -command ::racetrack::gui::Build]
    grid $f.lmol $f.mol $f.lpiece $f.piece -sticky w -padx 3 -pady 2
    grid $f.lflex $f.flex $f.lcolor $f.color -sticky w -padx 3 -pady 2
    grid $f.lmut $f.mut - $f.build -sticky w -padx 3 -pady 2
    grid configure $f.mut -sticky ew
}

proc ::racetrack::gui::FillPieces {mol} {
    variable S
    set labels {}
    if {$mol ne "" && [catch {racetrack pieces $mol} pieces] == 0} {
        foreach p $pieces { if {![dict get $p isNucleic]} { lappend labels [dict get $p label] } }
    }
    $S(piece) configure -values $labels
    set S(v,piece) [lindex $labels 0]
}

proc ::racetrack::gui::Key2 {map label} {
    dict for {k v} $map { if {$v eq $label} { return $k } }
    return [lindex [dict keys $map] 0]
}

# Build in the background: the controls disabled while it runs.
proc ::racetrack::gui::Build {} {
    variable S
    variable FLEX
    variable COLORS
    variable Busy
    set mol [vmdkit molpick get $S(mol)]
    if {$mol eq ""} {
        Status "Load a molecule first."
        return
    }
    set argv [list -mol $mol -piece $S(v,piece) -mutations $S(v,mutations) \
        -flex [Key2 $FLEX $S(v,flex)] -color [Key2 $COLORS $S(v,color)]]
    SetBusy 1
    vmdkit toolbar progress $S(tb) busy -text "Building…"
    Status "Building the circuit…"
    vmdkit job start [list ::racetrack::gui::BuildWork $argv] -host RaceTrack -label "RaceTrack build" \
        -progress ::racetrack::gui::BuildProgress -done ::racetrack::gui::Built
}

proc ::racetrack::gui::BuildWork {argv} {
    set P [::racetrack::Rethrow { vmdkit spec values $::racetrack::BUILD $argv -call "racetrack build" }]
    ::racetrack::Build $P {vmdkit job tick}
}

proc ::racetrack::gui::BuildProgress {done total} {
    variable S
    if {![info exists S(tb)] || ![winfo exists $S(tb)] || $total <= 0} return
    vmdkit toolbar progress $S(tb) [expr {double($done) / $total}] -text "Building…"
}

proc ::racetrack::gui::Built {status} {
    variable S
    variable w
    variable Busy
    set Busy 0
    if {![winfo exists $w]} return
    SetBusy 0
    vmdkit toolbar progress $S(tb) "" -text ""
    switch -- [dict get $status state] {
        done {
            set st [racetrack status]
            Status [format "Circuit built: %d m, loops: %d, jumps: %d, laps: %d. Race!" \
                [dict get $st length] [dict get $st loops] [dict get $st jumps] [dict get $st laps]]
        }
        stopped { Status "Build stopped." }
        default { Status [dict get $status error] }
    }
    Board [racetrack status]
    Buttons
}

proc ::racetrack::gui::SetBusy {on} {
    variable S
    variable Busy
    set Busy $on
    foreach k {build mol piece flex color mutations} { Able $S($k) [expr {!$on}] }
    Buttons
}

proc ::racetrack::gui::Able {widget on} {
    if {![winfo exists $widget]} return
    if {[winfo class $widget] in {TCombobox}} {
        if {$on} { $widget state {!disabled readonly} } else { $widget state disabled }
        return
    }
    if {[catch {
        if {$on} { $widget state !disabled } else { $widget state disabled }
    }]} {
        foreach c [winfo children $widget] { Able $c $on }
    }
}

# --- Drive --------------------------------------------------------------------------------------

proc ::racetrack::gui::DrivePart {f} {
    variable S
    variable CAMERAS
    ttk::labelframe $f -text Race -padding 6
    set S(drive) [ttk::button $f.drive -text "Race ▶" -command ::racetrack::gui::DriveOrPause]
    set S(reset) [ttk::button $f.reset -text "New race" -command {::racetrack::gui::Do reset}]
    set S(stop) [ttk::button $f.stop -text Stop -command {::racetrack::gui::Do stop}]
    ttk::label $f.lcamera -text Camera
    set S(v,camera) [dict get $CAMERAS [racetrack camera]]
    set S(camera) [ttk::combobox $f.camera -state readonly -width 10 -values [dict values $CAMERAS] \
        -textvariable ::racetrack::gui::S(v,camera)]
    bind $S(camera) <<ComboboxSelected>> {::racetrack::gui::Do camera [::racetrack::gui::Key2 $::racetrack::gui::CAMERAS $::racetrack::gui::S(v,camera)]}
    ttk::label $f.lcar -text Car
    set S(v,car) [string totitle [racetrack car]]
    set S(car) [ttk::combobox $f.car -state readonly -width 10 \
        -values [lmap c [::racetrack::fp::carts::names] {string totitle $c}] -textvariable ::racetrack::gui::S(v,car)]
    bind $S(car) <<ComboboxSelected>> {::racetrack::gui::Do car [string tolower $::racetrack::gui::S(v,car)]}
    grid $f.drive $f.reset $f.stop $f.lcamera $f.camera $f.lcar $f.car -sticky w -padx 3
}

proc ::racetrack::gui::DriveOrPause {} {
    variable w
    if {[dict get [racetrack status] state] in {lights racing}} {
        Do pause
    } elseif {[Do drive]} {
        # the keys go to this window
        focus $w
    }
}

proc ::racetrack::gui::Buttons {} {
    variable S
    variable Busy
    if {![info exists S(drive)] || ![winfo exists $S(drive)]} return
    set st [dict get [racetrack status] state]
    set built [expr {$st ne "idle" && !$Busy}]
    Able $S(drive) $built
    Able $S(reset) $built
    Able $S(stop) [expr {$st in {lights racing paused finished}}]
    if {$st in {lights racing}} { $S(drive) configure -text "Pause ❚❚" } else { $S(drive) configure -text "Race ▶" }
}

proc ::racetrack::gui::CameraShown {args} {
    variable S
    variable CAMERAS
    if {[info exists S(camera)]} { set S(v,camera) [dict get $CAMERAS $::racetrack::drive::Camera] }
}

proc ::racetrack::gui::CarShown {args} {
    variable S
    if {[info exists S(car)]} { set S(v,car) [string totitle $::racetrack::drive::CarName] }
}

# --- the run board ------------------------------------------------------------------------------

proc ::racetrack::gui::BoardPart {f} {
    variable S
    ttk::labelframe $f -text "Run board" -padding 6
    set c 0
    foreach {k label} {lap Lap run "Race time" laptime "This lap" speed Speed where Where} {
        ttk::label $f.l$k -text $label
        set S(v,$k) "–"
        set S($k) [ttk::label $f.$k -textvariable ::racetrack::gui::S(v,$k) -width 12 -font RtUIBold]
        grid $f.l$k -row 0 -column $c -sticky w -padx 4
        grid $f.$k -row 1 -column $c -sticky w -padx 4
        incr c
    }
}

proc ::racetrack::gui::Time {t} {
    if {$t eq ""} { return "–" }
    format "%.2f s" $t
}

proc ::racetrack::gui::Board {st} {
    variable S
    if {![info exists S(run)]} return
    set S(v,lap) "[dict get $st lap] / [dict get $st laps]"
    set S(v,run) [Time [dict get $st time]]
    set S(v,laptime) [Time [dict get $st lap_time]]
    set S(v,speed) [format "%.0f km/h" [expr {3.6 * [dict get $st v]}]]
    set S(v,where) [string trim "[dict get $st residue] [dict get $st element]"]
}

# The drive's news: the board, the buttons, the status line.
proc ::racetrack::gui::Heard {event st} {
    variable w
    if {![winfo exists $w]} return
    Board $st
    switch -- $event {
        state { Buttons }
        finish { Status [format "Finished in %.2f s." [dict get $st time]] }
        reset { Status "At the lights." }
    }
}

# --- the keys -----------------------------------------------------------------------------------

# A key of VMD's 3D window, which never says when it is let go.
proc ::racetrack::gui::from_display {keysym} {
    variable w
    variable UNHEARD
    if {![winfo exists $w]} { show }
    focus -force $w
    catch { KeyDown $keysym [expr {[clock milliseconds] + $UNHEARD}] }
    return ""
}

# A key pressed; with a time, down until then unless it is pressed again.
proc ::racetrack::gui::KeyDown {keysym {until ""}} {
    variable Keys
    variable Down
    variable Up
    variable REPEAT
    set ms [clock milliseconds]
    if {[::racetrack::keys::action $keysym] ne ""} {
        set Keys [::racetrack::keys::press $Keys $keysym $ms $until]
        return -code break
    }
    set what ""
    switch -- $keysym {
        p - P { set what pause }
        c - C { set what camera }
        m - M { set what map }
        r - R { set what reset }
        Escape { set what stop }
    }
    if {$what eq ""} return
    # held (a repeat: Aqua presses again; X11 releases and presses again)
    set repeat [expr {([dict exists $Down $keysym] && $ms < [dict get $Down $keysym]) || ([dict exists $Up $keysym] && $ms - [dict get $Up $keysym] < $REPEAT)}]
    if {$until eq ""} { set until Inf }
    dict set Down $keysym $until
    dict unset Up $keysym
    if {!$repeat} { Act $what }
    return -code break
}

proc ::racetrack::gui::KeyUp {keysym} {
    variable Keys
    variable Down
    variable Up
    set ms [clock milliseconds]
    if {[::racetrack::keys::action $keysym] ne ""} {
        set Keys [::racetrack::keys::release $Keys $keysym $ms]
        return -code break
    }
    if {[dict exists $Down $keysym]} {
        dict unset Down $keysym
        dict set Up $keysym $ms
    }
}

proc ::racetrack::gui::Act {what} {
    variable CAMERAS
    switch -- $what {
        pause {
            switch -- [dict get [racetrack status] state] {
                lights - racing { Do pause }
                ready - paused - finished { Do drive }
            }
        }
        camera {
            set order [dict keys $CAMERAS]
            Do camera [lindex $order [expr {([lsearch -exact $order [racetrack camera]] + 1) % [llength $order]}]]
        }
        map { Do map [dict get {on off off on} [racetrack map]] }
        reset { if {[dict get [racetrack status] state] ne "idle"} { Do reset } }
        stop { Do stop }
    }
}

# The window lost the keyboard to another application or window: nothing held.
proc ::racetrack::gui::FocusOut {widget detail} {
    variable w
    variable Keys
    variable Down
    if {$widget ne $w || $detail eq "NotifyInferior"} return
    set Keys [::racetrack::keys::blur $Keys]
    set Down [dict create]
    Push
}

# What the keys changed since the last push, given to racetrack input
# (what a script or the console holds is left alone).
proc ::racetrack::gui::Push {} {
    variable Keys
    variable Pushed
    set want [::racetrack::keys::held $Keys [clock milliseconds]]
    foreach a $Pushed { if {$a ni $want} { racetrack input $a off } }
    foreach a $want { if {$a ni $Pushed} { racetrack input $a on } }
    set Pushed $want
}

proc ::racetrack::gui::StartPoll {} {
    variable Poll
    variable POLL
    if {$Poll eq ""} { set Poll [after $POLL ::racetrack::gui::Polled] }
}

proc ::racetrack::gui::Polled {} {
    variable Poll
    variable POLL
    variable w
    set Poll ""
    if {![winfo exists $w]} return
    if {[catch {Push} err]} { vmdkit log error "RaceTrack: the keys: $err" }
    set Poll [after $POLL ::racetrack::gui::Polled]
}

package provide racetrack::gui 0.1.0
