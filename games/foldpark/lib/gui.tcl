# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::gui — FoldPark's window, as the spec's sketch: Track (the
# molecule, the chain, smoothing, helix loops, return to start, colour,
# Build), Ride (Board, Pause/Resume, Restart, Overview, the camera, the
# speed, a progress bar with the stops: a click or a drag seeks), the guided
# tour's card, and the contact map's window. Every control does what a
# foldpark subcommand does: the window is one user of the command. Build
# runs as a job of FoldPark's (the toolbar's ring shows it); never `update`
# (VMDKit's trap T-TK4).

package require Tcl 8.6-
package require Tk
package require vmdkit
foreach ::foldpark::_p {theme fonts tip toolbar window molpick job vmd} {
    package require vmdkit::$::foldpark::_p 1.0
}
unset ::foldpark::_p
package require foldpark::colors 0.1
package require foldpark::chromosome 0.1
package require foldpark::scene 0.1
package require foldpark::player 0.1
package require foldpark::tour 0.1
package require foldpark::guide 0.1
package require foldpark::landscape 0.1
package require foldpark::scenery 0.1
package require foldpark::carts 0.1

namespace eval ::foldpark::gui {
    variable w .foldpark
    # widgets and values: mol open piece info smoothing loops closed spine pillars
    # color build board pause restart overview camera scenery speed cruise
    # bar where tour contactmap card tb …; the controls' variables under
    # v,<name>; v,folded: the window folded to its Ride part (H)
    variable S
    array set S {}
    # the listeners: {player token guide token}
    variable Tokens {}
    # the stops' places, for the bar's pins
    variable Stops {}
    variable Busy 0
    # the build settings as the window last had them (kept when it closes)
    variable Kept {loops 1.45 closed 1 spine 1}
    # the kind of piece chosen, and what each kind was last built or shown
    # with (as the website's viewByLibrary)
    variable Kind protein
    variable ByKind {protein {smoothing 0.62 color ss} chromosome {smoothing 0.9 color compartment}}
    variable PAD 8
    # the website's colours of the secondary structure (exporters.js SS_RGB)
    variable SS_RGB {HELIX #ff3d8c SHEET #ffb803 LOOP #21d4ed DNA #a854f7 LIFT #73859e}
    variable COLORS {
        protein {ss Structure rainbow {Rainbow (N → C)} hydro Hydrophobicity bfactor {B-factor / pLDDT}}
        chromosome {compartment Compartment rainbow Rainbow}
    }
    variable CAMERAS {cockpit Cockpit chase Chase overview Overview}
}

# --- shown, made, gone --------------------------------------------------------------------------

# The window shown (made the first time), raised. Returns its path.
proc ::foldpark::gui::show {} {
    variable w
    if {![winfo exists $w]} { Make }
    wm deiconify $w
    raise $w
    return $w
}

proc ::foldpark::gui::Make {} {
    variable w
    variable S
    variable Tokens
    array unset S
    vmdkit theme init Fp
    vmdkit window make $w -title FoldPark -prefix Fp -layout {toolbar main status} -minmain {480 120} \
        -ondestroy ::foldpark::gui::Destroyed
    set tb [vmdkit toolbar make [vmdkit window part $w toolbar].tb -prefix Fp]
    pack $tb -fill x
    set S(tb) $tb
    vmdkit toolbar ring $tb -tip "Building the track"
    set main [vmdkit window part $w main]
    TrackPart $main.track
    RidePart $main.ride
    TourPart $main.tour
    grid $main.track -row 0 -column 0 -sticky ew -padx 6 -pady {6 3}
    grid $main.ride -row 1 -column 0 -sticky ew -padx 6 -pady 3
    grid $main.tour -row 2 -column 0 -sticky ew -padx 6 -pady 3
    grid $S(card) -row 3 -column 0 -sticky nsew -padx 6 -pady {3 6}
    grid remove $S(card)
    grid columnconfigure $main 0 -weight 1
    grid rowconfigure $main 3 -weight 1
    # Space is the window's pause key whichever control has the keyboard (a
    # click gives a button the keyboard, and its own Space would press it):
    # a bind tag ahead of every widget's, ended with break
    bind FoldParkKeys <KeyPress-space> {::foldpark::gui::Key space; break}
    # 1 2 3 the cameras, C the next one, H the window folded to its Ride part
    foreach {key what} {1 cockpit 2 chase 3 overview c cycle C cycle h fold H fold} {
        bind FoldParkKeys <KeyPress-$key> [list ::foldpark::gui::Key $what]\;break
    }
    set S(v,folded) 0
    foreach widget [Descendants $w] { bindtags $widget [linsert [bindtags $widget] 0 FoldParkKeys] }
    bind $w <KeyPress-r> {::foldpark::gui::Key restart}
    bind $w <KeyPress-R> {::foldpark::gui::Key restart}
    bind $w <Escape> {::foldpark::gui::Key overview}
    set Tokens [list player [::foldpark::player::on ::foldpark::gui::Heard] guide [::foldpark::guide::on ::foldpark::gui::Toured]]
    trace add variable ::foldpark::scenery::Name write ::foldpark::gui::SceneryShown
    trace add variable ::foldpark::scene::Pillars write ::foldpark::gui::PillarsShown
    trace add variable ::foldpark::player::Car write ::foldpark::gui::CartShown
    trace add variable ::foldpark::player::Speed write ::foldpark::gui::SpeedShown
    trace add variable ::foldpark::scene::Mode write ::foldpark::gui::ColorShown
    vmdkit window fit $w
    FillPieces [vmdkit molpick get $S(mol)]
    Buttons
    DrawBar
    UpdateCard [::foldpark::guide::state]
    vmdkit window status $w "Choose a molecule and a chain, then Build."
}

# A window and every window inside it.
proc ::foldpark::gui::Descendants {top} {
    set out [list $top]
    foreach child [winfo children $top] { lappend out {*}[Descendants $child] }
    return $out
}

# Closed or destroyed: the ride left (the views as before it), the build
# stopped (the controls free when the window opens again), the track kept
# drawn, the build settings kept.
proc ::foldpark::gui::Destroyed {top} {
    variable Tokens
    variable S
    variable Busy
    variable Kept
    foreach k [dict keys $Kept] {
        if {[info exists S(v,$k)]} { dict set Kept $k $S(v,$k) }
    }
    if {[info exists S(v,smoothing)]} { KeepKind }
    set Busy 0
    foreach {kind token} $Tokens { catch {::foldpark::${kind}::off $token} }
    set Tokens {}
    trace remove variable ::foldpark::scenery::Name write ::foldpark::gui::SceneryShown
    trace remove variable ::foldpark::scene::Pillars write ::foldpark::gui::PillarsShown
    trace remove variable ::foldpark::player::Car write ::foldpark::gui::CartShown
    trace remove variable ::foldpark::player::Speed write ::foldpark::gui::SpeedShown
    trace remove variable ::foldpark::scene::Mode write ::foldpark::gui::ColorShown
    catch {vmdkit job stop -host FoldPark}
    catch {::foldpark::cmd_overview}
    catch {::foldpark::contactview::hide}
    array unset S
}

proc ::foldpark::gui::Status {text} {
    variable w
    if {[winfo exists $w]} { vmdkit window status $w $text }
}

# --- Track --------------------------------------------------------------------------------------

proc ::foldpark::gui::TrackPart {f} {
    variable S
    variable COLORS
    variable Kept
    variable Kind
    variable ByKind
    ttk::labelframe $f -text Track -padding 6
    dict for {k v} $Kept { set S(v,$k) $v }
    set S(v,pillars) [::foldpark::scene::pillars]
    set S(v,smoothing) [dict get $ByKind $Kind smoothing]
    set S(v,color) [dict get $COLORS $Kind [dict get $ByKind $Kind color]]
    set S(v,piece) ""
    set S(v,info) ""
    ttk::label $f.lmol -text Molecule
    set S(mol) [vmdkit molpick make $f.mol -prefix Fp -top 0 -width 16 -command ::foldpark::gui::FillPieces]
    set S(open) [ttk::button $f.open -text "Open chromosome…" -command ::foldpark::gui::OpenChromosome]
    ttk::label $f.lpiece -text Chain
    set S(piece) [ttk::combobox $f.piece -state readonly -width 14 -textvariable ::foldpark::gui::S(v,piece)]
    bind $f.piece <<ComboboxSelected>> ::foldpark::gui::PieceInfo
    set S(info) [ttk::label $f.info -textvariable ::foldpark::gui::S(v,info)]
    ttk::label $f.lsmooth -text Smoothing
    set S(smoothing) [ttk::scale $f.smooth -from 0 -to 1 -length 120 -variable ::foldpark::gui::S(v,smoothing) \
        -command {::foldpark::gui::Shown smoothing 2}]
    ttk::label $f.vsmooth -width 5 -textvariable ::foldpark::gui::S(t,smoothing)
    ttk::label $f.lloops -text "Helix loops"
    set S(loops) [ttk::scale $f.loops -from 0 -to 2.4 -length 120 -variable ::foldpark::gui::S(v,loops) \
        -command {::foldpark::gui::Shown loops 2}]
    ttk::label $f.vloops -width 5 -textvariable ::foldpark::gui::S(t,loops)
    set S(closed) [ttk::checkbutton $f.closed -text "Return to start" -variable ::foldpark::gui::S(v,closed)]
    set S(spine) [ttk::checkbutton $f.spine -text "Central rail" -variable ::foldpark::gui::S(v,spine)]
    set S(pillars) [ttk::checkbutton $f.pillars -text "Pillars" -variable ::foldpark::gui::S(v,pillars) \
        -command {::foldpark::gui::Do cmd_pillars [expr {$::foldpark::gui::S(v,pillars) ? "on" : "off"}]}]
    ttk::label $f.lcolor -text Colour
    set S(color) [ttk::combobox $f.color -state readonly -width 16 -values [dict values [dict get $COLORS $Kind]] \
        -textvariable ::foldpark::gui::S(v,color)]
    bind $f.color <<ComboboxSelected>> ::foldpark::gui::Recolor
    set S(build) [ttk::button $f.build -text Build -command ::foldpark::gui::Build]
    Shown smoothing 2
    Shown loops 2
    Able $S(loops) [expr {$Kind ne "chromosome"}]
    # (the colour as the console set it while the window was closed)
    ColorShown
    grid $f.lmol $f.mol $f.lpiece $f.piece $f.info -sticky w -padx 3 -pady 2
    grid $f.open -row 1 -column 1 -columnspan 2 -sticky w -padx 3 -pady 2
    grid $f.lsmooth $f.smooth $f.vsmooth $f.lloops $f.loops $f.vloops -row 2 -sticky w -padx 3 -pady 2
    grid $f.closed -row 3 -column 0 -columnspan 2 -sticky w -padx 3 -pady 2
    grid $f.spine -row 3 -column 2 -columnspan 2 -sticky w -padx 3 -pady 2
    grid $f.pillars -row 3 -column 4 -columnspan 2 -sticky w -padx 3 -pady 2
    grid $f.lcolor -row 4 -column 0 -sticky w -padx 3
    grid $f.color -row 4 -column 1 -columnspan 2 -sticky w -padx 3
    grid $f.build -row 4 -column 5 -sticky e -padx 3
    vmdkit tip add $f.open "Open a chromosome model in the Nucleome Data Bank's text format (.ndb) as a molecule." -prefix Fp
    vmdkit tip add $f.smooth "How much the track rounds the chain's turns (0 to 1)." -prefix Fp
    vmdkit tip add $f.loops "The loops ridden around each α-helix, as a share of its radius (0 to 2.4). A chromosome has none." -prefix Fp
    vmdkit tip add $f.closed "A scenic lift from the last position back to the first." -prefix Fp
    vmdkit tip add $f.spine "The central rail under the track, as on the website. Off: two rails only, which read better from a distance." -prefix Fp
    vmdkit tip add $f.pillars "The website's support columns under the track, drawn at once and for every track built after." -prefix Fp
    vmdkit tip add $f.build "Build the track and draw it over the structure." -prefix Fp
}

# A slider's value, shown rounded.
proc ::foldpark::gui::Shown {name digits args} {
    variable S
    set S(t,$name) [format %.${digits}f $S(v,$name)]
}

# A chromosome model opened (asked for when no file is given) and chosen; a
# file that is none is said on the status line.
proc ::foldpark::gui::OpenChromosome {{file ""}} {
    variable S
    variable w
    if {$file eq ""} {
        set file [tk_getOpenFile -parent $w -title "Open chromosome" \
            -filetypes {{{Chromosome model} .ndb} {{All files} *}}]
        if {$file eq ""} return
    }
    if {[catch {::foldpark::cmd_open $file} m]} {
        Status $m
        return
    }
    vmdkit molpick put $S(mol) $m 1
    Status "[file tail $file] opened. Build its track to ride it."
}

# The smoothing and colour shown, kept for the kind of piece chosen.
proc ::foldpark::gui::KeepKind {} {
    variable S
    variable Kind
    variable ByKind
    dict set ByKind $Kind [dict create smoothing $S(v,smoothing) color [Mode]]
}

# The controls for a kind of piece, protein (nucleic acids too) or
# chromosome: the smoothing and colour it last had, the colours there are,
# the helix loops for a protein only.
proc ::foldpark::gui::SetKind {kind} {
    variable S
    variable Kind
    variable ByKind
    variable COLORS
    variable Busy
    if {$kind eq $Kind} return
    KeepKind
    set Kind $kind
    set labels [dict get $COLORS $kind]
    $S(color) configure -values [dict values $labels]
    set S(v,color) [dict get $labels [dict get $ByKind $kind color]]
    set S(v,smoothing) [dict get $ByKind $kind smoothing]
    Shown smoothing 2
    Able $S(loops) [expr {!$Busy && $kind ne "chromosome"}]
}

# The kind of a track (as it is, or as {chain …}).
proc ::foldpark::gui::KindOf {track} {
    if {[dict get $track chain isChromosome]} { return chromosome }
    return protein
}

# The pieces of the molecule chosen, in the Chain menu.
proc ::foldpark::gui::FillPieces {mol} {
    variable S
    variable Pieces
    set Pieces {}
    if {$mol ne "" && [catch {::foldpark::cmd_pieces $mol} pieces] == 0} {
        foreach p $pieces { dict set Pieces [dict get $p label] $p }
    }
    $S(piece) configure -values [dict keys $Pieces]
    if {[dict size $Pieces]} {
        set S(v,piece) [lindex [dict keys $Pieces] 0]
    } else {
        set S(v,piece) ""
    }
    PieceInfo
}

proc ::foldpark::gui::PieceInfo {} {
    variable S
    variable Pieces
    if {![info exists Pieces] || ![dict exists $Pieces $S(v,piece)]} {
        if {[vmdkit molpick get $S(mol)] eq ""} { set S(v,info) "" } else { set S(v,info) "(nothing to ride)" }
        return
    }
    set p [dict get $Pieces $S(v,piece)]
    if {[dict get $p isChromosome]} {
        SetKind chromosome
        set S(v,info) "(chromosome · [::foldpark::tour::thousands [dict get $p count]] beads)"
        return
    }
    SetKind protein
    set kind protein
    if {[dict get $p isNucleic]} { set kind "nucleic acid" }
    set S(v,info) "($kind · [dict get $p count] res)"
}

proc ::foldpark::gui::Mode {} {
    variable S
    variable COLORS
    variable Kind
    set labels [dict get $COLORS $Kind]
    dict for {mode label} $labels { if {$label eq $S(v,color)} { return $mode } }
    lindex $labels 0
}

# Build in the background: the controls disabled while it runs.
proc ::foldpark::gui::Build {} {
    variable S
    set mol [vmdkit molpick get $S(mol)]
    if {$mol eq ""} {
        Status "Load a molecule first."
        return
    }
    set argv [list -mol $mol -piece $S(v,piece) -smoothing [format %.2f $S(v,smoothing)] \
        -loops [format %.2f $S(v,loops)] -closed $S(v,closed) -spine $S(v,spine) -color [Mode]]
    SetBusy 1
    vmdkit toolbar progress $S(tb) busy -text "Building…"
    Status "Building the track…"
    vmdkit job start [list ::foldpark::gui::BuildWork $argv] -host FoldPark -label "FoldPark build" \
        -progress ::foldpark::gui::BuildProgress -done ::foldpark::gui::Built
}

proc ::foldpark::gui::BuildWork {argv} {
    set P [::foldpark::Rethrow { vmdkit spec values $::foldpark::BUILD $argv -call "foldpark build" }]
    ::foldpark::Build $P {vmdkit job tick}
}

proc ::foldpark::gui::BuildProgress {done total} {
    variable S
    if {![info exists S(tb)] || ![winfo exists $S(tb)] || $total <= 0} return
    vmdkit toolbar progress $S(tb) [expr {double($done) / $total}] -text "Building…"
}

proc ::foldpark::gui::Built {status} {
    variable S
    variable w
    variable Busy
    set Busy 0
    if {![winfo exists $w]} return
    SetBusy 0
    vmdkit toolbar progress $S(tb) "" -text ""
    switch -- [dict get $status state] {
        done {
            set t [::foldpark::player::track]
            Status [format "Track built: %.0f m, %d samples. Board to ride." [dict get $t totalLength] [dict get $t M]]
        }
        stopped { Status "Build stopped." }
        default { Status [dict get $status error] }
    }
    Buttons
}

proc ::foldpark::gui::Recolor {} {
    # (a track of another kind, drawn still, keeps its colours)
    variable Kind
    set track [::foldpark::player::track]
    if {$track eq "" || [KindOf $track] ne $Kind} return
    if {[catch {::foldpark::cmd_color [Mode]} err]} { Status $err }
}

# --- Ride ---------------------------------------------------------------------------------------

proc ::foldpark::gui::RidePart {f} {
    variable S
    variable CAMERAS
    ttk::labelframe $f -text Ride -padding 6
    set st [::foldpark::player::status]
    set S(v,camera) [dict get $CAMERAS [dict get $st camera]]
    set S(v,speed) [dict get $st speed]
    set S(v,cruise) [::foldpark::player::cruise]
    set S(v,scenery) [dict get [::foldpark::landscape::labels] [::foldpark::scenery::shown]]
    set S(v,cart) [::foldpark::carts::title [::foldpark::player::car]]
    set S(board) [ttk::button $f.board -text Board -command {::foldpark::gui::Do cmd_ride}]
    set S(pause) [ttk::button $f.pause -text Pause -command {::foldpark::gui::Key space}]
    set S(restart) [ttk::button $f.restart -text Restart -command {::foldpark::gui::Do cmd_restart}]
    set S(overview) [ttk::button $f.overview -text Overview -command {::foldpark::gui::Do cmd_overview}]
    ttk::label $f.lcamera -text Camera
    set S(camera) [ttk::combobox $f.camera -state readonly -width 10 -values [dict values $CAMERAS] \
        -textvariable ::foldpark::gui::S(v,camera)]
    bind $f.camera <<ComboboxSelected>> ::foldpark::gui::Camera
    ttk::label $f.lscenery -text Scenery
    set S(scenery) [ttk::combobox $f.scenery -state readonly -width 20 \
        -values [dict values [::foldpark::landscape::labels]] -textvariable ::foldpark::gui::S(v,scenery)]
    bind $f.scenery <<ComboboxSelected>> ::foldpark::gui::Scenery
    ttk::label $f.lcart -text Cart
    set S(cart) [ttk::combobox $f.cart -state readonly -width 9 \
        -values [lmap n [::foldpark::carts::names] { ::foldpark::carts::title $n }] -textvariable ::foldpark::gui::S(v,cart)]
    bind $f.cart <<ComboboxSelected>> ::foldpark::gui::Cart
    ttk::label $f.lspeed -text Speed
    set S(speed) [ttk::scale $f.speed -from 0.2 -to 3.5 -length 160 -variable ::foldpark::gui::S(v,speed) \
        -command ::foldpark::gui::Speed]
    ttk::label $f.vspeed -width 6 -textvariable ::foldpark::gui::S(t,speed)
    set S(t,speed) [format %.2f× $S(v,speed)]
    set S(cruise) [ttk::checkbutton $f.cruise -text Cruise -variable ::foldpark::gui::S(v,cruise) \
        -command {::foldpark::gui::Do cmd_cruise [expr {$::foldpark::gui::S(v,cruise) ? "on" : "off"}]}]
    set colors [vmdkit theme colors Fp]
    set S(bar) [canvas $f.bar -height 30 -width 360 -highlightthickness 0 -background [dict get $colors surface]]
    set S(v,where) ""
    set S(where) [ttk::label $f.where -width 21 -textvariable ::foldpark::gui::S(v,where)]
    bind $f.bar <Configure> ::foldpark::gui::DrawBar
    bind $f.bar <ButtonPress-1> {::foldpark::gui::SeekAt %x}
    bind $f.bar <B1-Motion> {::foldpark::gui::SeekAt %x}
    grid $f.board $f.pause $f.restart $f.overview $f.lcamera $f.camera $f.lscenery $f.scenery -sticky w -padx 3 -pady 2
    grid $f.lspeed -row 1 -column 0 -sticky w -padx 3 -pady 2
    grid $f.speed -row 1 -column 1 -columnspan 3 -sticky ew -padx 3
    grid $f.vspeed -row 1 -column 4 -sticky w -padx 3
    grid $f.cruise -row 1 -column 5 -sticky w -padx 3
    grid $f.lcart -row 1 -column 6 -sticky w -padx 3
    grid $f.cart -row 1 -column 7 -sticky w -padx 3
    grid $f.bar -row 2 -column 0 -columnspan 6 -sticky ew -padx 3 -pady {4 2}
    grid $f.where -row 2 -column 6 -columnspan 2 -sticky w -padx 3
    grid columnconfigure $f 3 -weight 1
    vmdkit tip add $f.camera "The camera: 1 Cockpit, 2 Chase, 3 Overview; C the next one. H folds the window to this part and back." -prefix Fp
    vmdkit tip add $f.scenery "The scenery around the ride, as on the website: its shapes, its sky and its fog." -prefix Fp
    vmdkit tip add $f.cart "The car, as on the website: Comet, Pulse, Nova, Skylark or Orbit, with its second car behind it." -prefix Fp
    vmdkit tip add $f.cruise "Cruise: the cart at its cruise speed all the way, without gravity, lifts or slowing for bends." -prefix Fp
    vmdkit tip add $f.bar "Where the cart is. Click or drag to move it; the marks are the tour's stops." -prefix Fp
}

# A subcommand, its refusal said on the status line.
proc ::foldpark::gui::Do {args} {
    if {[catch {::foldpark::[lindex $args 0] {*}[lrange $args 1 end]} err]} { Status $err }
    Buttons
}

proc ::foldpark::gui::Camera {} {
    variable S
    variable CAMERAS
    dict for {mode label} $CAMERAS { if {$label eq $S(v,camera)} { Do cmd_camera $mode } }
}

# The scenery menu: the setting labelled so.
proc ::foldpark::gui::Scenery {} {
    variable S
    dict for {name label} [::foldpark::landscape::labels] { if {$label eq $S(v,scenery)} { Do cmd_scenery $name } }
}

# The cart menu: the car titled so.
proc ::foldpark::gui::Cart {} {
    variable S
    foreach name [::foldpark::carts::names] {
        if {[::foldpark::carts::title $name] eq $S(v,cart)} { Do cmd_cart $name }
    }
}

# The car changed (the menu or the console): the menu says it.
proc ::foldpark::gui::CartShown {args} {
    variable S
    if {![info exists S(cart)]} return
    set title [::foldpark::carts::title $::foldpark::player::Car]
    if {$S(v,cart) ne $title} { set S(v,cart) $title }
}

# The scenery's name changed (the menu, the console, its molecule deleted): the menu says it.
proc ::foldpark::gui::SceneryShown {args} {
    variable S
    if {![info exists S(scenery)]} return
    set label [dict get [::foldpark::landscape::labels] $::foldpark::scenery::Name]
    if {$S(v,scenery) ne $label} { set S(v,scenery) $label }
}

# The pillars switched (the box or the console): the box says it.
proc ::foldpark::gui::PillarsShown {args} {
    variable S
    if {![info exists S(pillars)]} return
    if {$S(v,pillars) != $::foldpark::scene::Pillars} { set S(v,pillars) $::foldpark::scene::Pillars }
}

# The window folded to its Ride part and status line (H), or back as it was.
proc ::foldpark::gui::Fold {} {
    variable S
    variable w
    set main [vmdkit window part $w main]
    if {!$S(v,folded)} {
        set S(v,tall) [winfo height $w]
        grid remove $main.track $main.tour $S(card)
        vmdkit window visible $w toolbar 0
        set S(v,folded) 1
        vmdkit window fit $w -size [list [winfo width $w] 0]
    } else {
        grid $main.track
        grid $main.tour
        vmdkit window visible $w toolbar 1
        set S(v,folded) 0
        UpdateCard [::foldpark::guide::state]
        vmdkit window fit $w -size [list [winfo width $w] $S(v,tall)]
    }
}

# The speed slider and the Colour menu as the ride is (foldpark speed and
# foldpark color in the console move them too).
proc ::foldpark::gui::SpeedShown {args} {
    variable S
    if {![info exists S(speed)]} return
    set x $::foldpark::player::Speed
    if {$S(v,speed) != $x} { set S(v,speed) $x }
    set S(t,speed) [format %.2f× $x]
}

proc ::foldpark::gui::ColorShown {args} {
    variable S
    variable COLORS
    if {![info exists S(color)]} return
    variable Kind
    variable ByKind
    set mode $::foldpark::scene::Mode
    # (rainbow is a mode of both: the kind of the track drawn)
    set kind $Kind
    if {$mode eq "compartment"} {
        set kind chromosome
    } elseif {$mode ne "rainbow"} {
        set kind protein
    } elseif {$::foldpark::scene::Track ne ""} {
        set kind [KindOf $::foldpark::scene::Track]
    }
    dict set ByKind $kind color $mode
    if {$kind ne $Kind} return
    set label [dict get $COLORS $kind $mode]
    if {$S(v,color) ne $label} { set S(v,color) $label }
}

# The speed slider: steps of 0.05.
proc ::foldpark::gui::Speed {value} {
    variable S
    set x [expr {round($value / 0.05) * 0.05}]
    set x [expr {min(3.5, max(0.2, $x))}]
    set S(t,speed) [format %.2f× $x]
    catch {::foldpark::player::speed $x}
}

# Space, R, Esc, 1 2 3, C, H. Space pauses, goes on (with a tour: rides to
# the next stop) or boards, whichever control has the keyboard; 1 2 3 the
# cockpit, chase and overview cameras, C the next of them, H folds.
proc ::foldpark::gui::Key {what} {
    variable w
    variable CAMERAS
    if {$what in [dict keys $CAMERAS]} {
        Do cmd_camera $what
    } elseif {$what eq "cycle"} {
        set order [dict keys $CAMERAS]
        set at [lsearch -exact $order [dict get [::foldpark::player::status] camera]]
        Do cmd_camera [lindex $order [expr {($at + 1) % [llength $order]}]]
    } elseif {$what eq "fold"} {
        Fold
    } elseif {$what eq "space"} {
        switch -- [dict get [::foldpark::player::status] state] {
            riding { Do cmd_pause }
            paused {
                if {[dict get [::foldpark::guide::state] active]} { Do cmd_tour ride } else { Do cmd_resume }
            }
            built { Do cmd_ride }
        }
    } elseif {$what eq "restart"} {
        if {[::foldpark::player::track] ne ""} { Do cmd_restart }
    } else {
        Do cmd_overview
    }
}

# The bar: a click's x as a place on the track, 0 to 1.
proc ::foldpark::gui::progress_u {x} {
    variable S
    variable PAD
    set width [winfo width $S(bar)]
    if {$width < 2 * $PAD + 2} { set width [winfo reqwidth $S(bar)] }
    set u [expr {($x - $PAD) / double(max(1, $width - 2 * $PAD))}]
    expr {min(1.0, max(0.0, $u))}
}

proc ::foldpark::gui::SeekAt {x} {
    set track [::foldpark::player::track]
    if {$track eq ""} return
    set u [progress_u $x]
    if {[dict get $track closeLoop]} { set u [expr {min($u, 0.9999)}] }
    Do cmd_seek $u
}

proc ::foldpark::gui::BarX {u} {
    variable S
    variable PAD
    set width [winfo width $S(bar)]
    if {$width < 2 * $PAD + 2} { set width [winfo reqwidth $S(bar)] }
    expr {$PAD + $u * ($width - 2 * $PAD)}
}

# The bar drawn: the secondary structure, or the compartments, along the track, the stops, the cart.
proc ::foldpark::gui::DrawBar {} {
    variable S
    variable PAD
    variable SS_RGB
    variable Stops
    if {![info exists S(bar)] || ![winfo exists $S(bar)]} return
    set c $S(bar)
    $c delete all
    set colors [vmdkit theme colors Fp]
    set height [winfo height $c]
    if {$height < 10} { set height [winfo reqheight $c] }
    set y0 [expr {$height / 2.0 - 5}]
    set y1 [expr {$height / 2.0 + 5}]
    set track [::foldpark::player::track]
    set x0 [BarX 0]
    set x1 [BarX 1]
    if {$track eq ""} {
        $c create rectangle $x0 $y0 $x1 $y1 -fill [dict get $colors soft] -outline [dict get $colors border]
        return
    }
    set M [dict get $track M]
    set meta [dict get $track sampleMeta]
    set residues [dict get $track residues]
    set chromosome [dict get $track chain isChromosome]
    set n [expr {max(1, int($x1 - $x0))}]
    set from $x0
    set last ""
    for {set k 0} {$k <= $n} {incr k} {
        set colour ""
        if {$k < $n} {
            set i [expr {min($M - 1, int(($k + 0.5) / $n * $M))}]
            set m [lindex $meta $i]
            if {$chromosome && ![dict get $m isLift]} {
                set colour [::foldpark::colors::hex [dict get [lindex $residues [dict get $m resIdx]] resName]]
            } else {
                set colour [dict get $SS_RGB [dict get $m ss]]
            }
        }
        if {$colour ne $last} {
            set x [expr {$x0 + $k}]
            if {$last ne ""} { $c create rectangle $from $y0 $x $y1 -fill $last -width 0 }
            set from $x
            set last $colour
        }
    }
    set Stops [lmap s [::foldpark::tour::stops $track] { dict get $s u }]
    foreach u $Stops {
        set x [BarX $u]
        $c create line $x [expr {$y0 - 6}] $x [expr {$y1 + 2}] -fill [dict get $colors ink] -width 2 -tags pin
    }
    $c create oval 0 0 0 0 -fill white -outline [dict get $colors ink] -width 2 -tags cart
    MoveCart [dict get [::foldpark::player::status] u]
}

proc ::foldpark::gui::MoveCart {u} {
    variable S
    set c $S(bar)
    set height [winfo height $c]
    if {$height < 10} { set height [winfo reqheight $c] }
    set x [BarX $u]
    set y [expr {$height / 2.0}]
    $c coords cart [expr {$x - 6}] [expr {$y - 6}] [expr {$x + 6}] [expr {$y + 6}]
}

# What the ride says: the cart moved, the state changed, a track loaded or forgotten.
proc ::foldpark::gui::Heard {event status} {
    variable S
    variable w
    variable CAMERAS
    if {![winfo exists $w] || ![info exists S(bar)]} return
    # the camera menu as the ride is (the tour changes the camera too)
    set label [dict get $CAMERAS [dict get $status camera]]
    if {$S(v,camera) ne $label} { set S(v,camera) $label }
    switch -- $event {
        tick - seek {
            MoveCart [dict get $status u]
            Where $status
        }
        load - stop {
            DrawBar
            Where $status
            Buttons
        }
        state {
            Where $status
            Buttons
        }
        cruise {
            if {$S(v,cruise) != [dict get $status cruise]} { set S(v,cruise) [dict get $status cruise] }
        }
    }
}

proc ::foldpark::gui::Where {status} {
    variable S
    set track [::foldpark::player::track]
    if {$track eq ""} {
        set S(v,where) ""
        return
    }
    if {[dict get $track chain isChromosome]} {
        # the bead's place and its compartment, when it is known
        set S(v,where) [dict get $status label]
        set type [dict get [lindex [dict get $track residues] [dict get $status resIdx]] resName]
        if {$type ne "NA" && ![dict get [::foldpark::track::sample $track [dict get $status u]] meta isLift]} { append S(v,where) " · $type" }
        return
    }
    set ss [dict get [::foldpark::track::sample $track [dict get $status u]] meta ss]
    if {$ss ni {DNA}} { set ss [string tolower $ss] }
    set S(v,where) "[dict get $status label] · $ss"
    if {$ss eq "lift"} { set S(v,where) [dict get $status label] }
}

# The buttons as the ride is: disabled while building.
proc ::foldpark::gui::Buttons {} {
    variable S
    variable Busy
    if {![info exists S(board)] || ![winfo exists $S(board)]} return
    set state [dict get [::foldpark::player::status] state]
    set has [expr {$state ne "idle"}]
    Able $S(board) [expr {!$Busy && $has && $state ne "riding"}]
    Able $S(pause) [expr {!$Busy && $state in {riding paused}}]
    $S(pause) configure -text [expr {$state eq "paused" ? "Resume" : "Pause"}]
    Able $S(restart) [expr {!$Busy && $has}]
    Able $S(overview) [expr {!$Busy && $state in {riding paused}}]
    Able $S(tour) [expr {!$Busy && $has}]
}

proc ::foldpark::gui::Able {widget on} {
    if {$on} { $widget state !disabled } else { $widget state disabled }
}

proc ::foldpark::gui::SetBusy {on} {
    variable S
    variable Busy
    set Busy $on
    variable Kind
    foreach k {build mol open piece smoothing loops closed spine pillars color} { Able $S($k) [expr {!$on}] }
    if {$Kind eq "chromosome"} { Able $S(loops) 0 }
    Buttons
}

# --- the tour -----------------------------------------------------------------------------------

proc ::foldpark::gui::TourPart {f} {
    variable S
    ttk::frame $f
    set S(tour) [ttk::button $f.tour -text "Guided tour" -command {::foldpark::gui::Do cmd_tour start}]
    set S(v,contactmap) 0
    set S(contactmap) [ttk::checkbutton $f.map -text "Contact map" -variable ::foldpark::gui::S(v,contactmap) \
        -command ::foldpark::gui::ContactMap]
    grid $f.tour $f.map -sticky w -padx 3
    set card [ttk::labelframe [winfo parent $f].card -text "" -padding 8]
    set S(card) $card
    set S(v,head) ""
    set S(v,label) ""
    set S(v,text) ""
    ttk::label $card.head -textvariable ::foldpark::gui::S(v,head) -font FpUIBold
    ttk::label $card.label -textvariable ::foldpark::gui::S(v,label)
    ttk::label $card.text -textvariable ::foldpark::gui::S(v,text) -wraplength 440 -justify left
    ttk::frame $card.buttons
    set b $card.buttons
    ttk::button $b.back -text Back -command {::foldpark::gui::Do cmd_tour back}
    ttk::button $b.next -text Next -command {::foldpark::gui::Do cmd_tour next}
    ttk::button $b.ride -text "Ride ▶" -command {::foldpark::gui::Do cmd_tour ride}
    ttk::button $b.skip -text Skip -command {::foldpark::gui::Do cmd_tour skip}
    ttk::button $b.jump -text Jump -command {::foldpark::gui::Do cmd_tour pair}
    ttk::button $b.finish -text "Finish tour" -command {::foldpark::gui::Do cmd_tour end}
    grid $b.back $b.next $b.ride $b.skip $b.jump -sticky w -padx 2
    grid $b.finish -row 0 -column 5 -sticky e -padx 2
    grid columnconfigure $b 4 -weight 1
    grid $card.head -sticky w
    grid $card.label -sticky w
    grid $card.text -sticky w -pady 4
    grid $b -sticky ew
    grid columnconfigure $card 0 -weight 1
}

# The tour's card as the tour is.
proc ::foldpark::gui::Toured {st} {
    variable w
    if {[winfo exists $w]} { UpdateCard $st }
}

proc ::foldpark::gui::UpdateCard {st} {
    variable S
    variable w
    set card $S(card)
    set shown [winfo manager $card]
    if {![dict get $st active]} {
        grid remove $card
        if {$shown ne ""} { after idle [list ::foldpark::gui::Refit] }
        return
    }
    set b $card.buttons
    set stop [dict get $st stop]
    set i [dict get $st index]
    set n [dict get $st count]
    set last [expr {$i == $n - 1}]
    set label [dict get $stop label]
    if {[dict get $st partner]} { set label [dict get $stop partnerLabel] }
    set S(v,head) [format "Stop %02d / %02d · %s" [expr {$i + 1}] $n [dict get $stop title]]
    set S(v,label) $label
    set S(v,text) [dict get $stop text]
    Able $b.back [expr {$i > 0}]
    if {$last} { grid remove $b.next } else { grid $b.next }
    $b.ride configure -text [expr {$last ? "Finish and ride on ▶" : "Ride ▶"}]
    set target [dict get $st target]
    if {$target >= 0} {
        grid remove $b.ride
        set ::foldpark::gui::S(v,skip) ""
        $b.skip configure -text "Skip to [dict get [lindex [::foldpark::tour::stops [::foldpark::player::track]] $target] title]"
        grid $b.skip
    } else {
        grid $b.ride
        grid remove $b.skip
    }
    if {[dict get $stop partnerU] ne ""} {
        if {[dict get $st partner]} { set other [dict get $stop label] } else { set other [dict get $stop partnerLabel] }
        $b.jump configure -text "⇄ Jump to $other"
        grid $b.jump
    } else {
        grid remove $b.jump
    }
    # (folded: shown again when the window unfolds)
    if {$S(v,folded)} return
    grid $card
    if {$shown eq ""} { after idle [list ::foldpark::gui::Refit] }
}

# The window sized again to what it holds (the card shown or hidden).
proc ::foldpark::gui::Refit {} {
    variable w
    if {[winfo exists $w]} { vmdkit window fit $w }
}

# The contact map's window, shown while ticked.
proc ::foldpark::gui::ContactMap {} {
    variable S
    if {$S(v,contactmap)} {
        if {[catch {package require foldpark::contactview; ::foldpark::contactview::show} err]} {
            set S(v,contactmap) 0
            Status $err
        }
    } else {
        catch {::foldpark::contactview::hide}
    }
}

package provide foldpark::gui 0.1.0
