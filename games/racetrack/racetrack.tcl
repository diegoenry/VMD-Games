# racetrack — Race round a protein: its chain as a closed circuit, driven against the clock.
# Built on VMDKit (the repository's vendor/vmdkit); docs/commands.md describes the commands.
# The cars and the chain reader are FoldPark's (https://contessotolab.org/foldpark/,
# https://github.com/contessoto/Foldpark, MIT), in shared/foldpark.

package require Tcl 8.6-
package require vmdkit
# The releases of VMDKit RaceTrack takes (docs/decisions/0001): another
# plugin may have loaded another copy first, and need says so.
vmdkit need RaceTrack 1.9
package require vmdkit::vmd
package require vmdkit::spec
package require racetrack::circuit 0.2
package require racetrack::car 0.2
package require racetrack::driver 0.2
package require racetrack::race 0.2
package require racetrack::features 0.2
package require racetrack::source 0.2
package require racetrack::road 0.2
package require racetrack::hud 0.2
package require racetrack::drive 0.2

namespace eval ::racetrack {
    variable version 0.2.0
    # (subcommands go to cmd_<name>: some are named like Tcl's commands, T-NS2)
    variable SUBCOMMANDS {build pieces drive pause stop reset camera car map rival records status input clear gui version}
    # the circuit built: {mol label circuit placement residues f stretches
    # samples disp flex mutations color laps road id}, id its fingerprint; ""
    # before a build
    variable State ""
    variable BUILD [vmdkit spec parse {
        name build
        title "Build a circuit"
        help {Lay a protein chain of a molecule loaded in VMD out as a closed
              racing circuit and draw it under the structure. Returns the number
              of the road's molecule.}
        param mol mol top "Molecule" {The molecule whose chain is raced.}
        param piece text "" "Chain" {The chain or segment to race, as racetrack pieces labels it (chain A, segment PROA); empty: the first protein chain.}
        param mutations text "" "Mutations" {Mutations made to the chain before it is raced, like K48R A28V (the residue's letter, its number, the new letter), separated by spaces or commas. One to a big hydrophobic residue adds a pickup, one away from it takes one.}
        param flex choice auto "Flexibility" {Where the road sways and slips: from a trajectory's motion, the pLDDT of a predicted model, the B-factor, or nowhere. Auto: the trajectory when there are frames, pLDDT for a file named like a predicted model, else the B-factor.} values {auto bfactor plddt trajectory none} labels {auto Auto bfactor B-factor plddt pLDDT trajectory Trajectory none None}
        param color choice ss "Colour" {The road's colours: secondary structure (VMD's Structure colours) or flexibility (VMD's colour scale).} values {ss flex} labels {ss Structure flex Flexibility}
        param laps choice auto "Laps" {The laps of a race. Auto: about 3.5 km of them, 3, 2 or 1.} values {auto 1 2 3 4 5 6 7 8 9} labels {auto Auto 1 1 2 2 3 3 4 4 5 5 6 6 7 7 8 8 9 9}
    }]
    namespace ensemble create -command ::racetrack \
        -map [dict create {*}[concat {*}[lmap c $SUBCOMMANDS {list $c ::racetrack::cmd_$c}]]]
}

# RaceTrack's version.
proc ::racetrack::cmd_version {args} { NoArgs version {*}$args; variable version; return $version }

# A kit error from a check, raised as RaceTrack's: {RACETRACK KIND}, the same words.
proc ::racetrack::Rethrow {script} {
    try {
        uplevel 1 $script
    } trap {VMDKIT} {msg opts} {
        set kind [lindex [dict get $opts -errorcode] 2]
        if {$kind ni {USAGE VALUE STATE}} { set kind VALUE }
        return -code error -errorcode [list RACETRACK $kind] $msg
    }
}

# The molecule a spec names (top, a number, a name with spaces), checked as
# a source. (FoldPark's Molid.)
proc ::racetrack::Molid {spec call} {
    set m ""
    if {[string trim $spec] ni {"" top} && ![string is integer -strict [string trim $spec]]} {
        foreach x [molinfo list] {
            if {[lindex [molinfo $x get name] 0] eq $spec} { set m $x; break }
        }
    }
    if {$m eq ""} {
        try {
            Rethrow { set m [vmdkit vmd molid $spec] }
        } trap {RACETRACK} {msg opts} {
            return -options $opts [string map [list "vmdkit vmd molid:" "$call:"] $msg]
        }
    }
    ::racetrack::source::check $m $call
}

# Build a circuit; see the spec BUILD.
proc ::racetrack::cmd_build {args} {
    variable BUILD
    set P [Rethrow { vmdkit spec values $BUILD $args -call "racetrack build" }]
    Build $P ""
}

# The work of racetrack build, P its checked values; progress a kit
# progress command (the window's job), "" for none.
proc ::racetrack::Build {P progress} {
    variable State
    set call "racetrack build"
    set m [Molid [dict get $P mol] $call]
    vmdkit tick $progress 0 10
    set src [::racetrack::source::residues_of $m [dict get $P piece] $call]
    set residues [dict get $src residues]
    set muts [::racetrack::features::mutations [dict get $P mutations] $residues]
    vmdkit tick $progress 1 10
    set flex [dict get $P flex]
    if {$flex eq "auto"} { set flex [::racetrack::features::auto_source [dict get $src frames] [dict get $src file]] }
    set disp {}
    if {$flex eq "trajectory"} {
        if {[dict get $src frames] < 2} {
            return -code error -errorcode {RACETRACK VALUE} \
                "$call: -flex trajectory: [lindex [molinfo $m get name] 0] has one frame: load a trajectory into it first"
        }
        set frames [::racetrack::source::frames $m $residues]
        set values [::racetrack::features::rmsf $frames]
        set disp [::racetrack::features::displacements $frames [lindex [::racetrack::circuit::axes_of $residues] 3]]
    } else {
        set values [lmap r $residues {dict get $r b}]
    }
    set f [::racetrack::features::flex $values $flex]
    set stretches [::racetrack::features::stretches $f]
    set residues [::racetrack::features::mutate $residues $muts]
    vmdkit tick $progress 2 10
    set c [::racetrack::car::ready [::racetrack::circuit::build $residues $f [vmdkit part $progress 0.2 0.6]]]
    set placement [::racetrack::circuit::placement $c $residues]
    set laps [dict get $P laps]
    if {$laps eq "auto"} { set laps [::racetrack::driver::laps_for [dict get $c n]] }
    vmdkit tick $progress 7 10
    # (built in the background: the molecule may be gone by now)
    if {$m ni [molinfo list]} {
        return -code error -errorcode {RACETRACK VALUE} "$call: molecule $m was deleted while its circuit was being built"
    }
    # (a race going on stops here, when nothing can be refused any more, so that
    # the view put back is the user's)
    ::racetrack::drive::stop
    set road [::racetrack::road::paint $c $placement [dict get $src label] $m \
        [dict create color [dict get $P color] f $f residues $residues]]
    set State [dict create mol $m label [dict get $src label] circuit $c placement $placement residues $residues \
        f $f stretches $stretches samples [dict get [::racetrack::features::sway_runs $c $stretches] samples] disp $disp \
        flex $flex mutations [lmap x $muts {dict get $x label}] color [dict get $P color] laps $laps road $road \
        id [::racetrack::race::fingerprint $c $laps]]
    ::racetrack::drive::take $State
    vmdkit tick $progress 10 10
    return $road
}

# The pieces a molecule offers to race: {key label count isNucleic} each.
proc ::racetrack::cmd_pieces {args} {
    if {[llength $args] > 1} {
        return -code error -errorcode {RACETRACK USAGE} "wrong # args: should be \"racetrack pieces ?mol?\""
    }
    set mol top
    if {[llength $args]} { set mol [lindex $args 0] }
    ::foldpark::chain::pieces [Molid $mol "racetrack pieces"]
}

# Everything RaceTrack made deleted, VMD as it found it.
proc ::racetrack::cmd_clear {args} {
    NoArgs clear {*}$args
    variable State
    ::racetrack::drive::forget
    ::racetrack::road::clear
    set State ""
    return ""
}

# The circuit forgotten (its molecules gone).
proc ::racetrack::Forget {} { variable State; set State "" }

proc ::racetrack::NoArgs {call args} {
    if {[llength $args]} {
        return -code error -errorcode {RACETRACK USAGE} "wrong # args: should be \"racetrack $call\""
    }
}

# Start a race at the lights, or go on after a pause.
proc ::racetrack::cmd_drive {args} { NoArgs drive {*}$args; ::racetrack::drive::start }

# Pause the race; racetrack drive goes on.
proc ::racetrack::cmd_pause {args} { NoArgs pause {*}$args; ::racetrack::drive::halt }

# End the race: the user's view back.
proc ::racetrack::cmd_stop {args} { NoArgs stop {*}$args; ::racetrack::drive::stop }

# A new race, from the lights.
proc ::racetrack::cmd_reset {args} { NoArgs reset {*}$args; ::racetrack::drive::reset }

# The camera: chase, cockpit or overview; with none, the current one.
proc ::racetrack::cmd_camera {args} {
    if {[llength $args] > 1} {
        return -code error -errorcode {RACETRACK USAGE} "wrong # args: should be \"racetrack camera ?chase|cockpit|overview?\""
    }
    ::racetrack::drive::camera {*}$args
}

# The car: one of FoldPark's five; with none, the current one.
proc ::racetrack::cmd_car {args} {
    if {[llength $args] > 1} {
        return -code error -errorcode {RACETRACK USAGE} "wrong # args: should be \"racetrack car ?name?\""
    }
    ::racetrack::drive::car {*}$args
}

# The maps on the screen.
proc ::racetrack::cmd_map {args} {
    if {[llength $args] > 1} {
        return -code error -errorcode {RACETRACK USAGE} "wrong # args: should be \"racetrack map ?on|off?\""
    }
    ::racetrack::hud::maps {*}$args
}

# The rival to race; with none, the current choice.
proc ::racetrack::cmd_rival {args} {
    if {[llength $args] > 1} {
        return -code error -errorcode {RACETRACK USAGE} "wrong # args: should be \"racetrack rival ?auto|flat-out|careful|expert|best|off?\""
    }
    ::racetrack::drive::rival {*}$args
}

# This circuit's records; clear forgets yours.
proc ::racetrack::cmd_records {args} {
    if {[llength $args] > 1} {
        return -code error -errorcode {RACETRACK USAGE} "wrong # args: should be \"racetrack records ?clear?\""
    }
    ::racetrack::drive::records {*}$args
}

# Where the race is.
proc ::racetrack::cmd_status {args} { NoArgs status {*}$args; ::racetrack::drive::status }

# The driving actions held; an action and on|off sets one.
proc ::racetrack::cmd_input {args} {
    if {[llength $args] ni {0 2}} {
        return -code error -errorcode {RACETRACK USAGE} "wrong # args: should be \"racetrack input ?action on|off?\""
    }
    ::racetrack::drive::input {*}$args
}

# The window.
# A key pressed in VMD's 3D window during a race: the window's, which is opened
# when it is not there, and has the keyboard from then on.
proc ::racetrack::from_display {keysym} {
    package require racetrack::gui 0.2
    ::racetrack::gui::from_display $keysym
}

proc ::racetrack::cmd_gui {args} {
    NoArgs gui {*}$args
    package require racetrack::gui 0.2
    ::racetrack::gui::show
}

# The circuit built, "" before a build (for the window and the tests).
proc ::racetrack::circuit_built {} { variable State; return $State }

package provide racetrack 0.2.0

# VMD's Extensions menu: Visualization/RaceTrack, when VMD has a window
# (after the package is provided: VMD requires it again).
if {[info commands ::vmd_install_extension] ne "" && [info commands ::tk] ne ""} {
    catch {::vmd_install_extension racetrack ::racetrack::cmd_gui "Visualization/RaceTrack"}
}
