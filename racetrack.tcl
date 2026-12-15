# racetrack — Unfold a protein chain into a race stage and drive it against the clock.
# Built on VMDKit (vendor/vmdkit); docs/commands.md describes the commands.
# The cars and the chain reader are FoldPark's (https://contessotolab.org/foldpark/,
# https://github.com/contessoto/Foldpark, MIT), copied in lib/fp.

package require Tcl 8.6-
package require vmdkit
# The releases of VMDKit RaceTrack takes (docs/decisions/0001): another
# plugin may have loaded another copy first, and need says so.
vmdkit need RaceTrack 1.9
package require vmdkit::vmd
package require vmdkit::spec
package require racetrack::stage 0.1
package require racetrack::features 0.1
package require racetrack::source 0.1
package require racetrack::road 0.1
package require racetrack::drive 0.1

namespace eval ::racetrack {
    variable version 0.1.0
    # (subcommands go to cmd_<name>: some are named like Tcl's commands, T-NS2)
    variable SUBCOMMANDS {build pieces drive pause stop reset camera car runs status input clear gui version}
    # the stage built: {mol label stage placement residues f stretches disp
    # gates flex mutations color road}; "" before a build
    variable State ""
    variable BUILD [vmdkit spec parse {
        name build
        title "Build a stage"
        help {Unfold a protein chain of a molecule loaded in VMD into a race
              stage and draw it under the structure. Returns the number of the
              road's molecule.}
        param mol mol top "Molecule" {The molecule whose chain is raced.}
        param piece text "" "Chain" {The chain or segment to race, as racetrack pieces labels it (chain A, segment PROA); empty: the first protein chain.}
        param mutations text "" "Mutations" {Mutations to drive through as gates, like K48R A28V (the residue's letter, its number, the new letter), separated by spaces or commas.}
        param flex choice auto "Flexibility" {Where the road sways and slips: from a trajectory's motion, the pLDDT of a predicted model, the B-factor, or nowhere. Auto: the trajectory when there are frames, pLDDT for a file named like a predicted model, else the B-factor.} values {auto bfactor plddt trajectory none} labels {auto Auto bfactor B-factor plddt pLDDT trajectory Trajectory none None}
        param color choice ss "Colour" {The road's colours: secondary structure (VMD's Structure colours) or flexibility (VMD's colour scale).} values {ss flex} labels {ss Structure flex Flexibility}
        param layout choice stage "Layout" {How the chain is laid out: an unfolded stage from the first residue to the last.} values {stage} labels {stage Stage}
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

# Build a stage; see the spec BUILD.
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
    # (a drive going on stops first, so that the view put back is the user's)
    ::racetrack::drive::stop
    set src [::racetrack::source::residues_of $m [dict get $P piece] $call]
    set residues [dict get $src residues]
    set muts [::racetrack::features::mutations [dict get $P mutations] $residues]
    vmdkit tick $progress 3 10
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
        set disp [::racetrack::features::displacements $frames [lindex [dict get $src placement] 3]]
    } else {
        set values [lmap r $residues {dict get $r b}]
    }
    set f [::racetrack::features::flex $values $flex]
    set stretches [::racetrack::features::stretches $f]
    vmdkit tick $progress 5 10
    set stage [::racetrack::stage::layout $residues]
    set gates [::racetrack::features::gates $muts $stage]
    vmdkit tick $progress 7 10
    set road [::racetrack::road::paint $stage [dict get $src placement] [dict get $src label] $m \
        [dict create color [dict get $P color] f $f stretches $stretches residues $residues gates $gates]]
    set State [dict create mol $m label [dict get $src label] stage $stage placement [dict get $src placement] \
        residues $residues f $f stretches $stretches disp $disp gates $gates flex $flex \
        mutations [lmap x $muts {dict get $x label}] color [dict get $P color] road $road]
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
    ::racetrack::fp::chain::pieces [Molid $mol "racetrack pieces"]
}

# Everything RaceTrack made deleted, VMD as it found it.
proc ::racetrack::cmd_clear {} {
    variable State
    ::racetrack::drive::forget
    ::racetrack::road::clear
    set State ""
    return ""
}

# The stage forgotten (its molecules gone).
proc ::racetrack::Forget {} { variable State; set State "" }

proc ::racetrack::NoArgs {call args} {
    if {[llength $args]} {
        return -code error -errorcode {RACETRACK USAGE} "wrong # args: should be \"racetrack $call\""
    }
}

# Drive: start, or go on after a pause.
proc ::racetrack::cmd_drive {args} { NoArgs drive {*}$args; ::racetrack::drive::start }

# Pause the drive; racetrack drive goes on.
proc ::racetrack::cmd_pause {args} { NoArgs pause {*}$args; ::racetrack::drive::halt }

# Stop: the user's view back.
proc ::racetrack::cmd_stop {args} { NoArgs stop {*}$args; ::racetrack::drive::stop }

# The car back on the starting grid, for a new run.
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

# The last runs and the best.
proc ::racetrack::cmd_runs {args} { NoArgs runs {*}$args; ::racetrack::drive::runs }

# Where the drive is.
proc ::racetrack::cmd_status {args} { NoArgs status {*}$args; ::racetrack::drive::status }

# The driving actions held; an action and on|off sets one.
proc ::racetrack::cmd_input {args} {
    if {[llength $args] ni {0 2}} {
        return -code error -errorcode {RACETRACK USAGE} "wrong # args: should be \"racetrack input ?action on|off?\""
    }
    ::racetrack::drive::input {*}$args
}

# The window.
proc ::racetrack::cmd_gui {args} {
    NoArgs gui {*}$args
    package require racetrack::gui 0.1
    ::racetrack::gui::show
}

# The stage built, "" before a build (for the window and the tests).
proc ::racetrack::stage_built {} { variable State; return $State }

package provide racetrack 0.1.0

# VMD's Extensions menu: Visualization/RaceTrack, when VMD has a window
# (after the package is provided: VMD requires it again).
if {[info commands ::vmd_install_extension] ne "" && [info commands ::tk] ne ""} {
    catch {::vmd_install_extension racetrack ::racetrack::cmd_gui "Visualization/RaceTrack"}
}
