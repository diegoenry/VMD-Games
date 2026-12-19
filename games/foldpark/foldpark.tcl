# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark — FoldPark in VMD: ride a protein's chain, or a chromosome, as a
# roller coaster.
# Built on VMDKit (the repository's vendor/vmdkit); docs/commands.md describes the commands.

package require Tcl 8.6-
package require vmdkit
# The releases of VMDKit FoldPark takes (docs/decisions/0001): another
# plugin may have loaded another copy first, and need says so.
vmdkit need FoldPark 1.9
package require vmdkit::vmd
package require vmdkit::spec
package require foldpark::chain 0.1
package require foldpark::track 0.1
package require foldpark::chromosome 0.1
package require foldpark::colors 0.1
package require foldpark::scene 0.1
package require foldpark::player 0.1
package require foldpark::contacts 0.1
package require foldpark::tour 0.1
package require foldpark::guide 0.1
package require foldpark::scenery 0.1

namespace eval ::foldpark {
    variable version 0.1.0
    # (subcommands go to cmd_<name>: pause and seek would be named like
    # VMD's and Tcl's commands, T-NS2)
    variable SUBCOMMANDS {open build pieces ride pause resume restart overview seek speed cruise camera color scenery
        cart pillars tour contacts clear status gui version}
    variable BUILD [vmdkit spec parse {
        name build
        title "Build a ride"
        help {Build a roller-coaster track along a chain of a molecule loaded in
              VMD, as the FoldPark website builds it, and draw it over the
              structure. Returns the number of the track's molecule.}
        param mol mol top "Molecule" {The molecule whose chain is ridden.}
        param piece text "" "Chain" {The chain or segment to ride, as foldpark pieces labels it (chain A, segment PROA, chr22); empty: the first.}
        param smoothing float "" "Smoothing" {How much the track rounds the chain's turns: 0 follows every guide atom, 1 the smoothest. Not given: 0.62, or 0.9 on a chromosome.} min 0 max 1
        param loops float 1.45 "Helix loops" {The size of the loops ridden around each α-helix's axis, as a share of the helix's radius; 0: none.} min 0 max 2.4
        param closed bool 1 "Return to start" {A scenic lift from the last position back to the first, outside the structure.}
        param spine bool 1 "Central rail" {The central rail under the track and its struts, as on the website; 0: the two rails only, which read better from a distance.}
        param color choice auto "Colour" {The track's colours: secondary structure, position from N to C, hydrophobicity, or the B-factor (pLDDT for a predicted model); on a chromosome its compartments, or its position. auto: the structure, or the compartments.} values {auto ss rainbow hydro bfactor compartment} labels {auto Automatic compartment Compartment ss Structure rainbow {Rainbow (N → C)} hydro Hydrophobicity bfactor {B-factor / pLDDT}}
    }]
    namespace ensemble create -command ::foldpark \
        -map [dict create {*}[concat {*}[lmap c $SUBCOMMANDS {list $c ::foldpark::cmd_$c}]]]
}

# FoldPark's version.
proc ::foldpark::cmd_version {} { variable version; return $version }

# A kit error from a check, raised as FoldPark's: {FOLDPARK KIND}, the same words.
proc ::foldpark::Rethrow {script} {
    try {
        uplevel 1 $script
    } trap {VMDKIT} {msg opts} {
        set kind [lindex [dict get $opts -errorcode] 2]
        if {$kind ni {USAGE VALUE STATE}} { set kind VALUE }
        return -code error -errorcode [list FOLDPARK $kind] $msg
    }
}

proc ::foldpark::Molid {spec call} {
    # a name as VMD gives it, spaces and all (VMDKit's lookup compares the
    # name braced); else VMDKit's lookup, its errors named by FoldPark's call
    set m ""
    if {[string trim $spec] ni {"" top} && ![string is integer -strict [string trim $spec]]} {
        foreach x [molinfo list] {
            if {[lindex [molinfo $x get name] 0] eq $spec} { set m $x; break }
        }
    }
    if {$m eq ""} {
        try {
            Rethrow { set m [vmdkit vmd molid $spec] }
        } trap {FOLDPARK} {msg opts} {
            return -options $opts [string map [list "vmdkit vmd molid:" "$call:"] $msg]
        }
    }
    # (FoldPark's rails are stand-in residues that look like protein)
    if {$m in [dict values [vmdkit vmd owned_all -host FoldPark]]} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "$call: molecule $m is FoldPark's own (its track, rails or cars), not a structure to ride"
    }
    # (a PSF loaded before its trajectory)
    if {[molinfo $m get numframes] == 0} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "$call: [lindex [molinfo $m get name] 0]: no coordinates yet: load a coordinate file or trajectory into it first"
    }
    return $m
}

# A chromosome model in the Nucleome Data Bank's text format (.ndb), opened as
# a molecule to ride. Returns the molecule's number.
proc ::foldpark::cmd_open {file} {
    set m [::foldpark::chromosome::open_file $file]
    ::foldpark::player::joined $m
    return $m
}

# Build a ride; see the spec BUILD. A track being ridden is left first.
proc ::foldpark::cmd_build {args} {
    variable BUILD
    set P [Rethrow { vmdkit spec values $BUILD $args -call "foldpark build" }]
    Build $P ""
}

# The work of foldpark build, P its checked values; progress a kit progress
# command (the window's job), "" for none.
proc ::foldpark::Build {P progress} {
    set m [Molid [dict get $P mol] "foldpark build"]
    set name [lindex [molinfo $m get name] 0]
    # (a first report before the chain is read: STRIDE takes seconds on a
    # big molecule, and the window's job shows its progress in the meantime)
    vmdkit tick $progress 0 10
    if {[::foldpark::chromosome::is_beads $m]} {
        try {
            set structure [::foldpark::chromosome::structure_of $m]
        } trap {FOLDPARK} {msg opts} {
            return -options $opts "$name: $msg"
        }
    } else {
        set structure [::foldpark::chain::structure_of $m]
    }
    set chains [dict get $structure chains]
    if {[llength $chains] == 0} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "$name: no protein, nucleic-acid or chromosome chain to ride."
    }
    set piece [dict get $P piece]
    set at 0
    if {$piece ne ""} {
        set at [lsearch -exact [lmap c $chains {dict get $c label}] $piece]
        if {$at < 0} {
            return -code error -errorcode {FOLDPARK VALUE} \
                "foldpark build: -piece \"$piece\": not a piece of $name: one of [join [lmap c $chains {dict get $c label}] {, }]"
        }
    }
    # the piece ridden first, so that its id names it even when another piece shares it
    set chosen [lindex $chains $at]
    set color [dict get $P color]
    if {$color eq "auto"} { set color [::foldpark::colors::default [dict create chain $chosen]] }
    set modes [::foldpark::colors::modes [dict create chain $chosen]]
    if {$color ni $modes} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "foldpark build: -color \"$color\": on [dict get $chosen label] of $name must be one of [join $modes {, }]"
    }
    set smoothing [dict get $P smoothing]
    if {$smoothing eq ""} { set smoothing [expr {[dict get $chosen isChromosome] ? 0.9 : 0.62}] }
    dict set structure chains [linsert [lreplace $chains $at $at] 0 $chosen]
    set track [::foldpark::track::build $structure [dict get $chosen id] -smoothing $smoothing \
        -loops [dict get $P loops] -closed [dict get $P closed] -progress $progress]
    set frames [::foldpark::ride::seat_frames $track $progress]
    # a ride going on is left first, so that the view put back is the one before it
    ::foldpark::guide::end
    ::foldpark::player::overview
    set t [::foldpark::scene::draw_track $track -color $color -spine [dict get $P spine]]
    ::foldpark::player::load_track $track $m $frames
    return $t
}

# The pieces a molecule offers to ride: {key label count isNucleic
# isChromosome} each.
proc ::foldpark::cmd_pieces {{mol top}} {
    set m [Molid $mol "foldpark pieces"]
    if {[::foldpark::chromosome::is_beads $m]} { return [::foldpark::chromosome::pieces $m] }
    lmap p [::foldpark::chain::pieces $m] { dict set p isChromosome 0 }
}

proc ::foldpark::NeedTrack {call} {
    if {[::foldpark::player::track] eq ""} {
        return -code error -errorcode {FOLDPARK STATE} "foldpark $call: no track is built: run foldpark build first"
    }
}

# Board the ride (or go on with it).
proc ::foldpark::cmd_ride {} {
    NeedTrack ride
    if {[dict get [::foldpark::player::status] state] eq "paused"} {
        ::foldpark::player::resume
    } else {
        ::foldpark::player::board
    }
    return ""
}

proc ::foldpark::cmd_pause {} { ::foldpark::player::pause_ride }
proc ::foldpark::cmd_resume {} { NeedTrack resume; ::foldpark::player::resume }

# Back to the start, riding (the tour ends).
proc ::foldpark::cmd_restart {} {
    NeedTrack restart
    ::foldpark::guide::end
    ::foldpark::player::restart
}

# Leave the ride: the view, projection and clips as they were before it.
proc ::foldpark::cmd_overview {} {
    ::foldpark::guide::end
    ::foldpark::player::overview
}

# The cart moved to u, from 0 (the start) to 1 (the end), paused there.
proc ::foldpark::cmd_seek {u} {
    NeedTrack seek
    ::foldpark::guide::end
    ::foldpark::player::seek_to $u
}

proc ::foldpark::cmd_speed {x} { ::foldpark::player::speed $x }
proc ::foldpark::cmd_camera {mode} { ::foldpark::player::camera $mode }

# The website's Cruise, on or off: the cart at its cruise speed throughout.
# With no value, whether it is on.
proc ::foldpark::cmd_cruise {{on ""}} {
    if {$on ne ""} {
        if {![string is boolean -strict $on]} {
            return -code error -errorcode {FOLDPARK USAGE} "foldpark cruise \"$on\": must be on or off"
        }
        ::foldpark::player::cruise $on
    }
    expr {[::foldpark::player::cruise] ? "on" : "off"}
}

# The scenery around the ride: one of the website's settings, or off;
# remembered, and drawn when a track is built. With no name, the one chosen.
proc ::foldpark::cmd_scenery {{name ""}} {
    if {$name eq ""} { return [::foldpark::scenery::shown] }
    ::foldpark::scenery::show $name
}

# The website's car: comet (at first), pulse, nova, skylark or orbit, kept
# across builds; with no name, the car.
proc ::foldpark::cmd_cart {{name ""}} {
    ::foldpark::player::car $name
}

# The website's support columns under the track: on or off (at first);
# with no value, the choice.
proc ::foldpark::cmd_pillars {{on ""}} {
    if {$on ne ""} {
        if {![string is boolean -strict $on]} {
            return -code error -errorcode {FOLDPARK USAGE} "foldpark pillars \"$on\": must be on or off"
        }
        ::foldpark::scene::pillars $on
    }
    expr {[::foldpark::scene::pillars] ? "on" : "off"}
}

# The track drawn in another colour mode.
proc ::foldpark::cmd_color {mode} {
    set modes [::foldpark::colors::modes [::foldpark::player::track]]
    if {$mode ni $modes} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "foldpark color \"$mode\": must be one of [join $modes {, }]"
    }
    ::foldpark::scene::recolor $mode
    return ""
}

# The guided tour: start ?stop? ?partner?, next, back, ride, skip, pair, end.
proc ::foldpark::cmd_tour {what args} {
    set G ::foldpark::guide
    switch -- $what {
        start { NeedTrack tour; ${G}::start {*}$args }
        next { ${G}::next }
        back { ${G}::back }
        ride { ${G}::travel }
        skip { ${G}::skip }
        pair { ${G}::pair }
        end { ${G}::end }
        default {
            return -code error -errorcode {FOLDPARK USAGE} \
                "foldpark tour \"$what\": must be one of start, next, back, ride, skip, pair, end"
        }
    }
    return ""
}

# The contact map of the track's chain: {bins cutoff pairs occupied}.
proc ::foldpark::cmd_contacts {} {
    NeedTrack contacts
    set track [::foldpark::player::track]
    set xyz [::foldpark::contacts::coords [dict get $track residues]]
    ::foldpark::contacts::map $xyz -cutoff [::foldpark::contacts::cutoff $xyz [dict get $track chain isChromosome]]
}

# The ride left, the track forgotten, its molecules removed.
proc ::foldpark::cmd_clear {} {
    ::foldpark::guide::end
    ::foldpark::player::unload_track
    ::foldpark::scene::clear
    ::foldpark::scenery::show off
    return ""
}

# Where the ride is, and the tour.
proc ::foldpark::cmd_status {} {
    set st [::foldpark::player::status]
    dict set st color [::foldpark::scene::mode]
    dict set st pillars [::foldpark::scene::pillars]
    dict set st scenery [::foldpark::scenery::shown]
    dict set st sky [::foldpark::scenery::sky]
    dict set st tour [::foldpark::guide::state]
    return $st
}

# The window.
proc ::foldpark::cmd_gui {} {
    package require foldpark::gui
    ::foldpark::gui::show
}

package provide foldpark 0.1.0

# VMD's Extensions menu: Visualization/FoldPark, when VMD has a window
# (after the package is provided: VMD requires it again).
if {[info commands ::vmd_install_extension] ne "" && [info commands ::tk] ne ""} {
    catch {::vmd_install_extension foldpark ::foldpark::cmd_gui "Visualization/FoldPark"}
}
