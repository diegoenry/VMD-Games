# vmdkit::aggregates — amphiphiles in solution: micelles and other
# aggregates, frame by frame. Every molecule made whole; the aggregates
# (molecules whose tail atoms come within a cutoff, through the periodic
# box: vmdkit::clusters); each one's centre, gyration tensor and shape; the
# micelles followed from frame to frame (fusion, fission, formation,
# dissolution, molecules in and out); radial profiles from the micelles'
# centres (their heads, tails and chain ends, water, ions, solutes), the
# chain order against the radial direction, bound counterions, the
# solvent-accessible surface on whole images (coordinates put back
# exactly), the micelles' diffusion and rotation, the heads' motion on the
# surface, residence, a map of the heads over the surface, and the
# composition of mixed micelles against ideal mixing.
#
# Ported from the user's MembraneView (VMD-Membrane-Analysis/membraneview,
# 2026-10-09), its aggregates mode, for its port's gap G9:
#   lib/topo.tcl        amph_known, amph_patterns, amph_heads,
#                       is_amph_name, amph_resnames, auto_selection
#   lib/core.tcl        system_of, _run_agg's checks
#   lib/agg.tcl         cutoff, setup, environment, the pass (_pass_body),
#                       properties, _radial, _env_grid, _env_count,
#                       _env_count_grid, _chainorder, _ions, _sasa
#   lib/aggresults.tcl  every result (sizes, tracking, membership,
#                       instances, shapes, series, rg_vs_n, groups,
#                       summary, events, radial, radii, order_profile,
#                       molvalues, histogram, ions, _ions_all_c, sasa,
#                       segments, micelle_msd, micelle_rotation,
#                       surface_motion, residence, surface_map,
#                       composition, _spread, _lnfact)
# The clustering, a tensor's axes, shapes, tracking and survival are
# vmdkit::clusters (plain Tcl). Its arithmetic is kept; the records are in
# double precision (MembraneView keeps per-molecule values in single
# precision). Selections are borrowed through vmdkit vmd sel and freed;
# the loops over frames are procedures (T-PERF1).

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::vmd 1.9
package require vmdkit::table 1.9
package require vmdkit::clusters 1.9
package require vmdkit::membrane 1.9
package require vmdkit::diffusion 1.9

namespace eval ::vmdkit::aggregates {
    # Surfactants and detergents: CHARMM36 detergents, Martini and common
    # GROMOS / OPLS / AMBER names (MembraneView's list).
    variable known {
        SDS DPC LDAO DDM BDDM LMNG UDM BOG C12E8 C12E9 C10E5 C8E4 CTAB DTAB TTAB
        FOS10 FOS12 FOS13 FOS14 FOS15 FOS16 UFOS10 CYFOS3 CYFOS4 CYFOS5 CYFOS6 CYFOS7 FOIS9 FOIS11
        C6DHPC C7DHPC LMPG LPPG LPC12 LPC14 SB3-10 SB3-12 SB3-14 LAPAO LAPAOP TRIPAO TRPAOP
        DDMG DOMG DDAO DDAOP UDAO UDAOP LDAOP CHAPS CHAPSO TX100
        LAU MYR PAL STE OLE LAUP MYRP PALP STEP OLEP
        SYDS SYDT
    }
    variable patterns {
        {^C[0-9]+E[0-9]+$}
        {^(FOS|SB3-|DH?PC)[0-9]*}
    }
    # Head atoms of surfactants, in order of preference (sulfate,
    # phosphate, ammonium, amine oxide), then those of the lipids a
    # nanoparticle holds (MembraneView's amph_heads).
    variable heads {S SO4 S1 SO3 P PO4 PO41 P1 N NC3 NH3 N1 NO O1 NP ROH O3 BFO sO1 BOG1 AM1 AM2 GM1}
    # anions by name, when the structure has no charges
    variable anion_names {CL CLA BR IOD CL- I F CLW}
    # an aggregate's record: these values (MembraneView's Agg::fields)
    variable fields {n per cx cy cz l1 l2 l3 e1x e1y e1z e2x e2y e2z e3x e3y e3z rh re}
    variable AGGW 19
    # per molecule: rh re cos ux uy uz
    variable MOLW 6
    # a value that is none, in a packed record
    variable NA 1e30
    # what analyse can measure besides the aggregates (always)
    variable analyses {radial order ions sasa}
    namespace export {[a-z]*}
    namespace ensemble create
}

proc ::vmdkit::aggregates::_fail {kind call message} {
    ::vmdkit::fail [list AGGREGATES $kind] $call $message
}
proc ::vmdkit::aggregates::_bare {msg} { regsub {^vmdkit [a-z]+ [a-z_]+: } $msg "" }

# A selection text of these atoms by ranges (index 0 to 99 120 …), from
# indices VMD gave (whole numbers): vmdkit vmd index_text checks each one,
# 9 µs an index, 0.4 s for a nanoparticle's 47,151 atoms.
proc ::vmdkit::aggregates::_index_text {indices} {
    set idx [lsort -integer -unique $indices]
    if {![llength $idx]} { return "none" }
    set out {}
    set a [lindex $idx 0]; set b $a
    foreach i [lrange $idx 1 end] {
        if {$i == $b + 1} { set b $i; continue }
        if {$a == $b} { lappend out $a } else { lappend out "$a to $b" }
        set a $i; set b $i
    }
    if {$a == $b} { lappend out $a } else { lappend out "$a to $b" }
    return "index [join $out " "]"
}

proc ::vmdkit::aggregates::_resname_text {names} {
    set out {}
    foreach r $names {
        if {[regexp {^[A-Za-z0-9_]+$} $r]} { lappend out $r } else { lappend out "\"$r\"" }
    }
    return "resname [join $out { }]"
}

#---------------------------------------------------------------------------
# Which residues are amphiphiles, and of what system
#---------------------------------------------------------------------------

# 1 when a residue name is a surfactant's or detergent's by name.
proc ::vmdkit::aggregates::is_name {resname} {
    variable known; variable patterns
    if {[regexp {^s[A-Z][a-z]?$} $resname]} { return 0 }
    set r [string toupper $resname]
    if {$r in $::vmdkit::membrane::solvent} { return 0 }
    if {$r in $known} { return 1 }
    foreach p $patterns { if {[regexp $p $r]} { return 1 } }
    return 0
}

# The head atoms' names a surfactant's head is looked for among, in order.
proc ::vmdkit::aggregates::heads {} {
    variable heads
    return $heads
}

# A selection text of molecule m's amphiphiles: the residue names of its
# lipids (vmdkit membrane auto) and of its surfactants; "" when it has
# none.
proc ::vmdkit::aggregates::auto {m} {
    set call "vmdkit aggregates auto"
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    set lip [::vmdkit::membrane::auto $m]
    set rn {}
    if {[string match "resname *" $lip]} { set rn [lrange $lip 1 end] }
    ::vmdkit::vmd::scope { lappend rn {*}[_surfactant_names $m] }
    if {[llength $rn]} { return [_resname_text [lsort -unique $rn]] }
    return $lip
}

proc ::vmdkit::aggregates::_surfactant_names {m} {
    set S [::vmdkit::vmd::sel $m "not (protein or nucleic or water or ion)"]
    set out {}
    foreach r [lsort -unique [$S get resname]] { if {[is_name $r]} { lappend out $r } }
    return $out
}

# The amphiphiles of selection text: vmdkit membrane lipids, their heads
# looked for among -heads (default: heads). Two at least.
proc ::vmdkit::aggregates::molecules {m text args} {
    set call "vmdkit aggregates molecules"
    set o [::vmdkit::opts AGGREGATES $call [list -heads [heads] -units auto -frame 0 -names joined] $args]
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    if {[catch {::vmdkit::membrane::lipids $m $text -heads [dict get $o -heads] -units [dict get $o -units] \
            -frame [dict get $o -frame] -names [dict get $o -names]} lip opts]} {
        set code [dict get $opts -errorcode]
        if {[lindex $code 2] eq "USAGE"} { _fail USAGE $call [_bare $lip] }
        _fail VALUE $call [_bare $lip]
    }
    set n [llength [dict get $lip lipids]]
    if {$n < 2} { _fail VALUE $call "only $n amphiphile in \"$text\": aggregates need more" }
    return $lip
}

# The system the molecules make at frame f: {system axis score}, bilayer
# when their heads form two layers (vmdkit membrane normal's score 2.75 or
# more; fewer than 8 heads, too few to tell: bilayer), else aggregates.
proc ::vmdkit::aggregates::system {m mols args} {
    set call "vmdkit aggregates system"
    set o [::vmdkit::opts AGGREGATES $call {-frame 0} $args]
    _check_mols $call $mols
    if {[llength [dict get $mols lipids]] < 8} { return [list bilayer z ""] }
    if {[catch {::vmdkit::membrane::normal $m $mols -frame [dict get $o -frame]} r]} { _fail VALUE $call [_bare $r] }
    lassign $r axis score
    if {$score >= 2.75} { return [list bilayer $axis $score] }
    list aggregates $axis $score
}

proc ::vmdkit::aggregates::_check_mols {call mols} {
    if {[catch {dict exists $mols lipids} ok] || !$ok || ![dict exists $mols species]} {
        _fail VALUE $call "the molecules are what vmdkit aggregates molecules (or vmdkit membrane lipids) gives"
    }
    foreach L [dict get $mols lipids] {
        if {![dict exists $L tail] || ![dict exists $L heavy]} {
            _fail VALUE $call "the molecules come from a kit before 1.6.0 (no tail and heavy atoms): find them again"
        }
    }
}

# The clustering cutoff: 6.5 Å for beads (any species coarse-grained),
# else 5.0.
proc ::vmdkit::aggregates::cutoff {mols} {
    _check_mols "vmdkit aggregates cutoff" $mols
    foreach md [dict values [dict get $mols models]] { if {$md eq "cg"} { return 6.5 } }
    return 5.0
}

#---------------------------------------------------------------------------
# The data of a pass, and one frame
#---------------------------------------------------------------------------

# What a pass over the molecules reads, a dict:
#   atoms   the atoms read at every frame (every heavy atom and the head of
#           every molecule, by index)
#   weights their masses (1 for a massless bead)
#   mols    per molecule: positions in atoms of its heavy atoms, its head
#           first
#   contact per molecule: local positions (in its mols) of its clustering
#           atoms (-by tails, heads or any)
#   ends    per molecule: local positions of its chain ends
#   polar   per molecule: local positions of its polar atoms (not tail)
#   species per molecule: the place of its species in the species
#   nsp     the species
#   charge  per molecule: the sum of its atoms' charges (0 without)
#   cut     the clustering cutoff (Å)
#   by      tails, heads or any
# (MembraneView's Agg::setup.)
proc ::vmdkit::aggregates::static {m mols args} {
    set call "vmdkit aggregates static"
    set o [::vmdkit::opts AGGREGATES $call {-by tails -cut auto} $args]
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    _check_mols $call $mols
    set by [dict get $o -by]
    if {$by ni {tails heads any}} { _fail USAGE $call "-by is tails, heads or any, not \"$by\"" }
    set cut [_cut $call [dict get $o -cut] $mols]
    ::vmdkit::vmd::scope { set S [_static $m $mols $by $cut] }
    return $S
}

proc ::vmdkit::aggregates::_cut {call c mols} {
    if {$c eq "auto"} { return [cutoff $mols] }
    if {![::vmdkit::num::isnum $c] || $c < 1 || $c > 30} { _fail USAGE $call "-cut is auto or a distance from 1 to 30 Å, not \"$c\"" }
    expr {double([::vmdkit::num::dec $c])}
}

proc ::vmdkit::aggregates::_static {m mols by cut} {
    set lip [dict get $mols lipids]
    set need {}
    foreach L $lip { lappend need [dict get $L head] {*}[dict get $L heavy] }
    set U [lsort -integer -unique $need]
    set k 0
    foreach i $U { set pos($i) $k; incr k }
    set S [::vmdkit::vmd::sel $m [_index_text $U]]
    set W {}
    foreach w [$S get mass] {
        if {$w > 0} { lappend W $w } else { lappend W 1.0 }
    }
    # every atom's charge (the molecules' net charges)
    set all {}
    foreach L $lip { lappend all {*}[dict get $L atoms] }
    set A [::vmdkit::vmd::sel $m [_index_text $all]]
    foreach i [$A get index] q [$A get charge] { set Q($i) $q }
    set sps [dict get $mols species]
    set HV {}; set CL {}; set EN {}; set PL {}; set SPI {}; set MQ {}
    foreach L $lip {
        set h [dict get $L head]
        set hv [list $h]
        foreach a [dict get $L heavy] { if {$a != $h} { lappend hv $a } }
        array unset loc
        set q 0
        foreach a $hv { set loc($a) $q; incr q }
        set tail [dict get $L tail]
        switch -- $by {
            tails { set ca $tail }
            heads {
                set ca {}
                foreach a $hv { if {$a ni $tail} { lappend ca $a } }
            }
            default { set ca $hv }
        }
        set cl {}
        foreach a $ca { if {[info exists loc($a)]} { lappend cl $loc($a) } }
        if {![llength $cl]} { set cl {0} }
        lappend HV [lmap a $hv {set pos($a)}]
        lappend CL $cl
        set en {}
        foreach a [dict get $L ends] { if {[info exists loc($a)]} { lappend en $loc($a) } }
        lappend EN $en
        # polar atoms (ion binding): the heavy atoms that are not tail
        set pl {}
        foreach a $hv { if {$a ni $tail} { lappend pl $loc($a) } }
        if {![llength $pl]} { set pl {0} }
        lappend PL $pl
        lappend SPI [lsearch -exact $sps [dict get $L species]]
        set qs 0.0
        foreach a [dict get $L atoms] { set qs [expr {$qs + $Q($a)}] }
        lappend MQ $qs
    }
    dict create atoms $U weights $W mols $HV contact $CL ends $EN polar $PL species $SPI nsp [llength $sps] \
        charge $MQ cut $cut by $by
}

# The atoms around the aggregates, for the radial profiles and the ions:
# {name text} of water (one atom a molecule: no hydrogen), cations,
# anions, nucleic acid, PEG chains (outside the molecules) and other
# solutes, those present in molecule m; the molecules' own atoms left out.
# (MembraneView's Agg::environment.)
proc ::vmdkit::aggregates::environment {m mols} {
    set call "vmdkit aggregates environment"
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    _check_mols $call $mols
    ::vmdkit::vmd::scope { set out [_environment $m $mols] }
    return $out
}

proc ::vmdkit::aggregates::_environment {m mols} {
    variable anion_names
    set M ::vmdkit::membrane
    set own {}
    foreach L [dict get $mols lipids] { lappend own {*}[dict get $L atoms] }
    set a "([_index_text [lsort -integer $own]])"
    set wat "(water or [_resname_text [set ${M}::water_names]]) and not $a"
    set ion "(ion or [_resname_text [set ${M}::ion_names]]) and not ($wat) and not $a"
    set prot "(protein or [_resname_text [set ${M}::protein_names]])"
    set out {}
    set S [::vmdkit::vmd::sel $m "($wat) and not hydrogen"]
    if {[$S num]} { lappend out [list Water "($wat) and not hydrogen"] }
    # ions by the sign of their charge (by name without charges)
    set S [::vmdkit::vmd::sel $m $ion]
    if {[$S num]} {
        set cat {}; set an {}
        foreach i [$S get index] q [$S get charge] nm [$S get name] {
            if {$q == 0} {
                if {[string toupper $nm] in $anion_names} { set q -1 } else { set q 1 }
            }
            if {$q > 0} { lappend cat $i } else { lappend an $i }
        }
        if {[llength $cat]} { lappend out [list Cations "index [join $cat { }]"] }
        if {[llength $an]} { lappend out [list Anions "index [join $an { }]"] }
    }
    set rest "not ($wat) and not ($ion) and not $a and not $prot and not hydrogen"
    # the nucleic acids (VMD's, and the residues named as nucleotides that
    # hold a BB2 bead) and the PEG chains (by residue and bead names)
    set rn {}
    set S [::vmdkit::vmd::sel $m "name BB2 and not (protein or nucleic)"]
    foreach r [lsort -unique [$S get resname]] { if {[regexp [set ${M}::nucleic_pattern] [string toupper $r]]} { lappend rn $r } }
    set nuc nucleic
    if {[llength $rn]} { set nuc "(nucleic or [_resname_text $rn])" }
    set peg "([_resname_text [concat [set ${M}::peg_resnames] [set ${M}::peg_ends]]] or name \"[set ${M}::peg_beads]\")"
    foreach {name text} [list "Nucleic acid" $nuc PEG $peg] {
        if {[catch {::vmdkit::vmd::sel $m "($text) and $rest"} S]} continue
        if {[$S num]} {
            lappend out [list $name "($text) and $rest"]
            append rest " and not ($text)"
        }
    }
    set S [::vmdkit::vmd::sel $m $rest]
    if {[$S num]} { lappend out [list Solutes $rest] }
    return $out
}

# The aggregates of one frame: X Y Z the coordinates of the static data's
# atoms, box {Lx Ly Lz}. A dict: vmdkit clusters link's (root image
# periodic whole moments), and
#   labels  per molecule its aggregate's label (−1: a free molecule; the
#           aggregates of two or more, the largest first)
#   aggs    per aggregate its record (fields: n per cx cy cz l1 l2 l3 e1
#           e2 e3 rh re; a periodic one only n and per, the rest "")
#   mols    per molecule {rh re cos ux uy uz}: its head's and chain ends'
#           distances from its aggregate's centre, the cosine of its tail
#           to head vector with the radial direction, its head's direction
#           ("" where none)
#   finite  the finite aggregates: {label n cx cy cz e1 e2 e3 a1 a2 a3
#           members} each, the centre at the molecules' images (not
#           wrapped), a_i the semi-axes √(5 λ_i)
# (MembraneView's Agg::frame and Agg::snapshot.)
proc ::vmdkit::aggregates::snapshot {static X Y Z box} {
    set call "vmdkit aggregates snapshot"
    _check_static $call $static
    if {[catch {::vmdkit::clusters::link $X $Y $Z $box [dict get $static mols] -contact [dict get $static contact] \
            -weights [dict get $static weights] -cut [dict get $static cut]} L]} {
        _fail VALUE $call [_bare $L]
    }
    lassign $box Lx Ly Lz
    lassign [_properties [dict get $L root] [dict get $L image] [dict get $L periodic] [dict get $L whole] [dict get $L moments] \
        [dict get $static mols] [dict get $static contact] [dict get $static ends] $Lx $Ly $Lz] lab aggs amol mic
    variable NA; variable AGGW; variable MOLW
    dict set L labels $lab
    set out {}
    for {set i 0} {$i < [llength $aggs]} {incr i $AGGW} { lappend out [_nas [lrange $aggs $i [expr {$i + $AGGW - 1}]]] }
    dict set L aggs $out
    set out {}
    for {set i 0} {$i < [llength $amol]} {incr i $MOLW} { lappend out [_nas [lrange $amol $i [expr {$i + $MOLW - 1}]]] }
    dict set L mols $out
    dict set L finite $mic
    return $L
}

proc ::vmdkit::aggregates::_check_static {call static} {
    foreach k {atoms weights mols contact ends polar species nsp charge cut by} {
        if {[catch {dict exists $static $k} ok] || !$ok} { _fail VALUE $call "the static data are what vmdkit aggregates static gives" }
    }
}

# NA (1e30) as "".
proc ::vmdkit::aggregates::_nas {l} {
    lmap v $l {
        if {$v > 1e29} { set v "" }
        set v
    }
}

# Per aggregate and per molecule values of one frame's clusters:
# {labels aggs amol mic} (aggs, amol flat lists with NA 1e30).
# (MembraneView's Agg::properties, as it is.)
proc ::vmdkit::aggregates::_properties {root img per WA MS HV CL EN Lx Ly Lz} {
    variable AGGW; variable MOLW; variable NA
    set N [llength $root]
    # members of each aggregate, the largest first (then by first molecule)
    set i 0
    foreach r $root { lappend mem($r) $i; incr i }
    set order {}
    foreach r [array names mem] { lappend order [list [llength $mem($r)] $r] }
    set order [lsort -integer -index 1 $order]
    set order [lsort -integer -decreasing -index 0 $order]
    set labels [lrepeat $N -1]
    set amol [lrepeat [expr {$MOLW * $N}] $NA]
    set aggs {}
    set mic {}
    set label 0
    foreach o $order {
        lassign $o n r
        if {$n < 2} continue
        foreach i $mem($r) { lset labels $i $label }
        set pbits 0
        if {[dict exists $per $r]} { set pbits [dict get $per $r] }
        if {$pbits} {
            lappend aggs $n $pbits {*}[lrepeat [expr {$AGGW - 2}] $NA]
            incr label
            continue
        }
        # centre and gyration tensor from the molecules' moments, each at
        # its image (shift s): sum w (x + s)(x + s)^T
        set M 0.0; set s1x 0.0; set s1y 0.0; set s1z 0.0
        set sxx 0.0; set syy 0.0; set szz 0.0; set sxy 0.0; set sxz 0.0; set syz 0.0
        foreach i $mem($r) {
            lassign [lindex $MS $i] m ax ay az axx ayy azz axy axz ayz
            lassign [lindex $img $i] kx ky kz
            set tx [expr {$kx * $Lx}]; set ty [expr {$ky * $Ly}]; set tz [expr {$kz * $Lz}]
            set M [expr {$M + $m}]
            set s1x [expr {$s1x + $ax + $m * $tx}]; set s1y [expr {$s1y + $ay + $m * $ty}]; set s1z [expr {$s1z + $az + $m * $tz}]
            set sxx [expr {$sxx + $axx + 2.0 * $tx * $ax + $m * $tx * $tx}]
            set syy [expr {$syy + $ayy + 2.0 * $ty * $ay + $m * $ty * $ty}]
            set szz [expr {$szz + $azz + 2.0 * $tz * $az + $m * $tz * $tz}]
            set sxy [expr {$sxy + $axy + $tx * $ay + $ty * $ax + $m * $tx * $ty}]
            set sxz [expr {$sxz + $axz + $tx * $az + $tz * $ax + $m * $tx * $tz}]
            set syz [expr {$syz + $ayz + $ty * $az + $tz * $ay + $m * $ty * $tz}]
        }
        set cx [expr {$s1x / $M}]; set cy [expr {$s1y / $M}]; set cz [expr {$s1z / $M}]
        lassign [::vmdkit::clusters::eig3 [expr {$sxx / $M - $cx * $cx}] [expr {$syy / $M - $cy * $cy}] [expr {$szz / $M - $cz * $cz}] \
            [expr {$sxy / $M - $cx * $cy}] [expr {$sxz / $M - $cx * $cz}] [expr {$syz / $M - $cy * $cz}]] lam vec
        # per molecule: head and chain-end distances, radial orientation,
        # head direction
        set srh 0.0; set sre 0.0; set nre 0
        foreach i $mem($r) {
            set wa [lindex $WA $i]
            lassign [lindex $img $i] kx ky kz
            set tx [expr {$kx * $Lx - $cx}]; set ty [expr {$ky * $Ly - $cy}]; set tz [expr {$kz * $Lz - $cz}]
            # head (first atom) relative to the centre
            set hx [expr {[lindex $wa 0] + $tx}]; set hy [expr {[lindex $wa 1] + $ty}]; set hz [expr {[lindex $wa 2] + $tz}]
            set rh [expr {sqrt($hx * $hx + $hy * $hy + $hz * $hz)}]
            # clustering atoms' centroid (the tail) relative to the centre
            set ux 0.0; set uy 0.0; set uz 0.0
            set cl [lindex $CL $i]
            foreach q $cl {
                set j [expr {3 * $q}]
                set ux [expr {$ux + [lindex $wa $j]}]; set uy [expr {$uy + [lindex $wa $j+1]}]; set uz [expr {$uz + [lindex $wa $j+2]}]
            }
            set nc [llength $cl]
            set ux [expr {$hx - ($ux / $nc + $tx)}]; set uy [expr {$hy - ($uy / $nc + $ty)}]; set uz [expr {$hz - ($uz / $nc + $tz)}]
            set lu [expr {sqrt($ux * $ux + $uy * $uy + $uz * $uz)}]
            set cs $NA
            if {$lu > 1e-9 && $rh > 1e-9} { set cs [expr {($ux * $hx + $uy * $hy + $uz * $hz) / ($lu * $rh)}] }
            set re $NA
            if {[llength [lindex $EN $i]]} {
                set s 0.0
                foreach q [lindex $EN $i] {
                    set j [expr {3 * $q}]
                    set s [expr {$s + sqrt(([lindex $wa $j] + $tx) ** 2 + ([lindex $wa $j+1] + $ty) ** 2 + ([lindex $wa $j+2] + $tz) ** 2)}]
                }
                set re [expr {$s / [llength [lindex $EN $i]]}]
                set sre [expr {$sre + $re}]; incr nre
            }
            set srh [expr {$srh + $rh}]
            set j [expr {$MOLW * $i}]
            lset amol $j $rh; lset amol [expr {$j + 1}] $re; lset amol [expr {$j + 2}] $cs
            if {$rh > 1e-9} {
                lset amol [expr {$j + 3}] [expr {$hx / $rh}]; lset amol [expr {$j + 4}] [expr {$hy / $rh}]; lset amol [expr {$j + 5}] [expr {$hz / $rh}]
            }
        }
        lassign $lam l1 l2 l3
        lappend mic [list $label $n $cx $cy $cz {*}$vec [expr {sqrt(5.0 * $l1)}] [expr {sqrt(5.0 * $l2)}] [expr {sqrt(5.0 * $l3)}] $mem($r)]
        # the centre in the box
        set cxw [expr {$cx - $Lx * floor($cx / $Lx)}]; set cyw [expr {$cy - $Ly * floor($cy / $Ly)}]; set czw [expr {$cz - $Lz * floor($cz / $Lz)}]
        set mre $NA
        if {$nre} { set mre [expr {$sre / $nre}] }
        lappend aggs $n 0 $cxw $cyw $czw {*}$lam {*}[join $vec] [expr {$srh / $n}] $mre
        incr label
    }
    list $labels $aggs $amol $mic
}

#---------------------------------------------------------------------------
# The pass over the frames
#---------------------------------------------------------------------------

# The molecules followed over frames (-frames, default every frame), as
# records for the results below. The aggregates are found at every frame;
# -what adds any of radial (counts around the micelles' centres, every
# -revery frames), order (chain order against the radial direction), ions
# (the aggregate each counterion is bound to) and sasa (every -sasa_every
# frames). Options: -cut (auto: 6.5 Å for beads, else 5.0), -by (tails,
# heads, any), -nmin (the smallest micelle), -dt (ps a frame: "" from the
# trajectory, 0 unknown), -rbin -rmax (Å), -icut (auto: 7 Å with a cutoff
# over 6, else 4.5), -probe (Å), -sasa_max (the largest micelle measured),
# -progress (called with done total), -each (a command called with the
# frame and its aggregates, its answers kept). (MembraneView's
# Agg::pass and Core::_run_agg.)
proc ::vmdkit::aggregates::analyse {m mols args} {
    set call "vmdkit aggregates analyse"
    variable analyses
    set o [::vmdkit::opts AGGREGATES $call [list -frames {} -cut auto -by tails -nmin 5 -what $analyses -dt "" \
        -rbin 0.5 -rmax 30.0 -revery auto -icut auto -sasa_every 10 -probe 1.4 -sasa_max 2000 -progress "" -each ""] $args]
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    _check_mols $call $mols
    set what [dict get $o -what]
    if {[catch {llength $what}]} { _fail USAGE $call "-what is a list of analyses, not \"$what\"" }
    foreach w $what {
        if {$w ni $analyses} { _fail USAGE $call "there is no analysis \"$w\"; the analyses are [join $analyses {, }]" }
    }
    set by [dict get $o -by]
    if {$by ni {tails heads any}} { _fail USAGE $call "-by is tails, heads or any, not \"$by\"" }
    set cut [_cut $call [dict get $o -cut] $mols]
    dict set o -nmin [_nmin $call [dict get $o -nmin]]
    set ic [dict get $o -icut]
    if {$ic ne "auto" && (![::vmdkit::num::isnum $ic] || $ic < 1 || $ic > 20)} { _fail USAGE $call "-icut is auto or a distance from 1 to 20 Å, not \"$ic\"" }
    foreach {k lo hi} {-rbin 0.05 5 -rmax 5 200 -probe 0.5 5} {
        set v [dict get $o $k]
        if {![::vmdkit::num::isnum $v] || $v < $lo || $v > $hi} { _fail USAGE $call "$k is a length from $lo to $hi Å, not \"$v\"" }
        dict set o $k [expr {double([::vmdkit::num::dec $v])}]
    }
    foreach k {-revery -sasa_every} {
        set v [dict get $o $k]
        if {$k eq "-revery" && $v eq "auto"} continue
        if {![string is integer -strict $v] || $v < 1 || $v > 100000} { _fail USAGE $call "$k is a whole number of frames, 1 or more[expr {$k eq "-revery" ? " (or auto)" : ""}], not \"$v\"" }
    }
    set smax [dict get $o -sasa_max]
    if {![string is integer -strict $smax] || $smax < 2 || $smax > 10000000} { _fail USAGE $call "-sasa_max (the largest aggregate whose surface is measured) is a whole number, 2 or more, not \"$smax\"" }
    set frames [dict get $o -frames]
    if {[catch {llength $frames}]} { _fail USAGE $call "-frames is a list of frames, not \"$frames\"" }
    set nf [molinfo $m get numframes]
    if {![llength $frames]} {
        if {$nf == 0} { _fail VALUE $call "molecule $m has no frames" }
        for {set f 0} {$f < $nf} {incr f} { lappend frames $f }
    } else {
        set frames [lmap f $frames {::vmdkit::vmd::check_frame $m $f}]
    }
    set dt [_dt $call $m [dict get $o -dt]]
    ::vmdkit::vmd::scope {
        set S [_static $m $mols $by $cut]
        set rec [_pass $call $m $mols $S $frames $what $o]
    }
    dict set rec dt $dt
    dict set rec options [dict create -cut [dict get $o -cut] -by $by -nmin [dict get $o -nmin] -what $what \
        -rbin [dict get $o -rbin] -rmax [dict get $o -rmax] -revery [dict get $o -revery] -icut $ic \
        -sasa_every [dict get $o -sasa_every] -probe [dict get $o -probe] -sasa_max $smax]
    return $rec
}

proc ::vmdkit::aggregates::_nmin {call v} {
    if {![string is integer -strict $v] || $v < 2 || $v > 100000} { _fail USAGE $call "-nmin (the smallest micelle) is a whole number, 2 or more, not \"$v\"" }
    return $v
}

# ps a frame: given (0 for unknown), else what the trajectory says (0 when
# it cannot be told).
proc ::vmdkit::aggregates::_dt {call m dt} {
    if {$dt eq ""} {
        if {[catch {::vmdkit::vmd::frame_time $m} t] || [dict get $t ps] eq ""} { return 0.0 }
        return [expr {double([dict get $t ps])}]
    }
    if {![::vmdkit::num::isnum $dt] || $dt < 0 || ($dt != 0 && ($dt < 1e-6 || $dt > 1e7))} {
        _fail USAGE $call "-dt is the ps between frames, 0 (unknown) or 1e-6 to 1e7, not \"$dt\""
    }
    expr {double([::vmdkit::num::dec $dt])}
}

# A frame's box: {Lx Ly Lz}, refused without one, too large, or not
# rectangular.
proc ::vmdkit::aggregates::_frame_box {call m f} {
    lassign [molinfo $m get {a b c alpha beta gamma} frame $f] a b c al be ga
    if {!($a > 0) || !($b > 0) || !($c > 0)} {
        _fail VALUE $call "frame $f of molecule $m has no periodic box (all three sides are needed): aggregates are found through it"
    }
    foreach L [list $a $b $c] {
        if {$L > 1e6} { _fail VALUE $call "frame $f has a box of $a x $b x $c Å: no simulation cell is that large (1e6 Å a side at most)" }
    }
    foreach ang [list $al $be $ga] {
        if {abs($ang - 90.0) > 0.001} {
            _fail VALUE $call "frame $f has a box that is not rectangular (angles $al $be $ga): aggregates are found in rectangular boxes only"
        }
    }
    list $a $b $c
}

proc ::vmdkit::aggregates::_pass {call m mols S frames what o} {
    variable AGGW
    set lip [dict get $mols lipids]
    set sps [dict get $mols species]
    set nmin [dict get $o -nmin]
    set U [dict get $S atoms]; set HV [dict get $S mols]; set CL [dict get $S contact]; set EN [dict get $S ends]
    set W [dict get $S weights]; set cut [dict get $S cut]
    set sel [::vmdkit::vmd::sel $m [_index_text $U]]
    set env {}
    if {"radial" in $what || "ions" in $what} { set env [_environment $m $mols] }
    set esel {}
    set rad {}
    set rev 1
    if {"radial" in $what} {
        foreach e $env { lappend esel [::vmdkit::vmd::sel $m [lindex $e 1]] }
        set nsp [dict get $S nsp]
        set classes {}
        foreach sp $sps {
            set suf ""
            if {$nsp > 1} { set suf " $sp" }
            lappend classes "Heads$suf" "Tails$suf" "Chain ends$suf"
        }
        foreach e $env { lappend classes [lindex $e 0] }
        set dr [dict get $o -rbin]
        lassign [_frame_box $call $m [lindex $frames 0]] ba bb bc
        set rmax [expr {min([dict get $o -rmax], 0.5 * min($ba, $bb, $bc))}]
        # (a whole number of bins: an atom just inside rmax has a bin)
        set nbin [expr {max(1, int($rmax / $dr))}]
        set rmax [expr {$nbin * $dr}]
        set rad [dict create classes $classes nb $nbin dr $dr rmax $rmax nsp $nsp nenv [llength $env]]
        # profiles of at most ~250 frames by default (averages converge)
        set rev [dict get $o -revery]
        if {$rev eq "auto"} { set rev [expr {max(1, int(ceil([llength $frames] / 250.0)))}] }
    }
    # chain order: every atom of the order terms, and the heads
    set nslot [llength [dict get $mols slots]]
    if {"order" in $what} {
        set oat {}
        foreach L $lip {
            lappend oat [dict get $L head]
            foreach t [dict get $L order] { lappend oat {*}[lindex $t 2] }
        }
        set OA [lsort -integer -unique $oat]
        set k 0
        foreach i $OA { set opos($i) $k; incr k }
        set OT {}
        foreach L $lip {
            lappend OT [list $opos([dict get $L head]) [lmap t [dict get $L order] {
                list [lindex $t 0] [lindex $t 1] [lmap a [lindex $t 2] {set opos($a)}]}]]
        }
        set osel [::vmdkit::vmd::sel $m [_index_text $OA]]
    }
    # ions: the counterions have the sign opposite to the amphiphiles' charge
    set ions {}
    set isel ""
    set icut 0.0
    if {"ions" in $what} {
        set iidx {}; set isign {}
        foreach e $env {
            if {[lindex $e 0] ni {Cations Anions}} continue
            set s [::vmdkit::vmd::sel $m [lindex $e 1]]
            foreach i [$s get index] {
                lappend iidx $i
                if {[lindex $e 0] eq "Cations"} { lappend isign 1 } else { lappend isign -1 }
            }
        }
        set mq [dict get $S charge]
        set tot 0.0
        foreach q $mq { set tot [expr {$tot + $q}] }
        # (the ions in index order, as the selection returns them)
        set ord [lsort -integer -indices $iidx]
        set iidx [lmap q $ord {lindex $iidx $q}]; set isign [lmap q $ord {lindex $isign $q}]
        set counter 1
        if {$tot > 0.5} { set counter -1 }
        set ions [dict create n [llength $iidx] index $iidx sign $isign counter $counter charge $mq]
        if {[llength $iidx]} { set isel [::vmdkit::vmd::sel $m "index [join $iidx { }]"] }
        set icut [dict get $o -icut]
        if {$icut eq "auto"} {
            if {$cut > 6} { set icut 7.0 } else { set icut 4.5 }
        }
        set icut [expr {double([::vmdkit::num::dec $icut])}]
        dict set ions cut $icut
    }
    set sev [dict get $o -sasa_every]
    set each [dict get $o -each]
    foreach k {boxes labels aggs amol arad aord aion asasa each} { set R($k) {} }
    set total [llength $frames]
    set done 0
    foreach f $frames {
        set box [_frame_box $call $m $f]
        lassign $box Lx Ly Lz
        $sel frame $f
        set X_ [$sel get x]; set Y_ [$sel get y]; set Z_ [$sel get z]
        set L [::vmdkit::clusters::link $X_ $Y_ $Z_ $box $HV -contact $CL -weights $W -cut $cut]
        set img [dict get $L image]; set WA [dict get $L whole]
        lassign [_properties [dict get $L root] $img [dict get $L periodic] $WA [dict get $L moments] $HV $CL $EN $Lx $Ly $Lz] lab aggs amol mic
        lappend R(labels) [binary format i* $lab]
        lappend R(aggs) [binary format d* $aggs]
        lappend R(amol) [binary format d* $amol]
        lappend R(boxes) $box
        # each molecule's shift from its raw head to its image in its aggregate
        set T [_shifts $HV $WA $img $X_ $Y_ $Z_ $Lx $Ly $Lz]
        if {"radial" in $what} {
            if {$done % $rev == 0} {
                set ecoord {}
                foreach s $esel { $s frame $f; lappend ecoord [list [$s get x] [$s get y] [$s get z]] }
                lappend R(arad) [binary format i* [_radial $mic $WA $img $CL $EN [dict get $S species] $ecoord $Lx $Ly $Lz $rad $nmin]]
            } else {
                lappend R(arad) ""
            }
        }
        if {"order" in $what} {
            $osel frame $f
            lappend R(aord) [binary format d* [_chainorder $mic [$osel get x] [$osel get y] [$osel get z] $OT $T $Lx $Ly $Lz $nslot $nmin]]
        }
        if {"ions" in $what} {
            if {$isel ne ""} {
                $isel frame $f
                lappend R(aion) [binary format i* [_ions $lab $WA $img [dict get $S polar] [$isel get x] [$isel get y] [$isel get z] $Lx $Ly $Lz $icut]]
            } else {
                lappend R(aion) ""
            }
        }
        if {"sasa" in $what} {
            if {$done % $sev == 0} {
                lappend R(asasa) [_sasa $m $f $mic $lip $HV $T $X_ $Y_ $Z_ $Lx $Ly $Lz [expr {[llength $aggs] / $AGGW}] $nmin \
                    [dict get $o -probe] [dict get $o -sasa_max]]
            } else {
                lappend R(asasa) ""
            }
        }
        if {$each ne ""} {
            lappend R(each) [{*}$each $f [dict create frame $f box $box X $X_ Y $Y_ Z $Z_ root [dict get $L root] image $img \
                periodic [dict get $L periodic] whole $WA labels $lab finite $mic shifts $T mols $amol]]
        }
        incr done
        ::vmdkit::tick [dict get $o -progress] $done $total
    }
    set rec [dict create molecule $m frames $frames boxes $R(boxes) labels $R(labels) aggs $R(aggs) amol $R(amol) \
        species $sps nmol [llength $lip] cut $cut what $what rad $rad ions $ions slots [dict get $mols slots] \
        molspecies [dict get $S species] heads [lmap L $lip {dict get $L head}] \
        resids [lmap L $lip {dict get $L resid}] segnames [lmap L $lip {dict get $L segname}] \
        charge [dict get $S charge]]
    foreach k {arad aord aion asasa} {
        if {[llength $R($k)]} { dict set rec $k $R($k) }
    }
    if {$each ne ""} { dict set rec each $R(each) }
    return $rec
}

# Each molecule's shift from its raw head to its image in its aggregate.
proc ::vmdkit::aggregates::_shifts {HV WA img X Y Z Lx Ly Lz} {
    set T {}
    foreach hv $HV wa $WA im $img {
        set h [lindex $hv 0]
        lassign $im kx ky kz
        lappend T [list [expr {[lindex $wa 0] - [lindex $X $h] + $kx * $Lx}] [expr {[lindex $wa 1] - [lindex $Y $h] + $ky * $Ly}] \
            [expr {[lindex $wa 2] - [lindex $Z $h] + $kz * $Lz}]]
    }
    return $T
}

# Radial counts around the micelles (finite aggregates of at least nmin):
# the heads, tails and chain ends of each micelle's own molecules (by
# species), and every environment atom within rmax of its centre; each by
# its distance r and its ellipsoid-scaled distance R0 |(q.e_i / a_i)|
# (R0 = (a1 a2 a3)^(1/3)). Layout: {all, largest} x classes x {spherical,
# scaled} x bins. (MembraneView's Agg::_radial.)
proc ::vmdkit::aggregates::_radial {mic WA img CL EN SPI ecoord Lx Ly Lz rad nmin} {
    set nb [dict get $rad nb]; set dr [dict get $rad dr]; set rmax [dict get $rad rmax]
    set ncl [llength [dict get $rad classes]]
    set nsp [dict get $rad nsp]
    set H [lrepeat [expr {2 * $ncl * 2 * $nb}] 0]
    set r2max [expr {$rmax * $rmax}]
    set use {}; set big -1; set bign 0
    foreach mc $mic {
        set n [lindex $mc 1]
        if {$n >= $nmin} {
            lappend use $mc
            if {$n > $bign} { set bign $n; set big [lindex $mc 0] }
        }
    }
    set stride [expr {2 * $nb}]
    set setoff [expr {$ncl * $stride}]
    # many environment atoms: a grid of them, visited cell by cell
    set nenv 0
    foreach ec $ecoord { incr nenv [llength [lindex $ec 0]] }
    set grid 0
    if {$nenv > 3000 && [llength $use]} { set grid [_env_grid $ecoord $Lx $Ly $Lz $rmax] }
    foreach mc $use {
        lassign $mc lab n cx cy cz e1 e2 e3 a1 a2 a3 mem
        lassign $e1 e1x e1y e1z; lassign $e2 e2x e2y e2z; lassign $e3 e3x e3y e3z
        set R0 [expr {pow($a1 * $a2 * $a3, 1.0 / 3.0)}]
        set b1 [expr {$R0 / max($a1, 1e-6)}]; set b2 [expr {$R0 / max($a2, 1e-6)}]; set b3 [expr {$R0 / max($a3, 1e-6)}]
        set both [expr {$lab == $big}]
        # the micelle's own molecules
        foreach i $mem {
            set wa [lindex $WA $i]
            lassign [lindex $img $i] kx ky kz
            set tx [expr {$kx * $Lx - $cx}]; set ty [expr {$ky * $Ly - $cy}]; set tz [expr {$kz * $Lz - $cz}]
            set base [expr {3 * [lindex $SPI $i]}]
            foreach cls [list $base [expr {$base + 1}] [expr {$base + 2}]] poss [list {0} [lindex $CL $i] [lindex $EN $i]] {
                set off [expr {$cls * $stride}]
                foreach q $poss {
                    set j [expr {3 * $q}]
                    set dx [expr {[lindex $wa $j] + $tx}]; set dy [expr {[lindex $wa $j+1] + $ty}]; set dz [expr {[lindex $wa $j+2] + $tz}]
                    set d2 [expr {$dx * $dx + $dy * $dy + $dz * $dz}]
                    if {$d2 >= $r2max} continue
                    set k [expr {$off + int(sqrt($d2) / $dr)}]
                    lset H $k [expr {[lindex $H $k] + 1}]
                    if {$both} { set k [expr {$k + $setoff}]; lset H $k [expr {[lindex $H $k] + 1}] }
                    set rs [expr {sqrt((($dx * $e1x + $dy * $e1y + $dz * $e1z) * $b1) ** 2 + (($dx * $e2x + $dy * $e2y + $dz * $e2z) * $b2) ** 2 +
                                       (($dx * $e3x + $dy * $e3y + $dz * $e3z) * $b3) ** 2)}]
                    if {$rs < $rmax} {
                        set k [expr {$off + $nb + int($rs / $dr)}]
                        lset H $k [expr {[lindex $H $k] + 1}]
                        if {$both} { set k [expr {$k + $setoff}]; lset H $k [expr {[lindex $H $k] + 1}] }
                    }
                }
            }
        }
        # the environment within rmax of the centre (in the box)
        set cx [expr {$cx - $Lx * floor($cx / $Lx)}]; set cy [expr {$cy - $Ly * floor($cy / $Ly)}]; set cz [expr {$cz - $Lz * floor($cz / $Lz)}]
        set base [expr {3 * $nsp * $stride}]
        set geo [list $cx $cy $cz $e1x $e1y $e1z $e2x $e2y $e2z $e3x $e3y $e3z $b1 $b2 $b3]
        if {$grid} {
            _env_count_grid H $geo $base $stride $nb $dr $rmax $both $setoff $Lx $Ly $Lz
        } else {
            _env_count H $ecoord $geo $base $stride $nb $dr $rmax $both $setoff $Lx $Ly $Lz
        }
    }
    return $H
}

# A grid of the environment atoms (cells of about rmax / 4, integer keys
# (g nx + ix) ny ... per group g), and the cell offsets that can hold an
# atom within rmax of a point of the central cell. Returns 0 when the box is
# too small for that (the offsets would reach a cell twice).
proc ::vmdkit::aggregates::_env_grid {ecoord Lx Ly Lz rmax} {
    variable EG; variable EGP
    array unset EG
    set cs [expr {max(4.0, $rmax / 4.0)}]
    set nx [expr {max(1, int($Lx / $cs))}]; set ny [expr {max(1, int($Ly / $cs))}]; set nz [expr {max(1, int($Lz / $cs))}]
    set cx [expr {$Lx / $nx}]; set cy [expr {$Ly / $ny}]; set cz [expr {$Lz / $nz}]
    set kx [expr {int(ceil($rmax / $cx))}]; set ky [expr {int(ceil($rmax / $cy))}]; set kz [expr {int(ceil($rmax / $cz))}]
    if {2 * $kx + 1 > $nx || 2 * $ky + 1 > $ny || 2 * $kz + 1 > $nz} { return 0 }
    set off {}
    set r2 [expr {$rmax * $rmax}]
    for {set a -$kx} {$a <= $kx} {incr a} {
        set ex [expr {max(0, abs($a) - 1) * $cx}]
        for {set b -$ky} {$b <= $ky} {incr b} {
            set ey [expr {max(0, abs($b) - 1) * $cy}]
            for {set c -$kz} {$c <= $kz} {incr c} {
                set ez [expr {max(0, abs($c) - 1) * $cz}]
                if {$ex * $ex + $ey * $ey + $ez * $ez < $r2} { lappend off $a $b $c }
            }
        }
    }
    set g 0
    foreach ec $ecoord {
        lassign $ec EX EY EZ
        set gb [expr {$g * $nx}]
        foreach x $EX y $EY z $EZ {
            # (wrapped only when outside the box: usually not)
            if {$x < 0 || $x >= $Lx} { set x [expr {$x - $Lx * floor($x / $Lx)}] }
            if {$y < 0 || $y >= $Ly} { set y [expr {$y - $Ly * floor($y / $Ly)}] }
            if {$z < 0 || $z >= $Lz} { set z [expr {$z - $Lz * floor($z / $Lz)}] }
            lappend EG([expr {(($gb + min($nx - 1, int($x / $cx))) * $ny + min($ny - 1, int($y / $cy))) * $nz + min($nz - 1, int($z / $cz))}]) $x $y $z
        }
        incr g
    }
    set EGP [list [llength $ecoord] $nx $ny $nz $cx $cy $cz $off]
    return 1
}

# Count the environment atoms around one micelle into H (radial layout):
# geo {cx cy cz e1 e2 e3 b1 b2 b3} (centre in the box, axes, R0 / a_i).
# Every atom (minimum image), or those of the grid cells within reach.
proc ::vmdkit::aggregates::_env_count {Hvar ecoord geo base stride nb dr rmax both setoff Lx Ly Lz} {
    upvar $Hvar H
    lassign $geo cx cy cz e1x e1y e1z e2x e2y e2z e3x e3y e3z b1 b2 b3
    set r2max [expr {$rmax * $rmax}]
    set off $base
    foreach ec $ecoord {
        lassign $ec EX EY EZ
        foreach x $EX y $EY z $EZ {
            set dx [expr {$x - $cx}]; set dx [expr {$dx - $Lx * round($dx / $Lx)}]
            if {$dx >= $rmax || $dx <= -$rmax} continue
            set dy [expr {$y - $cy}]; set dy [expr {$dy - $Ly * round($dy / $Ly)}]
            if {$dy >= $rmax || $dy <= -$rmax} continue
            set dz [expr {$z - $cz}]; set dz [expr {$dz - $Lz * round($dz / $Lz)}]
            set d2 [expr {$dx * $dx + $dy * $dy + $dz * $dz}]
            if {$d2 >= $r2max} continue
            set k [expr {$off + int(sqrt($d2) / $dr)}]
            lset H $k [expr {[lindex $H $k] + 1}]
            if {$both} { set k [expr {$k + $setoff}]; lset H $k [expr {[lindex $H $k] + 1}] }
            set rs [expr {sqrt((($dx * $e1x + $dy * $e1y + $dz * $e1z) * $b1) ** 2 + (($dx * $e2x + $dy * $e2y + $dz * $e2z) * $b2) ** 2 +
                               (($dx * $e3x + $dy * $e3y + $dz * $e3z) * $b3) ** 2)}]
            if {$rs < $rmax} {
                set k [expr {$off + $nb + int($rs / $dr)}]
                lset H $k [expr {[lindex $H $k] + 1}]
                if {$both} { set k [expr {$k + $setoff}]; lset H $k [expr {[lindex $H $k] + 1}] }
            }
        }
        incr off $stride
    }
}
proc ::vmdkit::aggregates::_env_count_grid {Hvar geo base stride nb dr rmax both setoff Lx Ly Lz} {
    upvar $Hvar H
    variable EG; variable EGP
    lassign $geo cx cy cz e1x e1y e1z e2x e2y e2z e3x e3y e3z b1 b2 b3
    lassign $EGP ng nx ny nz csx csy csz offs
    set r2max [expr {$rmax * $rmax}]
    set gx [expr {min($nx - 1, int($cx / $csx))}]; set gy [expr {min($ny - 1, int($cy / $csy))}]; set gz [expr {min($nz - 1, int($cz / $csz))}]
    foreach {a b c} $offs {
        set vx [expr {$gx + $a}]; set vy [expr {$gy + $b}]; set vz [expr {$gz + $c}]
        set ox [expr {$vx % $nx}]; set oy [expr {$vy % $ny}]; set oz [expr {$vz % $nz}]
        # (the cell's image next to the centre)
        set sx [expr {($vx - $ox) / $nx * $Lx - $cx}]; set sy [expr {($vy - $oy) / $ny * $Ly - $cy}]; set sz [expr {($vz - $oz) / $nz * $Lz - $cz}]
        set cell [expr {($ox * $ny + $oy) * $nz + $oz}]
        set cstride [expr {$nx * $ny * $nz}]
        set off $base
        for {set g 0} {$g < $ng} {incr g} {
            set key [expr {$g * $cstride + $cell}]
            if {[info exists EG($key)]} {
                foreach {x y z} $EG($key) {
                    set dx [expr {$x + $sx}]; set dy [expr {$y + $sy}]; set dz [expr {$z + $sz}]
                    set d2 [expr {$dx * $dx + $dy * $dy + $dz * $dz}]
                    if {$d2 >= $r2max} continue
                    set k [expr {$off + int(sqrt($d2) / $dr)}]
                    lset H $k [expr {[lindex $H $k] + 1}]
                    if {$both} { set k [expr {$k + $setoff}]; lset H $k [expr {[lindex $H $k] + 1}] }
                    set rs [expr {sqrt((($dx * $e1x + $dy * $e1y + $dz * $e1z) * $b1) ** 2 + (($dx * $e2x + $dy * $e2y + $dz * $e2z) * $b2) ** 2 +
                                       (($dx * $e3x + $dy * $e3y + $dz * $e3z) * $b3) ** 2)}]
                    if {$rs < $rmax} {
                        set k [expr {$off + $nb + int($rs / $dr)}]
                        lset H $k [expr {[lindex $H $k] + 1}]
                        if {$both} { set k [expr {$k + $setoff}]; lset H $k [expr {[lindex $H $k] + 1}] }
                    }
                }
            }
            incr off $stride
        }
    }
}

# Chain order against the radial direction, over the molecules of the
# micelles (finite, at least nmin): {sum n} per order slot. P2 of each C-H
# (all-atom), of the two rebuilt C-H of a united-atom carbon, or of a bond
# (beads), with the direction from the micelle's centre to the carbon (the
# bond's middle). (MembraneView's Agg::_chainorder.)
proc ::vmdkit::aggregates::_chainorder {mic X Y Z OT T Lx Ly Lz nslot nmin} {
    set sums [lrepeat [expr {2 * $nslot}] 0.0]
    set cb 0.5771; set sb 0.8167
    foreach mc $mic {
        lassign $mc lab n cx cy cz
        if {$n < $nmin} continue
        foreach i [lindex $mc end] {
            lassign [lindex $OT $i] hp terms
            lassign [lindex $T $i] tx ty tz
            set hx [lindex $X $hp]; set hy [lindex $Y $hp]; set hz [lindex $Z $hp]
            foreach term $terms {
                lassign $term slot kind poss
                # the term's atoms at their images, relative to the centre
                set P {}
                foreach q $poss {
                    set dx [expr {[lindex $X $q] - $hx}]; set dy [expr {[lindex $Y $q] - $hy}]; set dz [expr {[lindex $Z $q] - $hz}]
                    lappend P [expr {$hx + $dx - $Lx * round($dx / $Lx) + $tx - $cx}] [expr {$hy + $dy - $Ly * round($dy / $Ly) + $ty - $cy}] \
                        [expr {$hz + $dz - $Lz * round($dz / $Lz) + $tz - $cz}]
                }
                switch -- $kind {
                    ch {
                        lassign $P rx ry rz
                        set rr [expr {$rx * $rx + $ry * $ry + $rz * $rz}]
                        if {$rr < 1e-12} continue
                        set s 0.0; set k 0
                        foreach {x y z} [lrange $P 3 end] {
                            set vx [expr {$x - $rx}]; set vy [expr {$y - $ry}]; set vz [expr {$z - $rz}]
                            set vv [expr {$vx * $vx + $vy * $vy + $vz * $vz}]
                            if {$vv < 1e-12} continue
                            set c2 [expr {($vx * $rx + $vy * $ry + $vz * $rz) ** 2 / ($vv * $rr)}]
                            set s [expr {$s + 1.5 * $c2 - 0.5}]; incr k
                        }
                        if {!$k} continue
                        set v [expr {$s / $k}]
                    }
                    ua {
                        lassign $P ax ay az rx ry rz bx by bz
                        set v1x [expr {$ax - $rx}]; set v1y [expr {$ay - $ry}]; set v1z [expr {$az - $rz}]
                        set v2x [expr {$bx - $rx}]; set v2y [expr {$by - $ry}]; set v2z [expr {$bz - $rz}]
                        set la [expr {sqrt($v1x ** 2 + $v1y ** 2 + $v1z ** 2)}]; set lb [expr {sqrt($v2x ** 2 + $v2y ** 2 + $v2z ** 2)}]
                        set lr [expr {sqrt($rx * $rx + $ry * $ry + $rz * $rz)}]
                        if {$la < 1e-9 || $lb < 1e-9 || $lr < 1e-9} continue
                        set ux [expr {-($v1x / $la + $v2x / $lb)}]; set uy [expr {-($v1y / $la + $v2y / $lb)}]; set uz [expr {-($v1z / $la + $v2z / $lb)}]
                        set lu [expr {sqrt($ux * $ux + $uy * $uy + $uz * $uz)}]
                        set nx [expr {$v1y * $v2z - $v1z * $v2y}]; set ny [expr {$v1z * $v2x - $v1x * $v2z}]; set nz [expr {$v1x * $v2y - $v1y * $v2x}]
                        set ln [expr {sqrt($nx * $nx + $ny * $ny + $nz * $nz)}]
                        if {$lu < 1e-9 || $ln < 1e-9} continue
                        # the cosines of the bisector and the normal with the radial direction
                        set cu [expr {($ux * $rx + $uy * $ry + $uz * $rz) / ($lu * $lr)}]
                        set cn [expr {($nx * $rx + $ny * $ry + $nz * $rz) / ($ln * $lr)}]
                        set h1 [expr {$cb * $cu + $sb * $cn}]; set h2 [expr {$cb * $cu - $sb * $cn}]
                        set v [expr {0.75 * ($h1 * $h1 + $h2 * $h2) - 0.5}]
                    }
                    bond {
                        lassign $P ax ay az bx by bz
                        set vx [expr {$bx - $ax}]; set vy [expr {$by - $ay}]; set vz [expr {$bz - $az}]
                        set rx [expr {0.5 * ($ax + $bx)}]; set ry [expr {0.5 * ($ay + $by)}]; set rz [expr {0.5 * ($az + $bz)}]
                        set vv [expr {$vx * $vx + $vy * $vy + $vz * $vz}]; set rr [expr {$rx * $rx + $ry * $ry + $rz * $rz}]
                        if {$vv < 1e-12 || $rr < 1e-12} continue
                        set v [expr {1.5 * ($vx * $rx + $vy * $ry + $vz * $rz) ** 2 / ($vv * $rr) - 0.5}]
                    }
                    default continue
                }
                set j [expr {2 * $slot}]
                lset sums $j [expr {[lindex $sums $j] + $v}]
                incr j
                lset sums $j [expr {[lindex $sums $j] + 1}]
            }
        }
    }
    return $sums
}

# The aggregate each ion is bound to: the label of the aggregate with a
# polar atom within icut (the nearest), else -1. (MembraneView's
# Agg::_ions.)
proc ::vmdkit::aggregates::_ions {lab WA img PL IX IY IZ Lx Ly Lz icut} {
    set c2 [expr {$icut * $icut}]
    set nx [expr {max(1, int($Lx / $icut))}]; set ny [expr {max(1, int($Ly / $icut))}]; set nz [expr {max(1, int($Lz / $icut))}]
    set cells [expr {$nx >= 3 && $ny >= 3 && $nz >= 3}]
    # polar atoms of the molecules in aggregates, at their images in the box
    array set G {}
    set all {}
    foreach l $lab wa $WA im $img pl $PL {
        if {$l < 0} continue
        lassign $im kx ky kz
        foreach q $pl {
            set j [expr {3 * $q}]
            set x [expr {[lindex $wa $j] + $kx * $Lx}]; set y [expr {[lindex $wa $j+1] + $ky * $Ly}]; set z [expr {[lindex $wa $j+2] + $kz * $Lz}]
            set x [expr {$x - $Lx * floor($x / $Lx)}]; set y [expr {$y - $Ly * floor($y / $Ly)}]; set z [expr {$z - $Lz * floor($z / $Lz)}]
            if {$cells} {
                lappend G([expr {min($nx - 1, int($x / $Lx * $nx))}],[expr {min($ny - 1, int($y / $Ly * $ny))}],[expr {min($nz - 1, int($z / $Lz * $nz))}]) $x $y $z $l
            } else {
                lappend all $x $y $z $l
            }
        }
    }
    set out {}
    foreach x $IX y $IY z $IZ {
        set x [expr {$x - $Lx * floor($x / $Lx)}]; set y [expr {$y - $Ly * floor($y / $Ly)}]; set z [expr {$z - $Lz * floor($z / $Lz)}]
        set best $c2; set bl -1
        if {$cells} {
            set gx [expr {min($nx - 1, int($x / $Lx * $nx))}]; set gy [expr {min($ny - 1, int($y / $Ly * $ny))}]; set gz [expr {min($nz - 1, int($z / $Lz * $nz))}]
            foreach a {-1 0 1} {
                set vx [expr {$gx + $a}]; set ox [expr {$vx % $nx}]; set sx [expr {($vx - $ox) / $nx * $Lx}]
                foreach b {-1 0 1} {
                    set vy [expr {$gy + $b}]; set oy [expr {$vy % $ny}]; set sy [expr {($vy - $oy) / $ny * $Ly}]
                    foreach c {-1 0 1} {
                        set vz [expr {$gz + $c}]; set oz [expr {$vz % $nz}]
                        if {![info exists G($ox,$oy,$oz)]} continue
                        set sz [expr {($vz - $oz) / $nz * $Lz}]
                        foreach {px py pz l} $G($ox,$oy,$oz) {
                            set d2 [expr {($px + $sx - $x) ** 2 + ($py + $sy - $y) ** 2 + ($pz + $sz - $z) ** 2}]
                            if {$d2 < $best} { set best $d2; set bl $l }
                        }
                    }
                }
            }
        } else {
            foreach {px py pz l} $all {
                set dx [expr {$px - $x}]; set dy [expr {$py - $y}]; set dz [expr {$pz - $z}]
                set d2 [expr {($dx - $Lx * round($dx / $Lx)) ** 2 + ($dy - $Ly * round($dy / $Ly)) ** 2 + ($dz - $Lz * round($dz / $Lz)) ** 2}]
                if {$d2 < $best} { set best $d2; set bl $l }
            }
        }
        lappend out $bl
    }
    return $out
}

# Solvent-accessible surface of each micelle (finite, at least nmin, at
# most smax molecules), total and of its hydrophobic atoms (tails and their
# hydrogens), with VMD's measure sasa (probe radius in Å). A micelle split
# by the box is measured on its whole image: its atoms are moved there for
# the measure and put back exactly (vmdkit vmd with_coords). A list, per
# aggregate label, of {sasa hydrophobic} or {}. (MembraneView's Agg::_sasa.)
proc ::vmdkit::aggregates::_sasa {m f mic lip HV T X Y Z Lx Ly Lz naggs nmin probe smax} {
    set out [lrepeat $naggs {}]
    foreach mc $mic {
        lassign $mc lab n
        # (not of a large aggregate, a nanoparticle: it takes minutes)
        if {$n < $nmin || $n > $smax} continue
        # (each micelle's selections freed at once: a long run measures
        # thousands)
        ::vmdkit::vmd::scope { set v [_sasa_one $m $f [lindex $mc end] $lip $HV $T $X $Y $Z $Lx $Ly $Lz $probe] }
        lset out $lab $v
    }
    return $out
}
proc ::vmdkit::aggregates::_sasa_one {m f mem lip HV T X Y Z Lx Ly Lz probe} {
    set atoms {}; set tails {}
    foreach i $mem {
        set L [lindex $lip $i]
        foreach a [dict get $L atoms] { set A2M($a) $i }
        lappend atoms {*}[dict get $L atoms]
        lappend tails {*}[dict get $L tail]
    }
    set atext [_index_text $atoms]
    set rtext [_index_text $tails]
    set sel [::vmdkit::vmd::sel $m $atext -frame $f]
    if {[catch {::vmdkit::vmd::sel $m "($atext) and ($rtext or (hydrogen and withinbonds 1 of ($rtext)))" -frame $f} rsel]} {
        set rsel [::vmdkit::vmd::sel $m $rtext -frame $f]
    }
    set old [$sel get {x y z}]
    # every atom at its whole image: head + minimum image + shift
    set new {}
    foreach a [$sel get index] p $old {
        set i $A2M($a)
        set h [lindex $HV $i 0]
        set hx [lindex $X $h]; set hy [lindex $Y $h]; set hz [lindex $Z $h]
        lassign $p x y z
        lassign [lindex $T $i] tx ty tz
        set dx [expr {$x - $hx}]; set dy [expr {$y - $hy}]; set dz [expr {$z - $hz}]
        lappend new [list [expr {$hx + $dx - $Lx * round($dx / $Lx) + $tx}] [expr {$hy + $dy - $Ly * round($dy / $Ly) + $ty}] \
            [expr {$hz + $dz - $Lz * round($dz / $Lz) + $tz}]]
    }
    ::vmdkit::vmd::with_coords $sel {
        $sel set {x y z} $new
        set tot [measure sasa $probe $sel]
        set hyd [measure sasa $probe $sel -restrict $rsel]
    }
    list $tot $hyd
}

#---------------------------------------------------------------------------
# Results: the records read (MembraneView's aggresults.tcl). An aggregate
# is a cluster of two or more molecules; a micelle a finite aggregate of
# -nmin molecules or more; free molecules the others. Periodic aggregates
# (through the box) are counted apart and have no shape. Positions in the
# records' frames are "samples"; VMD's frames are given where said.
#---------------------------------------------------------------------------

proc ::vmdkit::aggregates::_check_rec {call rec} {
    foreach k {frames labels aggs amol boxes options nmol} {
        if {[catch {dict exists $rec $k} ok] || !$ok} { _fail VALUE $call "the records are what vmdkit aggregates analyse gives" }
    }
}
proc ::vmdkit::aggregates::_nminof {rec} { dict get $rec options -nmin }
proc ::vmdkit::aggregates::_K {rec} { llength [dict get $rec frames] }
proc ::vmdkit::aggregates::_labels {rec k} {
    binary scan [lindex [dict get $rec labels] $k] i* l
    return $l
}
# The aggregates of sample k: their records (fields; NA 1e30).
proc ::vmdkit::aggregates::_aggs {rec k} {
    variable AGGW
    binary scan [lindex [dict get $rec aggs] $k] d* v
    set out {}
    for {set i 0} {$i < [llength $v]} {incr i $AGGW} { lappend out [lrange $v $i [expr {$i + $AGGW - 1}]] }
    return $out
}
proc ::vmdkit::aggregates::_amol {rec k} {
    binary scan [lindex [dict get $rec amol] $k] d* v
    return $v
}
proc ::vmdkit::aggregates::_is_micelle {a nmin} { expr {[lindex $a 0] >= $nmin && [lindex $a 1] == 0} }

# Small numerics (MembraneView's Results: mean, sd, block_se, linfit).
proc ::vmdkit::aggregates::_mean {l} {
    set n [llength $l]
    if {!$n} { return "" }
    set s 0.0
    foreach v $l { set s [expr {$s + $v}] }
    expr {$s / $n}
}
proc ::vmdkit::aggregates::_sd {l} {
    set n [llength $l]
    if {$n < 2} { return 0.0 }
    set m [_mean $l]
    set s 0.0
    foreach v $l { set s [expr {$s + ($v - $m) * ($v - $m)}] }
    expr {sqrt($s / ($n - 1))}
}
# The standard error from nb block means (a correlated series).
proc ::vmdkit::aggregates::_block_se {l {nb 5}} {
    set n [llength $l]
    if {$n < 2 * $nb} {
        if {$n > 1} { return [expr {[_sd $l] / sqrt($n)}] }
        return 0.0
    }
    set means {}
    for {set b 0} {$b < $nb} {incr b} {
        set a [expr {$b * $n / $nb}]; set e [expr {($b + 1) * $n / $nb - 1}]
        lappend means [_mean [lrange $l $a $e]]
    }
    expr {[_sd $means] / sqrt($nb)}
}
proc ::vmdkit::aggregates::_known {l} {
    set out {}
    foreach v $l { if {$v ne ""} { lappend out $v } }
    return $out
}
# Mean, standard deviation and block standard error of the values that are
# not "".
proc ::vmdkit::aggregates::_stats {vals} {
    set v [_known $vals]
    if {![llength $v]} { return [dict create mean "" sd "" se "" n 0] }
    dict create mean [_mean $v] sd [_sd $v] se [_block_se $v] n [llength $v]
}
# Least squares y = a + b x: {b a r2}.
proc ::vmdkit::aggregates::_linfit {xs ys} {
    set n [llength $xs]
    if {$n < 2} { return {0 0 0} }
    set sx 0.0; set sy 0.0; set sxx 0.0; set sxy 0.0; set syy 0.0
    foreach x $xs y $ys {
        set sx [expr {$sx + $x}]; set sy [expr {$sy + $y}]
        set sxx [expr {$sxx + $x * $x}]; set sxy [expr {$sxy + $x * $y}]; set syy [expr {$syy + $y * $y}]
    }
    set d [expr {$n * $sxx - $sx * $sx}]
    # (all x equal, relative to their scale)
    if {abs($d) <= 1e-12 * $n * $sxx || $sxx == 0} { return {0 0 0} }
    set b [expr {($n * $sxy - $sx * $sy) / $d}]
    set a [expr {($sy - $b * $sx) / $n}]
    set vy [expr {$n * $syy - $sy * $sy}]
    set r2 1.0
    if {$vy > 0} { set r2 [expr {pow($n * $sxy - $sx * $sy, 2) / ($d * $vy)}] }
    list $b $a $r2
}
# Time between samples (ns, or frames without a time step).
proc ::vmdkit::aggregates::_sample_dt {rec} {
    set fr [dict get $rec frames]
    set step 1
    if {[llength $fr] > 1} { set step [expr {[lindex $fr 1] - [lindex $fr 0]}] }
    set dt [dict get $rec dt]
    if {$dt > 0} { return [expr {$step * $dt / 1000.0}] }
    expr {double($step)}
}
# Lags (samples) of the correlation functions: MembraneView's (every lag up
# to 10, then log-spaced, up to the share maxlag of the samples).
proc ::vmdkit::aggregates::_lags {K {maxlag 0.5}} {
    if {$K < 2} { return {1} }
    ::vmdkit::diffusion::lags $K -maxlag $maxlag
}
# A group: all, free, or track:ID of a followed micelle.
proc ::vmdkit::aggregates::_group {call rec g tr} {
    if {$g in {all free}} { return $g }
    if {[regexp {^track:([0-9]+)$} $g -> id] && [dict exists [dict get $tr tracks] $id]} { return $g }
    _fail VALUE $call "there is no group \"$g\" (groups: all, free, track:ID with ID one of the followed micelles)"
}

# The records with another smallest micelle.
proc ::vmdkit::aggregates::with_nmin {rec nmin} {
    set call "vmdkit aggregates with_nmin"
    _check_rec $call $rec
    dict set rec options -nmin [_nmin $call $nmin]
    return $rec
}

# The records of the analysed VMD frames first..last (last −1: to the
# end), as if those had been analysed alone: micelles followed from first.
proc ::vmdkit::aggregates::window {rec first last} {
    set call "vmdkit aggregates window"
    _check_rec $call $rec
    foreach v [list $first $last] {
        if {![string is integer -strict $v]} { _fail USAGE $call "first and last are frames, not \"$v\"" }
    }
    set keep {}
    set k 0
    foreach f [dict get $rec frames] {
        if {$f >= $first && ($last < 0 || $f <= $last)} { lappend keep $k }
        incr k
    }
    if {![llength $keep]} { _fail VALUE $call "no analysed frame from $first to $last" }
    set a [lindex $keep 0]; set b [lindex $keep end]
    foreach key {frames boxes labels aggs amol arad aord aion asasa each} {
        if {[dict exists $rec $key]} { dict set rec $key [lrange [dict get $rec $key] $a $b] }
    }
    return $rec
}

# A dict of the shape of an aggregate's record (raw, NA 1e30): n periodic,
# and for a finite one vmdkit clusters shape's (rg l1 l2 l3 b c k2 a1 a2
# a3 ratio class), rh re, centre (in the box), axes {e1 e2 e3}.
proc ::vmdkit::aggregates::_shape {a} {
    lassign $a n per cx cy cz l1 l2 l3
    lassign [lrange $a 17 18] rh re
    set n [expr {int($n)}]; set per [expr {int($per)}]
    if {$per || $l1 > 1e29} { return [dict create n $n periodic $per] }
    set d [dict merge [dict create n $n periodic 0] [::vmdkit::clusters::shape $l1 $l2 $l3]]
    dict set d rh [lindex [_nas [list $rh]] 0]
    dict set d re [lindex [_nas [list $re]] 0]
    dict set d centre [list $cx $cy $cz]
    dict set d axes [list [lrange $a 8 10] [lrange $a 11 13] [lrange $a 14 16]]
    return $d
}

# A frame's position in the records (an analysed VMD frame).
proc ::vmdkit::aggregates::_sample {call rec f} {
    set k [lsearch -exact [dict get $rec frames] $f]
    if {$k < 0} { _fail VALUE $call "frame $f was not analysed" }
    return $k
}

# Per molecule, its aggregate's label at analysed VMD frame f (−1: free;
# the aggregates of two or more, the largest first).
proc ::vmdkit::aggregates::labels {rec f} {
    set call "vmdkit aggregates labels"
    _check_rec $call $rec
    _labels $rec [_sample $call $rec $f]
}

# The aggregates' records at analysed VMD frame f, by label: the values
# of fields (n per cx cy cz l1 l2 l3 e1x … e3z rh re: size, periodic
# directions, the centre in the box, the gyration tensor's eigenvalues
# and axes, the mean head and chain-end distances), "" where none (a
# periodic aggregate's).
proc ::vmdkit::aggregates::records {rec f} {
    set call "vmdkit aggregates records"
    _check_rec $call $rec
    lmap a [_aggs $rec [_sample $call $rec $f]] { _nas $a }
}

# Per molecule at analysed VMD frame f: {rh re cos ux uy uz}, its head's
# and chain ends' distances from its aggregate's centre, the cosine of its
# tail to head vector with the radial direction, its head's direction
# ("" where none: a free molecule).
proc ::vmdkit::aggregates::values {rec f} {
    set call "vmdkit aggregates values"
    _check_rec $call $rec
    variable MOLW
    set v [_nas [_amol $rec [_sample $call $rec $f]]]
    set out {}
    for {set i 0} {$i < [llength $v]} {incr i $MOLW} { lappend out [lrange $v $i [expr {$i + $MOLW - 1}]] }
    return $out
}

# The aggregates of an analysed VMD frame f: one dict each (the largest
# first), as _shape.
proc ::vmdkit::aggregates::clusters_at {rec f} {
    set call "vmdkit aggregates clusters_at"
    _check_rec $call $rec
    lmap a [_aggs $rec [_sample $call $rec $f]] { _shape $a }
}

# The sizes, per sample and over them, a dict:
#   nmic largest free nper nw (per sample): the micelles, the largest, the
#     free molecules, the periodic aggregates, the micelles' weight-average
#     aggregation number ("" without micelles)
#   conc (per sample) the free molecules' concentration (mM)
#   hist {N count …}: aggregates of each size (monomers as size 1, periodic
#     aggregates left out), over all samples
#   Nn Nw the micelles' number- and weight-average aggregation numbers
#   free_mM free_se the mean concentration of free molecules (a CMC
#     estimate when micelles and monomers are at equilibrium), its block
#     error
#   mic_mean the mean number of micelles
proc ::vmdkit::aggregates::sizes {rec} {
    set call "vmdkit aggregates sizes"
    _check_rec $call $rec
    _sizes $rec
}
proc ::vmdkit::aggregates::_sizes {rec} {
    set NAv 6.02214076e23
    set nmin [_nminof $rec]
    set nmic {}; set largest {}; set free {}; set nper {}; set nw {}; set conc {}
    array set H {}
    set s1 0.0; set s2 0.0
    set k 0
    foreach b [dict get $rec boxes] {
        set mono 0
        foreach l [_labels $rec $k] { if {$l < 0} { incr mono } }
        if {[info exists H(1)]} { incr H(1) $mono } else { set H(1) $mono }
        set nm 0; set big 0; set fr $mono; set np 0; set a1 0.0; set a2 0.0
        foreach a [_aggs $rec $k] {
            set n [expr {int([lindex $a 0])}]
            if {[lindex $a 1]} { incr np; continue }
            incr H($n)
            if {$n >= $nmin} {
                incr nm
                if {$n > $big} { set big $n }
                set a1 [expr {$a1 + $n}]; set a2 [expr {$a2 + $n * $n}]
                set s1 [expr {$s1 + $n}]; set s2 [expr {$s2 + $n * $n}]
            } else {
                incr fr $n
            }
        }
        lappend nmic $nm; lappend largest $big; lappend free $fr; lappend nper $np
        if {$a1 > 0} { lappend nw [expr {$a2 / $a1}] } else { lappend nw "" }
        # molecules per litre: V in Å^3 = 1e-27 L
        lassign $b Lx Ly Lz
        lappend conc [expr {$fr / ($NAv * $Lx * $Ly * $Lz * 1e-27) * 1000.0}]
        incr k
    }
    set hist {}
    foreach n [lsort -integer [array names H]] { lappend hist $n $H($n) }
    set st [_stats $conc]
    set cnt 0
    foreach c $nmic { incr cnt $c }
    set Nn ""; set Nw ""
    if {$cnt} { set Nn [expr {$s1 / $cnt}] }
    if {$s1 > 0} { set Nw [expr {$s2 / $s1}] }
    dict create nmic $nmic largest $largest free $free nper $nper nw $nw conc $conc hist $hist \
        Nn $Nn Nw $Nw free_mM [dict get $st mean] free_se [dict get $st se] mic_mean [_mean $nmic]
}

# The micelles followed through the samples (vmdkit clusters track, every
# aggregate of -nmin molecules or more, periodic ones too): a dict tid
# tracks events ins exp (positions of samples).
proc ::vmdkit::aggregates::tracking {rec} {
    set call "vmdkit aggregates tracking"
    _check_rec $call $rec
    _tracking $rec
}
proc ::vmdkit::aggregates::_tracking {rec} {
    set frames {}
    for {set k 0} {$k < [_K $rec]} {incr k} {
        lappend frames [list [_labels $rec $k] [lmap a [_aggs $rec $k] { expr {int([lindex $a 0])} }]]
    }
    ::vmdkit::clusters::track $frames -nmin [_nminof $rec]
}

# The events, with VMD's frames: {frame kind before after} each.
proc ::vmdkit::aggregates::events {rec} {
    set call "vmdkit aggregates events"
    _check_rec $call $rec
    set fr [dict get $rec frames]
    lmap e [dict get [_tracking $rec] events] {
        lassign $e k kind a b
        list [lindex $fr $k] $kind $a $b
    }
}

# The followed micelles: {id first last frames} each (VMD's frames).
proc ::vmdkit::aggregates::tracks {rec} {
    set call "vmdkit aggregates tracks"
    _check_rec $call $rec
    set fr [dict get $rec frames]
    set out {}
    dict for {id v} [dict get [_tracking $rec] tracks] {
        set sm [lindex $v 0]
        lappend out [list $id [lindex $fr [lindex $sm 0]] [lindex $fr [lindex $sm end]] [llength $sm]]
    }
    return $out
}

# Per sample, the id of each molecule's micelle (−1 when free).
proc ::vmdkit::aggregates::membership {rec} {
    set call "vmdkit aggregates membership"
    _check_rec $call $rec
    _membership $rec [_tracking $rec]
}
proc ::vmdkit::aggregates::_membership {rec tr} {
    set out {}
    set k 0
    foreach ids [dict get $tr tid] {
        lappend out [lmap l [_labels $rec $k] {
            set v -1
            if {$l >= 0} { set v [lindex $ids $l] }
            set v
        }]
        incr k
    }
    return $out
}

# The groups (rows of a table): all, the micelles followed through at least
# -minframes samples (the longest-lived first, at most -most), free.
proc ::vmdkit::aggregates::groups {rec args} {
    set call "vmdkit aggregates groups"
    set o [::vmdkit::opts AGGREGATES $call {-most 30 -minframes 2} $args]
    _check_rec $call $rec
    foreach k {-most -minframes} {
        if {![string is integer -strict [dict get $o $k]] || [dict get $o $k] < 1} { _fail USAGE $call "$k is a whole number, 1 or more" }
    }
    _groups $rec [_tracking $rec] [dict get $o -most] [dict get $o -minframes]
}
proc ::vmdkit::aggregates::_groups {rec tr most minframes} {
    set out {all}
    set rows {}
    dict for {id v} [dict get $tr tracks] {
        set n [llength [lindex $v 0]]
        if {$n >= $minframes} { lappend rows [list $id $n] }
    }
    set rows [lsort -integer -index 0 $rows]
    set rows [lsort -integer -decreasing -index 1 $rows]
    foreach r [lrange $rows 0 [expr {$most - 1}]] { lappend out track:[lindex $r 0] }
    lappend out free
}

# 1 when group g (track:ID) is an aggregate through the periodic box.
proc ::vmdkit::aggregates::is_periodic {rec g} {
    set call "vmdkit aggregates is_periodic"
    _check_rec $call $rec
    _is_periodic $rec [_tracking $rec] $g
}
proc ::vmdkit::aggregates::_is_periodic {rec tr g} {
    if {![regexp {^track:([0-9]+)$} $g -> id]} { return 0 }
    set T [dict get $tr tracks]
    if {![dict exists $T $id]} { return 0 }
    lassign [dict get $T $id] sm lb
    expr {[lindex [lindex [_aggs $rec [lindex $sm 0]] [lindex $lb 0]] 1] != 0}
}
# A group's name for people: All micelles, Free molecules, Micelle ID,
# Periodic aggregate ID.
proc ::vmdkit::aggregates::group_label {rec g} {
    set call "vmdkit aggregates group_label"
    _check_rec $call $rec
    switch -glob -- $g {
        all { return "All micelles" }
        free { return "Free molecules" }
        track:* {
            if {[_is_periodic $rec [_tracking $rec] $g]} { return "Periodic aggregate [string range $g 6 end]" }
            return "Micelle [string range $g 6 end]"
        }
    }
    return $g
}

# The micelles of group g: {sample label} pairs.
proc ::vmdkit::aggregates::_instances {rec tr g} {
    set nmin [_nminof $rec]
    set out {}
    if {$g eq "all"} {
        for {set k 0} {$k < [_K $rec]} {incr k} {
            set l 0
            foreach a [_aggs $rec $k] { if {[_is_micelle $a $nmin]} { lappend out [list $k $l] }; incr l }
        }
    } elseif {[regexp {^track:([0-9]+)$} $g -> id]} {
        lassign [dict get $tr tracks $id] sm lb
        foreach k $sm l $lb { lappend out [list $k $l] }
    }
    return $out
}
proc ::vmdkit::aggregates::instances {rec {g all}} {
    set call "vmdkit aggregates instances"
    _check_rec $call $rec
    set tr [_tracking $rec]
    _instances $rec $tr [_group $call $rec $g $tr]
}

# The shape of group g's micelles: a dict of lists, one value per finite
# instance, of rg k2 b c a1 a2 a3 ratio n rh re ("" where none), and their
# samples.
proc ::vmdkit::aggregates::shapes {rec {g all}} {
    set call "vmdkit aggregates shapes"
    _check_rec $call $rec
    set tr [_tracking $rec]
    _shapes $rec $tr [_group $call $rec $g $tr]
}
proc ::vmdkit::aggregates::_shapes {rec tr g} {
    set keys {rg k2 b c a1 a2 a3 ratio n rh re}
    foreach q $keys { set V($q) {} }
    set sm {}
    set ck -1
    foreach inst [_instances $rec $tr $g] {
        lassign $inst k l
        if {$k != $ck} { set ag [_aggs $rec $k]; set ck $k }
        set s [_shape [lindex $ag $l]]
        if {[dict get $s periodic]} continue
        foreach q $keys { lappend V($q) [dict get $s $q] }
        lappend sm $k
    }
    set out [dict create samples $sm]
    foreach q $keys { dict set out $q $V($q) }
    return $out
}

# A per-sample series of group g: count (micelles), largest, free, nw,
# conc, nper (of all), or the mean over the group's micelles of each
# sample of n rg k2 b c ratio a1 a2 a3 rh re ("" where none).
proc ::vmdkit::aggregates::series {rec key {g all}} {
    set call "vmdkit aggregates series"
    _check_rec $call $rec
    set szk {count nmic largest largest free free nw nw conc conc nper nper}
    if {[dict exists $szk $key]} { return [dict get [_sizes $rec] [dict get $szk $key]] }
    if {$key ni {n rg k2 b c ratio a1 a2 a3 rh re}} {
        _fail VALUE $call "there is no series \"$key\"; one of count largest free nw conc nper n rg k2 b c ratio a1 a2 a3 rh re"
    }
    set tr [_tracking $rec]
    set sh [_shapes $rec $tr [_group $call $rec $g $tr]]
    _series_of $rec $sh $key
}
proc ::vmdkit::aggregates::_series_of {rec sh key} {
    set K [_K $rec]
    set S [lrepeat $K 0.0]; set C [lrepeat $K 0]
    foreach k [dict get $sh samples] v [dict get $sh $key] {
        if {$v eq ""} continue
        lset S $k [expr {[lindex $S $k] + $v}]; lset C $k [expr {[lindex $C $k] + 1}]
    }
    lmap s $S c $C {
        set v ""
        if {$c} { set v [expr {$s / $c}] }
        set v
    }
}

# Rg against N over the micelle instances, and the fit Rg = A N^(1/3):
# {Ns Rgs A}.
proc ::vmdkit::aggregates::rgn {rec} {
    set call "vmdkit aggregates rgn"
    _check_rec $call $rec
    set sh [_shapes $rec [_tracking $rec] all]
    set Ns [dict get $sh n]; set Rs [dict get $sh rg]
    set sxy 0.0; set sxx 0.0
    foreach n $Ns r $Rs {
        set x [expr {pow($n, 1.0 / 3.0)}]
        set sxy [expr {$sxy + $x * $r}]; set sxx [expr {$sxx + $x * $x}]
    }
    set A ""
    if {$sxx > 0} { set A [expr {$sxy / $sxx}] }
    list $Ns $Rs $A
}

# One row of a table of groups: a dict n (mean aggregation number), count
# (micelles a sample, or samples seen), rg rg_se k2 ratio b c rh re, hyd
# (the hydrophobic share of the surface), D (the micelles' diffusion), beta
# (bound counterions), frames {first last} for a track; for free: n conc
# conc_se.
proc ::vmdkit::aggregates::summary {rec {g all}} {
    set call "vmdkit aggregates summary"
    _check_rec $call $rec
    set tr [_tracking $rec]
    set g [_group $call $rec $g $tr]
    set d [dict create]
    if {$g eq "free"} {
        set sz [_sizes $rec]
        dict set d n [_mean [dict get $sz free]]
        dict set d conc [dict get $sz free_mM]
        dict set d conc_se [dict get $sz free_se]
        return $d
    }
    set sh [_shapes $rec $tr $g]
    set inst [_instances $rec $tr $g]
    foreach q {rg k2 ratio b c rh re} { dict set d $q [_mean [_known [dict get $sh $q]]] }
    set ns {}
    foreach i $inst {
        lassign $i k l
        lappend ns [expr {int([lindex [lindex [_aggs $rec $k] $l] 0])}]
    }
    dict set d n [_mean $ns]
    if {![catch {sasa $rec $g} sa]} { dict set d hyd [_mean [dict get $sa frac]] }
    if {![catch {msd $rec $g} md]} { dict set d D [dict get $md D] }
    if {![catch {ions $rec $g} io]} { dict set d beta [_mean [_known [dict get $io beta]]] }
    if {$g eq "all"} {
        dict set d count [dict get [_sizes $rec] mic_mean]
        dict set d rg_se [dict get [_stats [_series_of $rec $sh rg]] se]
    } else {
        dict set d count [llength $inst]
        set fr [dict get $rec frames]
        dict set d frames [list [lindex $fr [lindex $inst 0 0]] [lindex $fr [lindex $inst end 0]]]
    }
    return $d
}

#---------------------------------------------------------------------------
# Radial profiles
#---------------------------------------------------------------------------

# The classes of the radial profiles: every recorded class, and for mixed
# micelles first the totals Heads, Tails, Chain ends ({} without profiles).
proc ::vmdkit::aggregates::radial_classes {rec} {
    _check_rec "vmdkit aggregates radial_classes" $rec
    if {![dict exists $rec arad] || ![llength [dict get $rec rad]]} { return {} }
    set rad [dict get $rec rad]
    set cl [dict get $rad classes]
    if {[dict get $rad nsp] > 1} { set cl [concat {Heads Tails {Chain ends}} $cl] }
    return $cl
}

# Number density (nm⁻³) of class cls around the micelles (-set all) or the
# largest one (largest), against the distance from the centre (-kind
# spherical) or the ellipsoid-scaled distance (scaled): {r rho
# counts_per_micelle}. A total class (Heads …) sums the species'.
proc ::vmdkit::aggregates::radial {rec cls args} {
    set call "vmdkit aggregates radial"
    set o [::vmdkit::opts AGGREGATES $call {-set all -kind spherical} $args]
    _check_rec $call $rec
    set set [dict get $o -set]; set kind [dict get $o -kind]
    if {$set ni {all largest}} { _fail USAGE $call "-set is all or largest, not \"$set\"" }
    if {$kind ni {spherical scaled}} { _fail USAGE $call "-kind is spherical or scaled, not \"$kind\"" }
    set cl [radial_classes $rec]
    if {![llength $cl]} { _fail VALUE $call "radial profiles were not analysed" }
    if {$cls ni $cl} { _fail VALUE $call "there is no radial class \"$cls\"; one of [join $cl {, }]" }
    _radial_of $rec $cls $set $kind
}
proc ::vmdkit::aggregates::_radial_of {rec cls set kind} {
    set rad [dict get $rec rad]
    set nmin [_nminof $rec]
    set classes [dict get $rad classes]
    set nb [dict get $rad nb]; set dr [dict get $rad dr]
    set ncl [llength $classes]
    set idx [lsearch -all -exact $classes $cls]
    if {![llength $idx]} { set idx [lsearch -all -glob $classes "$cls *"] }
    set so 0
    if {$set eq "largest"} { set so [expr {$ncl * 2 * $nb}] }
    set ko 0
    if {$kind eq "scaled"} { set ko $nb }
    set sum [lrepeat $nb 0.0]
    set norm 0
    set k 0
    foreach b [dict get $rec arad] {
        if {$b ne ""} {
            # micelles counted in this sample
            set nm 0
            foreach a [_aggs $rec $k] { if {[_is_micelle $a $nmin]} { incr nm } }
            if {$set eq "largest"} { incr norm [expr {$nm > 0}] } else { incr norm $nm }
            foreach c $idx {
                binary scan $b @[expr {4 * ($so + $c * 2 * $nb + $ko)}]i$nb v
                set sum [lmap a $sum x $v {expr {$a + $x}}]
            }
        }
        incr k
    }
    set r {}; set rho {}; set per {}
    for {set j 0} {$j < $nb} {incr j} {
        set r0 [expr {$j * $dr}]; set r1 [expr {$r0 + $dr}]
        set vol [expr {4.0 / 3.0 * 3.141592653589793 * ($r1 ** 3 - $r0 ** 3)}]
        set c [lindex $sum $j]
        lappend r [expr {$r0 + 0.5 * $dr}]
        if {$norm} {
            lappend rho [expr {1000.0 * $c / ($norm * $vol)}]
            lappend per [expr {double($c) / $norm}]
        } else {
            lappend rho 0.0; lappend per 0.0
        }
    }
    list $r $rho $per
}

# The micelles' radii from the profiles: rhead (the peak of the heads'
# density), rcore (the uniform sphere of the tails' radius of gyration,
# √(5/3 ⟨r²⟩) of their atoms), and per molecule the waters inside the
# head radius and inside the core (water_head water_core; "" without
# water).
proc ::vmdkit::aggregates::radii {rec args} {
    set call "vmdkit aggregates radii"
    set o [::vmdkit::opts AGGREGATES $call {-set all} $args]
    _check_rec $call $rec
    set set [dict get $o -set]
    if {$set ni {all largest}} { _fail USAGE $call "-set is all or largest, not \"$set\"" }
    set out [dict create rhead "" rcore "" water_head "" water_core ""]
    set cl [radial_classes $rec]
    if {"Heads" in $cl} {
        lassign [_radial_of $rec Heads $set spherical] r rho
        set mx [::tcl::mathfunc::max {*}$rho]
        if {$mx > 0} {
            foreach x $r y $rho { if {$y == $mx} { dict set out rhead $x; break } }
        }
    }
    if {"Tails" in $cl} {
        lassign [_radial_of $rec Tails $set spherical] r rho per
        set s2 0.0; set n 0.0
        foreach x $r c $per { set s2 [expr {$s2 + $c * $x * $x}]; set n [expr {$n + $c}] }
        if {$n > 0} { dict set out rcore [expr {sqrt(5.0 / 3.0 * $s2 / $n)}] }
    }
    if {"Water" in $cl && [dict get $out rhead] ne ""} {
        lassign [_radial_of $rec Water $set spherical] r rho per
        # molecules per micelle: the mean aggregation number of the micelles
        set N [dict get [_sizes $rec] Nn]
        foreach {key R} [list water_head [dict get $out rhead] water_core [dict get $out rcore]] {
            if {$R eq "" || $N eq "" || $N <= 0} continue
            set w 0.0
            foreach x $r c $per { if {$x < $R} { set w [expr {$w + $c}] } }
            dict set out $key [expr {$w / $N}]
        }
    }
    return $out
}

#---------------------------------------------------------------------------
# Order and orientation
#---------------------------------------------------------------------------

# Chain order of species sp against the radial direction: {label kind
# {{position name S se n} …}} per chain.
proc ::vmdkit::aggregates::order {rec sp} {
    set call "vmdkit aggregates order"
    _check_rec $call $rec
    if {![dict exists $rec aord]} { _fail VALUE $call "chain order was not analysed" }
    if {$sp ni [dict get $rec species]} { _fail VALUE $call "there is no species \"$sp\" (species: [join [dict get $rec species] {, }])" }
    set slots [dict get $rec slots]
    set chains {}
    set k 0
    foreach s $slots {
        if {[lindex $s 0] eq $sp} {
            lassign $s - label pos name kind
            set sums {}; set tot 0.0; set cnt 0
            foreach b [dict get $rec aord] {
                binary scan $b @[expr {16 * $k}]d2 v
                lassign $v su nu
                if {$nu > 0} { lappend sums [expr {$su / $nu}]; set tot [expr {$tot + $su}]; set cnt [expr {$cnt + $nu}] }
            }
            if {$cnt} { dict lappend chains $label [list $pos $name [expr {$tot / $cnt}] [_block_se $sums] [expr {int($cnt)}]] }
        }
        incr k
    }
    set out {}
    dict for {lab pts} $chains {
        set kind [lindex [lindex $slots [lsearch -exact -index 1 $slots $lab]] 4]
        lappend out [list $lab $kind [lsort -integer -index 0 $pts]]
    }
    return $out
}

# Per molecule and sample, of the molecules in group g's micelles: a dict
# of lists cos (tail to head against the radial direction), re (the chain
# ends' distance, Å), depth (re over the head radius of its micelle).
proc ::vmdkit::aggregates::molvalues {rec {g all}} {
    set call "vmdkit aggregates molvalues"
    _check_rec $call $rec
    set tr [_tracking $rec]
    _molvalues $rec $tr [_group $call $rec $g $tr]
}
proc ::vmdkit::aggregates::_molvalues {rec tr g} {
    variable MOLW
    set nmin [_nminof $rec]
    set cs {}; set re {}; set dp {}
    set want ""
    if {$g ne "all"} { set want [string range $g 6 end] }
    set k 0
    foreach ids [dict get $tr tid] {
        set ag [_aggs $rec $k]
        set am [_amol $rec $k]
        set i 0
        foreach l [_labels $rec $k] {
            if {$l >= 0 && [_is_micelle [lindex $ag $l] $nmin] && ($want eq "" || [lindex $ids $l] == $want)} {
                set j [expr {$MOLW * $i}]
                set c [lindex $am $j+2]; set e [lindex $am $j+1]
                if {$c < 1e29} { lappend cs $c }
                if {$e < 1e29} {
                    lappend re $e
                    set rh [lindex [lindex $ag $l] 17]
                    if {$rh > 0 && $rh < 1e29} { lappend dp [expr {$e / $rh}] }
                }
            }
            incr i
        }
        incr k
    }
    dict create cos $cs re $re depth $dp
}

# Histograms of group g's molecules: {cos depth}, each {centres percent}:
# cos over −1..1 in 40 bins, depth over 0..1.4 in 35.
proc ::vmdkit::aggregates::orientation {rec {g all}} {
    set call "vmdkit aggregates orientation"
    _check_rec $call $rec
    set tr [_tracking $rec]
    set mv [_molvalues $rec $tr [_group $call $rec $g $tr]]
    list [_histogram [dict get $mv cos] -1.0 1.0 40] [_histogram [dict get $mv depth] 0.0 1.4 35]
}
# Histogram of values over [lo, hi] in nb bins: {centres percent}.
proc ::vmdkit::aggregates::_histogram {vals lo hi nb} {
    set h [lrepeat $nb 0]
    set bw [expr {($hi - $lo) / double($nb)}]
    foreach v $vals {
        set b [expr {int(($v - $lo) / $bw)}]
        if {$b < 0 || $b > $nb} continue
        if {$b == $nb} { set b [expr {$nb - 1}] }
        lset h $b [expr {[lindex $h $b] + 1}]
    }
    set n [llength $vals]
    set c {}
    for {set b 0} {$b < $nb} {incr b} { lappend c [expr {$lo + ($b + 0.5) * $bw}] }
    list $c [lmap x $h {
        set v 0.0
        if {$n} { set v [expr {100.0 * $x / $n}] }
        set v
    }]
}

#---------------------------------------------------------------------------
# Counterions and the surface
#---------------------------------------------------------------------------

# Bound counterions of group g's micelles: a dict beta (per sample the
# bound share of the micelles' charge, "" without micelles), bound (per
# sample), survival {lags S} (of the bound ions' stays), tau (its
# integral, ns or samples), counter (+1 cations, −1 anions).
proc ::vmdkit::aggregates::ions {rec {g all}} {
    set call "vmdkit aggregates ions"
    _check_rec $call $rec
    set I {}
    if {[dict exists $rec ions]} { set I [dict get $rec ions] }
    if {![dict exists $rec aion] || ![llength $I] || ![dict get $I n]} { _fail VALUE $call "no ions were analysed" }
    set tr [_tracking $rec]
    set g [_group $call $rec $g $tr]
    set A [_ions_all $rec $tr]
    set K [_K $rec]
    set key all
    if {$g ne "all"} { set key [string range $g 6 end] }
    set bound [lrepeat $K 0]; set beta [lrepeat $K ""]
    if {[dict exists $A per $key]} {
        foreach {k nb q} [dict get $A per $key] {
            lset bound $k $nb
            if {abs($q) > 1e-6} { lset beta $k [expr {$nb / abs($q)}] }
        }
    }
    set runs {}
    if {[dict exists $A runs $key]} { set runs [dict get $A runs $key] }
    lassign [::vmdkit::clusters::survival $runs [_lags $K] -dt [_sample_dt $rec]] L S tau
    dict create beta $beta bound $bound survival [list $L $S] tau $tau counter [dict get $A counter]
}
# One pass over the ion records for every micelle: per {id|all → {sample
# bound charge …}}, runs {id|all → run lengths}, counter.
proc ::vmdkit::aggregates::_ions_all {rec tr} {
    set I [dict get $rec ions]
    set nmin [_nminof $rec]
    set counter [dict get $I counter]
    set sign [dict get $I sign]
    set mq [dict get $I charge]
    set nion [dict get $I n]
    set cid [lrepeat $nion -1]; set clen [lrepeat $nion 0]
    array set RUN {}
    set k 0
    foreach b [dict get $rec aion] ids [dict get $tr tid] {
        binary scan $b i* il
        set ag [_aggs $rec $k]
        # the micelles of this sample: id by label, their charges
        set idof {}
        set l 0
        foreach a $ag {
            if {[_is_micelle $a $nmin]} { lappend idof [lindex $ids $l] } else { lappend idof -1 }
            incr l
        }
        array unset Q; array unset NB
        set Q(all) 0.0; set NB(all) 0
        foreach l [_labels $rec $k] q $mq {
            if {$l < 0} continue
            set id [lindex $idof $l]
            if {$id < 0} continue
            if {[info exists Q($id)]} { set Q($id) [expr {$Q($id) + $q}] } else { set Q($id) [expr {0.0 + $q}] }
            set Q(all) [expr {$Q(all) + $q}]
        }
        set j 0
        foreach l $il s $sign {
            set id -1
            if {$l >= 0 && $s == $counter} { set id [lindex $idof $l] }
            if {$id >= 0} { incr NB($id); incr NB(all) }
            set p [lindex $cid $j]
            if {$id >= 0 && $id == $p} {
                lset clen $j [expr {[lindex $clen $j] + 1}]
            } else {
                if {$p >= 0} { lappend RUN($p) [lindex $clen $j]; lappend RUN(all) [lindex $clen $j] }
                lset cid $j $id; lset clen $j [expr {$id >= 0}]
            }
            incr j
        }
        foreach id [array names Q] {
            set nb 0
            if {[info exists NB($id)]} { set nb $NB($id) }
            lappend PER($id) $k $nb $Q($id)
        }
        incr k
    }
    foreach p $cid l $clen { if {$p >= 0} { lappend RUN($p) $l; lappend RUN(all) $l } }
    dict create per [array get PER] runs [array get RUN] counter $counter
}

# The surface of group g's micelle instances: a dict of lists sasa hyd
# frac (its hydrophobic share) apm (per molecule), and their samples.
proc ::vmdkit::aggregates::sasa {rec {g all}} {
    set call "vmdkit aggregates sasa"
    _check_rec $call $rec
    if {![dict exists $rec asasa]} { _fail VALUE $call "SASA was not analysed" }
    set tr [_tracking $rec]
    set g [_group $call $rec $g $tr]
    set out [dict create sasa {} hyd {} frac {} apm {} samples {}]
    set ss [dict get $rec asasa]
    foreach inst [_instances $rec $tr $g] {
        lassign $inst k l
        set s [lindex $ss $k]
        if {$s eq ""} continue
        set v [lindex $s $l]
        if {![llength $v]} continue
        lassign $v tot hyd
        set n [lindex [lindex [_aggs $rec $k] $l] 0]
        dict lappend out sasa $tot
        dict lappend out hyd $hyd
        if {$tot > 0} { dict lappend out frac [expr {$hyd / $tot}] } else { dict lappend out frac 0.0 }
        dict lappend out apm [expr {$tot / $n}]
        dict lappend out samples $k
    }
    return $out
}

#---------------------------------------------------------------------------
# Dynamics
#---------------------------------------------------------------------------

# The segments of the followed micelles between fusions and fissions:
# {id samples labels} each.
proc ::vmdkit::aggregates::_segments {tr g} {
    array set cut {}
    foreach e [dict get $tr events] {
        lassign $e k kind before after
        if {$kind ni {fusion fission}} continue
        foreach id [concat $before $after] { lappend cut($id) $k }
    }
    set out {}
    dict for {id v} [dict get $tr tracks] {
        if {$g ne "all" && "track:$id" ne $g} continue
        lassign $v sm lb
        set seg {}; set sl {}; set pk ""
        foreach k $sm l $lb {
            set brk [expr {$pk ne "" && ($k != $pk + 1 || ([info exists cut($id)] && $k in $cut($id)))}]
            if {$brk} {
                if {[llength $seg] >= 2} { lappend out [list $id $seg $sl] }
                set seg {}; set sl {}
            }
            lappend seg $k; lappend sl $l
            set pk $k
        }
        if {[llength $seg] >= 2} { lappend out [list $id $seg $sl] }
    }
    return $out
}

# The mean square displacement of group g's micelles' centres (3D, over
# their segments, unwrapped from sample to sample): a dict tau msd n D
# (µm²/s, or Å² a frame without a time step) line {a b} fit {from to}
# unit; -maxlag the longest lag (a share of the samples), -fit the range
# of the fit (shares of the longest lag).
proc ::vmdkit::aggregates::msd {rec {g all} args} {
    set call "vmdkit aggregates msd"
    set o [::vmdkit::opts AGGREGATES $call {-maxlag 0.5 -fit {0.1 0.5}} $args]
    _check_rec $call $rec
    lassign [_lagfit $call $o] maxlag f0 f1
    set tr [_tracking $rec]
    set segs [_segments $tr [_group $call $rec $g $tr]]
    if {![llength $segs]} { _fail VALUE $call "no micelle followed through two samples or more" }
    set boxes [dict get $rec boxes]
    set tracks {}
    set K 0
    foreach s $segs {
        lassign $s id sm lb
        set pts {}; set prev ""
        foreach k $sm l $lb {
            set a [lindex [_aggs $rec $k] $l]
            if {[lindex $a 1]} { set pts {}; break }
            set c [lrange $a 2 4]
            if {$prev ne ""} {
                set b [lindex $boxes $k]
                set c [lmap x $c p $prev L $b {expr {$x - $L * round(($x - $p) / $L)}}]
            }
            lappend pts $c
            set prev $c
        }
        if {[llength $pts] >= 3} { lappend tracks $pts; set K [expr {max($K, [llength $pts])}] }
    }
    if {![llength $tracks]} { _fail VALUE $call "no finite micelle followed through three samples or more" }
    set L [_lags $K $maxlag]
    set dts [_sample_dt $rec]
    set msd {}; set ns {}
    foreach l $L {
        set s 0.0; set n 0
        foreach pts $tracks {
            set np [llength $pts]
            for {set a 0} {$a + $l < $np} {incr a} {
                lassign [lindex $pts $a] x0 y0 z0
                lassign [lindex $pts [expr {$a + $l}]] x1 y1 z1
                set s [expr {$s + ($x1 - $x0) ** 2 + ($y1 - $y0) ** 2 + ($z1 - $z0) ** 2}]; incr n
            }
        }
        if {$n} { lappend msd [expr {$s / $n}] } else { lappend msd "" }
        lappend ns $n
    }
    set taus [lmap l $L {expr {$l * $dts}}]
    set tmax [lindex $taus end]
    set fx {}; set fy {}
    foreach t $taus m $msd { if {$t >= $f0 * $tmax - 1e-9 && $t <= $f1 * $tmax + 1e-9 && $m ne ""} { lappend fx $t; lappend fy $m } }
    set D ""; set line {}
    set has [expr {[dict get $rec dt] > 0}]
    if {[llength $fx] >= 2} {
        lassign [_linfit $fx $fy] b a
        # 3D: D = slope / 6; Å²/ns -> µm²/s: x 10
        set D [expr {$b / 6.0}]
        if {$has} { set D [expr {$D * 10.0}] }
        set line [list $a $b]
    }
    set unit "Å²/frame"
    if {$has} { set unit "µm²/s" }
    dict create tau $taus msd $msd n $ns D $D line $line fit [list [expr {$f0 * $tmax}] [expr {$f1 * $tmax}]] unit $unit
}
proc ::vmdkit::aggregates::_lagfit {call o} {
    set ml [dict get $o -maxlag]
    if {![::vmdkit::num::isnum $ml] || $ml <= 0 || $ml > 1} { _fail USAGE $call "-maxlag is a share of the samples, more than 0 and at most 1, not \"$ml\"" }
    set fit [dict get $o -fit]
    if {[catch {llength $fit} n] || $n != 2} { _fail USAGE $call "-fit is {from to}, shares of the longest lag, not \"$fit\"" }
    lassign $fit f0 f1
    if {![::vmdkit::num::isnum $f0] || ![::vmdkit::num::isnum $f1] || $f0 < 0 || $f1 > 1 || $f0 >= $f1} {
        _fail USAGE $call "-fit is {from to}, shares of the longest lag (0 to 1, from before to), not \"$fit\""
    }
    list [expr {double([::vmdkit::num::dec $ml])}] [expr {double([::vmdkit::num::dec $f0])}] [expr {double([::vmdkit::num::dec $f1])}]
}

# The rotation of group g's micelles: ⟨P2(e1(t)·e1(t + τ))⟩ of the long
# axis over their segments: a dict tau values tau_e (the 1/e decay time).
proc ::vmdkit::aggregates::rotation {rec {g all} args} {
    set call "vmdkit aggregates rotation"
    set o [::vmdkit::opts AGGREGATES $call {-maxlag 0.5} $args]
    _check_rec $call $rec
    dict set o -fit {0.1 0.5}
    lassign [_lagfit $call $o] maxlag
    set tr [_tracking $rec]
    set tracks {}; set K 0
    foreach s [_segments $tr [_group $call $rec $g $tr]] {
        lassign $s id sm lb
        set ax {}
        foreach k $sm l $lb {
            set a [lindex [_aggs $rec $k] $l]
            if {[lindex $a 1]} { set ax {}; break }
            lappend ax [lrange $a 8 10]
        }
        if {[llength $ax] >= 3} { lappend tracks $ax; set K [expr {max($K, [llength $ax])}] }
    }
    if {![llength $tracks]} { _fail VALUE $call "no finite micelle followed through three samples or more" }
    set L [_lags $K $maxlag]
    set vals {}
    foreach l $L {
        set s 0.0; set n 0
        foreach ax $tracks {
            set np [llength $ax]
            for {set a 0} {$a + $l < $np} {incr a} {
                lassign [lindex $ax $a] x0 y0 z0; lassign [lindex $ax [expr {$a + $l}]] x1 y1 z1
                set c [expr {$x0 * $x1 + $y0 * $y1 + $z0 * $z1}]
                set s [expr {$s + 1.5 * $c * $c - 0.5}]; incr n
            }
        }
        if {$n} { lappend vals [expr {$s / $n}] } else { lappend vals "" }
    }
    set dts [_sample_dt $rec]
    set taus [lmap l $L {expr {$l * $dts}}]
    set te ""
    foreach t $taus v $vals { if {$v ne "" && $v <= 1.0 / exp(1.0)} { set te $t; break } }
    dict create tau $taus values $vals tau_e $te
}

# The heads' motion over the micelles' surface: ⟨u(t)·u(t + τ)⟩ of each
# molecule's head direction from its micelle's centre while it stays in
# that micelle (the micelle's own rotation included), at most -origins
# time origins a lag: a dict tau values rate (1/ns, −d ln C/dt over the
# early decay) Ds (Å²/ns, rate R²/2 with R the mean head radius) R.
proc ::vmdkit::aggregates::surface_motion {rec {g all} args} {
    set call "vmdkit aggregates surface_motion"
    set o [::vmdkit::opts AGGREGATES $call {-maxlag 0.5 -origins 250} $args]
    _check_rec $call $rec
    dict set o -fit {0.1 0.5}
    lassign [_lagfit $call $o] maxlag
    set maxo [dict get $o -origins]
    if {![string is integer -strict $maxo] || $maxo < 1} { _fail USAGE $call "-origins is a whole number, 1 or more, not \"$maxo\"" }
    variable MOLW
    set tr [_tracking $rec]
    set g [_group $call $rec $g $tr]
    set N [dict get $rec nmol]
    set want ""
    if {$g ne "all"} { set want [string range $g 6 end] }
    set runs {}
    set cid [lrepeat $N -1]
    for {set i 0} {$i < $N} {incr i} { set RU($i) {} }
    set rs 0.0; set rn 0
    set k 0
    foreach ids [dict get $tr tid] {
        set am [_amol $rec $k]
        set i 0
        foreach l [_labels $rec $k] {
            set id -1
            if {$l >= 0} { set id [lindex $ids $l] }
            if {$id >= 0 && $want ne "" && $id != $want} { set id -1 }
            set j [expr {$MOLW * $i}]
            set u [lrange $am [expr {$j + 3}] [expr {$j + 5}]]
            if {$id >= 0 && [lindex $u 0] < 1e29} {
                if {$id != [lindex $cid $i]} {
                    if {[llength $RU($i)] >= 2} { lappend runs $RU($i) }
                    set RU($i) {}; lset cid $i $id
                }
                lappend RU($i) $u
                set rs [expr {$rs + [lindex $am $j]}]; incr rn
            } else {
                if {[llength $RU($i)] >= 2} { lappend runs $RU($i) }
                set RU($i) {}; lset cid $i -1
            }
            incr i
        }
        incr k
    }
    for {set i 0} {$i < $N} {incr i} { if {[llength $RU($i)] >= 2} { lappend runs $RU($i) } }
    if {![llength $runs]} { _fail VALUE $call "no molecule stays in a micelle for two samples" }
    set K 0
    foreach r $runs { set K [expr {max($K, [llength $r])}] }
    set L [_lags $K $maxlag]
    set vals [_head_corr $runs $L $maxo]
    set dts [_sample_dt $rec]
    set taus [lmap l $L {expr {$l * $dts}}]
    set fx {}; set fy {}
    foreach t $taus v $vals { if {$v ne "" && $v > 0.3} { lappend fx $t; lappend fy [expr {log($v)}] } }
    set rate ""; set Ds ""; set R ""
    if {$rn} { set R [expr {$rs / $rn}] }
    if {[llength $fx] >= 2} {
        # through the origin: ln C = -rate t
        set sxy 0.0; set sxx 0.0
        foreach x $fx y $fy { set sxy [expr {$sxy + $x * $y}]; set sxx [expr {$sxx + $x * $x}] }
        if {$sxx > 0} {
            set rate [expr {-$sxy / $sxx}]
            if {$R ne ""} { set Ds [expr {$rate * $R * $R / 2.0}] }
        }
    }
    dict create tau $taus values $vals rate $rate Ds $Ds R $R
}
proc ::vmdkit::aggregates::_head_corr {runs L maxo} {
    set vals {}
    foreach l $L {
        set s 0.0; set n 0
        foreach r $runs {
            set np [llength $r]
            if {$np <= $l} continue
            set step [expr {max(1, ($np - $l) / $maxo)}]
            for {set a 0} {$a + $l < $np} {incr a $step} {
                lassign [lindex $r $a] x0 y0 z0; lassign [lindex $r [expr {$a + $l}]] x1 y1 z1
                set s [expr {$s + $x0 * $x1 + $y0 * $y1 + $z0 * $z1}]; incr n
            }
        }
        if {$n} { lappend vals [expr {$s / $n}] } else { lappend vals "" }
    }
    return $vals
}

# How long molecules stay in one micelle (group g: in that one): the
# survival of their runs: a dict tau S tau_res.
proc ::vmdkit::aggregates::residence {rec {g all}} {
    set call "vmdkit aggregates residence"
    _check_rec $call $rec
    set tr [_tracking $rec]
    set g [_group $call $rec $g $tr]
    set mem [_membership $rec $tr]
    set N [dict get $rec nmol]
    set want ""
    if {$g ne "all"} { set want [string range $g 6 end] }
    set runs {}
    set cid [lrepeat $N -1]; set len [lrepeat $N 0]
    foreach row $mem {
        set i 0
        foreach id $row {
            if {$id >= 0 && $id == [lindex $cid $i]} {
                lset len $i [expr {[lindex $len $i] + 1}]
            } else {
                set p [lindex $cid $i]
                if {$p >= 0 && ($want eq "" || $p == $want)} { lappend runs [lindex $len $i] }
                lset cid $i $id; lset len $i [expr {$id >= 0}]
            }
            incr i
        }
    }
    foreach p $cid l $len { if {$p >= 0 && ($want eq "" || $p == $want)} { lappend runs $l } }
    if {![llength $runs]} { _fail VALUE $call "no molecule in a micelle" }
    lassign [::vmdkit::clusters::survival $runs [_lags [_K $rec]] -dt [_sample_dt $rec]] L S tau
    dict create tau $L S $S tau_res $tau
}

#---------------------------------------------------------------------------
# The surface map, and composition
#---------------------------------------------------------------------------

# The heads over the micelles' surfaces, in each micelle's principal frame
# (e1 the long axis, e3 = e1 × e2; signs fixed by e·(1,1,1) ≥ 0), on a grid
# of -nlon × -nlat cells of equal area (longitude against e1–e2, sine of
# the latitude along e3). kind density: heads in a cell over the mean;
# roughness: the mean head radius of the cell minus its micelle's (Å).
# {nlon nlat values}, by rows of latitude, "" where empty.
proc ::vmdkit::aggregates::surface_map {rec kind {g all} args} {
    set call "vmdkit aggregates surface_map"
    set o [::vmdkit::opts AGGREGATES $call {-nlon 36 -nlat 18} $args]
    _check_rec $call $rec
    if {$kind ni {density roughness}} { _fail USAGE $call "the kind is density or roughness, not \"$kind\"" }
    set nlon [dict get $o -nlon]; set nlat [dict get $o -nlat]
    foreach v [list $nlon $nlat] {
        if {![string is integer -strict $v] || $v < 2 || $v > 1000} { _fail USAGE $call "-nlon and -nlat are whole numbers from 2 to 1000" }
    }
    variable MOLW
    set nmin [_nminof $rec]
    set tr [_tracking $rec]
    set g [_group $call $rec $g $tr]
    set want ""
    if {$g ne "all"} { set want [string range $g 6 end] }
    set nc [expr {$nlon * $nlat}]
    set C [lrepeat $nc 0]; set Rsum [lrepeat $nc 0.0]
    set tot 0
    set k 0
    foreach ids [dict get $tr tid] {
        set ag [_aggs $rec $k]; set am [_amol $rec $k]
        # the frame of each micelle
        array unset E
        set l 0
        foreach a $ag {
            if {[_is_micelle $a $nmin] && ($want eq "" || [lindex $ids $l] == $want)} {
                set e1 [lrange $a 8 10]; set e2 [lrange $a 11 13]
                if {[::tcl::mathop::+ {*}$e1] < 0} { set e1 [lmap x $e1 {expr {-$x}}] }
                if {[::tcl::mathop::+ {*}$e2] < 0} { set e2 [lmap x $e2 {expr {-$x}}] }
                lassign $e1 a1 a2 a3; lassign $e2 b1 b2 b3
                set e3 [list [expr {$a2 * $b3 - $a3 * $b2}] [expr {$a3 * $b1 - $a1 * $b3}] [expr {$a1 * $b2 - $a2 * $b1}]]
                set E($l) [list $e1 $e2 $e3 [lindex $a 17]]
            }
            incr l
        }
        set i 0
        foreach l [_labels $rec $k] {
            if {$l >= 0 && [info exists E($l)]} {
                set j [expr {$MOLW * $i}]
                lassign [lrange $am [expr {$j + 3}] [expr {$j + 5}]] ux uy uz
                if {$ux < 1e29} {
                    lassign $E($l) e1 e2 e3 rh
                    set p [expr {$ux * [lindex $e1 0] + $uy * [lindex $e1 1] + $uz * [lindex $e1 2]}]
                    set q [expr {$ux * [lindex $e2 0] + $uy * [lindex $e2 1] + $uz * [lindex $e2 2]}]
                    set s [expr {max(-1.0, min(1.0, $ux * [lindex $e3 0] + $uy * [lindex $e3 1] + $uz * [lindex $e3 2]))}]
                    set lon [expr {atan2($q, $p)}]
                    set bi [expr {min($nlon - 1, int(($lon + 3.141592653589793) / 6.283185307179586 * $nlon))}]
                    set bj [expr {min($nlat - 1, int(($s + 1.0) / 2.0 * $nlat))}]
                    set c [expr {$bj * $nlon + $bi}]
                    lset C $c [expr {[lindex $C $c] + 1}]
                    lset Rsum $c [expr {[lindex $Rsum $c] + [lindex $am $j] - $rh}]
                    incr tot
                }
            }
            incr i
        }
        incr k
    }
    if {!$tot} { _fail VALUE $call "no micelle to map" }
    set mean [expr {double($tot) / $nc}]
    set vals {}
    foreach c $C r $Rsum {
        if {$kind eq "density"} {
            lappend vals [expr {$c / $mean}]
        } elseif {$c} {
            lappend vals [expr {$r / $c}]
        } else {
            lappend vals ""
        }
    }
    list $nlon $nlat $vals
}

# The share of species sp in each micelle instance of group g, and the
# distribution expected for ideal mixing (each micelle drawing its
# molecules at random, with the overall share p in the micelles): a dict
# x (per instance) hist {centres percent} ideal {centres percent} p, in
# -bins bins.
proc ::vmdkit::aggregates::composition {rec sp {g all} args} {
    set call "vmdkit aggregates composition"
    set o [::vmdkit::opts AGGREGATES $call {-bins 20} $args]
    _check_rec $call $rec
    set nb [dict get $o -bins]
    if {![string is integer -strict $nb] || $nb < 1 || $nb > 1000} { _fail USAGE $call "-bins is a whole number from 1 to 1000, not \"$nb\"" }
    set sps [dict get $rec species]
    if {$sp ni $sps} { _fail VALUE $call "there is no species \"$sp\" (species: [join $sps {, }])" }
    set tr [_tracking $rec]
    set g [_group $call $rec $g $tr]
    set lsp [lmap s [dict get $rec molspecies] {lindex $sps $s}]
    set xs {}; set Cs {}; set Ns {}
    set ns 0; set nt 0
    foreach inst [_instances $rec $tr $g] {
        lassign $inst k l
        if {![info exists cache($k)]} { set cache($k) [_labels $rec $k] }
        set n 0; set c 0
        foreach lb $cache($k) t $lsp { if {$lb == $l} { incr n; if {$t eq $sp} { incr c } } }
        if {!$n} continue
        lappend xs [expr {double($c) / $n}]; lappend Cs $c; lappend Ns $n
        incr ns $c; incr nt $n
    }
    if {!$nt} { _fail VALUE $call "no micelle" }
    set p [expr {double($ns) / $nt}]
    # A share c/N stands for the interval of width 1/N around it: spread
    # over the bins it covers, else the bins catch unequal numbers of the
    # discrete fractions (a sawtooth in both curves).
    set hist [lrepeat $nb 0.0]
    foreach c $Cs n $Ns { _spread hist $nb $c $n 1.0 }
    # ideal: sum over instances of Binomial(N, p) mapped to x = c / N
    set ideal [lrepeat $nb 0.0]
    set lp -1e300; set lq -1e300
    if {$p > 0} { set lp [expr {log($p)}] }
    if {$p < 1} { set lq [expr {log(1.0 - $p)}] }
    foreach n $Ns {
        for {set c 0} {$c <= $n} {incr c} {
            set pr [expr {[_lnfact $n] - [_lnfact $c] - [_lnfact [expr {$n - $c}]]}]
            if {$c > 0} { set pr [expr {$pr + $c * $lp}] }
            if {$n - $c > 0} { set pr [expr {$pr + ($n - $c) * $lq}] }
            if {$pr < -700} continue
            _spread ideal $nb $c $n [expr {exp($pr)}]
        }
    }
    set ni [llength $Ns]
    set cs {}
    for {set b 0} {$b < $nb} {incr b} { lappend cs [expr {($b + 0.5) / $nb}] }
    dict create x $xs hist [list $cs [lmap v $hist {expr {100.0 * $v / $ni}}]] \
        ideal [list $cs [lmap v $ideal {expr {100.0 * $v / $ni}}]] p $p
}
# Add weight w over [(c − 1/2)/n, (c + 1/2)/n] clipped to [0, 1], shared
# among the nb bins by overlap.
proc ::vmdkit::aggregates::_spread {hvar nb c n w} {
    upvar 1 $hvar h
    set lo [expr {max(0.0, ($c - 0.5) / $n)}]; set hi [expr {min(1.0, ($c + 0.5) / $n)}]
    set len [expr {$hi - $lo}]
    if {$len <= 0} return
    set b0 [expr {min($nb - 1, int($lo * $nb))}]; set b1 [expr {min($nb - 1, int($hi * $nb))}]
    for {set b $b0} {$b <= $b1} {incr b} {
        set ov [expr {min($hi, double($b + 1) / $nb) - max($lo, double($b) / $nb)}]
        if {$ov > 0} { lset h $b [expr {[lindex $h $b] + $w * $ov / $len}] }
    }
}
proc ::vmdkit::aggregates::_lnfact {n} {
    variable lnf
    if {![info exists lnf($n)]} {
        set s 0.0
        for {set i 2} {$i <= $n} {incr i} { set s [expr {$s + log($i)}] }
        set lnf($n) $s
    }
    return $lnf($n)
}

#---------------------------------------------------------------------------
# Tables
#---------------------------------------------------------------------------

# The kit's tables of the records: what is
#   sizes         per sample: frame time nmic largest free nper nw conc
#   distribution  size count (vmdkit aggregates sizes' hist)
#   clusters      per sample and aggregate: frame label n periodic cx cy cz
#                 rg k2 b c a1 a2 a3 ratio class rh re
#   events        frame kind before after
#   tracks        id first last frames
#   radial        r, then each class's density (nm⁻³) around all micelles
#   order         species chain position name S se n
# (time in ns, "" without a time step).
proc ::vmdkit::aggregates::table {rec what} {
    set call "vmdkit aggregates table"
    _check_rec $call $rec
    set fr [dict get $rec frames]
    set dt [dict get $rec dt]
    switch -- $what {
        sizes {
            set sz [_sizes $rec]
            set rows {}
            foreach f $fr a [dict get $sz nmic] b [dict get $sz largest] c [dict get $sz free] d [dict get $sz nper] \
                    e [dict get $sz nw] q [dict get $sz conc] {
                set t ""
                if {$dt > 0} { set t [expr {$f * $dt / 1000.0}] }
                lappend rows [list $f $t $a $b $c $d $e $q]
            }
            return [::vmdkit::table::from_rows [list frame time nmic largest free nper nw conc] $rows]
        }
        distribution {
            return [::vmdkit::table::from_rows {size count} [lmap {n c} [dict get [_sizes $rec] hist] {list $n $c}]]
        }
        clusters {
            set rows {}
            set k 0
            foreach f $fr {
                set l 0
                foreach a [_aggs $rec $k] {
                    set s [_shape $a]
                    if {[dict get $s periodic]} {
                        lappend rows [list $f $l [dict get $s n] [dict get $s periodic] "" "" "" "" "" "" "" "" "" "" "" "" "" ""]
                    } else {
                        lappend rows [list $f $l [dict get $s n] 0 {*}[dict get $s centre] {*}[lmap q {rg k2 b c a1 a2 a3 ratio class rh re} {dict get $s $q}]]
                    }
                    incr l
                }
                incr k
            }
            return [::vmdkit::table::from_rows [list frame label n periodic cx cy cz rg k2 b c a1 a2 a3 ratio class rh re] $rows]
        }
        events {
            return [::vmdkit::table::from_rows [list frame kind before after] [events $rec]]
        }
        tracks {
            return [::vmdkit::table::from_rows {id first last frames} [tracks $rec]]
        }
        radial {
            set cl [radial_classes $rec]
            if {![llength $cl]} { _fail VALUE $call "radial profiles were not analysed" }
            set cols {r}
            set data {}
            set r {}
            foreach c $cl {
                lassign [_radial_of $rec $c all spherical] r rho
                lappend cols [string map {{ } _} $c]
                lappend data $rho
            }
            return [::vmdkit::table::new $cols [concat [list $r] $data]]
        }
        order {
            set rows {}
            foreach sp [dict get $rec species] {
                if {[catch {order $rec $sp} chains]} { _fail VALUE $call [_bare $chains] }
                foreach ch $chains {
                    lassign $ch label kind pts
                    foreach p $pts { lappend rows [list $sp $label {*}$p] }
                }
            }
            return [::vmdkit::table::from_rows {species chain position name S se n} $rows]
        }
    }
    _fail USAGE $call "there is no table \"$what\"; one of sizes, distribution, clusters, events, tracks, radial, order"
}

package provide vmdkit::aggregates 1.9.0
