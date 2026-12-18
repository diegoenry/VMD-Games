# vmdkit::membrane — lipid membranes: the lipids of a selection (their head
# atom, tail ends, acyl chains and order-parameter terms, from the bonds),
# their leaflets at every frame, the bilayer's thickness, the area per
# lipid (the box's, and each lipid's Voronoi cell in its leaflet), order
# parameters (S_CD of C–H bonds; P2 of coarse-grained bonds) and each
# lipid's tilt against its leaflet's normal.
#
# Ported from the user's MembraneView (VMD-Membrane-Analysis/membraneview,
# 2026-10-09; its own code, for VMDFlow's membrane nodes, 2026-11-08):
#   lib/topo.tcl   units, _split_repeats, unit_info, _el, _connected, _nn,
#                  _model, _mean_bond, _bfs, template, _walk_chain,
#                  _name_chains, _chain_label, _cg_bonds, _fits, detect,
#                  is_lipid_name, lipid_resnames, _bead_lipid,
#                  _lipid_selection, layer_score
#   lib/core.tcl   _basic (the bilayer's centre, the local midplane, the
#                  leaflets), the thickness of _pass_body, _unit3,
#                  _order_generic, _d3, _areas
#   lib/voronoi.tcl cells_tcl, _clip
#   lib/results.tcl the area per lipid of _series, angles (tilt), the
#                  leaflet changes of _flip_events_c
# Its arithmetic is kept; what is left out is said on the page
# (docs/modules/membrane.md). Since 1.3.0 also SIRAH, Lipid21's names,
# united-atom order terms and protein-aware areas; then PEG chains and the
# charge families of ionizable lipids (topo.tcl's _peg, the PEG-lipid's
# head in template, families, is_cationic).
# Selections are borrowed through vmdkit vmd sel and freed; the loops over
# frames are procedures (T-PERF1).

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::vmd 1.9
package require vmdkit::table 1.9
package require vmdkit::files 1.9
package require vmdkit::native 1.9

namespace eval ::vmdkit::membrane {
    # Lipid residue names of CHARMM36, Slipids, Lipid21 and Martini 2/3
    # (MembraneView's list; the patterns below catch most others).
    variable known {
        POPC POPE POPS POPG POPA POPI DOPC DOPE DOPS DOPG DOPA DPPC DPPE DPPS DPPG DPPA
        DMPC DMPE DMPS DMPG DMPA DLPC DLPE DLPS DLPG DSPC DSPE DSPS DSPG SOPC SOPE SDPC
        SAPC SAPE PAPC PAPE PAPS PLPC PLPE DLIPC DLIPE DYPC DYPE DAPC DAPE DEPC DGPC DNPC
        DUPC DUPE DIPC DIPE DRPC DTPC DVPC DXPC LPPC PGPC PIPC PRPC PUPC OPPC PNGS
        PSM SSM NSM DPSM DBSM POSM PGSM PNSM DPCE DXCE CER CER160 CER180 DPG1 DPG3 GM1 GM3 DPGS
        CHL1 CHOL CHL ERG ERGO STIG SITO LAN
        PIP2 POP1 POP2 POP3 SAPI SAP1 SAP2 PIPI PIP3 SAPI24 SAPI25 CDL0 CDL1 CDL2 CARD TOCL TOCL2 PVCL2
        DAG TAG DPGG DPMG
        PC PE PS PGR PGS OL LA MY ST SA AR DHA LAL
        CMM CPP CPO EPO SPO GPO KK CZP CZS HZS XPC XPE XPS XMY XPA XOL
        MC3 MC3H KC2 KC2H DLDMA DLDMAH DLDAP DLDAPH DLDM DLDMH A3D A3P S1D S12 LI2 LI2H LI5 LI5H LI10 LI10H
        DLMC3 DLMC3H DLKC2 DLKC2H DODAP DODAPH DODMA DODMAH ACLN ACLP AL3 IMC3 DMG ALC AL1
    }
    # (since 1.3.0, the rest of MembraneView's list: Lipid21's head and tail
    # residues, SIRAH's lipids and their fragments, the ionizable lipids of
    # nanoparticles.) SIRAH: its lipid fragments (a head or a tail, joined by
    # bonds), its lipids; its protein residues are never lipids (sA, sT …,
    # whatever Lipid21 calls SA and ST).
    variable sirah_fragments {xPC xPE xPS xMY xPA xOL}
    variable sirah_lipids {CMM CPP CPO EPO SPO GPO KK CZP CZS HZS xPC xPE xPS xMY xPA xOL}
    # the residues that end a PEG chain (for -names common)
    variable peg_ends {OHter OHte OHTER OHTE TER}
    variable patterns {
        {^[A-Z]{2,4}(PC|PE|PS|PG|PA|PI|SM|CE)$}
        {^(CHL|CHO|ERG)}
        {^(PIP|POP|SAP)[0-9]}
        {^CDL}
    }
    # never lipids: water and ions (compared in upper case)
    variable solvent {W WF PW SOL WAT HOH TIP3 TIP4 TIP5 SPC SPCE T3P T4P ION NA CL NA+ CL- CLA SOD
                      POT K CAL CA MG ZN CS LI RB BR IOD NC3P WN
                      WT4 WLS NAW KW CLW CAX MGX ZNX}
    # Head atoms, in order of preference: the first present in a lipid is
    # its head (MembraneView's list).
    variable head_names {P P1 PO4 PO41 P31 PO1 PO2 PO3 BFO ROH O3 O1 sO1 BOG1 AM1 AM2 GM1 NH3 NC3}
    # The other end of the headgroup vector, from a phosphate head (the
    # choline, ethanolamine and serine; SIRAH's beads): MembraneView's list.
    variable hvec_names {N NC3 NH3 CNO BCO BPE BPSN}
    # Ionizable lipids: their head is the amine (MembraneView's list).
    variable ionizable {MC3 MC3H KC2 KC2H DLDMA DLDMAH DLDAP DLDAPH DLDM DLDMH A3D A3P S1D S12 LI2 LI2H LI5 LI5H LI10 LI10H
                        DLMC3 DLMC3H DLKC2 DLKC2H DODAP DODAPH DODMA DODMAH ACLN ACLP AL3 IMC3}
    # the protonated ones whose name is not NAME + H, and the pairs
    # {neutral protonated} that are one lipid (a family): MembraneView's
    variable protonated {A3P AL3 S12 ACLP IMC3}
    variable charge_pairs {A3D A3P A3D AL3 S1D S12 ACLN ACLP MC3 IMC3}
    # a PEG chain: its residues and beads (Martini: residue PEO of beads EC;
    # the AMBER set of the vaccine lipids: PEG), MembraneView's; the
    # residues that end one are peg_ends, above
    variable peg_resnames {PEO PEG PEGM EO}
    variable peg_beads {^(EC|EO|PEO|PEG)[0-9]*$}
    # a lipid of more atoms than this is not one (a lipidated protein, a
    # leaflet bonded by a guess gone wrong)
    variable max_unit 1000
    # what analyse can measure, in its order; what it measures when -what
    # names none (1.2.0's, unchanged: the others since 1.3.0, when asked)
    variable analyses {leaflets thickness voronoi order tilt heads orientation geometry protein density surface}
    variable defaults {leaflets thickness voronoi order tilt}
    # what table makes, and the analysis each needs
    variable tables {frames leaflets flips areas order tilt heads orientation geometry neighbours protein distances lipid_order
        density potential peaks surfaces surface curvature curvature_dist curvature_summary}
    variable needs {frames {} leaflets {} flips {} areas voronoi order order tilt tilt heads heads
        orientation orientation geometry geometry neighbours heads protein protein distances protein lipid_order order
        density density potential density peaks density surfaces surface surface surface curvature surface
        curvature_dist surface curvature_summary surface}
    # the records kept frame by frame (sliced by table -frames), and those of
    # them held a value per lipid (packed 4 bytes a value with -compact 1)
    variable perframe {box centre leaf thickness counts voronoi order tilt order_lipid heads axis hvec splay geometry
        pcentre protein_angle pdist protein_area density surface surface_area surface_empty}
    variable perlipid {voronoi tilt order_lipid heads axis hvec splay geometry pdist}
    # a value that is none, in a packed record (MembraneView's)
    variable NA 1e30
    namespace export {[a-z]*}
    namespace ensemble create
}

proc ::vmdkit::membrane::_fail {kind call message} {
    ::vmdkit::fail [list MEMBRANE $kind] $call $message
}
# A message of the kit without the kit's call before it.
proc ::vmdkit::membrane::_bare {msg} { regsub {^vmdkit [a-z]+ [a-z_]+: } $msg "" }

proc ::vmdkit::membrane::_resname_text {names} {
    set out {}
    foreach r $names {
        if {[regexp {^[A-Za-z0-9_]+$} $r]} { lappend out $r } else { lappend out "\"$r\"" }
    }
    return "resname [join $out { }]"
}

#---------------------------------------------------------------------------
# Which residues are lipids
#---------------------------------------------------------------------------

# 1 when a residue name is a lipid's by name.
proc ::vmdkit::membrane::is_lipid_name {resname} {
    variable known; variable patterns; variable solvent
    if {[_sirah_protein $resname]} { return 0 }
    set r [string toupper $resname]
    if {$r in $solvent} { return 0 }
    if {$r in $known} { return 1 }
    foreach p $patterns { if {[regexp $p $r]} { return 1 } }
    return 0
}

# A selection text of molecule m's lipids ("" when none is found): the
# residue names of lipids, and those of molecules built like a Martini
# lipid (3 to 40 beads, two or more named as tail beads); else VMD's own
# macro "lipid" when it selects something.
proc ::vmdkit::membrane::auto {m} {
    set call "vmdkit membrane auto"
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    ::vmdkit::vmd::scope {
        set S [::vmdkit::vmd::sel $m "not (protein or nucleic or water or ion)"]
        set rn {}
        foreach r [lsort -unique [$S get resname]] {
            if {[is_lipid_name $r] || [_bead_lipid $m $r]} { lappend rn $r }
        }
        if {[llength $rn]} { return [_resname_text $rn] }
        if {[catch {::vmdkit::vmd::sel $m lipid} L] || [$L num] == 0} { return "" }
        return lipid
    }
}

# A SIRAH protein residue (sA, sLy …): never a lipid. (MembraneView's.)
proc ::vmdkit::membrane::_sirah_protein {rn} { regexp {^s[A-Z][a-z]?$} $rn }

# A residue name whose molecules are built like a Martini lipid.
proc ::vmdkit::membrane::_bead_lipid {m rn} {
    variable solvent
    if {[_sirah_protein $rn]} { return 0 }
    if {[string toupper $rn] in $solvent} { return 0 }
    if {[catch {::vmdkit::vmd::sel $m [_resname_text [list $rn]]} s]} { return 0 }
    lassign [list [$s get name] [$s get resid] [$s get x] [$s get y] [$s get z]] names rid X Y Z
    # the first molecule: to the next residue number, or the first name again
    set n 1
    foreach nm [lrange $names 1 60] q [lrange $rid 1 60] {
        if {$nm eq "" || $q != [lindex $rid 0] || $nm eq [lindex $names 0]} break
        incr n
    }
    if {$n < 3 || $n > 40} { return 0 }
    set tails 0
    foreach nm [lrange $names 0 [expr {$n - 1}]] { if {[regexp {^[CD][0-9][A-Z]$} $nm]} { incr tails } }
    if {$tails < 2} { return 0 }
    set e [expr {$n - 1}]
    set nn [_nn [dict create n $n x [lrange $X 0 $e] y [lrange $Y 0 $e] z [lrange $Z 0 $e]]]
    expr {$nn ne "" && $nn > 2.5}
}

#---------------------------------------------------------------------------
# Lipids: units, their atoms' data, templates
#---------------------------------------------------------------------------

# The selected atoms grouped into lipids: {mode units}, mode residue or
# fragment, units lists of atom indices in the order of their first atom.
proc ::vmdkit::membrane::_units {call m text mode} {
    variable max_unit; variable solvent
    set S [::vmdkit::vmd::sel $m $text]
    if {[$S num] == 0} { _fail VALUE $call "selection \"$text\" matches no atoms in molecule $m" }
    lassign [list [$S get index] [$S get resid] [$S get resname] [$S get segname] [$S get chain] \
        [$S get fragment] [$S get name]] idx rid rn sg ch frag anames
    # residues: runs of consecutive atoms of one resid, name, segment and
    # chain (VMD's residue numbers are one per atom for some files)
    set res {}
    set r -1; set last ""
    foreach a $rid b $rn c $sg d $ch {
        set k "$a|$b|$c|$d"
        if {$k ne $last} { incr r; set last $k }
        lappend res $r
    }
    lassign [_split_repeats $res $anames] res r
    if {$mode eq "auto"} {
        # fragments when they join whole residues (Lipid21); bonds VMD
        # guessed from distances can split residues or join neighbours
        set mode residue
        set nr [expr {$r + 1}]
        set nf [llength [lsort -unique -integer $frag]]
        if {$nf < $nr} {
            set mode fragment
            foreach q $res f $frag {
                if {[info exists RF($q)] && $RF($q) != $f} { set mode residue; break }
                set RF($q) $f
            }
        }
    }
    if {$mode eq "residue"} {
        # (since 1.3.0) SIRAH's fragments are a head or a tail, not a lipid:
        # without the bonds that join them, no lipid can be made
        variable sirah_fragments
        foreach n [lsort -unique $rn] {
            if {$n in $sirah_fragments} {
                _fail VALUE $call "the selection holds SIRAH lipid fragments ($n: a head or a tail, not a lipid) and the structure has no bonds that join them: load a topology (parm7, PSF) with the coordinates"
            }
        }
    }
    if {$mode eq "residue"} { set key $res } else { set key $frag }
    foreach k $key n $rn { if {[string toupper $n] in $solvent} { set SOLV($k) 1 } }
    set order {}
    foreach i $idx k $key {
        if {![info exists U($k)]} { lappend order $k }
        lappend U($k) $i
    }
    set out {}
    set small 0
    foreach k $order {
        if {[llength $U($k)] > $max_unit} {
            _fail VALUE $call "a lipid of the selection ($mode $k) has [llength $U($k)] atoms: is the selection only lipids?"
        }
        if {[llength $U($k)] < 3 || [info exists SOLV($k)]} { incr small; continue }
        lappend out $U($k)
    }
    if {![llength $out]} {
        _fail VALUE $call "selection \"$text\" holds no lipids (only water, ions or molecules of one or two atoms)"
    }
    list $mode $out $small
}

# Residues a file numbers alike (every molecule from 1, no chain or segment
# to tell them apart) come as one run: a run whose atom names repeat from
# its first on, exactly to its end, is as many residues. Returns
# {residue-of-each-atom last-residue}. (MembraneView's _split_repeats.)
proc ::vmdkit::membrane::_split_repeats {res names} {
    set n [llength $res]
    set out {}; set r -1
    set a 0
    while {$a < $n} {
        set id [lindex $res $a]
        set b $a
        while {$b + 1 < $n && [lindex $res [expr {$b + 1}]] == $id} { incr b }
        set len [expr {$b - $a + 1}]
        set p 0
        if {$len >= 6} {
            set first [lindex $names $a]
            set q [lsearch -exact [lrange $names [expr {$a + 1}] $b] $first]
            if {$q >= 0} {
                set p [expr {$q + 1}]
                if {$p < 3 || $len % $p} {
                    set p 0
                } else {
                    set unit [lrange $names $a [expr {$a + $p - 1}]]
                    for {set k [expr {$a + $p}]} {$k <= $b} {incr k $p} {
                        if {[lrange $names $k [expr {$k + $p - 1}]] ne $unit} { set p 0; break }
                    }
                }
            }
        }
        if {$p} {
            for {set k 0} {$k < $len} {incr k} {
                if {$k % $p == 0} { incr r }
                lappend out $r
            }
        } else {
            incr r
            lappend out {*}[lrepeat $len $r]
        }
        set a [expr {$b + 1}]
    }
    list $out $r
}

# The atoms of one lipid (indices in order) at frame f, as a dict: n idx
# key ("k:name", k the residue's place in the lipid) name resnames element
# mass x y z nb (bonded neighbours, local) hyd carbon hdeg (heavy degree).
proc ::vmdkit::membrane::_unit_info {m atoms f} {
    set S [::vmdkit::vmd::sel $m [::vmdkit::vmd::index_text $atoms] -frame $f]
    set idx [$S get index]
    lassign [list [$S get name] [$S get resname] [$S get element] [$S get mass] \
        [$S get x] [$S get y] [$S get z] [$S get resid] [$S get charge]] names rns els masses X Y Z rids qs
    set gb [$S getbonds]
    set n [llength $idx]
    set p 0
    foreach i $idx { set L($i) $p; incr p }
    set ro {}; set rnlist {}; set keys {}
    foreach nm $names r $rids rn $rns {
        set k [lsearch -exact $ro "$r|$rn"]
        if {$k < 0} { lappend ro "$r|$rn"; lappend rnlist $rn; set k [expr {[llength $ro] - 1}] }
        set key "$k:$nm"
        if {[info exists seenkey($key)]} { set key "$key#[incr seenkey($key)]" } else { set seenkey($key) 1 }
        lappend keys $key
    }
    set nb {}
    foreach b $gb {
        set l {}
        foreach j $b { if {[info exists L($j)]} { lappend l $L($j) } }
        lappend nb $l
    }
    _with_kinds [dict create n $n idx $idx key $keys name $names resnames $rnlist element $els \
        mass $masses x $X y $Y z $Z nb $nb resname $rns charge $qs]
}

# A lipid's atoms told apart: hydrogens (by element, else by name and
# mass), carbons (united-atom CH2 and CH3 carry their hydrogens' mass) and
# each atom's number of heavy neighbours.
proc ::vmdkit::membrane::_with_kinds {u} {
    set hyd {}; set carb {}
    foreach nm [dict get $u name] el [dict get $u element] ms [dict get $u mass] {
        set e [string toupper $el]
        if {$e in {"" X}} {
            set h [expr {[regexp {^[0-9]*H} $nm] && $ms < 3.5}]
            set c [expr {[string match C* $nm] && $ms > 10.5 && $ms < 16.5}]
        } else {
            set h [expr {$e eq "H"}]
            set c [expr {$e eq "C" && $ms < 16.5}]
        }
        lappend hyd $h; lappend carb $c
    }
    set hdeg {}
    foreach l [dict get $u nb] {
        set d 0
        foreach j $l { if {![lindex $hyd $j]} { incr d } }
        lappend hdeg $d
    }
    dict set u hyd $hyd
    dict set u carbon $carb
    dict set u hdeg $hdeg
    return $u
}

# A species' name: its residue name, or its residues' names joined by "-"
# (a lipid of several residues; Lipid21's own names are not made here).
proc ::vmdkit::membrane::_species_name {resnames} {
    join [lmap r $resnames {string map {: _} $r}] -
}

# The element of atom p (one letter): the element field, or, unknown, the
# first letter of its name.
# (since 1.3.0, lipids -names common) A lipid of several residues named as
# its force field names it: a Lipid21 lipid of a tail, a head and a tail
# (PA PC OL: POPC; MY PC MY: DMPC), SIRAH's of fragments (xMY xPC xMY:
# DMPC); a polymer run counted (a PEG-lipid: DMG-PEO45, the end residue
# left out); else the residues' names joined, as without it.
# (MembraneView's species_name.)
proc ::vmdkit::membrane::_common_name {resnames} {
    variable peg_ends
    set resnames [lmap r $resnames {string map {: _} $r}]
    if {[llength $resnames] == 1} { return [lindex $resnames 0] }
    set tails {PA P OL O ST S MY M LA L AR A DHA D SA S LAL L}
    set heads {PC PC PE PE PS PS PGR PG PGS PG PH- PA PI PI}
    if {[llength $resnames] == 3} {
        set parts {}
        foreach r $resnames { if {[regexp {^x([A-Z]{2})$} $r -> q]} { lappend parts $q } else { lappend parts $r } }
        lassign $parts t1 h t2
        if {[dict exists $tails $t1] && [dict exists $tails $t2] && [dict exists $heads $h]} {
            set a [dict get $tails $t1]; set b [dict get $tails $t2]
            if {$a eq $b} { return "D$a[dict get $heads $h]" }
            return "$a$b[dict get $heads $h]"
        }
    }
    set runs {}
    foreach r $resnames {
        if {[llength $runs] && [lindex $runs end 0] eq $r} {
            lset runs end 1 [expr {[lindex $runs end 1] + 1}]
        } else {
            lappend runs [list $r 1]
        }
    }
    if {[llength $runs] < [llength $resnames]} {
        if {[llength $runs] > 1 && [lindex $runs end 0] in $peg_ends} { set runs [lrange $runs 0 end-1] }
        return [join [lmap q $runs {if {[lindex $q 1] > 1} {list "[lindex $q 0][lindex $q 1]"} else {lindex $q 0}}] -]
    }
    join $resnames -
}

proc ::vmdkit::membrane::_el {u p} {
    set e [string toupper [lindex [dict get $u element] $p]]
    if {$e in {"" X}} { set e [string toupper [string index [string trimleft [lindex [dict get $u name] $p] 0123456789] 0]] }
    string index $e 0
}

# 1 when the lipid's bonds join all its atoms (not bonds guessed from the
# distances between beads, which leave pieces).
proc ::vmdkit::membrane::_connected {u} {
    set n [dict get $u n]
    if {$n < 2} { return 0 }
    set nb [dict get $u nb]
    set seen [lrepeat $n 0]
    lset seen 0 1
    set q {0}; set k 1
    while {[llength $q]} {
        set q [lassign $q a]
        foreach b [lindex $nb $a] {
            if {![lindex $seen $b]} { lset seen $b 1; incr k; lappend q $b }
        }
    }
    expr {$k == $n}
}

# The mean distance of each atom to its nearest in the lipid (beads ~4.7 Å
# apart, atoms 1–1.5 Å), or "" for one atom; an atom split away by the box
# is left out.
proc ::vmdkit::membrane::_nn {u} {
    set X [dict get $u x]; set Y [dict get $u y]; set Z [dict get $u z]
    set n [dict get $u n]
    if {$n < 2} { return "" }
    set s 0.0; set m 0
    for {set i 0} {$i < $n} {incr i} {
        set best 1e30
        set xi [lindex $X $i]; set yi [lindex $Y $i]; set zi [lindex $Z $i]
        for {set j 0} {$j < $n} {incr j} {
            if {$j == $i} continue
            set d [expr {($xi - [lindex $X $j]) ** 2 + ($yi - [lindex $Y $j]) ** 2 + ($zi - [lindex $Z $j]) ** 2}]
            if {$d < $best} { set best $d }
        }
        if {$best < 100} { set s [expr {$s + sqrt($best)}]; incr m }
    }
    if {!$m} { return "" }
    expr {$s / $m}
}

# The model of a lipid: aa (explicit hydrogens), ua (united atoms) or cg
# (beads).
proc ::vmdkit::membrane::_model {u} {
    variable sirah_lipids
    foreach rn [dict get $u resnames] { if {$rn in $sirah_lipids} { return cg } }
    set nh [::tcl::mathop::+ 0 {*}[dict get $u hyd]]
    set nn [_nn $u]
    if {$nn ne "" && $nn > 2.5} { return cg }
    if {$nh > 0} { return aa }
    set heavy 0; set msum 0.0
    foreach ms [dict get $u mass] { incr heavy; set msum [expr {$msum + $ms}] }
    if {$heavy == 0} { return cg }
    set blen [_mean_bond $u]
    if {$msum / $heavy > 25 || ($blen ne "" && $blen > 2.6)} { return cg }
    return ua
}
proc ::vmdkit::membrane::_mean_bond {u} {
    set X [dict get $u x]; set Y [dict get $u y]; set Z [dict get $u z]
    set s 0.0; set n 0
    set p 0
    foreach l [dict get $u nb] {
        foreach q $l {
            if {$q <= $p} continue
            set dx [expr {[lindex $X $q] - [lindex $X $p]}]
            set dy [expr {[lindex $Y $q] - [lindex $Y $p]}]
            set dz [expr {[lindex $Z $q] - [lindex $Z $p]}]
            set d [expr {sqrt($dx*$dx + $dy*$dy + $dz*$dz)}]
            if {$d < 10} { set s [expr {$s + $d}]; incr n }
        }
        incr p
    }
    if {!$n} { return "" }
    expr {$s / $n}
}

# Breadth-first distances and parents over the heavy atoms from `start`.
proc ::vmdkit::membrane::_bfs {u start} {
    set nb [dict get $u nb]; set hyd [dict get $u hyd]
    set dist [lrepeat [dict get $u n] -1]
    set par [lrepeat [dict get $u n] -1]
    lset dist $start 0
    set q [list $start]
    while {[llength $q]} {
        set q [lassign $q a]
        set da [lindex $dist $a]
        foreach b [lindex $nb $a] {
            if {[lindex $hyd $b] || [lindex $dist $b] >= 0} continue
            lset dist $b [expr {$da + 1}]
            lset par $b $a
            lappend q $b
        }
    }
    list $dist $par
}

# The PEG chain of a lipid: {monomers atoms}, the monomers (one atom each:
# a bead, or the ether oxygen of an all-atom repeat) from the link to the
# free end, and every atom of the chain (hydrogens and the end group too).
# Beads: those of the PEG residues, or named as PEG beads. Atoms (bonded):
# the longest run of four or more -CH2-O-CH2- oxygens joined by their
# carbons. {} {} without one, or when the chain would be the whole lipid.
# (MembraneView's topo.tcl _peg, since 1.4.0.)
proc ::vmdkit::membrane::_peg {u bonded} {
    variable peg_resnames; variable peg_beads; variable peg_ends
    set n [dict get $u n]
    set names [dict get $u name]; set rns [dict get $u resname]; set hyd [dict get $u hyd]; set nb [dict get $u nb]
    set mon {}; set all {}
    set nn [_nn $u]
    set beads [expr {$nn ne "" && $nn > 2.5}]
    set several [expr {[llength [lsort -unique $rns]] > 1}]
    # beads and residues named as PEG
    set p 0
    foreach nm $names rn $rns h $hyd {
        if {[string toupper $rn] in $peg_resnames || ($beads && [regexp $peg_beads $nm])} {
            lappend all $p
            if {!$h && ($beads || [_el $u $p] eq "O")} { lappend mon $p }
        } elseif {$rn in $peg_ends && $several} {
            lappend all $p
        }
        incr p
    }
    if {![llength $mon] && $bonded} {
        # ether oxygens between two CH2 carbons
        set eth {}
        for {set p 0} {$p < $n} {incr p} {
            if {[lindex $hyd $p] || [_el $u $p] ne "O"} continue
            set cs {}
            foreach j [lindex $nb $p] { if {![lindex $hyd $j]} { lappend cs $j } }
            if {[llength $cs] != 2} continue
            set ok 1
            foreach c $cs {
                if {[_el $u $c] ne "C"} { set ok 0; break }
                set hv 0
                foreach j [lindex $nb $c] { if {![lindex $hyd $j]} { incr hv } }
                if {$hv != 2} { set ok 0; break }
            }
            if {$ok} { lappend eth $p; set EC($p) $cs; foreach c $cs { lappend OC($c) $p } }
        }
        # joined by a carbon-carbon bond: the largest group of four or more
        foreach o $eth { set adj($o) {} }
        foreach o $eth {
            foreach c $EC($o) {
                foreach j [lindex $nb $c] {
                    if {[info exists OC($j)]} { foreach o2 $OC($j) { if {$o2 != $o} { lappend adj($o) $o2 } } }
                }
            }
        }
        set best {}
        foreach o $eth {
            if {[info exists seen($o)]} continue
            set grp {}; set q [list $o]; set seen($o) 1
            while {[llength $q]} {
                set q [lassign $q a]
                lappend grp $a
                foreach b $adj($a) { if {![info exists seen($b)]} { set seen($b) 1; lappend q $b } }
            }
            if {[llength $grp] > [llength $best]} { set best $grp }
        }
        if {[llength $best] >= 4} {
            set mon $best
            foreach o $best { lappend all $o {*}$EC($o) }
            set all [lsort -integer -unique $all]
        }
    }
    if {[llength $all] && $bonded} {
        # what is left of the lipid without the chain: its largest piece is
        # the body; the others hang at the free end (a methyl, a hydroxyl)
        # and belong to the chain, as the hydrogens of its atoms do
        set inpeg {}
        foreach a $all { dict set inpeg $a 1 }
        set comp {}
        for {set p 0} {$p < $n} {incr p} {
            if {[lindex $hyd $p] || [dict exists $inpeg $p] || [info exists cseen($p)]} continue
            set grp {}; set q [list $p]; set cseen($p) 1
            while {[llength $q]} {
                set q [lassign $q a]
                lappend grp $a
                foreach j [lindex $nb $a] {
                    if {[lindex $hyd $j] || [dict exists $inpeg $j] || [info exists cseen($j)]} continue
                    set cseen($j) 1; lappend q $j
                }
            }
            lappend comp $grp
        }
        set comp [lsort -decreasing -integer -index 0 [lmap g $comp {list [llength $g] $g}]]
        foreach g [lrange $comp 1 end] { foreach a [lindex $g 1] { dict set inpeg $a 1 } }
        foreach a [dict keys $inpeg] { foreach j [lindex $nb $a] { if {[lindex $hyd $j]} { dict set inpeg $j 1 } } }
        set all [lsort -integer [dict keys $inpeg]]
    }
    if {[llength $mon] < 3} { return {{} {}} }
    # a whole lipid cannot be its own PEG chain
    set body 0
    for {set p 0} {$p < $n} {incr p} { if {![lindex $hyd $p] && $p ni $all} { incr body } }
    if {$body < 3} { return {{} {}} }
    # from the link to the free end: through the bonds from the atom of the
    # body nearest to the chain, else in the order of the file
    if {$bonded} {
        set start -1
        foreach p $all {
            foreach j [lindex $nb $p] { if {$j ni $all && ![lindex $hyd $j]} { set start $j; break } }
            if {$start >= 0} break
        }
        if {$start >= 0} {
            lassign [_bfs $u $start] dist
            set mon [lmap x [lsort -integer -index 0 [lmap p $mon {list [lindex $dist $p] $p}]] {lindex $x 1}]
        }
    }
    list $mon $all
}

# The template of a species from one of its lipids (_unit_info u): a dict
#   species model bonded head ends chains {{label keys} ...}
#   order {{label pos name kind keys} ...}
# atoms as keys ("k:name"). Warnings are appended to the caller's list.
# (MembraneView's template, without cations. Since 1.4.0 its PEG chain:
# peg, the monomers' keys from the link to the free end; and charge, the
# net charge the structure gives, heavy, the body's heavy atoms' keys.)
proc ::vmdkit::membrane::_template {u warnvar hnames} {
    variable ionizable
    upvar $warnvar warn
    set n [dict get $u n]
    set keys [dict get $u key]; set names [dict get $u name]
    set bonded [_connected $u]
    set model [_model $u]
    set sp [_species_name [dict get $u resnames]]
    set qnet 0.0
    if {[dict exists $u charge]} { set qnet [::tcl::mathop::+ 0.0 {*}[dict get $u charge]] }
    # a PEG chain is not part of the lipid's body: its atoms are set aside
    # (as the hydrogens are) for the head, the tails and the chains, and the
    # link is the atom of the body the chain is bonded to (MembraneView's)
    lassign [_peg $u $bonded] pegmon pegall
    set link -1
    if {[llength $pegall]} {
        set hyd [dict get $u hyd]
        foreach p $pegall { lset hyd $p 1 }
        set hdeg {}
        foreach l [dict get $u nb] {
            set d 0
            foreach j $l { if {![lindex $hyd $j]} { incr d } }
            lappend hdeg $d
        }
        dict set u hyd $hyd; dict set u hdeg $hdeg
        foreach p $pegall {
            foreach j [lindex [dict get $u nb] $p] { if {![lindex $hyd $j]} { set link $j; break } }
            if {$link >= 0} break
        }
    }
    set hyd [dict get $u hyd]; set hdeg [dict get $u hdeg]; set nb [dict get $u nb]
    # the head: an ionizable lipid's amine; else a known name; else the
    # polar heavy atom farthest (by bonds) from the rest
    set head -1
    set ion 0
    foreach rn [dict get $u resnames] { if {[string toupper $rn] in $ionizable} { set ion 1 } }
    if {$ion} {
        foreach hn {NP N1 N} {
            set p [lsearch -exact $names $hn]
            if {$p >= 0 && ![lindex $hyd $p]} { set head $p; break }
        }
        if {$head < 0 && $model ne "cg"} {
            set ns {}
            for {set p 0} {$p < $n} {incr p} { if {![lindex $hyd $p] && [_el $u $p] eq "N"} { lappend ns $p } }
            if {[llength $ns] == 1} { set head [lindex $ns 0] }
        }
    }
    # a PEG-lipid: its phosphate, else the link to its chain
    if {$head < 0 && $link >= 0} {
        foreach hn {P P1 PO4 PO41 P31 BFO} {
            set p [lsearch -exact $names $hn]
            if {$p >= 0 && ![lindex $hyd $p]} { set head $p; break }
        }
        if {$head < 0} { set head $link }
    }
    if {$head < 0} {
        foreach hn $hnames {
            set p [lsearch -exact $names $hn]
            if {$p >= 0 && ![lindex $hyd $p]} { set head $p; break }
        }
    }
    if {$head < 0 && $bonded} {
        set best -1
        for {set p 0} {$p < $n} {incr p} {
            if {[lindex $hyd $p]} continue
            if {[_el $u $p] ni {O N P S}} continue
            lassign [_bfs $u $p] dist
            set far [::tcl::mathfunc::max {*}$dist]
            if {$far > $best} { set best $far; set head $p }
        }
    }
    if {$head < 0} {
        set head [lsearch -exact -not $hyd 1]
        if {$head < 0} { set head 0 }
        # (beads: a molecule begins with its head, by the convention of the
        # coarse-grained models; a tail bead there is worth a warning)
        if {$model ne "cg" || [regexp {^([CD][0-9]+[A-Z]?|BC[0-9T][0-9])$} [lindex $names $head]]} {
            lappend warn "$sp: no head atom found (looked for [join $hnames {, }]); using [lindex $names $head]"
        }
    }
    # tail ends and chains
    set ends {}; set chains {}
    if {$bonded} {
        lassign [_bfs $u $head] dist par
        set maxd [::tcl::mathfunc::max {*}$dist]
        for {set p 0} {$p < $n} {incr p} {
            if {$p == $head || [lindex $hyd $p] || [lindex $hdeg $p] != 1} continue
            if {[lindex $dist $p] >= max(1, ceil(0.65 * $maxd))} { lappend ends $p }
        }
        if {![llength $ends]} {
            set far [lsearch -exact $dist $maxd]
            if {$far >= 0 && $far != $head} { lappend ends $far }
        }
        if {$model eq "cg"} { set least 3 } else { set least 5 }
        foreach e $ends {
            set ch [_walk_chain $u $e $par $head $model]
            if {[llength $ch] >= $least} { lappend chains $ch }
        }
    } else {
        lassign [_name_chains $u $head] ends chains
    }
    set lab {}
    foreach ch $chains { lappend lab [list [_chain_label $u $ch $model] $ch] }
    set chains [lsort -dictionary -index 0 $lab]
    # order-parameter terms: {label pos name kind atoms}
    set order {}
    if {$model eq "cg"} {
        set order [_cg_bonds $u $head $chains $bonded]
    } else {
        foreach lc $chains {
            lassign $lc cl ch
            if {$model eq "aa"} {
                for {set k 1} {$k < [llength $ch]} {incr k} {
                    set c [lindex $ch $k]
                    set hs {}
                    foreach j [lindex $nb $c] { if {[lindex $hyd $j]} { lappend hs [lindex $keys $j] } }
                    if {[llength $hs]} {
                        lappend order [list $cl [expr {$k + 1}] [lindex $names $c] ch [concat [list [lindex $keys $c]] $hs]]
                    }
                }
            } elseif {$model eq "ua"} {
                # (since 1.3.0) a united-atom CH2 within a chain: its two
                # hydrogens rebuilt from its neighbours, {before CH2 after}
                for {set k 1} {$k < [llength $ch] - 1} {incr k} {
                    set c [lindex $ch $k]
                    if {[lindex $hdeg $c] != 2} continue
                    lappend order [list $cl [expr {$k + 1}] [lindex $names $c] ua \
                        [lmap q [lrange $ch [expr {$k - 1}] [expr {$k + 1}]] {lindex $keys $q}]]
                }
            }
        }
    }
    # (since 1.3.0) the in-plane rotation vector: the first atom of each of
    # the first two chains not in the other (glycerol carbonyls, GL beads),
    # else an atom off the long axis; the headgroup vector P -> N from a
    # phosphate head. (MembraneView's template.)
    set rot {}
    if {[llength $chains] >= 2} {
        set c1 [lindex $chains 0 1]; set c2 [lindex $chains 1 1]
        set a ""; set b ""
        foreach q $c1 { if {$q ni $c2} { set a $q; break } }
        foreach q $c2 { if {$q ni $c1} { set b $q; break } }
        if {$a ne "" && $b ne ""} { set rot [list [lindex $keys $a] [lindex $keys $b]] }
    }
    if {![llength $rot] && [llength $ends]} {
        set off [_off_axis $u $head $ends]
        if {$off >= 0} { set rot [list [lindex $keys $head] [lindex $keys $off]] }
    }
    set hvec {}
    if {[regexp {^(P[0-9]*|PO[0-9]+|BFO)$} [lindex $names $head]]} {
        variable hvec_names
        set best ""
        if {$bonded} { set hd [lindex [_bfs $u $head] 0] }
        foreach hn $hvec_names {
            foreach p [lsearch -all -exact $names $hn] {
                if {$bonded} { set d [lindex $hd $p] } else { set d 1 }
                if {$d > 0 && ($best eq "" || $d < [lindex $best 0])} { set best [list $d $p] }
            }
            if {$best ne ""} break
        }
        if {$best ne ""} { set hvec [list [lindex $keys $head] [lindex $keys [lindex $best 1]]] }
    }
    # (since 1.6.0) the apolar atoms, by which vmdkit::aggregates joins
    # molecules into micelles (MembraneView's _tail)
    set tail [_tail $u $head $chains $bonded]
    dict create species $sp model $model bonded $bonded head [lindex $keys $head] \
        ends [lmap e $ends {lindex $keys $e}] \
        chains [lmap lc $chains {list [lindex $lc 0] [lmap q [lindex $lc 1] {lindex $keys $q}]}] \
        order $order rot $rot hvec $hvec peg [lmap q $pegmon {lindex $keys $q}] charge $qnet \
        heavy [lmap q [lsearch -all -exact $hyd 0] {lindex $keys $q}] \
        tail [lmap q $tail {lindex $keys $q}]
}

# The apolar atoms of a lipid or surfactant (local positions): the atoms of
# its chains; without chains, the beads named like Martini's tail beads
# (C1, C2A, D3B …); else the heavy atoms farther from the head than half
# the farthest one (through bonds, or in space). Since 1.6.0, from
# MembraneView's topo.tcl (_tail), as it is.
proc ::vmdkit::membrane::_tail {u head chains bonded} {
    set out {}
    foreach lc $chains { foreach q [lindex $lc 1] { if {$q ni $out} { lappend out $q } } }
    if {[llength $out]} { return [lsort -integer $out] }
    set names [dict get $u name]; set hyd [dict get $u hyd]
    set p 0
    foreach nm $names {
        if {$p != $head && ![lindex $hyd $p] && [regexp {^([CD][0-9]+[A-Z]?|BC[0-9T][0-9])$} $nm]} { lappend out $p }
        incr p
    }
    if {[llength $out]} { return $out }
    set n [dict get $u n]
    if {$bonded} {
        lassign [_bfs $u $head] dist
    } else {
        set X [dict get $u x]; set Y [dict get $u y]; set Z [dict get $u z]
        set dist {}
        for {set p 0} {$p < $n} {incr p} {
            lappend dist [expr {sqrt(([lindex $X $p] - [lindex $X $head]) ** 2 + ([lindex $Y $p] - [lindex $Y $head]) ** 2 +
                                     ([lindex $Z $p] - [lindex $Z $head]) ** 2)}]
        }
    }
    set far [::tcl::mathfunc::max {*}$dist]
    for {set p 0} {$p < $n} {incr p} {
        if {$p != $head && ![lindex $hyd $p] && [lindex $dist $p] >= 0.5 * $far} { lappend out $p }
    }
    return $out
}

# An atom off a lipid's long axis (head to the tail ends' mean), farthest
# from it between 0.5 and 15 Å; -1 when none. (MembraneView's _off_axis.)
proc ::vmdkit::membrane::_off_axis {u head ends} {
    set X [dict get $u x]; set Y [dict get $u y]; set Z [dict get $u z]; set hyd [dict get $u hyd]
    set hx [lindex $X $head]; set hy [lindex $Y $head]; set hz [lindex $Z $head]
    set ex 0.0; set ey 0.0; set ez 0.0
    foreach e $ends {
        set ex [expr {$ex + [lindex $X $e]}]; set ey [expr {$ey + [lindex $Y $e]}]; set ez [expr {$ez + [lindex $Z $e]}]
    }
    set ne [llength $ends]
    set ax [expr {$ex / $ne - $hx}]; set ay [expr {$ey / $ne - $hy}]; set az [expr {$ez / $ne - $hz}]
    set L [expr {sqrt($ax*$ax + $ay*$ay + $az*$az)}]
    if {$L < 1e-6 || $L > 60} { return -1 }
    set ax [expr {$ax / $L}]; set ay [expr {$ay / $L}]; set az [expr {$az / $L}]
    set best -1; set bd 0.5
    for {set p 0} {$p < [dict get $u n]} {incr p} {
        if {[lindex $hyd $p] || $p == $head} continue
        set vx [expr {[lindex $X $p] - $hx}]; set vy [expr {[lindex $Y $p] - $hy}]; set vz [expr {[lindex $Z $p] - $hz}]
        set t [expr {$vx*$ax + $vy*$ay + $vz*$az}]
        set d [expr {sqrt(max(0.0, $vx*$vx + $vy*$vy + $vz*$vz - $t*$t))}]
        if {$d > $bd && $d < 15} { set bd $d; set best $p }
    }
    return $best
}

# The atoms of a chain from its root (a carbonyl carbon, a glycerol bead)
# to the end atom e, along the path to the head.
proc ::vmdkit::membrane::_walk_chain {u e par head model} {
    set hdeg [dict get $u hdeg]; set carb [dict get $u carbon]; set nb [dict get $u nb]
    set out {}
    set a $e
    while {$a >= 0 && $a != $head} {
        if {$model eq "cg"} {
            lappend out $a
            if {[lindex $hdeg $a] >= 3} break
        } else {
            if {![lindex $carb $a]} break
            if {[lindex $hdeg $a] >= 3} {
                # a carbonyl (or amide, hydroxyl) carbon is the root
                set polar 0
                foreach j [lindex $nb $a] { if {[_el $u $j] in {O N}} { set polar 1 } }
                if {$polar} { lappend out $a }
                break
            }
            lappend out $a
            set polar 0
            foreach j [lindex $nb $a] { if {[_el $u $j] in {O N}} { set polar 1 } }
            if {$polar} break
        }
        set a [lindex $par $a]
    }
    lreverse $out
}

# Without bonds (a coarse-grained .gro): Martini chains by name, C1A..C4A
# after GL1, C1B.. after GL2. Ends: the last bead of each, or the atom
# farthest from the head.
proc ::vmdkit::membrane::_name_chains {u head} {
    set names [dict get $u name]
    array set grp {}
    set p 0
    foreach nm $names {
        if {[regexp {^[CD]([0-9]+)([A-Z])$} $nm -> num let]} {
            lappend grp($let) [list $num $p]
        } elseif {[regexp {^BC([12])([0-9])$} $nm -> let num]} {
            # (SIRAH's chain beads, from its ester beads BE1, BE2)
            lappend grp($let) [list $num $p]
        } elseif {[regexp {^BCT([12])$} $nm -> let]} {
            lappend grp($let) [list 99 $p]
        }
        incr p
    }
    set ends {}; set chains {}
    set roots {A GL1 B GL2 1 BE1 2 BE2}
    foreach let [lsort [array names grp]] {
        set ch [lmap x [lsort -integer -index 0 $grp($let)] {lindex $x 1}]
        set r -1
        if {[dict exists $roots $let]} { set r [lsearch -exact $names [dict get $roots $let]] }
        if {$r >= 0} { set ch [linsert $ch 0 $r] }
        lappend ends [lindex $ch end]
        if {[llength $ch] >= 3} { lappend chains $ch }
    }
    if {![llength $ends]} {
        set X [dict get $u x]; set Y [dict get $u y]; set Z [dict get $u z]
        set best -1; set far -1.0
        for {set p 0} {$p < [dict get $u n]} {incr p} {
            set d [expr {pow([lindex $X $p] - [lindex $X $head], 2) + pow([lindex $Y $p] - [lindex $Y $head], 2) +
                         pow([lindex $Z $p] - [lindex $Z $head], 2)}]
            if {$d > $far} { set far $d; set best $p }
        }
        if {$best >= 0 && $best != $head} { lappend ends $best }
    }
    list $ends $chains
}

proc ::vmdkit::membrane::_chain_label {u ch model} {
    set names [dict get $u name]
    set root [lindex $names [lindex $ch 0]]
    set end [lindex $names [lindex $ch end]]
    if {$model eq "cg"} {
        if {[regexp {^[CD][0-9]+([A-Z])$} $end -> let]} { return "tail $let" }
        # (since 1.3.0) SIRAH: the chain on the first ester bead is sn-1;
        # the tails of a lipid made of fragments share their bead names (a
        # sphingolipid has no ester beads: its chains are numbered)
        foreach q $ch { if {[regexp {^BE([12])$} [lindex $names $q] -> k]} { return "sn-$k" } }
        if {[regexp {^BCT([12])$} $end -> k]} { return "chain $k" }
        return "tail $end"
    }
    switch -- $root {
        C31 { return "sn-1" }
        C21 { return "sn-2" }
    }
    if {[llength [dict get $u resnames]] > 1} {
        set k [lindex [split [lindex [dict get $u key] [lindex $ch end]] :] 0]
        return "[lindex [dict get $u resnames] $k] chain"
    }
    return "chain $root"
}

# Coarse-grained order terms: every bond on the paths from the head to the
# chain ends, and the head's other neighbours (NC3–PO4), labelled "A-B".
proc ::vmdkit::membrane::_cg_bonds {u head chains bonded} {
    set keys [dict get $u key]; set names [dict get $u name]; set nb [dict get $u nb]
    set pairs {}
    if {$bonded} {
        lassign [_bfs $u $head] dist par
        foreach j [lindex $nb $head] {
            if {[llength [lindex $nb $j]] == 1} { lappend pairs [list $j $head] }
        }
        foreach lc $chains {
            set path {}
            set a [lindex $lc 1 end]
            while {$a >= 0} { set path [linsert $path 0 $a]; set a [lindex $par $a] }
            for {set i 0} {$i < [llength $path] - 1} {incr i} {
                lappend pairs [list [lindex $path $i] [lindex $path [expr {$i + 1}]]]
            }
        }
    } else {
        foreach lc $chains {
            set ch [lindex $lc 1]
            for {set i 0} {$i < [llength $ch] - 1} {incr i} {
                lappend pairs [list [lindex $ch $i] [lindex $ch [expr {$i + 1}]]]
            }
        }
    }
    set out {}; set seen {}
    set pos 1
    foreach pr $pairs {
        lassign $pr a b
        set k [lsort -integer $pr]
        if {$k in $seen} continue
        lappend seen $k
        lappend out [list bonds $pos "[lindex $names $a]-[lindex $names $b]" bond [list [lindex $keys $a] [lindex $keys $b]]]
        incr pos
    }
    return $out
}

# 1 when every atom key a template needs is among keys.
proc ::vmdkit::membrane::_fits {t keys} {
    set need [concat [list [dict get $t head]] [dict get $t ends] [dict get $t rot] [dict get $t hvec] [dict get $t peg]]
    foreach lc [dict get $t chains] { lappend need {*}[lindex $lc 1] }
    foreach o [dict get $t order] { lappend need {*}[lindex $o 4] }
    foreach q $need { if {$q ni $keys} { return 0 } }
    return 1
}

#---------------------------------------------------------------------------
# lipids
#---------------------------------------------------------------------------

proc ::vmdkit::membrane::lipids {m text args} {
    set call "vmdkit membrane lipids"
    variable head_names
    set o [::vmdkit::opts MEMBRANE $call [list -heads $head_names -units auto -frame 0 -names joined] $args]
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    if {[string trim $text] eq ""} { _fail VALUE $call "the atom selection is empty" }
    set mode [dict get $o -units]
    if {$mode ni {auto residue fragment}} { _fail USAGE $call "-units is auto, residue or fragment, not \"$mode\"" }
    set hnames [dict get $o -heads]
    if {[catch {llength $hnames} nh] || $nh == 0} { _fail USAGE $call "-heads is a list of atom names, not \"$hnames\"" }
    set naming [dict get $o -names]
    if {$naming ni {joined common}} { _fail USAGE $call "-names is joined or common, not \"$naming\"" }
    set f [::vmdkit::vmd::check_frame $m [dict get $o -frame]]
    ::vmdkit::vmd::scope {
        if {[catch {::vmdkit::vmd::sel $m $text} S]} {
            _fail VALUE $call "invalid atom selection \"$text\": [_bare $S]"
        }
        set result [_detect $call $m $text $mode $f $hnames $naming]
    }
    return $result
}

proc ::vmdkit::membrane::_detect {call m text mode f hnames {naming joined}} {
    lassign [_units $call $m $text $mode] mode units small
    set warn {}
    if {$small} { lappend warn "$small molecules of one or two atoms in the selection were left out (not lipids)" }
    set species {}
    array set tmpl {}
    array set count {}
    set lipids {}
    set slots {}
    array set slotid {}
    set all [::vmdkit::vmd::sel $m $text]
    foreach i [$all get index] nm [$all get name] rn [$all get resname] \
            rid [$all get resid] sg [$all get segname] chn [$all get chain] ins [$all get insertion] {
        set A($i) [list $nm "$rid|$rn" $rn $rid $sg $chn [string trim $ins]]
    }
    foreach atoms $units {
        set ro {}; set rnl {}; set keys {}
        array unset seenkey
        set dup 0
        foreach i $atoms {
            lassign $A($i) nm rs rn
            set q [lsearch -exact $ro $rs]
            if {$q < 0} { lappend ro $rs; lappend rnl $rn; set q [expr {[llength $ro] - 1}] }
            set key "$q:$nm"
            if {[info exists seenkey($key)]} { set key "$key#[incr seenkey($key)]"; set dup 1 } else { set seenkey($key) 1 }
            lappend keys $key
        }
        if {$naming eq "common"} { set sp [_common_name $rnl] } else { set sp [_species_name $rnl] }
        set sig "$sp|[llength $atoms]"
        if {![info exists tmpl($sig)] || ![_fits $tmpl($sig) $keys]} {
            set u [_unit_info $m $atoms $f]
            set t [_template $u warn $hnames]
            if {[info exists tmpl($sig)]} { lappend warn "$sp: lipids with different atoms; each variant has its own template" }
            set tmpl($sig) $t
            if {$sp ni $species} { lappend species $sp; set count($sp) 0; set tsp($sp) $t }
        }
        set t $tmpl($sig)
        if {$dup} { lappend warn "$sp: atoms of the same name in a lipid; they are matched by their order" }
        if {![llength [dict get $t ends]]} {
            lappend warn "$sp: no tail found; left out (not a lipid?)"
            continue
        }
        set K {}
        foreach i $atoms kk $keys { dict set K $kk $i }
        set chains {}
        foreach lc [dict get $t chains] { lappend chains [lmap q [lindex $lc 1] {dict get $K $q}] }
        set ord {}
        foreach ot [dict get $t order] {
            lassign $ot cl pos name kind ak
            set sk "$sp|$cl|$pos"
            if {![info exists slotid($sk)]} {
                set slotid($sk) [llength $slots]
                lappend slots [list $sp $cl $pos $name $kind]
            }
            lappend ord [list $slotid($sk) $kind [lmap q $ak {dict get $K $q}]]
        }
        lassign $A([lindex $atoms 0]) - - rn rid sg chn ins
        lappend lipids [dict create species $sp resname $rn resid $rid segname $sg chain $chn \
            atoms $atoms head [dict get $K [dict get $t head]] \
            ends [lmap q [dict get $t ends] {dict get $K $q}] \
            chains $chains order $ord insertion $ins \
            rot [lmap q [dict get $t rot] {dict get $K $q}] \
            hvec [lmap q [dict get $t hvec] {dict get $K $q}] \
            peg [lmap q [dict get $t peg] {dict get $K $q}] \
            heavy [lmap q [dict get $t heavy] {dict get $K $q}] \
            tail [lmap q [dict get $t tail] {dict get $K $q}]]
        incr count($sp)
    }
    if {![llength $lipids]} { _fail VALUE $call "selection \"$text\" holds no lipid with a tail" }
    set kept {}
    foreach sp $species { if {$count($sp)} { lappend kept $sp } }
    set counts {}; set models {}; set heads {}; set chs {}; set charges {}; set pegs {}; set heavy {}
    foreach sp $kept {
        set t $tsp($sp)
        dict set counts $sp $count($sp)
        dict set models $sp [dict get $t model]
        dict set heads $sp [lindex [split [dict get $t head] :] 1]
        dict set chs $sp [lmap lc [dict get $t chains] {list [lindex $lc 0] [llength [lindex $lc 1]]}]
        dict set charges $sp [dict get $t charge]
        dict set pegs $sp [llength [dict get $t peg]]
        dict set heavy $sp [lsort [lmap k [dict get $t heavy] {lindex [split $k :] 1}]]
    }
    dict create units $mode species $kept counts $counts models $models heads $heads chains $chs \
        slots $slots lipids $lipids warnings [lsort -unique $warn] charges $charges pegs $pegs heavy $heavy
}

# The lipids dict checked enough to be used.
proc ::vmdkit::membrane::_check_lipids {call lip} {
    if {[catch {dict size $lip}] || ![dict exists $lip lipids] || ![dict exists $lip slots] || ![dict exists $lip species]} {
        _fail VALUE $call "not the lipids of a membrane (vmdkit membrane lipids gives them)"
    }
    if {![llength [dict get $lip lipids]]} { _fail VALUE $call "no lipids" }
}

#---------------------------------------------------------------------------
# Charge families and cationic lipids (MembraneView's topo.tcl families and
# is_cationic, since 1.4.0)
#---------------------------------------------------------------------------

# The species of the lipids that are two charge states of one lipid (an
# ionizable lipid, neutral and protonated): a dict  family -> {neutral
# protonated}, a family named by its neutral species. -pairs auto: by name
# (NAME and NAMEH; the pairs of charge_pairs), or, when the structure gives
# charges, two species of as many heavy atoms (eight or more), whose names
# differ in one at most and whose net charges differ by one. none: none.
# Else the families given, {name {neutral protonated} ...}.
proc ::vmdkit::membrane::families {lip args} {
    set call "vmdkit membrane families"
    variable charge_pairs
    set o [::vmdkit::opts MEMBRANE $call {-pairs auto} $args]
    _check_lipids $call $lip
    set sps [dict get $lip species]
    set pairs [dict get $o -pairs]
    if {$pairs eq "none"} { return {} }
    if {$pairs ne "auto"} {
        if {[catch {dict size $pairs} np] || $np == 0} {
            _fail USAGE $call "-pairs is auto, none, or {name {neutral protonated} ...}, not \"$pairs\""
        }
        dict for {name pair} $pairs {
            if {[catch {llength $pair} k] || $k != 2 || [lindex $pair 0] eq [lindex $pair 1]} {
                _fail USAGE $call "a family is a name and two species, the neutral one first (\"$name\": \"$pair\")"
            }
            foreach x $pair {
                if {$x ni $sps} { _fail VALUE $call "family \"$name\": the lipids have no species \"$x\" ([join $sps {, }])" }
            }
        }
        return $pairs
    }
    set out {}; set used {}
    foreach a $sps {
        foreach b $sps {
            if {$a eq $b || $a in $used || $b in $used} continue
            set pair 0
            if {[string toupper $b] eq "[string toupper $a]H"} { set pair 1 }
            foreach {x y} $charge_pairs { if {[string toupper $a] eq $x && [string toupper $b] eq $y} { set pair 1 } }
            if {!$pair && [dict exists $lip charges $a] && [dict exists $lip charges $b] &&
                    [dict exists $lip heavy $a] && [dict exists $lip heavy $b]} {
                set dq [expr {[dict get $lip charges $b] - [dict get $lip charges $a]}]
                set ha [dict get $lip heavy $a]; set hb [dict get $lip heavy $b]
                if {abs($dq - 1.0) < 0.2 && [llength $ha] == [llength $hb] && [llength $ha] >= 8} {
                    set diff 0
                    foreach nm $ha { if {$nm ni $hb} { incr diff } }
                    if {$diff <= 1} { set pair 1 }
                }
            }
            if {$pair} { dict set out $a [list $a $b]; lappend used $a $b }
        }
    }
    return $out
}

# 1 when species sp of the lipids is cationic (its head carries a positive
# charge), else 0: by its net charge when the structure gives charges (above
# +0.5: 1; below -0.5: 0); else by its name (an ionizable lipid named as
# protonated) or its head bead (NP, Martini 3's protonated amine).
proc ::vmdkit::membrane::cationic {lip sp} {
    set call "vmdkit membrane cationic"
    variable ionizable; variable protonated
    _check_lipids $call $lip
    if {$sp ni [dict get $lip species]} {
        _fail VALUE $call "the lipids have no species \"$sp\" ([join [dict get $lip species] {, }])"
    }
    set q 0.0
    if {[dict exists $lip charges $sp]} { set q [dict get $lip charges $sp] }
    if {$q > 0.5} { return 1 }
    if {$q < -0.5} { return 0 }
    set r [string toupper $sp]
    if {$r in $protonated || ($r in $ionizable && [string index $r end] eq "H")} { return 1 }
    if {[dict exists $lip heads $sp] && [dict get $lip heads $sp] eq "NP"} { return 1 }
    return 0
}

#---------------------------------------------------------------------------
# The normal
#---------------------------------------------------------------------------

proc ::vmdkit::membrane::normal {m lip args} {
    set call "vmdkit membrane normal"
    set o [::vmdkit::opts MEMBRANE $call {-frame 0} $args]
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    _check_lipids $call $lip
    set f [::vmdkit::vmd::check_frame $m [dict get $o -frame]]
    ::vmdkit::vmd::scope {
        set heads [lmap L [dict get $lip lipids] {dict get $L head}]
        set S [::vmdkit::vmd::sel $m [::vmdkit::vmd::index_text $heads] -frame $f]
        lassign [molinfo $m get {a b c alpha beta gamma} frame $f] La Lb Lc al be ga
        # (a box whose sides are not all at right angles: its third side,
        # along z, is the only axis it repeats along)
        set axes {x y z}
        if {[_oblique $al $be $ga]} { set axes z }
        set X [$S get x]; set Y [$S get y]; set Z [$S get z]
        set result [_layers $X $Y $Z $La $Lb $Lc $axes]
        # (since 1.3.0) heads in two layers nowhere along a whole axis (a
        # membrane that waves: score below 3) may be in two layers in every
        # part of the plane: the score of each cell of about 20 Å, when the
        # heads fill at least 80 % of the cells, as a membrane does and
        # micelles do not. It is taken only when it names another axis with
        # a score of 3 or more: wherever 1.2.0's axis is right, its answer
        # (axis and score) is kept.
        if {[lindex $result 1] < 3.0 && !([_oblique $al $be $ga])} {
            set loc [_layers_local $X $Y $Z $La $Lb $Lc $axes 20.0]
            if {[lindex $loc 1] >= 3.0 && [lindex $loc 0] ne [lindex $result 0]} { set result $loc }
        }
    }
    return $result
}

# {axis score} from the cells of the plane across each axis: each cell of
# about `cell` Å with 4 heads or more scored as _layers scores the whole
# box (0 when its heads are not in two layers of a quarter each at least),
# the axis's score the median of its cells', when 80 % of its cells hold 4
# heads or more (else 0).
proc ::vmdkit::membrane::_layers_local {X Y Z La Lb Lc axes cell} {
    set best z; set bestscore 0.0
    set V [dict create x $X y $Y z $Z]
    set Ls [dict create x $La y $Lb z $Lc]
    foreach ax {x y z} {
        if {$ax ni $axes} continue
        set L [dict get $Ls $ax]
        lassign [dict get {x {y z} y {z x} z {x y}} $ax] u v
        set Lu [dict get $Ls $u]; set Lv [dict get $Ls $v]
        if {!($L > 0) || !($Lu > 0) || !($Lv > 0)} continue
        set nu [expr {max(1, int($Lu / $cell))}]; set nv [expr {max(1, int($Lv / $cell))}]
        array unset C
        foreach a [dict get $V $u] b [dict get $V $v] q [dict get $V $ax] {
            set ia [expr {min($nu - 1, int(($a - $Lu * floor($a / $Lu)) / $Lu * $nu))}]
            set ib [expr {min($nv - 1, int(($b - $Lv * floor($b / $Lv)) / $Lv * $nv))}]
            lappend C($ia,$ib) $q
        }
        set scores {}; set full 0
        foreach k [array names C] {
            if {[llength $C($k)] < 4} continue
            incr full
            lappend scores [_layer_score $C($k) $L]
        }
        if {$full < 0.8 * $nu * $nv || ![llength $scores]} continue
        set scores [lsort -real $scores]
        set n [llength $scores]
        if {$n % 2} { set med [lindex $scores [expr {$n / 2}]] } else {
            set med [expr {0.5 * ([lindex $scores [expr {$n / 2 - 1}]] + [lindex $scores [expr {$n / 2}]])}]
        }
        if {$med > $bestscore} { set bestscore $med; set best $ax }
    }
    list $best $bestscore
}
# The two-layer score of positions along an axis of a periodic box of side
# L (0 when either layer holds less than a quarter of them): _layers'
# arithmetic for one axis.
proc ::vmdkit::membrane::_layer_score {v L} {
    set n [llength $v]
    set k [expr {6.283185307179586 / $L}]
    set c 0.0; set s 0.0
    foreach q $v { set c [expr {$c + cos($k * $q)}]; set s [expr {$s + sin($k * $q)}] }
    set ctr [expr {atan2($s, $c) / $k}]
    set lo {}; set hi {}
    foreach q $v {
        set d [expr {($q - $ctr) - $L * round(($q - $ctr) / $L)}]
        if {$d < 0} { lappend lo $d } else { lappend hi $d }
    }
    if {[llength $lo] < 0.25 * $n || [llength $hi] < 0.25 * $n} { return 0.0 }
    lassign [_msd $lo] mlo slo
    lassign [_msd $hi] mhi shi
    expr {($mhi - $mlo) / max(0.5, $slo + $shi)}
}

# {axis score}: the axis along which the heads split best into two layers,
# through the periodic box (positions from the heads' circular mean along
# each axis, split by sign; separation over spread: a bilayer ~5 and more,
# heads on spheres ~1.7). Score 0 with fewer than 8 heads.
# (MembraneView's layer_score.)
proc ::vmdkit::membrane::_layers {X Y Z La Lb Lc {axes {x y z}}} {
    set n [llength $X]
    if {$n < 8} { return {z 0.0} }
    set best z; set bestscore 0.0
    foreach ax {x y z} v [list $X $Y $Z] L [list $La $Lb $Lc] {
        if {$ax ni $axes} continue
        if {$L > 0} {
            set k [expr {6.283185307179586 / $L}]
            set c 0.0; set s 0.0
            foreach q $v { set c [expr {$c + cos($k * $q)}]; set s [expr {$s + sin($k * $q)}] }
            set ctr [expr {atan2($s, $c) / $k}]
            set d [lmap q $v {expr {($q - $ctr) - $L * round(($q - $ctr) / $L)}}]
        } else {
            set ctr [expr {[::tcl::mathop::+ {*}$v] / double($n)}]
            set d [lmap q $v {expr {$q - $ctr}}]
        }
        set lo {}; set hi {}
        foreach q $d { if {$q < 0} { lappend lo $q } else { lappend hi $q } }
        if {[llength $lo] < 0.25 * $n || [llength $hi] < 0.25 * $n} continue
        lassign [_msd $lo] mlo slo
        lassign [_msd $hi] mhi shi
        set score [expr {($mhi - $mlo) / max(0.5, $slo + $shi)}]
        if {$score > $bestscore} { set bestscore $score; set best $ax }
    }
    list $best $bestscore
}
# 1 when a box's angles are not all 90 degrees (within 1e-3).
proc ::vmdkit::membrane::_oblique {al be ga} {
    foreach v [list $al $be $ga] {
        if {[::vmdkit::num::isnum $v] && abs($v - 90.0) > 1e-3} { return 1 }
    }
    return 0
}
proc ::vmdkit::membrane::_msd {v} {
    set n [llength $v]
    set mean [expr {[::tcl::mathop::+ {*}$v] / double($n)}]
    set s 0.0
    foreach q $v { set s [expr {$s + ($q - $mean) * ($q - $mean)}] }
    list $mean [expr {sqrt($s / max(1, $n))}]
}

#---------------------------------------------------------------------------
# analyse: the frames
#---------------------------------------------------------------------------

proc ::vmdkit::membrane::analyse {m lip args} {
    set call "vmdkit membrane analyse"
    variable analyses; variable defaults
    set o [::vmdkit::opts MEMBRANE $call {-frames {} -normal auto -leaflets local -midcell 20.0 -midzone 5.0
        -what {} -progress "" -protein "" -protref auto -slab 25.0 -rmax 30.0 -pairs {} -compact 0
        -dbin 0.5 -groups {} -dref global -smooth auto -nbr_radius 10.0 -pair_xy 6.0 -vor_every 1 -surf_every 1
        -contact_cut auto -hb_cut 3.5 -hb_angle 30.0 -sb_cut 4.0 -map_atoms head} $args]
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    # (since 1.6.0) the maps' mapping atoms
    set mapspec [_check_map_atoms $call [dict get $o -map_atoms]]
    _check_lipids $call $lip
    set what [dict get $o -what]
    if {[catch {llength $what}]} { _fail USAGE $call "-what is a list of analyses, not \"$what\"" }
    if {![llength $what]} { set what $defaults }
    foreach w $what {
        if {$w ni $analyses} { _fail USAGE $call "there is no analysis \"$w\"; the analyses are [join $analyses {, }]" }
    }
    set normal [dict get $o -normal]
    if {$normal ni {auto x y z}} { _fail USAGE $call "-normal is auto, x, y or z, not \"$normal\"" }
    set lmode [dict get $o -leaflets]
    if {$lmode ni {local global}} { _fail USAGE $call "-leaflets is local or global, not \"$lmode\"" }
    foreach k {-midcell -midzone -slab -rmax} {
        set v [dict get $o $k]
        if {![::vmdkit::num::isnum $v] || $v <= 0 || $v > 1000} {
            _fail USAGE $call "$k is a length in Å, more than 0 and at most 1000, not \"$v\""
        }
        dict set o $k [expr {double([::vmdkit::num::dec $v])}]
    }
    set compact [dict get $o -compact]
    if {$compact ni {0 1}} { _fail USAGE $call "-compact is 0 or 1, not \"$compact\"" }
    # (since 1.3.0: the density profiles and the leaflets' surfaces)
    set extra [_check_extra $call $o]
    # (since 1.6.0) the contacts' options, through the pass's extra options
    set extra [dict merge $extra [_check_contacts $call $o]]
    set pairs [_check_pairs $call [dict get $o -pairs]]
    set ptext [string trim [dict get $o -protein]]
    set pref [string trim [dict get $o -protref]]
    # (since 1.5.0) the neighbours, the pair thickness, every n-th frame;
    # -protein auto
    set every [_check_every $call $o]
    set pauto ""
    if {$ptext eq "auto"} {
        ::vmdkit::vmd::scope { set pauto [_protein_auto $m $lip $pref] }
        if {[llength $pauto]} {
            lassign $pauto ptext pref
        } elseif {"protein" in $what} {
            _fail VALUE $call "-protein auto: molecule $m has no protein (or nucleic acid) outside the lipids"
        } else {
            set ptext ""
        }
    }
    if {"protein" in $what && $ptext eq ""} {
        _fail USAGE $call "the analysis \"protein\" needs the protein's atoms (-protein, a selection)"
    }
    set frames [dict get $o -frames]
    if {[catch {llength $frames}]} { _fail USAGE $call "-frames is a list of frames, not \"$frames\"" }
    set nf [molinfo $m get numframes]
    if {![llength $frames]} {
        if {$nf == 0} { _fail VALUE $call "molecule $m has no frames" }
        for {set f 0} {$f < $nf} {incr f} { lappend frames $f }
    } else {
        set frames [lmap f $frames {::vmdkit::vmd::check_frame $m $f}]
    }
    set score ""
    if {$normal eq "auto"} {
        lassign [normal $m $lip -frame [lindex $frames 0]] normal score
    }
    ::vmdkit::vmd::scope {
        set prot [_protein_atoms $call $m $lip $ptext $pref]
        set mapat {}
        if {$mapspec ne "head"} { lassign [_map_atoms $m $lip $mapspec] mapat mapnames mapwarn }
        set rec [_pass $call $m $lip $frames $normal $lmode [dict get $o -midcell] [dict get $o -midzone] \
            $what [dict get $o -progress] $prot [dict get $o -slab] [dict get $o -rmax] $pairs $compact $extra $ptext $every $mapat]
    }
    if {[llength $mapat]} {
        set mo {}
        set i 0
        foreach ids $mapat { foreach a $ids { lappend mo $i }; incr i }
        dict set rec map_owner $mo
        dict set rec map_names $mapnames
        dict set rec map_warnings $mapwarn
    }
    dict set rec normal $normal
    dict set rec score $score
    if {$pauto ne ""} { set ptext auto; set pref [dict get $o -protref] }
    dict set rec options [dict create -leaflets $lmode -midcell [dict get $o -midcell] -midzone [dict get $o -midzone] \
        -protein $ptext -protref $pref -slab [dict get $o -slab] -rmax [dict get $o -rmax] -pairs $pairs -compact $compact]
    # (since 1.3.0: added options, kept when the profiles or surfaces were asked for)
    if {"density" in $what || "surface" in $what} {
        foreach k {-dbin -groups -dref -smooth} { dict set rec options $k [dict get $extra $k] }
    }
    # (since 1.5.0: kept when asked for)
    _note_every rec $what $every
    # (since 1.6.0: the contacts' options, kept when asked for)
    if {"contacts" in $what} { foreach k {-contact_cut -hb_cut -hb_angle -sb_cut} { dict set rec options $k [dict get $extra $k] } }
    if {$mapspec ne "head"} { dict set rec options -map_atoms $mapspec }
    if {$pauto ne ""} { dict set rec protein_selection $pauto }
    return $rec
}

# -pairs checked: {label atom atom} each, at most 8, labels told apart.
# (MembraneView's lipid_pairs.)
proc ::vmdkit::membrane::_check_pairs {call pairs} {
    if {[catch {llength $pairs} n]} { _fail USAGE $call "-pairs is a list of pairs (a label, then two atom names), not \"$pairs\"" }
    if {$n > 8} { _fail USAGE $call "-pairs: at most 8 pairs, not $n" }
    set seen {}
    foreach pr $pairs {
        if {[catch {llength $pr} k] || $k != 3} { _fail USAGE $call "-pairs: each is a label, then two atom names, not \"$pr\"" }
        lassign $pr lab a b
        if {![regexp {^[A-Za-z0-9_+-]{1,16}$} $lab] || $lab in $seen} {
            _fail USAGE $call "-pairs: \"$lab\" is not a label (letters, digits, _ + -; each once)"
        }
        if {![regexp {^[A-Za-z0-9'*_+-]{1,8}$} $a] || ![regexp {^[A-Za-z0-9'*_+-]{1,8}$} $b] || $a eq $b} {
            _fail USAGE $call "-pairs: \"$a\" and \"$b\" are not two atom names"
        }
        lappend seen $lab
    }
    return $pairs
}

# The protein's reference atoms (indices), not the lipids'; "" when no
# protein was given. Its reference atoms: -protref (auto: CA, BB, GC, the
# alpha carbons and backbone beads), else every atom of it.
# (MembraneView's protein_selections.)
proc ::vmdkit::membrane::_protein_atoms {call m lip ptext pref} {
    if {$ptext eq ""} { return "" }
    set own {}
    foreach L [dict get $lip lipids] { lappend own {*}[dict get $L atoms] }
    if {[catch {::vmdkit::vmd::sel $m $ptext} P]} { _fail VALUE $call "invalid protein selection \"$ptext\": [_bare $P]" }
    set idx {}
    foreach i [$P get index] { set mine($i) 1 }
    foreach i $own { unset -nocomplain mine($i) }
    set idx [lsort -integer [array names mine]]
    if {![llength $idx]} { _fail VALUE $call "the protein selection \"$ptext\" holds no atom outside the lipids" }
    if {$pref eq "auto"} { set pref "name CA BB GC" }
    if {[catch {::vmdkit::vmd::sel $m "([::vmdkit::vmd::index_text $idx]) and ($pref)"} R]} {
        _fail VALUE $call "invalid protein reference selection \"$pref\": [_bare $R]"
    }
    set ref [$R get index]
    if {![llength $ref]} { set ref $idx }
    return $ref
}

# The box of frame f along the in-plane axes p q and the normal n:
# {Lp Lq Ln γ}, γ 90.0 for a rectangular box. Refused when it has no
# in-plane sides; when its third side is not at right angles to the other
# two (α, β); when a and b are not at right angles (γ) and the normal is
# not along z. (MembraneView warns then, "the box is not rectangular …:
# areas, maps and distances assume a rectangular box", and computes as if
# it were.)
proc ::vmdkit::membrane::_box {call m f p q n} {
    lassign [molinfo $m get {a b c alpha beta gamma} frame $f] a b c al be ga
    foreach v [list $a $b $c $al $be $ga] {
        if {![::vmdkit::num::isnum $v]} { _fail VALUE $call "frame $f: the box is not numbers ($a $b $c $al $be $ga)" }
    }
    set L [dict create x $a y $b z $c]
    set Lp [dict get $L $p]; set Lq [dict get $L $q]; set Ln [dict get $L $n]
    if {!($Lp > 1.0) || !($Lq > 1.0)} {
        _fail VALUE $call "frame $f has no periodic box in the membrane's plane ($p $Lp, $q $Lq Å): the leaflets' areas need one"
    }
    foreach v [list $Lp $Lq $Ln] {
        if {$v > 1e6} { _fail VALUE $call "frame $f: a box side of $v Å is not a simulation's" }
    }
    # (VMD's box: a along x, b in the xy plane at γ from a, c at β from a
    # and α from b. The membrane's plane may be oblique, a hexagonal box's
    # 120 or 60 degrees, when c is at right angles to it: the normal along z)
    foreach v [list $al $be] nm {alpha beta} {
        if {abs($v - 90.0) > 1e-3} {
            _fail VALUE $call "frame $f: the box's $nm is $v degrees: its third side must be at right angles to the other two (α and β 90 degrees)"
        }
    }
    set g 90.0
    if {abs($ga - 90.0) > 1e-3} {
        if {$n ne "z"} {
            _fail VALUE $call "frame $f: the box's sides a and b make γ = $ga degrees: a box not rectangular needs the membrane's normal along z (its third side)"
        }
        if {!($ga > 0.0 && $ga < 180.0) || abs(sin($ga * 0.017453292519943295)) < 1e-3} {
            _fail VALUE $call "frame $f: the box's γ of $ga degrees makes no cell"
        }
        set g [expr {double($ga)}]
    }
    if {!($Ln > 0)} { set Ln 0.0 }
    list [expr {double($Lp)}] [expr {double($Lq)}] [expr {double($Ln)}] $g
}

# The oblique cell in the plane, for a box whose sides a and b make the
# angle g (degrees): {a bx by b Ln lim2}, B = (bx, by) = b (cos g, sin g),
# lim2 the square of half the shortest of its lattice's vectors (a
# displacement shorter than that is its own nearest image); "" for a
# rectangular box (g 90), whose code is the rectangular one, unchanged.
proc ::vmdkit::membrane::_cell {a b Ln g} {
    if {$g == 90.0} { return "" }
    set r [expr {$g * 0.017453292519943295}]
    set bx [expr {$b * cos($r)}]; set by [expr {$b * sin($r)}]
    set l2 [expr {min($a * $a, $b * $b, ($a + $bx) ** 2 + $by * $by, ($a - $bx) ** 2 + $by * $by)}]
    list $a $bx $by $b $Ln [expr {0.25 * $l2 * (1.0 - 1e-12)}]
}

proc ::vmdkit::membrane::_axes {n} {
    dict get {z {x y z} x {y z x} y {z x y}} $n
}

# Every frame: the records. The atoms used (heads, tail ends, order terms;
# with the analyses that need them the headgroup vectors, the chains' ends,
# every atom of the lipids) are one selection; positions in its coordinate
# lists. The protein's reference atoms (prot) are another.
proc ::vmdkit::membrane::_pass {call m lip frames normal lmode midcell midzone what progress {prot ""} {slab 25.0} {rmax 30.0} {pairs {}} {compact 0} {extra {}} {ptext ""} {every {}} {mapat {}}} {
    lassign [_axes $normal] ap aq an
    set L [dict get $lip lipids]
    set slots [dict get $lip slots]
    set nslot [llength $slots]
    set wv [expr {"voronoi" in $what}]
    set wo [expr {"order" in $what}]
    set wt [expr {"tilt" in $what}]
    set wh [expr {"heads" in $what}]
    set wr [expr {"orientation" in $what}]
    set wg [expr {"geometry" in $what}]
    set wp [expr {"protein" in $what}]
    # (since 1.5.0) the neighbours and pair thickness; Voronoi and surfaces
    # every n-th frame
    if {![llength $every]} { set every [dict create -nbr_radius 10.0 -pair_xy 6.0 -vor_every 1 -surf_every 1] }
    set wn [expr {"neighbours" in $what}]
    set wpt [expr {"pair_thickness" in $what}]
    set vev [dict get $every -vor_every]; set sev [dict get $every -surf_every]
    set U {}
    foreach l $L {
        lappend U [dict get $l head] {*}[dict get $l ends]
        # (since 1.6.0: the order's atoms only when it is asked, as
        # MembraneView reads them; the same numbers)
        if {$wo} { foreach t [dict get $l order] { lappend U {*}[lindex $t 2] } }
        if {$wr} { lappend U {*}[_dget $l hvec] {*}[_chain_ends $l] }
        if {$wg} { lappend U {*}[dict get $l atoms] }
    }
    # (since 1.6.0) the maps' mapping atoms
    set wm [llength $mapat]
    foreach ids $mapat { lappend U {*}$ids }
    set U [lsort -integer -unique $U]
    set k 0
    foreach i $U { set pos($i) $k; incr k }
    set S [::vmdkit::vmd::sel $m [::vmdkit::vmd::index_text $U]]
    set names [$S get name]
    set HP {}; set EP {}; set OT {}; set thickflag {}; set VP {}; set CP {}
    foreach l $L {
        set h $pos([dict get $l head])
        lappend HP $h
        lappend EP [lmap e [dict get $l ends] {set pos($e)}]
        if {$wo} { lappend OT [lmap t [dict get $l order] {list [lindex $t 0] [lindex $t 1] [lmap e [lindex $t 2] {set pos($e)}]}] }
        lappend thickflag [regexp {^(P[0-9]*|PO[0-9]+|BFO)$} [lindex $names $h]]
        if {$wr} {
            lappend VP [lmap e [_dget $l hvec] {set pos($e)}]
            lappend CP [lmap e [_chain_ends $l] {set pos($e)}]
        }
    }
    set MP {}
    if {$wm} { set MP [lmap a [concat {*}$mapat] {set pos($a)}] }
    # the P–P thickness: the lipids whose head is a phosphate (all of them
    # when none is)
    if {[::tcl::mathop::+ 0 {*}$thickflag] == 0} { set thickflag [lrepeat [llength $L] 1] }
    if {$wg} { lassign [_geometry_plan $S $L [array get pos] $pairs] GA GM GC GP }
    set PS ""
    if {$prot ne ""} { set PS [::vmdkit::vmd::sel $m [::vmdkit::vmd::index_text $prot]] }
    # (since 1.3.0) the density profiles: their groups, the atoms' classes
    # and the bins (from the first frame's height along the normal); the
    # leaflets' surfaces, also for profiles from the local midplane
    set wd [expr {"density" in $what}]
    set ws [expr {"surface" in $what}]
    set dlocal 0; set smooth auto
    if {[llength $extra]} {
        set dlocal [expr {$wd && [dict get $extra -dref] eq "local"}]
        set smooth [dict get $extra -smooth]
    }
    if {$wd} {
        lassign [_box $call $m [lindex $frames 0] $ap $aq $an] - - Ln0
        if {!($Ln0 > 0)} {
            _fail VALUE $call "frame [lindex $frames 0]: the density profiles need the box's side along the normal ($an), and the box has none"
        }
        set dgroups [_dgroups $call $m $lip $ptext [dict get $extra -groups]]
        set dnb [expr {max(20, int(round($Ln0 / [dict get $extra -dbin])))}]
        set dsels [_dsetup $m $dgroups]
    }
    # (since 1.6.0) the lipid contacts
    set wc [expr {"contacts" in $what}]
    if {$wc} { set CT [_contacts_setup $call $m $lip $ptext $extra $ap $aq $an [lindex $frames 0]] }
    set sg {}; set snone 0; set swarn {}
    variable perframe
    foreach key $perframe { set R($key) {} }
    set pref0 {}
    set nfr [llength $frames]
    set done 0
    foreach f $frames {
        lassign [_box $call $m $f $ap $aq $an] Lp Lq Ln g
        set ob [_cell $Lp $Lq $Ln $g]
        $S frame $f
        foreach v [concat {*}[measure minmax $S]] {
            if {![::vmdkit::num::isnum $v] || abs($v) > 1e12} { _fail VALUE $call "frame $f: a coordinate is not a finite number" }
        }
        set P [$S get $ap]; set Q [$S get $aq]; set Z [$S get $an]
        lassign [_basic $P $Q $Z $Lp $Lq $Ln $HP $EP $lmode $midcell $midzone $ob] cz leaf hx hy hz hloc
        lappend R(box) [list $Lp $Lq $Ln $g]
        lappend R(centre) $cz
        lappend R(leaf) $leaf
        lassign [_thickness $leaf $hloc $thickflag] th cnt
        lappend R(thickness) $th
        lappend R(counts) $cnt
        # the protein's reference atoms: in the plane, and from the centre
        set PX {}; set PY {}; set PZ {}
        if {$PS ne ""} {
            $PS frame $f
            set PX [$PS get $ap]; set PY [$PS get $aq]
            foreach z [$PS get $an] {
                set d [expr {$z - $cz}]
                if {$Ln > 0} { set d [expr {$d - $Ln * round($d / $Ln)}] }
                lappend PZ $d
            }
        }
        if {$wv && $done % $vev != 0} {
            # (since 1.5.0: a frame left out, -vor_every)
            lappend R(voronoi) ""
            if {$PS ne ""} { lappend R(protein_area) {} }
        } elseif {$wv} {
            if {$PS ne ""} {
                lassign [_areas_protein $hx $hy $leaf $Lp $Lq $ob $PX $PY $PZ $slab] va pa
                lappend R(voronoi) [_keep $va $compact]
                lappend R(protein_area) $pa
            } else {
                lappend R(voronoi) [_keep [_areas $hx $hy $leaf $Lp $Lq $ob] $compact]
            }
        }
        if {$wo} {
            lassign [_order $P $Q $Z $Lp $Lq $Ln $OT $leaf $nslot $ob] lipm sums
            lappend R(order) $sums
            lappend R(order_lipid) [_keep $lipm $compact]
        }
        # (since 1.6.0: the orientation's axes give the tilts, the same
        # vectors, when both are asked)
        if {$wr} { lassign [_orientation $P $Q $Z $Lp $Lq $Ln $HP $EP $VP $CP $ob] ax hv sp }
        if {$wt && $wr} {
            lappend R(tilt) [_keep [_tilts_of_axes $ax $leaf] $compact]
        } elseif {$wt} {
            lappend R(tilt) [_keep [_tilts $P $Q $Z $Lp $Lq $Ln $HP $EP $leaf $ob] $compact]
        }
        if {$wh} {
            set hb {}
            foreach x $hx y $hy z $hz { lappend hb $x $y $z }
            lappend R(heads) [_keep $hb $compact]
        }
        if {$wm} { lappend R(map_points) [_keep [_map_points $P $Q $Z $MP $Lp $Lq $Ln $cz $ob] $compact] }
        if {$wn} {
            set hb {}
            foreach x $hx y $hy z $hz { lappend hb $x $y $z }
            lappend R(neighbours) [_keep [_neighbours $hb $leaf $Lp $Lq $ob [dict get $every -nbr_radius]] $compact]
        }
        if {$wpt} { lappend R(pair_thickness) [_keep [_pair_thickness $hx $hy $hz $leaf $Lp $Lq $ob [dict get $every -pair_xy]] $compact] }
        if {$wc} {
            lassign [_contacts_frame CT $f $leaf $Lp $Lq $g $hz $compact] cb cr hr sr
            lappend R(contacts) $cb; lappend R(contact_residues) $cr; lappend R(hbond_residues) $hr; lappend R(salt_bridge_residues) $sr
        }
        if {$wr} {
            lappend R(axis) [_keep $ax $compact]
            lappend R(hvec) [_keep $hv $compact]
            lappend R(splay) [_keep $sp $compact]
        }
        if {$wg} { lappend R(geometry) [_keep [_geometry $P $Q $Z $Lp $Lq $Ln $GA $GM $GC $GP $ob] $compact] }
        if {$wp} {
            set pc [_pcentre $PX $PY $Lp $Lq $ob]
            lappend R(pcentre) $pc
            set poff [_prot_offsets $PX $PY {*}$pc $Lp $Lq $ob]
            if {![llength $pref0]} { set pref0 $poff }
            lappend R(protein_angle) [_prot_angle $poff $pref0]
            lappend R(pdist) [_keep [_pdist $hx $hy $leaf $PX $PY $PZ $Lp $Lq $ob $slab $rmax] $compact]
        }
        # (since 1.3.0) the leaflets' surfaces: their curved areas and
        # heights; their midplane, for profiles from it
        set mid {}; set mnx 0; set mny 0
        if {$ws || $dlocal} {
            # (since 1.5.0: the surfaces kept every -surf_every frames; the
            # midplane of the profiles at every frame)
            set keep [expr {$ws && $done % $sev == 0}]
            set sf {}
            if {$keep || $dlocal} {
                if {![llength $sg]} {
                    set sg [_surface_grid $leaf $thickflag $Lp $Lq $g $smooth]
                    if {[llength $sg] > 3} { lappend swarn [lindex $sg 3]; set sg [lrange $sg 0 2] }
                }
                lassign $sg snx sny sig
                set sf [_surfaces $hx $hy $hz $leaf $thickflag $Lp $Lq $ob $snx $sny $sig]
                if {![llength $sf]} { incr snone }
            }
            if {$ws} {
                if {$keep && [llength $sf]} {
                    lassign $sf zu zl em
                    lappend R(surface_area) [_area_factors $zu $zl $snx $sny $Lp $Lq $ob]
                    lappend R(surface) [_keep [concat $zu $zl] $compact]
                    lappend R(surface_empty) $em
                } else {
                    lappend R(surface_area) {}; lappend R(surface) ""; lappend R(surface_empty) ""
                }
            }
            if {$dlocal && [llength $sf]} {
                lassign [_refine [lmap a [lindex $sf 0] b [lindex $sf 1] {expr {0.5 * ($a + $b)}}] $snx $sny 3] mid mnx mny
            }
        }
        if {$wd} {
            if {!($Ln > 0)} { _fail VALUE $call "frame $f has no box side along the normal ($an), which the density profiles need" }
            lappend R(density) [_keep [_density $dsels $f $an $cz $Lp $Lq $Ln $g $ob $dnb $mid $mnx $mny $ap $aq] $compact]
        }
        ::vmdkit::tick $progress [incr done] $nfr
    }
    set ids [lmap l $L {list [dict get $l species] [dict get $l chain] [dict get $l segname] [dict get $l resid]}]
    set info [lmap l $L {list [dict get $l resname] [_dget $l insertion]}]
    set rec [dict create kind membrane frames $frames what $what lipids $ids slots $slots \
        box $R(box) centre $R(centre) leaf $R(leaf) thickness $R(thickness) counts $R(counts) \
        voronoi $R(voronoi) order $R(order) tilt $R(tilt)]
    # (since 1.3.0: added keys)
    dict set rec lipid_info $info
    dict set rec compact $compact
    if {$wo} { dict set rec order_lipid $R(order_lipid) }
    if {$wh} { dict set rec heads $R(heads) }
    if {$wm} { dict set rec map_points $R(map_points) }
    if {$wr} { dict set rec axis $R(axis); dict set rec hvec $R(hvec); dict set rec splay $R(splay) }
    if {$wg} { dict set rec geometry $R(geometry); dict set rec geometry_columns [concat {chain1 chain2 rg} [lmap pr $pairs {lindex $pr 0}]] }
    if {$wp} { dict set rec pcentre $R(pcentre); dict set rec protein_angle $R(protein_angle); dict set rec pdist $R(pdist) }
    if {$wv && $PS ne ""} { dict set rec protein_area $R(protein_area) }
    if {$wn} { dict set rec neighbours $R(neighbours) }
    if {$wpt} { dict set rec pair_thickness $R(pair_thickness) }
    if {$wc} {
        foreach k {contacts contact_residues hbond_residues salt_bridge_residues} { dict set rec $k $R($k) }
        set rec [dict merge $rec [_contacts_end $CT]]
    }
    if {$wd} {
        dict set rec density $R(density)
        dict set rec density_groups [lmap gr $dgroups {list [lindex $gr 0] [lindex $gr 1] [llength [lindex $gr 2]]}]
        dict set rec density_bins $dnb
    }
    if {$ws} {
        dict set rec surface $R(surface)
        dict set rec surface_area $R(surface_area)
        dict set rec surface_empty $R(surface_empty)
        dict set rec surface_grid $sg
    }
    if {$ws || $dlocal} {
        if {$snone} { lappend swarn "$snone frames have a leaflet of fewer than 3 heads, and no surface" }
        dict set rec surface_warnings $swarn
    }
    return $rec
}

# A key of a dict, or "" when it has none.
proc ::vmdkit::membrane::_dget {d k} { if {[dict exists $d $k]} { return [dict get $d $k] }; return "" }

# A list of numbers kept as it is, or packed 4 bytes a value (-compact 1:
# "" as NA). (MembraneView's pack.)
proc ::vmdkit::membrane::_keep {vals compact} {
    if {!$compact} { return $vals }
    variable NA
    binary format f* [lmap v $vals {if {$v eq ""} {set NA} else {set v}}]
}
# The values of a record kept by _keep, as a list ("" where none).
proc ::vmdkit::membrane::_vals {b compact} {
    if {!$compact} { return $b }
    binary scan $b f* v
    lmap x $v {if {$x > 1e29} {list} else {set x}}
}

# The first and last atom of a lipid's first two chains, each chain from
# its first atom not in the other: {r1 e1 r2 e2}, or {} for fewer than two
# chains. (MembraneView's _chain_ends.)
proc ::vmdkit::membrane::_chain_ends {l} {
    set cp {}
    set chs [dict get $l chains]
    if {[llength $chs] >= 2} {
        lassign $chs c1 c2
        foreach ch [list $c1 $c2] other [list $c2 $c1] {
            set first [lindex $ch 0]
            foreach q $ch { if {$q ni $other} { set first $q; break } }
            if {$first != [lindex $ch end]} { lappend cp $first [lindex $ch end] }
        }
    }
    if {[llength $cp] != 4} { return {} }
    return $cp
}

# Orientation of every lipid: its long axis (the tail ends' mean to the
# head), its headgroup vector (P to N: {0 0 0} without one) as unit vectors
# in the membrane's frame (in-plane, in-plane, along the normal), 3 values
# a lipid; and the splay of its first two chains (degrees, "" without
# two). (MembraneView's orientation of _pass_body.)
proc ::vmdkit::membrane::_orientation {P Q Z Lp Lq Ln HP EP VP CP ob} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin orientation r $P $Q $Z $Lp $Lq $Ln $HP $EP $VP $CP $ob]} { return $r }
    set ax {}; set hv {}; set sp {}
    # (since 1.6.0: _unit3_box at once in a rectangular box, _unit3's own
    # choice, the same numbers)
    if {$ob eq ""} { set u3 _unit3_box; set ox {} } else { set u3 _unit3; set ox [list $ob] }
    foreach h $HP e $EP vp $VP cp $CP {
        if {[llength $e]} {
            lappend ax {*}[$u3 $P $Q $Z $Lp $Lq $Ln $e [list $h] {*}$ox]
        } else {
            lappend ax 0 0 0
        }
        if {[llength $vp] == 2} {
            lappend hv {*}[$u3 $P $Q $Z $Lp $Lq $Ln [lrange $vp 0 0] [lrange $vp 1 1] {*}$ox]
        } else {
            lappend hv 0 0 0
        }
        if {[llength $cp] == 4} {
            lassign $cp r1 e1 r2 e2
            lassign [$u3 $P $Q $Z $Lp $Lq $Ln [list $r1] [list $e1] {*}$ox] a1 b1 c1
            lassign [$u3 $P $Q $Z $Lp $Lq $Ln [list $r2] [list $e2] {*}$ox] a2 b2 c2
            set c [expr {$a1*$a2 + $b1*$b2 + $c1*$c2}]
            lappend sp [expr {acos(max(-1.0, min(1.0, $c))) * 57.29577951308232}]
        } else {
            lappend sp ""
        }
    }
    list $ax $hv $sp
}

# For the geometry: per lipid the positions of its atoms and their masses
# (every atom the same when the file has none), its two chains' ends
# (positions; -1 none) and each pair's two atoms by name (-1 none).
proc ::vmdkit::membrane::_geometry_plan {S L posl pairs} {
    array set pos $posl
    foreach i [$S get index] nm [$S get name] ms [$S get mass] { set GNAME($i) $nm; set GMASS($i) $ms }
    set GA {}; set GM {}; set GC {}; set GP {}
    foreach l $L {
        set at [dict get $l atoms]
        set ms [lmap i $at {set GMASS($i)}]
        if {[::tcl::mathop::+ 0.0 {*}$ms] <= 0} { set ms [lrepeat [llength $at] 1.0] }
        set ce [_chain_ends $l]
        if {[llength $ce] != 4} { set ce {-1 -1 -1 -1} }
        set pp {}
        foreach pr $pairs {
            lassign $pr lab a b
            set ia -1; set ib -1
            foreach i $at {
                if {$GNAME($i) eq $a && $ia < 0} { set ia $i }
                if {$GNAME($i) eq $b && $ib < 0} { set ib $i }
            }
            if {$ia < 0 || $ib < 0} { set ia -1; set ib -1 }
            lappend pp $ia $ib
        }
        lappend GA [lmap i $at {set pos($i)}]
        lappend GM $ms
        lappend GC [lmap i $ce {if {$i < 0} {list -1} else {set pos($i)}}]
        lappend GP [lmap i $pp {if {$i < 0} {list -1} else {set pos($i)}}]
    }
    list $GA $GM $GC $GP
}

# The geometry of every lipid, 3 + pairs values each: the end-to-end
# distance of its two chains, its radius of gyration (mass-weighted, its
# atoms brought next to the first by the minimum image) and the distance of
# each named pair ("" where none). (MembraneView's _geometry.)
proc ::vmdkit::membrane::_geometry {P Q Z Lp Lq Ln GA GM GC GP ob} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin geometry r $P $Q $Z $Lp $Lq $Ln $GA $GM $GC $GP $ob]} { return $r }
    if {$ob eq ""} { return [_geometry_box $P $Q $Z $Lp $Lq $Ln $GA $GM $GC $GP] }
    set out {}
    foreach atoms $GA masses $GM cp $GC pp $GP {
        foreach {a b} $cp {
            if {$a < 0 || $b < 0} { lappend out ""; continue }
            lassign [_mia [expr {[lindex $P $b] - [lindex $P $a]}] [expr {[lindex $Q $b] - [lindex $Q $a]}] \
                [expr {[lindex $Z $b] - [lindex $Z $a]}] $Lp $Lq $Ln $ob] dx dy dz
            lappend out [expr {sqrt($dx*$dx + $dy*$dy + $dz*$dz)}]
        }
        set r [lindex $atoms 0]
        set x0 [lindex $P $r]; set y0 [lindex $Q $r]; set z0 [lindex $Z $r]
        set sm 0.0; set sx 0.0; set sy 0.0; set sz 0.0; set s2 0.0
        foreach q $atoms w $masses {
            lassign [_mia [expr {[lindex $P $q] - $x0}] [expr {[lindex $Q $q] - $y0}] [expr {[lindex $Z $q] - $z0}] $Lp $Lq $Ln $ob] dx dy dz
            set sm [expr {$sm + $w}]
            set sx [expr {$sx + $w * $dx}]; set sy [expr {$sy + $w * $dy}]; set sz [expr {$sz + $w * $dz}]
            set s2 [expr {$s2 + $w * ($dx*$dx + $dy*$dy + $dz*$dz)}]
        }
        if {$sm > 0} {
            lappend out [expr {sqrt(max(0.0, $s2 / $sm - ($sx*$sx + $sy*$sy + $sz*$sz) / ($sm * $sm)))}]
        } else {
            lappend out ""
        }
        foreach {a b} $pp {
            if {$a < 0 || $b < 0} { lappend out ""; continue }
            lassign [_mia [expr {[lindex $P $b] - [lindex $P $a]}] [expr {[lindex $Q $b] - [lindex $Q $a]}] \
                [expr {[lindex $Z $b] - [lindex $Z $a]}] $Lp $Lq $Ln $ob] dx dy dz
            lappend out [expr {sqrt($dx*$dx + $dy*$dy + $dz*$dz)}]
        }
    }
    return $out
}

# _geometry in a rectangular box, the minimum image written out (since
# 1.6.0: _mi's arithmetic, the same numbers, without a call an atom).
proc ::vmdkit::membrane::_geometry_box {P Q Z Lp Lq Ln GA GM GC GP} {
    set out {}
    set wrapz [expr {$Ln > 0}]
    foreach atoms $GA masses $GM cp $GC pp $GP {
        foreach {a b} [concat $cp {- -} $pp] {
            if {$a eq "-"} {
                # (between the chains' ends and the pairs: the radius of gyration)
                set r [lindex $atoms 0]
                set x0 [lindex $P $r]; set y0 [lindex $Q $r]; set z0 [lindex $Z $r]
                set sm 0.0; set sx 0.0; set sy 0.0; set sz 0.0; set s2 0.0
                foreach q $atoms w $masses {
                    set dx [expr {[lindex $P $q] - $x0}]; set dx [expr {$dx - $Lp * round($dx / $Lp)}]
                    set dy [expr {[lindex $Q $q] - $y0}]; set dy [expr {$dy - $Lq * round($dy / $Lq)}]
                    set dz [expr {[lindex $Z $q] - $z0}]
                    if {$wrapz} { set dz [expr {$dz - $Ln * round($dz / $Ln)}] }
                    set sm [expr {$sm + $w}]
                    set sx [expr {$sx + $w * $dx}]; set sy [expr {$sy + $w * $dy}]; set sz [expr {$sz + $w * $dz}]
                    set s2 [expr {$s2 + $w * ($dx*$dx + $dy*$dy + $dz*$dz)}]
                }
                if {$sm > 0} {
                    lappend out [expr {sqrt(max(0.0, $s2 / $sm - ($sx*$sx + $sy*$sy + $sz*$sz) / ($sm * $sm)))}]
                } else {
                    lappend out ""
                }
                continue
            }
            if {$a < 0 || $b < 0} { lappend out ""; continue }
            set dx [expr {[lindex $P $b] - [lindex $P $a]}]; set dx [expr {$dx - $Lp * round($dx / $Lp)}]
            set dy [expr {[lindex $Q $b] - [lindex $Q $a]}]; set dy [expr {$dy - $Lq * round($dy / $Lq)}]
            set dz [expr {[lindex $Z $b] - [lindex $Z $a]}]
            if {$wrapz} { set dz [expr {$dz - $Ln * round($dz / $Ln)}] }
            lappend out [expr {sqrt($dx*$dx + $dy*$dy + $dz*$dz)}]
        }
    }
    return $out
}

# The fractions of a point in the plane along the cell's sides a and b
# (a rectangular box: x / Lp, y / Lq).
proc ::vmdkit::membrane::_frac {x y Lp Lq ob} {
    if {$ob eq ""} { return [list [expr {$x / $Lp}] [expr {$y / $Lq}]] }
    lassign $ob a bx by
    set fb [expr {$y / $by}]
    list [expr {($x - $fb * $bx) / $a}] $fb
}
proc ::vmdkit::membrane::_unfrac {fa fb Lp Lq ob} {
    if {$ob eq ""} { return [list [expr {$fa * $Lp}] [expr {$fb * $Lq}]] }
    lassign $ob a bx by
    list [expr {$fa * $a + $fb * $bx}] [expr {$fb * $by}]
}

# The circular mean position of the protein's reference atoms in the plane,
# in the box. (MembraneView's _pcentre; an oblique cell through its
# fractions.)
proc ::vmdkit::membrane::_pcentre {PX PY Lp Lq ob} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin pcentre r $PX $PY $Lp $Lq $ob]} { return $r }
    if {$ob eq ""} {
        # (MembraneView's arithmetic, as it is)
        set kx [expr {6.283185307179586 / $Lp}]; set ky [expr {6.283185307179586 / $Lq}]
        set cx 0.0; set sx 0.0; set cy 0.0; set sy 0.0
        foreach x $PX y $PY {
            set cx [expr {$cx + cos($kx * $x)}]; set sx [expr {$sx + sin($kx * $x)}]
            set cy [expr {$cy + cos($ky * $y)}]; set sy [expr {$sy + sin($ky * $y)}]
        }
        set x [expr {atan2($sx, $cx) / $kx}]; set y [expr {atan2($sy, $cy) / $ky}]
        return [list [expr {$x - $Lp * floor($x / $Lp)}] [expr {$y - $Lq * floor($y / $Lq)}]]
    }
    set k 6.283185307179586
    set ca 0.0; set sa 0.0; set cb 0.0; set sb 0.0
    foreach x $PX y $PY {
        lassign [_frac $x $y $Lp $Lq $ob] fa fb
        set ca [expr {$ca + cos($k * $fa)}]; set sa [expr {$sa + sin($k * $fa)}]
        set cb [expr {$cb + cos($k * $fb)}]; set sb [expr {$sb + sin($k * $fb)}]
    }
    set fa [expr {atan2($sa, $ca) / $k}]; set fb [expr {atan2($sb, $cb) / $k}]
    _unfrac [expr {$fa - floor($fa)}] [expr {$fb - floor($fb)}] $Lp $Lq $ob
}

# The protein's reference atoms from its centre in the plane (minimum
# image): {dx dy …}. (MembraneView's _prot_offsets.)
proc ::vmdkit::membrane::_prot_offsets {PX PY cx cy Lp Lq ob} {
    set out {}
    if {$ob eq ""} {
        foreach x $PX y $PY {
            set dx [expr {$x - $cx}]; set dy [expr {$y - $cy}]
            lappend out [expr {$dx - $Lp * round($dx / $Lp)}] [expr {$dy - $Lq * round($dy / $Lq)}]
        }
        return $out
    }
    foreach x $PX y $PY {
        lassign [_mia [expr {$x - $cx}] [expr {$y - $cy}] 0.0 $Lp $Lq 0.0 $ob] dx dy
        lappend out $dx $dy
    }
    return $out
}
# The rotation in the plane (radians, anticlockwise) that takes the first
# frame's offsets onto these, by least squares. (MembraneView's _prot_angle.)
proc ::vmdkit::membrane::_prot_angle {off ref} {
    set sn 0.0; set cs 0.0
    foreach {dx dy} $off {rx ry} $ref {
        set sn [expr {$sn + $rx * $dy - $ry * $dx}]
        set cs [expr {$cs + $rx * $dx + $ry * $dy}]
    }
    expr {atan2($sn, $cs)}
}

# The protein's reference atoms on each side of the midplane, within the
# slab, one per cell of `cell` Å a side: {xs-upper ys-upper xs-lower
# ys-lower}; with wrap, wrapped into the box first (as MembraneView's
# distances do; its areas do not).
proc ::vmdkit::membrane::_protein_sides {PX PY PZ slab cell {wrap 0} {Lp 0} {Lq 0} {ob ""}} {
    set ux {}; set uy {}; set lx {}; set ly {}
    foreach x $PX y $PY z $PZ {
        if {$z > $slab || $z < -$slab} continue
        if {$wrap && $ob eq ""} {
            set x [expr {$x - $Lp * floor($x / $Lp)}]; set y [expr {$y - $Lq * floor($y / $Lq)}]
        } elseif {$wrap} {
            lassign [_frac $x $y $Lp $Lq $ob] fa fb
            lassign [_unfrac [expr {$fa - floor($fa)}] [expr {$fb - floor($fb)}] $Lp $Lq $ob] x y
        }
        set k "[expr {int(floor($x / $cell))}],[expr {int(floor($y / $cell))}]"
        if {$z >= 0 && ![info exists su($k)]} { set su($k) 1; lappend ux $x; lappend uy $y }
        if {$z <= 0 && ![info exists sl($k)]} { set sl($k) 1; lappend lx $x; lappend ly $y }
    }
    list $ux $uy $lx $ly
}

# The in-plane distance of each lipid's head to the nearest reference atom
# of the protein on its leaflet's side ("" beyond rmax, or for a lipid in
# the middle). (MembraneView's _pdist, by the minimum image over the
# protein's atoms, one per 1.5 Å cell a side: the same nearest distance
# within the cell's size.) In a rectangular box the atoms are looked for in
# rings of cells about rmax / 2 wide around each head, nearest rings first
# (since 1.6.0: the same distances, each pair's by the same arithmetic,
# much faster than every pair; MembraneView searched rings too).
proc ::vmdkit::membrane::_pdist {hx hy leaf PX PY PZ Lp Lq ob slab rmax} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin pdist r $hx $hy $leaf $PX $PY $PZ $Lp $Lq $ob $slab $rmax]} { return $r }
    lassign [_protein_sides $PX $PY $PZ $slab 1.5 1 $Lp $Lq $ob] ux uy lx ly
    set best0 [expr {$rmax * $rmax}]
    set nx [expr {max(1, int($Lp / max(2.0, 0.5 * $rmax)))}]
    set ny [expr {max(1, int($Lq / max(2.0, 0.5 * $rmax)))}]
    set cx [expr {$Lp / double($nx)}]; set cy [expr {$Lq / double($ny)}]
    set cmin [expr {min($cx, $cy)}]
    # rings out to rmax, and one more for a head or atom on a cell's edge
    set K [expr {int(ceil($rmax / $cmin)) + 1}]
    if {$ob ne "" || 2 * $K + 1 > $nx || 2 * $K + 1 > $ny} {
        return [_pdist_every $hx $hy $leaf $ux $uy $lx $ly $Lp $Lq $ob $best0]
    }
    set nc [expr {$nx * $ny}]
    foreach s {u l} xs [list $ux $lx] ys [list $uy $ly] {
        array unset C
        foreach px $xs py $ys {
            set gx [expr {int($px / $cx)}]; set gy [expr {int($py / $cy)}]
            if {$gx < 0} { set gx 0 } elseif {$gx >= $nx} { set gx [expr {$nx - 1}] }
            if {$gy < 0} { set gy 0 } elseif {$gy >= $ny} { set gy [expr {$ny - 1}] }
            lappend C([expr {$gy * $nx + $gx}]) $px $py
        }
        set G($s) {}
        for {set k 0} {$k < $nc} {incr k} {
            if {[info exists C($k)]} { lappend G($s) $C($k) } else { lappend G($s) {} }
        }
    }
    # a coarse grid of cells more than rmax wide: a head with no atom in the
    # 3 x 3 coarse cells around its own has none within rmax (a cell 1 Å
    # wider than rmax, so that no atom on a cell's edge is missed)
    set mc [expr {int($Lp / ($rmax + 1.0))}]; set nc2 [expr {int($Lq / ($rmax + 1.0))}]
    set coarse [expr {$mc >= 3 && $nc2 >= 3}]
    if {$coarse} {
        set wc [expr {$Lp / double($mc)}]; set hc [expr {$Lq / double($nc2)}]
        foreach s {u l} xs [list $ux $lx] ys [list $uy $ly] {
            foreach px $xs py $ys {
                set a [expr {min($mc - 1, max(0, int($px / $wc)))}]; set b [expr {min($nc2 - 1, max(0, int($py / $hc)))}]
                set CO($s,$a,$b) 1
            }
        }
    }
    set ring(0) {0 0}
    for {set r 1} {$r <= $K} {incr r} {
        set ring($r) {}
        for {set a -$r} {$a <= $r} {incr a} {
            for {set b -$r} {$b <= $r} {incr b} {
                if {max(abs($a), abs($b)) == $r} { lappend ring($r) $a $b }
            }
        }
    }
    set out {}
    foreach x $hx y $hy s [split $leaf ""] {
        if {$s eq "m"} { lappend out ""; continue }
        if {$coarse} {
            set a0 [expr {min($mc - 1, max(0, int($x / $wc)))}]; set b0 [expr {min($nc2 - 1, max(0, int($y / $hc)))}]
            set near 0
            foreach {a b} {0 0 -1 -1 -1 0 -1 1 0 -1 0 1 1 -1 1 0 1 1} {
                if {[info exists CO($s,[expr {($a0 + $a) % $mc}],[expr {($b0 + $b) % $nc2}])]} { set near 1; break }
            }
            if {!$near} { lappend out ""; continue }
        }
        set gx0 [expr {int($x / $cx)}]; set gy0 [expr {int($y / $cy)}]
        if {$gx0 < 0} { set gx0 0 } elseif {$gx0 >= $nx} { set gx0 [expr {$nx - 1}] }
        if {$gy0 < 0} { set gy0 0 } elseif {$gy0 >= $ny} { set gy0 [expr {$ny - 1}] }
        set Gs $G($s)
        set best $best0
        set lim [expr {$best0 + 1e-6}]
        for {set r 0} {$r <= $K} {incr r} {
            # an atom of ring r is (r - 1) cells away at least, less what
            # rounding moves a position across a cell's edge (far less
            # than 1e-6 Å)
            if {$r >= 2 && (($r - 1) * $cmin - 1e-6) * (($r - 1) * $cmin - 1e-6) >= $best} break
            foreach {a b} $ring($r) {
                set vx [expr {$gx0 + $a}]; set vy [expr {$gy0 + $b}]
                set gx [expr {$vx % $nx}]; set gy [expr {$vy % $ny}]
                # the cell's image next to the head: its squared distance
                # from that image first (within 1e-11 Å² of the minimum
                # image's), the minimum image's arithmetic for the atoms
                # that may be nearer than the nearest so far
                set ox [expr {($vx - $gx) / $nx * $Lp - $x}]; set oy [expr {($vy - $gy) / $ny * $Lq - $y}]
                foreach {px py} [lindex $Gs [expr {$gy * $nx + $gx}]] {
                    if {($px + $ox) * ($px + $ox) + ($py + $oy) * ($py + $oy) >= $lim} continue
                    set dx [expr {($px - $x) - $Lp * round(($px - $x) / $Lp)}]
                    set dy [expr {($py - $y) - $Lq * round(($py - $y) / $Lq)}]
                    set d2 [expr {$dx * $dx + $dy * $dy}]
                    if {$d2 < $best} { set best $d2; set lim [expr {$d2 + 1e-6}] }
                }
            }
        }
        if {$best < $best0} { lappend out [expr {sqrt($best)}] } else { lappend out "" }
    }
    return $out
}
# Every pair (an oblique cell, or a box too small for the rings).
proc ::vmdkit::membrane::_pdist_every {hx hy leaf ux uy lx ly Lp Lq ob best0} {
    set A(u) [list $ux $uy]; set A(l) [list $lx $ly]
    set out {}
    foreach x $hx y $hy s [split $leaf ""] {
        if {$s eq "m"} { lappend out ""; continue }
        lassign $A($s) xs ys
        set best $best0
        if {$ob eq ""} {
            foreach px $xs py $ys {
                set dx [expr {($px - $x) - $Lp * round(($px - $x) / $Lp)}]
                set dy [expr {($py - $y) - $Lq * round(($py - $y) / $Lq)}]
                set d2 [expr {$dx * $dx + $dy * $dy}]
                if {$d2 < $best} { set best $d2 }
            }
        } else {
            foreach px $xs py $ys {
                lassign [_mio [expr {$px - $x}] [expr {$py - $y}] 0.0 $ob] dx dy
                set d2 [expr {$dx * $dx + $dy * $dy}]
                if {$d2 < $best} { set best $d2 }
            }
        }
        if {$best < $best0} { lappend out [expr {sqrt($best)}] } else { lappend out "" }
    }
    return $out
}

# The Voronoi areas of the lipids of each leaflet, the protein's reference
# atoms on a leaflet's side (within the slab, one per 2 Å cell) taking part
# as obstacles: {areas {protein-area-upper lower}}, the protein's area the
# box's less its lipids' cells (0 without the protein there). (MembraneView's
# _areas with vor_protein.)
proc ::vmdkit::membrane::_areas_protein {hx hy leaf Lp Lq ob PX PY PZ slab} {
    lassign [_protein_sides $PX $PY $PZ $slab 2.0] ux uy lx ly
    set O(u) [list $ux $uy]; set O(l) [list $lx $ly]
    if {$ob eq ""} { set A [expr {$Lp * $Lq}] } else { set A [expr {[lindex $ob 0] * [lindex $ob 2]}] }
    set areas [lrepeat [llength $hx] ""]
    set pa {}
    foreach side {u l} {
        set xs {}; set ys {}; set who {}
        set i 0
        foreach x $hx y $hy s [split $leaf ""] {
            if {$s eq $side} { lappend xs $x; lappend ys $y; lappend who $i }
            incr i
        }
        lassign $O($side) ox oy
        set np [llength $ox]
        if {[llength $who] < 3} { lappend pa 0.0; continue }
        lappend xs {*}$ox; lappend ys {*}$oy
        if {$ob eq ""} {
            set cells [lindex [_cells $xs $ys $Lp $Lq [llength $who]] 0]
        } else {
            set cells [lindex [_cells_oblique $xs $ys [lindex $ob 0] [lindex $ob 1] [lindex $ob 2] [llength $who]] 0]
        }
        set sum 0.0
        foreach i $who a [lrange $cells 0 [expr {[llength $who] - 1}]] { lset areas $i $a; set sum [expr {$sum + $a}] }
        if {$np} { lappend pa [expr {max(0.0, $A - $sum)}] } else { lappend pa 0.0 }
    }
    list $areas $pa
}

# The bilayer's centre along the normal, each lipid's leaflet (u above, l
# below, m within midzone of the midplane), the heads' positions in the
# plane (wrapped into the box) and along the normal (from the centre, by
# the minimum image), and their heights over the local midplane.
# Returns {cz leaf hx hy hz hloc}. (MembraneView's _basic; an oblique cell
# ob, _cell's, through fractional coordinates.)
proc ::vmdkit::membrane::_basic {P Q Z Lp Lq Ln HP EP lmode midcell midzone {ob ""}} {
    if {$ob ne ""} { return [_basic_oblique $P $Q $Z $Ln $HP $EP $lmode $midcell $midzone $ob] }
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin basic r $P $Q $Z $Lp $Lq $Ln $HP $EP $lmode $midcell $midzone]} { return $r }
    # the centre: the circular mean of the heads and tail ends along the
    # normal (a bilayer split by the box has its centre found all the same),
    # refined by the plain mean of the positions brought next to it
    set zs {}
    foreach h $HP { lappend zs [lindex $Z $h] }
    set ze {}
    foreach e $EP { foreach q $e { lappend ze [lindex $Z $q] } }
    if {$Ln > 0} {
        set k [expr {6.283185307179586 / $Ln}]
        set c 0.0; set s 0.0
        foreach z $zs { set c [expr {$c + cos($k * $z)}]; set s [expr {$s + sin($k * $z)}] }
        foreach z $ze { set c [expr {$c + cos($k * $z)}]; set s [expr {$s + sin($k * $z)}] }
        set cz [expr {atan2($s, $c) / $k}]
        set sum 0.0; set n 0
        foreach z [concat $zs $ze] {
            set d [expr {$z - $cz}]
            set sum [expr {$sum + $d - $Ln * round($d / $Ln)}]; incr n
        }
        set cz [expr {$cz + $sum / max(1, $n)}]
    } else {
        set all [concat $zs $ze]
        set cz [expr {[::tcl::mathop::+ {*}$all] / double([llength $all])}]
    }
    set hx {}; set hy {}; set hz {}
    foreach h $HP z $zs {
        set x [lindex $P $h]; set y [lindex $Q $h]
        lappend hx [expr {$x - $Lp * floor($x / $Lp)}]
        lappend hy [expr {$y - $Lq * floor($y / $Lq)}]
        set d [expr {$z - $cz}]
        if {$Ln > 0} { set d [expr {$d - $Ln * round($d / $Ln)}] }
        lappend hz $d
    }
    # the local midplane: the mean height of the tail ends in a grid, over
    # the 3 x 3 cells around each (it follows undulations)
    set mid {}
    if {$lmode eq "local" && [llength $ze]} {
        set nx [expr {max(1, min(200, int(round($Lp / $midcell))))}]
        set ny [expr {max(1, min(200, int(round($Lq / $midcell))))}]
        set nc [expr {$nx * $ny}]
        set ix [expr {$nx / double($Lp)}]; set iy [expr {$ny / double($Lq)}]
        set Ssum [lrepeat $nc 0.0]; set C [lrepeat $nc 0]
        foreach e $EP {
            foreach q $e {
                set k [expr {(int(floor([lindex $Q $q] * $iy)) % $ny) * $nx + int(floor([lindex $P $q] * $ix)) % $nx}]
                set d [expr {[lindex $Z $q] - $cz}]
                if {$Ln > 0} { set d [expr {$d - $Ln * round($d / $Ln)}] }
                lset Ssum $k [expr {[lindex $Ssum $k] + $d}]
                lset C $k [expr {[lindex $C $k] + 1}]
            }
        }
        set M {}
        for {set gy 0} {$gy < $ny} {incr gy} {
            set r0 [expr {(($gy - 1) % $ny) * $nx}]; set r1 [expr {$gy * $nx}]; set r2 [expr {(($gy + 1) % $ny) * $nx}]
            for {set gx 0} {$gx < $nx} {incr gx} {
                set a [expr {($gx - 1) % $nx}]; set b [expr {($gx + 1) % $nx}]
                set s 0.0; set n 0
                foreach k [list [expr {$r0 + $a}] [expr {$r1 + $a}] [expr {$r2 + $a}] [expr {$r0 + $gx}] [expr {$r1 + $gx}] \
                               [expr {$r2 + $gx}] [expr {$r0 + $b}] [expr {$r1 + $b}] [expr {$r2 + $b}]] {
                    set s [expr {$s + [lindex $Ssum $k]}]; incr n [lindex $C $k]
                }
                if {$n} { lappend M [expr {$s / $n}] } else { lappend M 0.0 }
            }
        }
        foreach x $hx y $hy {
            lappend mid [lindex $M [expr {min($ny - 1, int($y * $iy)) * $nx + min($nx - 1, int($x * $ix))}]]
        }
    } else {
        set mid [lrepeat [llength $hx] 0.0]
    }
    set leaf ""
    set loc {}
    foreach z $hz md $mid {
        set d [expr {$z - $md}]
        lappend loc $d
        if {$d > $midzone} { append leaf u } elseif {$d < -$midzone} { append leaf l } else { append leaf m }
    }
    list $cz $leaf $hx $hy $hz $loc
}

# The same in an oblique cell: positions in the plane as fractions of a
# and b, wrapped into [0, 1); the midplane's cells in those fractions.
proc ::vmdkit::membrane::_basic_oblique {P Q Z Ln HP EP lmode midcell midzone ob} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin basic_oblique r $P $Q $Z $Ln $HP $EP $lmode $midcell $midzone $ob]} { return $r }
    lassign $ob a bx by b
    # the centre: the circular mean of the heads and tail ends along the
    # normal (a bilayer split by the box has its centre found all the same),
    # refined by the plain mean of the positions brought next to it
    set zs {}
    foreach h $HP { lappend zs [lindex $Z $h] }
    set ze {}
    foreach e $EP { foreach q $e { lappend ze [lindex $Z $q] } }
    if {$Ln > 0} {
        set k [expr {6.283185307179586 / $Ln}]
        set c 0.0; set s 0.0
        foreach z $zs { set c [expr {$c + cos($k * $z)}]; set s [expr {$s + sin($k * $z)}] }
        foreach z $ze { set c [expr {$c + cos($k * $z)}]; set s [expr {$s + sin($k * $z)}] }
        set cz [expr {atan2($s, $c) / $k}]
        set sum 0.0; set n 0
        foreach z [concat $zs $ze] {
            set d [expr {$z - $cz}]
            set sum [expr {$sum + $d - $Ln * round($d / $Ln)}]; incr n
        }
        set cz [expr {$cz + $sum / max(1, $n)}]
    } else {
        set all [concat $zs $ze]
        set cz [expr {[::tcl::mathop::+ {*}$all] / double([llength $all])}]
    }
    set hx {}; set hy {}; set hz {}; set fa {}; set fb {}
    foreach h $HP z $zs {
        set y [lindex $Q $h]
        set sb [expr {$y / $by}]
        set sa [expr {([lindex $P $h] - $sb * $bx) / $a}]
        set sa [expr {$sa - floor($sa)}]; set sb [expr {$sb - floor($sb)}]
        lappend fa $sa; lappend fb $sb
        lappend hx [expr {$sa * $a + $sb * $bx}]
        lappend hy [expr {$sb * $by}]
        set d [expr {$z - $cz}]
        if {$Ln > 0} { set d [expr {$d - $Ln * round($d / $Ln)}] }
        lappend hz $d
    }
    set mid {}
    if {$lmode eq "local" && [llength $ze]} {
        set nx [expr {max(1, min(200, int(round($a / $midcell))))}]
        set ny [expr {max(1, min(200, int(round($b / $midcell))))}]
        set nc [expr {$nx * $ny}]
        set Ssum [lrepeat $nc 0.0]; set C [lrepeat $nc 0]
        foreach e $EP {
            foreach q $e {
                set sb [expr {[lindex $Q $q] / $by}]
                set sa [expr {([lindex $P $q] - $sb * $bx) / $a}]
                set k [expr {(int(floor($sb * $ny)) % $ny) * $nx + int(floor($sa * $nx)) % $nx}]
                set d [expr {[lindex $Z $q] - $cz}]
                if {$Ln > 0} { set d [expr {$d - $Ln * round($d / $Ln)}] }
                lset Ssum $k [expr {[lindex $Ssum $k] + $d}]
                lset C $k [expr {[lindex $C $k] + 1}]
            }
        }
        set M {}
        for {set gy 0} {$gy < $ny} {incr gy} {
            set r0 [expr {(($gy - 1) % $ny) * $nx}]; set r1 [expr {$gy * $nx}]; set r2 [expr {(($gy + 1) % $ny) * $nx}]
            for {set gx 0} {$gx < $nx} {incr gx} {
                set ga [expr {($gx - 1) % $nx}]; set gb [expr {($gx + 1) % $nx}]
                set sum 0.0; set n 0
                foreach k [list [expr {$r0 + $ga}] [expr {$r1 + $ga}] [expr {$r2 + $ga}] [expr {$r0 + $gx}] [expr {$r1 + $gx}] \
                               [expr {$r2 + $gx}] [expr {$r0 + $gb}] [expr {$r1 + $gb}] [expr {$r2 + $gb}]] {
                    set sum [expr {$sum + [lindex $Ssum $k]}]; incr n [lindex $C $k]
                }
                if {$n} { lappend M [expr {$sum / $n}] } else { lappend M 0.0 }
            }
        }
        foreach sa $fa sb $fb {
            lappend mid [lindex $M [expr {min($ny - 1, int($sb * $ny)) * $nx + min($nx - 1, int($sa * $nx))}]]
        }
    } else {
        set mid [lrepeat [llength $hx] 0.0]
    }
    set leaf ""
    set loc {}
    foreach z $hz md $mid {
        set d [expr {$z - $md}]
        lappend loc $d
        if {$d > $midzone} { append leaf u } elseif {$d < -$midzone} { append leaf l } else { append leaf m }
    }
    list $cz $leaf $hx $hy $hz $loc
}

# The P–P thickness of a frame (the mean height of the upper leaflet's
# phosphate heads over the local midplane, less the lower's; "" without
# both) and the leaflets' counts {upper lower middle}.
proc ::vmdkit::membrane::_thickness {leaf hloc thickflag} {
    set su 0.0; set nu 0; set sl 0.0; set nl 0
    set cu 0; set cl 0; set cm 0
    foreach s [split $leaf ""] d $hloc t $thickflag {
        switch -- $s {
            u { incr cu; if {$t} { set su [expr {$su + $d}]; incr nu } }
            l { incr cl; if {$t} { set sl [expr {$sl + $d}]; incr nl } }
            default { incr cm }
        }
    }
    set th ""
    if {$nu && $nl} { set th [expr {$su / $nu - $sl / $nl}] }
    list $th [list $cu $cl $cm]
}

# The Voronoi area of each lipid's head in its leaflet ("" for one in the
# middle, or of a leaflet of fewer than 3 lipids). (MembraneView's _areas,
# without the protein.)
proc ::vmdkit::membrane::_areas {hx hy leaf Lp Lq {ob ""}} {
    set areas [lrepeat [llength $hx] ""]
    foreach side {u l} {
        set xs {}; set ys {}; set who {}
        set i 0
        foreach x $hx y $hy s [split $leaf ""] {
            if {$s eq $side} { lappend xs $x; lappend ys $y; lappend who $i }
            incr i
        }
        if {[llength $who] < 3} continue
        if {$ob eq ""} {
            set cells [_cells $xs $ys $Lp $Lq]
        } else {
            set cells [_cells_oblique $xs $ys [lindex $ob 0] [lindex $ob 1] [lindex $ob 2]]
        }
        foreach i $who a [lindex $cells 0] { lset areas $i $a }
    }
    return $areas
}

# The tilt of each lipid (degrees): its long axis, from the mean of its
# tail ends to its head, against its leaflet's outward normal (the normal
# for u, its opposite for l, either for m); "" when the axis has no length.
proc ::vmdkit::membrane::_tilts {P Q Z Lp Lq Ln HP EP leaf {ob ""}} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin tilts r $P $Q $Z $Lp $Lq $Ln $HP $EP $leaf $ob]} { return $r }
    set out {}
    foreach h $HP e $EP s [split $leaf ""] {
        lassign [_unit3 $P $Q $Z $Lp $Lq $Ln $e [list $h] $ob] vx vy vz
        if {$vx == 0 && $vy == 0 && $vz == 0} { lappend out ""; continue }
        if {$s eq "u"} { set c $vz } elseif {$s eq "l"} { set c [expr {-$vz}] } else { set c [expr {abs($vz)}] }
        lappend out [expr {acos(max(-1.0, min(1.0, $c))) * 57.29577951308232}]
    }
    return $out
}

# The tilts from the lipids' long axes (_orientation's: 3 values a lipid),
# as _tilts makes them.
proc ::vmdkit::membrane::_tilts_of_axes {ax leaf} {
    set out {}
    foreach {vx vy vz} $ax s [split $leaf ""] {
        if {$vx == 0 && $vy == 0 && $vz == 0} { lappend out ""; continue }
        if {$s eq "u"} { set c $vz } elseif {$s eq "l"} { set c [expr {-$vz}] } else { set c [expr {abs($vz)}] }
        lappend out [expr {acos(max(-1.0, min(1.0, $c))) * 57.29577951308232}]
    }
    return $out
}

# The unit vector from the mean of atoms `from` to the mean of atoms `to`
# (positions in the lists), each brought next to the first `from` atom by
# the minimum image; {0 0 0} when they meet. (MembraneView's _unit3.)
proc ::vmdkit::membrane::_unit3 {P Q Z Lp Lq Ln from to {ob ""}} {
    if {![llength $from] || ![llength $to]} { return {0 0 0} }
    if {$ob eq ""} { return [_unit3_box $P $Q $Z $Lp $Lq $Ln $from $to] }
    set r [lindex $from 0]
    set x0 [lindex $P $r]; set y0 [lindex $Q $r]; set z0 [lindex $Z $r]
    set ax 0.0; set ay 0.0; set az 0.0
    foreach q $from {
        lassign [_mia [expr {[lindex $P $q] - $x0}] [expr {[lindex $Q $q] - $y0}] [expr {[lindex $Z $q] - $z0}] $Lp $Lq $Ln $ob] dx dy dz
        set ax [expr {$ax + $dx}]; set ay [expr {$ay + $dy}]; set az [expr {$az + $dz}]
    }
    set n [llength $from]
    set ax [expr {$ax / $n}]; set ay [expr {$ay / $n}]; set az [expr {$az / $n}]
    set bx 0.0; set by 0.0; set bz 0.0
    foreach q $to {
        lassign [_mia [expr {[lindex $P $q] - $x0}] [expr {[lindex $Q $q] - $y0}] [expr {[lindex $Z $q] - $z0}] $Lp $Lq $Ln $ob] dx dy dz
        set bx [expr {$bx + $dx}]; set by [expr {$by + $dy}]; set bz [expr {$bz + $dz}]
    }
    set n [llength $to]
    set vx [expr {$bx / $n - $ax}]; set vy [expr {$by / $n - $ay}]; set vz [expr {$bz / $n - $az}]
    set len [expr {sqrt($vx*$vx + $vy*$vy + $vz*$vz)}]
    if {$len < 1e-9} { return {0 0 0} }
    list [expr {$vx / $len}] [expr {$vy / $len}] [expr {$vz / $len}]
}

# _unit3 in a rectangular box, the minimum image written out (since 1.6.0:
# _mi's arithmetic, the same numbers, without a call an atom).
proc ::vmdkit::membrane::_unit3_box {P Q Z Lp Lq Ln from to} {
    set r [lindex $from 0]
    set x0 [lindex $P $r]; set y0 [lindex $Q $r]; set z0 [lindex $Z $r]
    set ax 0.0; set ay 0.0; set az 0.0
    set bx 0.0; set by 0.0; set bz 0.0
    if {$Ln > 0} {
        foreach q $from {
            set dx [expr {[lindex $P $q] - $x0}]; set dy [expr {[lindex $Q $q] - $y0}]; set dz [expr {[lindex $Z $q] - $z0}]
            set ax [expr {$ax + ($dx - $Lp * round($dx / $Lp))}]
            set ay [expr {$ay + ($dy - $Lq * round($dy / $Lq))}]
            set az [expr {$az + ($dz - $Ln * round($dz / $Ln))}]
        }
        foreach q $to {
            set dx [expr {[lindex $P $q] - $x0}]; set dy [expr {[lindex $Q $q] - $y0}]; set dz [expr {[lindex $Z $q] - $z0}]
            set bx [expr {$bx + ($dx - $Lp * round($dx / $Lp))}]
            set by [expr {$by + ($dy - $Lq * round($dy / $Lq))}]
            set bz [expr {$bz + ($dz - $Ln * round($dz / $Ln))}]
        }
    } else {
        foreach q $from {
            set dx [expr {[lindex $P $q] - $x0}]; set dy [expr {[lindex $Q $q] - $y0}]
            set ax [expr {$ax + ($dx - $Lp * round($dx / $Lp))}]
            set ay [expr {$ay + ($dy - $Lq * round($dy / $Lq))}]
            set az [expr {$az + ([lindex $Z $q] - $z0)}]
        }
        foreach q $to {
            set dx [expr {[lindex $P $q] - $x0}]; set dy [expr {[lindex $Q $q] - $y0}]
            set bx [expr {$bx + ($dx - $Lp * round($dx / $Lp))}]
            set by [expr {$by + ($dy - $Lq * round($dy / $Lq))}]
            set bz [expr {$bz + ([lindex $Z $q] - $z0)}]
        }
    }
    set n [llength $from]
    set ax [expr {$ax / $n}]; set ay [expr {$ay / $n}]; set az [expr {$az / $n}]
    set n [llength $to]
    set vx [expr {$bx / $n - $ax}]; set vy [expr {$by / $n - $ay}]; set vz [expr {$bz / $n - $az}]
    set len [expr {sqrt($vx*$vx + $vy*$vy + $vz*$vz)}]
    if {$len < 1e-9} { return {0 0 0} }
    list [expr {$vx / $len}] [expr {$vy / $len}] [expr {$vz / $len}]
}

# A displacement brought to its minimum image, in a rectangular box (_mi)
# or an oblique cell (_mio); _mia chooses.
proc ::vmdkit::membrane::_mia {dx dy dz Lp Lq Ln ob} {
    if {$ob eq ""} { return [_mi $dx $dy $dz $Lp $Lq $Ln] }
    _mio $dx $dy $dz $ob
}
# In the oblique cell: the fractions of a and b rounded off, then, for a
# displacement longer than half the shortest lattice vector, the nearest of
# the eight images around (rounding alone can miss it in a hexagonal cell).
proc ::vmdkit::membrane::_mio {dx dy dz ob} {
    lassign $ob a bx by b Ln lim2
    set rb [expr {round($dy / $by)}]
    set ra [expr {round(($dx - $dy / $by * $bx) / $a)}]
    set dx [expr {$dx - $ra * $a - $rb * $bx}]
    set dy [expr {$dy - $rb * $by}]
    set d2 [expr {$dx * $dx + $dy * $dy}]
    if {$d2 > $lim2} {
        set ux $dx; set uy $dy
        foreach i {-1 0 1} {
            foreach j {-1 0 1} {
                set ex [expr {$ux + $i * $a + $j * $bx}]; set ey [expr {$uy + $j * $by}]
                set e2 [expr {$ex * $ex + $ey * $ey}]
                if {$e2 < $d2} { set d2 $e2; set dx $ex; set dy $ey }
            }
        }
    }
    if {$Ln > 0} { set dz [expr {$dz - $Ln * round($dz / $Ln)}] }
    list $dx $dy $dz
}
# In a rectangular box (none along the normal when the box has no height).
proc ::vmdkit::membrane::_mi {dx dy dz Lp Lq Ln} {
    set dx [expr {$dx - $Lp * round($dx / $Lp)}]
    set dy [expr {$dy - $Lq * round($dy / $Lq)}]
    if {$Ln > 0} { set dz [expr {$dz - $Ln * round($dz / $Ln)}] }
    list $dx $dy $dz
}

# The order parameters of one frame, term by term: {per-lipid means, slot
# sums}; slot sums: for each slot {sum count} in the upper then the lower
# leaflet (4 numbers a slot).
#   ch   : S = <3 cos² θ − 1>/2 of a carbon's C–H bonds (all-atom)
#   bond : P2 of a bond between beads (coarse-grained)
# θ against the normal. (MembraneView's _order_generic, without its
# united-atom terms.)
proc ::vmdkit::membrane::_order {P Q Z Lp Lq Ln OT leaf nslot {ob ""}} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin order r $P $Q $Z $Lp $Lq $Ln $OT $leaf $nslot $ob]} { return $r }
    set sums [lrepeat [expr {4 * $nslot}] 0.0]
    set lipm {}
    foreach ot $OT st [split $leaf ""] {
        set ls 0.0; set ln 0
        foreach o $ot {
            lassign $o slot kind ps
            if {$kind eq "ch"} {
                set c [lindex $ps 0]
                set x0 [lindex $P $c]; set y0 [lindex $Q $c]; set z0 [lindex $Z $c]
                set s 0.0; set k 0
                foreach h [lrange $ps 1 end] {
                    set dx [expr {[lindex $P $h] - $x0}]; set dy [expr {[lindex $Q $h] - $y0}]; set dz [expr {[lindex $Z $h] - $z0}]
                    set r2 [expr {$dx*$dx + $dy*$dy + $dz*$dz}]
                    if {$r2 > 4.0} {
                        # split by the box
                        lassign [_mia $dx $dy $dz $Lp $Lq $Ln $ob] dx dy dz
                        set r2 [expr {$dx*$dx + $dy*$dy + $dz*$dz}]
                    }
                    if {$r2 < 1e-12} continue
                    set s [expr {$s + 1.5 * $dz * $dz / $r2 - 0.5}]
                    incr k
                }
                if {!$k} continue
                set v [expr {$s / $k}]
            } elseif {$kind eq "ua"} {
                # (since 1.3.0) a united-atom CH2: its two C–H bonds rebuilt,
                # tetrahedral, 54.75° either side of the bisector of its
                # neighbours, in the plane at right angles to theirs
                # (MembraneView's ua term)
                lassign $ps a c b
                lassign [_mia [expr {[lindex $P $a] - [lindex $P $c]}] [expr {[lindex $Q $a] - [lindex $Q $c]}] \
                    [expr {[lindex $Z $a] - [lindex $Z $c]}] $Lp $Lq $Ln $ob] ax ay az
                lassign [_mia [expr {[lindex $P $b] - [lindex $P $c]}] [expr {[lindex $Q $b] - [lindex $Q $c]}] \
                    [expr {[lindex $Z $b] - [lindex $Z $c]}] $Lp $Lq $Ln $ob] bx by bz
                set la [expr {sqrt($ax*$ax + $ay*$ay + $az*$az)}]; set lb [expr {sqrt($bx*$bx + $by*$by + $bz*$bz)}]
                if {$la < 1e-9 || $lb < 1e-9} continue
                set ux [expr {-($ax / $la + $bx / $lb)}]; set uy [expr {-($ay / $la + $by / $lb)}]; set uz [expr {-($az / $la + $bz / $lb)}]
                set lu [expr {sqrt($ux*$ux + $uy*$uy + $uz*$uz)}]
                set nx [expr {$ay*$bz - $az*$by}]; set ny [expr {$az*$bx - $ax*$bz}]; set nz [expr {$ax*$by - $ay*$bx}]
                set ln2 [expr {sqrt($nx*$nx + $ny*$ny + $nz*$nz)}]
                if {$lu < 1e-9 || $ln2 < 1e-9} continue
                set uz [expr {$uz / $lu}]; set nz [expr {$nz / $ln2}]
                set h1 [expr {0.5771 * $uz + 0.8167 * $nz}]; set h2 [expr {0.5771 * $uz - 0.8167 * $nz}]
                set v [expr {0.75 * ($h1 * $h1 + $h2 * $h2) - 0.5}]
            } else {
                set a [lindex $ps 0]; set b [lindex $ps 1]
                set dx [expr {[lindex $P $b] - [lindex $P $a]}]; set dy [expr {[lindex $Q $b] - [lindex $Q $a]}]
                set dz [expr {[lindex $Z $b] - [lindex $Z $a]}]
                if {$ob eq ""} {
                    # (_mi written out: the same numbers, since 1.6.0)
                    set dx [expr {$dx - $Lp * round($dx / $Lp)}]; set dy [expr {$dy - $Lq * round($dy / $Lq)}]
                    if {$Ln > 0} { set dz [expr {$dz - $Ln * round($dz / $Ln)}] }
                } else {
                    lassign [_mio $dx $dy $dz $ob] dx dy dz
                }
                set r2 [expr {$dx*$dx + $dy*$dy + $dz*$dz}]
                if {$r2 < 1e-12} continue
                set v [expr {1.5 * $dz * $dz / $r2 - 0.5}]
            }
            set ls [expr {$ls + $v}]; incr ln
            if {$st eq "u"} {
                set j [expr {4 * $slot}]
            } elseif {$st eq "l"} {
                set j [expr {4 * $slot + 2}]
            } else continue
            lset sums $j [expr {[lindex $sums $j] + $v}]
            incr j
            lset sums $j [expr {[lindex $sums $j] + 1}]
        }
        if {$ln} { lappend lipm [expr {$ls / $ln}] } else { lappend lipm "" }
    }
    list $lipm $sums
}

#---------------------------------------------------------------------------
# Voronoi cells in a periodic box
#---------------------------------------------------------------------------

proc ::vmdkit::membrane::voronoi {xs ys lx ly args} {
    set call "vmdkit membrane voronoi"
    set o [::vmdkit::opts MEMBRANE $call {-gamma 90} $args]
    set g [dict get $o -gamma]
    if {![::vmdkit::num::isnum $g] || !($g > 0) || !($g < 180) || abs(sin([::vmdkit::num::dec $g] * 0.017453292519943295)) < 1e-3} {
        _fail USAGE $call "-gamma is the angle between the box's two sides, more than 0 and less than 180 degrees, not \"$g\""
    }
    set g [expr {double([::vmdkit::num::dec $g])}]
    if {[catch {llength $xs} nx] || [catch {llength $ys} ny] || $nx != $ny} {
        _fail VALUE $call "x and y are two lists of one number per point"
    }
    foreach v [concat $xs $ys] {
        if {![::vmdkit::num::isnum $v]} { _fail VALUE $call "a coordinate is not a number: \"$v\"" }
    }
    foreach v [list $lx $ly] {
        if {![::vmdkit::num::isnum $v] || $v <= 0} { _fail VALUE $call "the box's sides are numbers above 0, not \"$v\"" }
    }
    set X [lmap v $xs {expr {double([::vmdkit::num::dec $v])}}]
    set Y [lmap v $ys {expr {double([::vmdkit::num::dec $v])}}]
    set a [expr {double([::vmdkit::num::dec $lx])}]
    set b [expr {double([::vmdkit::num::dec $ly])}]
    if {$g == 90.0} { return [lindex [_cells $X $Y $a $b] 0] }
    lassign [_cell $a $b 0.0 $g] - bx by
    lindex [_cells_oblique $X $Y $a $bx $by] 0
}

# The cells of points (xs, ys) in the periodic box Lx × Ly: {areas polys}
# (polys empty). Each cell is a square around its point clipped by the
# bisectors of its neighbours, nearest first, by the minimum image;
# clipping stops once the next neighbour is farther than twice the cell's
# farthest vertex. The cells are exact, their areas add up to the box's.
# (MembraneView's Voronoi::cells_tcl.)
proc ::vmdkit::membrane::_cells {xs ys Lx Ly {only ""}} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin cells r $xs $ys $Lx $Ly $only]} { return $r }
    set n [llength $xs]
    # (since 1.6.0) the cells of the first `only` points only, the others
    # bounding them (a protein's atoms): each cell as when every cell is
    # made, the same grid and first radius
    if {$only eq "" || $only > $n} { set only $n }
    if {$n == 0} { return [list {} {}] }
    if {$n == 1} { return [list [list [expr {$Lx * $Ly}]] {}] }
    set X {}; set Y {}
    foreach x $xs y $ys {
        lappend X [expr {$x - $Lx * floor($x / $Lx)}]
        lappend Y [expr {$y - $Ly * floor($y / $Ly)}]
    }
    set sp [expr {sqrt($Lx * $Ly / double($n))}]
    set half [expr {0.5 * min($Lx, $Ly)}]
    set R0 [expr {min(2.5 * $sp, $half)}]
    set cs [expr {max($R0 / 2.0, 1e-3)}]
    set nx [expr {max(1, int($Lx / $cs))}]; set ny [expr {max(1, int($Ly / $cs))}]
    set cx [expr {$Lx / $nx}]; set cy [expr {$Ly / $ny}]
    set G [lrepeat [expr {$nx * $ny}] {}]
    set GX {}; set GY {}
    foreach x $X y $Y {
        set gx [expr {min($nx - 1, int($x / $cx))}]; set gy [expr {min($ny - 1, int($y / $cy))}]
        set q [expr {$gy * $nx + $gx}]
        lset G $q [list {*}[lindex $G $q] $x $y]
        lappend GX $gx; lappend GY $gy
    }
    set areas {}
    set hLx [expr {0.5 * $Lx}]; set hLy [expr {0.5 * $Ly}]
    for {set i 0} {$i < $only} {incr i} {
        set xi [lindex $X $i]; set yi [lindex $Y $i]
        set gx0 [lindex $GX $i]; set gy0 [lindex $GY $i]
        set R $R0
        while 1 {
            set R2 [expr {$R * $R}]
            set kx [expr {int(ceil($R / $cx))}]; set ky [expr {int(ceil($R / $cy))}]
            set cand {}
            if {2 * $kx + 1 <= $nx && 2 * $ky + 1 <= $ny} {
                # the grid cells around, each once: the neighbours' images
                # across the box's edge shifted by a box length
                for {set b -$ky} {$b <= $ky} {incr b} {
                    set vy [expr {$gy0 + $b}]; set gy [expr {$vy % $ny}]
                    set oy [expr {($vy - $gy) / $ny * $Ly - $yi}]
                    set row [expr {$gy * $nx}]
                    for {set a -$kx} {$a <= $kx} {incr a} {
                        set vx [expr {$gx0 + $a}]; set gx [expr {$vx % $nx}]
                        set ox [expr {($vx - $gx) / $nx * $Lx - $xi}]
                        foreach {x y} [lindex $G [expr {$row + $gx}]] {
                            set dx [expr {$x + $ox}]; set dy [expr {$y + $oy}]
                            set d2 [expr {$dx * $dx + $dy * $dy}]
                            if {$d2 <= $R2 && $d2 > 1e-12} { lappend cand $d2 $dx $dy }
                        }
                    }
                }
            } else {
                # a radius near half the box: every point, minimum image
                foreach x $X y $Y {
                    set dx [expr {$x - $xi}]; set dy [expr {$y - $yi}]
                    if {$dx > $hLx} { set dx [expr {$dx - $Lx}] } elseif {$dx < -$hLx} { set dx [expr {$dx + $Lx}] }
                    if {$dy > $hLy} { set dy [expr {$dy - $Ly}] } elseif {$dy < -$hLy} { set dy [expr {$dy + $Ly}] }
                    set d2 [expr {$dx * $dx + $dy * $dy}]
                    if {$d2 <= $R2 && $d2 > 1e-12} { lappend cand $d2 $dx $dy }
                }
            }
            lassign [_clip [lsort -real -stride 3 -index 0 $cand] $R] poly m2
            if {4.0 * $m2 <= $R2 * 1.000001} break
            if {$R >= $half - 1e-9} {
                # a cell reaching half the box (few lipids, a gap): every
                # point with its eight periodic images
                set cand {}
                foreach x $X y $Y {
                    set dx0 [expr {$x - $xi}]; set dy0 [expr {$y - $yi}]
                    if {$dx0 > $hLx} { set dx0 [expr {$dx0 - $Lx}] } elseif {$dx0 < -$hLx} { set dx0 [expr {$dx0 + $Lx}] }
                    if {$dy0 > $hLy} { set dy0 [expr {$dy0 - $Ly}] } elseif {$dy0 < -$hLy} { set dy0 [expr {$dy0 + $Ly}] }
                    foreach kx2 {-1 0 1} {
                        foreach ky2 {-1 0 1} {
                            set dx [expr {$dx0 + $kx2 * $Lx}]; set dy [expr {$dy0 + $ky2 * $Ly}]
                            set d2 [expr {$dx * $dx + $dy * $dy}]
                            if {$d2 > 1e-12} { lappend cand $d2 $dx $dy }
                        }
                    }
                }
                lassign [_clip [lsort -real -stride 3 -index 0 $cand] [expr {max($Lx, $Ly)}]] poly m2
                break
            }
            set R [expr {min($half, $R * 1.7)}]
        }
        set A 0.0
        lassign [lrange $poly end-1 end] px py
        foreach {x y} $poly { set A [expr {$A + $px * $y - $x * $py}]; set px $x; set py $y }
        lappend areas [expr {abs(0.5 * $A)}]
    }
    list $areas {}
}

# The cells in an oblique periodic cell, A = (a, 0), B = (bx, by): as
# _cells, its grid and its neighbours' images in the fractions of A and B.
# A disk of radius R spans R n / (a sin γ) grid cells along A's fraction
# and R n / (b sin γ) along B's; each grid cell visited is an image of its
# own (shifted by whole A and B), so a radius beyond the box's is fine. The
# radius grows to the cell's longer diagonal at most, past which no image
# can cut a cell. Returns {areas {}}.
proc ::vmdkit::membrane::_cells_oblique {xs ys a bx by {only ""}} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin cells_oblique r $xs $ys $a $bx $by $only]} { return $r }
    set n [llength $xs]
    if {$only eq "" || $only > $n} { set only $n }
    set area [expr {$a * $by}]
    if {$n == 0} { return [list {} {}] }
    if {$n == 1} { return [list [list $area] {}] }
    set b [expr {sqrt($bx * $bx + $by * $by)}]
    set sing [expr {$by / $b}]
    set X {}; set Y {}; set FA {}; set FB {}
    foreach x $xs y $ys {
        set sb [expr {$y / $by}]
        set sa [expr {($x - $sb * $bx) / $a}]
        set sa [expr {$sa - floor($sa)}]; set sb [expr {$sb - floor($sb)}]
        lappend FA $sa; lappend FB $sb
        lappend X [expr {$sa * $a + $sb * $bx}]; lappend Y [expr {$sb * $by}]
    }
    set sp [expr {sqrt($area / double($n))}]
    set R0 [expr {2.5 * $sp}]
    set cs [expr {max($R0 / 2.0, 1e-3)}]
    set nx [expr {max(1, int($a / $cs))}]; set ny [expr {max(1, int($b / $cs))}]
    set ha [expr {$a * $sing}]; set hb [expr {$b * $sing}]
    set Rmax [expr {sqrt(max(($a + $bx) ** 2 + $by * $by, ($a - $bx) ** 2 + $by * $by))}]
    set G [lrepeat [expr {$nx * $ny}] {}]
    set GX {}; set GY {}
    foreach x $X y $Y sa $FA sb $FB {
        set gx [expr {min($nx - 1, int($sa * $nx))}]; set gy [expr {min($ny - 1, int($sb * $ny))}]
        set q [expr {$gy * $nx + $gx}]
        lset G $q [list {*}[lindex $G $q] $x $y]
        lappend GX $gx; lappend GY $gy
    }
    set areas {}
    for {set i 0} {$i < $only} {incr i} {
        set xi [lindex $X $i]; set yi [lindex $Y $i]
        set gx0 [lindex $GX $i]; set gy0 [lindex $GY $i]
        set R [expr {min($R0, $Rmax)}]
        while 1 {
            set R2 [expr {$R * $R}]
            set kx [expr {int(ceil($R * $nx / $ha))}]; set ky [expr {int(ceil($R * $ny / $hb))}]
            set cand {}
            for {set j -$ky} {$j <= $ky} {incr j} {
                set vy [expr {$gy0 + $j}]; set gy [expr {$vy % $ny}]
                set sB [expr {($vy - $gy) / $ny}]
                set row [expr {$gy * $nx}]
                for {set k -$kx} {$k <= $kx} {incr k} {
                    set vx [expr {$gx0 + $k}]; set gx [expr {$vx % $nx}]
                    set sA [expr {($vx - $gx) / $nx}]
                    set ox [expr {$sA * $a + $sB * $bx - $xi}]; set oy [expr {$sB * $by - $yi}]
                    foreach {x y} [lindex $G [expr {$row + $gx}]] {
                        set dx [expr {$x + $ox}]; set dy [expr {$y + $oy}]
                        set d2 [expr {$dx * $dx + $dy * $dy}]
                        if {$d2 <= $R2 && $d2 > 1e-12} { lappend cand $d2 $dx $dy }
                    }
                }
            }
            lassign [_clip [lsort -real -stride 3 -index 0 $cand] $R] poly m2
            if {4.0 * $m2 <= $R2 * 1.000001 || $R >= $Rmax} break
            set R [expr {min($Rmax, $R * 1.7)}]
        }
        set A 0.0
        lassign [lrange $poly end-1 end] px py
        foreach {x y} $poly { set A [expr {$A + $px * $y - $x * $py}]; set px $x; set py $y }
        lappend areas [expr {abs(0.5 * $A)}]
    }
    list $areas {}
}

# The square of half-side R around the origin clipped by the bisectors of
# the candidates {d2 dx dy ...} (nearest first); stops once no later
# bisector can cut. Returns {polygon max-vertex-distance²}.
proc ::vmdkit::membrane::_clip {cand R} {
    set poly [list -$R -$R $R -$R $R $R -$R $R]
    set m2 [expr {2.0 * $R * $R}]
    foreach {d2 a b} $cand {
        if {0.25 * $d2 >= $m2} break
        set h [expr {0.5 * $d2}]
        set cut 0
        foreach {x y} $poly { if {$a * $x + $b * $y > $h} { set cut 1; break } }
        if {!$cut} continue
        set out {}
        lassign [lrange $poly end-1 end] px py
        set pin [expr {$a * $px + $b * $py <= $h}]
        foreach {x y} $poly {
            set in [expr {$a * $x + $b * $y <= $h}]
            if {$in != $pin} {
                set den [expr {$a * ($x - $px) + $b * ($y - $py)}]
                if {$den != 0} {
                    set t [expr {($h - $a * $px - $b * $py) / $den}]
                    lappend out [expr {$px + $t * ($x - $px)}] [expr {$py + $t * ($y - $py)}]
                }
            }
            if {$in} { lappend out $x $y }
            set px $x; set py $y; set pin $in
        }
        set poly $out
        if {[llength $poly] < 6} break
        set m2 0.0
        foreach {x y} $poly { set q [expr {$x * $x + $y * $y}]; if {$q > $m2} { set m2 $q } }
    }
    list $poly $m2
}

#---------------------------------------------------------------------------
# table: the records as tables
#---------------------------------------------------------------------------

proc ::vmdkit::membrane::table {rec what args} {
    set call "vmdkit membrane table"
    variable tables; variable needs
    if {[catch {dict get $rec kind} k] || $k ne "membrane"} {
        _fail VALUE $call "not the records of a membrane (vmdkit membrane analyse gives them)"
    }
    if {$what ni $tables} { _fail USAGE $call "there is no table \"$what\"; the tables are [join $tables {, }]" }
    # (since 1.5.0) the tables of the per-lipid quantities, with options of their own
    variable qtables
    if {$what in $qtables} { return [_qtable $call $rec $what $args] }
    # (since 1.6.0) the contacts' tables and the free energy
    variable ctables
    if {$what in $ctables} { return [_ctable $call $rec $what $args] }
    set o [::vmdkit::opts MEMBRANE $call {-frames {} -radius 10.0 -symmetric 0 -surface midplane -maxf 300 -frame ""} $args]
    set need [dict get $needs $what]
    if {$need ne "" && $need ni [dict get $rec what]} {
        _fail VALUE $call "the $what table needs the analysis \"$need\", which was not asked for (analyse -what)"
    }
    set win [dict get $o -frames]
    if {[catch {llength $win} nw] || ($nw != 0 && $nw != 2)} {
        _fail USAGE $call "-frames is {first last}, the frames of the analysis' window, not \"$win\""
    }
    if {$nw == 2} {
        lassign $win a b
        if {![string is integer -strict $a] || ![string is integer -strict $b] || $a > $b} {
            _fail USAGE $call "-frames is {first last}, two frames, the first not after the last, not \"$win\""
        }
        set rec [_window $rec $a $b]
        if {![llength [dict get $rec frames]]} { _fail VALUE $call "no frame of the analysis is within $a to $b" }
    }
    set r [dict get $o -radius]
    if {![::vmdkit::num::isnum $r] || $r <= 0 || $r > 1000} { _fail USAGE $call "-radius is a length in Å, more than 0 and at most 1000, not \"$r\"" }
    if {$what eq "neighbours"} { return [_table_neighbours $rec [expr {double([::vmdkit::num::dec $r])}]] }
    # (since 1.3.0) the profiles' and the surfaces' options
    set sym [dict get $o -symmetric]
    if {$sym ni {0 1}} { _fail USAGE $call "-symmetric is 0 or 1, not \"$sym\"" }
    set surf [dict get $o -surface]
    if {$surf ni {midplane upper lower}} { _fail USAGE $call "-surface is midplane, upper or lower, not \"$surf\"" }
    set maxf [dict get $o -maxf]
    if {![string is integer -strict $maxf] || $maxf < 1} { _fail USAGE $call "-maxf is a number of frames, at least 1, not \"$maxf\"" }
    set one [dict get $o -frame]
    if {$one ne "" && ![string is integer -strict $one]} { _fail USAGE $call "-frame is a frame of the analysis, not \"$one\"" }
    switch -- $what {
        density - potential - peaks { return [_table_$what $rec $sym] }
        curvature - curvature_dist { return [_table_$what $rec $surf $maxf] }
        curvature_summary { return [_table_curvature_summary $rec $maxf] }
        surface { return [_table_surface $rec $surf $one] }
    }
    _table_$what $rec
}

# The records of the frames from a to b (frame numbers, both included):
# every record kept frame by frame, sliced. (MembraneView's analysis
# window, without reading the frames again.)
proc ::vmdkit::membrane::_window {rec a b} {
    variable perframe
    set keep {}
    set k 0
    foreach f [dict get $rec frames] {
        if {$f >= $a && $f <= $b} { lappend keep $k }
        incr k
    }
    dict set rec frames [lmap k $keep {lindex [dict get $rec frames] $k}]
    foreach key $perframe {
        if {![dict exists $rec $key]} continue
        set v [dict get $rec $key]
        if {![llength $v]} continue
        dict set rec $key [lmap k $keep {lindex $v $k}]
    }
    return $rec
}

# A record kept a value a lipid a frame, as lists ("" where none), packed
# or not.
proc ::vmdkit::membrane::_lists {rec key} {
    set c 0
    if {[dict exists $rec compact]} { set c [dict get $rec compact] }
    lmap b [dict get $rec $key] {_vals $b $c}
}

# Each lipid's residue name and insertion code ("" for none), for the
# tables' last columns.
proc ::vmdkit::membrane::_info {rec} {
    if {[dict exists $rec lipid_info]} { return [dict get $rec lipid_info] }
    lrepeat [llength [dict get $rec lipids]] {"" ""}
}

proc ::vmdkit::membrane::_table_frames {rec} {
    set cols [list frame centre thickness n_upper n_lower n_middle area apl apl_upper apl_lower]
    set rows {}
    foreach f [dict get $rec frames] c [dict get $rec centre] th [dict get $rec thickness] \
            n [dict get $rec counts] b [dict get $rec box] {
        lassign $n nu nl nm
        lassign $b Lp Lq - g
        # (a box not rectangular: its area a b sin γ)
        if {$g eq "" || $g == 90.0} {
            set A [expr {$Lp * $Lq}]
        } else {
            set A [expr {$Lp * $Lq * sin($g * 0.017453292519943295)}]
        }
        set apl ""; set au ""; set al ""
        if {$nu && $nl} { set apl [expr {2.0 * $A / ($nu + $nl)}] }
        if {$nu} { set au [expr {$A / $nu}] }
        if {$nl} { set al [expr {$A / $nl}] }
        lappend rows [list $f $c $th $nu $nl $nm $A $apl $au $al]
    }
    ::vmdkit::table::from_rows $cols $rows
}

# Each lipid's leaflet over the frames: the share of frames in each, the
# one it was in most (upper, lower, middle; ties in that order), and its
# changes from one leaflet to the other (a stay in the middle between two
# frames of one leaflet is none).
proc ::vmdkit::membrane::_table_leaflets {rec} {
    set ids [dict get $rec lipids]
    set n [llength $ids]
    set cu [lrepeat $n 0]; set cl [lrepeat $n 0]; set cm [lrepeat $n 0]
    foreach s [dict get $rec leaf] {
        set i 0
        foreach c [split $s ""] {
            switch -- $c { u { lset cu $i [expr {[lindex $cu $i] + 1}] } l { lset cl $i [expr {[lindex $cl $i] + 1}] } default { lset cm $i [expr {[lindex $cm $i] + 1}] } }
            incr i
        }
    }
    set nfl [lrepeat $n 0]
    foreach e [_flip_events $rec] { set i [lindex $e 0]; lset nfl $i [expr {[lindex $nfl $i] + 1}] }
    set nf [llength [dict get $rec leaf]]
    set rows {}
    foreach id $ids u $cu l $cl md $cm k $nfl in [_info $rec] {
        lassign $id sp chain seg resid
        if {$u >= $l && $u >= $md} { set lf upper } elseif {$l >= $md} { set lf lower } else { set lf middle }
        lappend rows [list $sp $chain $seg $resid $lf [expr {double($u) / $nf}] [expr {double($l) / $nf}] [expr {double($md) / $nf}] $k {*}$in]
    }
    # (resname and insertion: since 1.3.0, at the end)
    ::vmdkit::table::from_rows {species chain segname resid leaflet upper lower middle flips resname insertion} $rows
}

# The leaflet changes: {lipid sample from to}, a lipid's leaflet compared
# with the last one it was in (a frame in the middle is none).
proc ::vmdkit::membrane::_flip_events {rec} {
    set n [llength [dict get $rec lipids]]
    set last [lrepeat $n ""]
    set ev {}
    set k 0
    foreach s [dict get $rec leaf] {
        set i 0
        foreach c [split $s ""] {
            if {$c ne "m"} {
                set p [lindex $last $i]
                if {$p ne $c} {
                    if {$p ne ""} { lappend ev [list $i $k $p $c] }
                    lset last $i $c
                }
            }
            incr i
        }
        incr k
    }
    return $ev
}

proc ::vmdkit::membrane::_table_flips {rec} {
    set ids [dict get $rec lipids]
    set frames [dict get $rec frames]
    set info [_info $rec]
    set rows {}
    foreach e [_flip_events $rec] {
        lassign $e i k p c
        lassign [lindex $ids $i] sp chain seg resid
        lappend rows [list $sp $chain $seg $resid [lindex $frames $k] [_side $p] [_side $c] {*}[lindex $info $i]]
    }
    ::vmdkit::table::from_rows {species chain segname resid frame from to resname insertion} $rows
}
proc ::vmdkit::membrane::_side {c} { dict get {u upper l lower m middle} $c }

# Mean and sd (n − 1) of samples gathered per {species leaflet}; rows in
# the order of the species, upper then lower; "" for a sd of one sample.
proc ::vmdkit::membrane::_by_species {rec values} {
    set species {}
    foreach id [dict get $rec lipids] { set sp [lindex $id 0]; if {$sp ni $species} { lappend species $sp } }
    set spl [lmap id [dict get $rec lipids] {lindex $id 0}]
    foreach vs $values s [dict get $rec leaf] {
        foreach v $vs c [split $s ""] sp $spl {
            if {$v eq "" || $c eq "m"} continue
            lappend V($sp,$c) $v
        }
    }
    set rows {}
    foreach sp $species {
        foreach c {u l} {
            if {![info exists V($sp,$c)]} continue
            set n [llength $V($sp,$c)]
            set mean [expr {[::tcl::mathop::+ 0.0 {*}$V($sp,$c)] / $n}]
            set sd ""
            if {$n > 1} {
                set ss 0.0
                foreach v $V($sp,$c) { set ss [expr {$ss + ($v - $mean) * ($v - $mean)}] }
                set sd [expr {sqrt($ss / ($n - 1))}]
            }
            lappend rows [list $sp [_side $c] $n $mean $sd]
        }
    }
    return $rows
}

proc ::vmdkit::membrane::_table_areas {rec} {
    ::vmdkit::table::from_rows {species leaflet n area sd} [_by_species $rec [_lists $rec voronoi]]
}
proc ::vmdkit::membrane::_table_tilt {rec} {
    ::vmdkit::table::from_rows {species leaflet n tilt sd} [_by_species $rec [_lists $rec tilt]]
}

# Per slot (a species' chain's carbon, or a coarse-grained bond): S in the
# upper leaflet, the lower, and both, over every frame and lipid; "" where
# none.
proc ::vmdkit::membrane::_table_order {rec} {
    set slots [dict get $rec slots]
    set ns [llength $slots]
    set tot [lrepeat [expr {4 * $ns}] 0.0]
    foreach sums [dict get $rec order] {
        set tot [lmap a $tot b $sums {expr {$a + $b}}]
    }
    set rows {}
    set j 0
    foreach sl $slots {
        lassign $sl sp chain pos name kind
        lassign [lrange $tot $j [expr {$j + 3}]] su nu sl2 nl
        incr j 4
        set nu [expr {int(round($nu))}]; set nl [expr {int(round($nl))}]
        set u ""; set l ""; set b ""
        if {$nu} { set u [expr {$su / $nu}] }
        if {$nl} { set l [expr {$sl2 / $nl}] }
        if {$nu + $nl} { set b [expr {($su + $sl2) / ($nu + $nl)}] }
        lappend rows [list $sp $chain $pos $name $kind $u $l $b $nu $nl]
    }
    ::vmdkit::table::from_rows {species chain position name kind upper lower both n_upper n_lower} $rows
}

# (since 1.3.0) Each lipid's head at every frame: in the membrane's plane
# (in the box) and its height from the bilayer's centre.
proc ::vmdkit::membrane::_table_heads {rec} {
    set ids [dict get $rec lipids]
    set info [_info $rec]
    set rows {}
    foreach f [dict get $rec frames] hb [_lists $rec heads] s [dict get $rec leaf] {
        set i 0
        foreach {x y z} $hb c [split $s ""] {
            lassign [lindex $ids $i] sp chain seg resid
            lappend rows [list $f $sp $chain $seg $resid [_side $c] $x $y $z {*}[lindex $info $i]]
            incr i
        }
    }
    ::vmdkit::table::from_rows [list frame species chain segname resid leaflet x y height resname insertion] $rows
}

# The angle (degrees) of unit vectors (3 values a lipid) against each
# lipid's leaflet's outward normal (either way in the middle); "" for none.
proc ::vmdkit::membrane::_angles {v leaf} {
    set out {}
    foreach {vx vy vz} $v c [split $leaf ""] {
        if {$vx eq "" || ($vx == 0 && $vy == 0 && $vz == 0)} { lappend out ""; continue }
        if {$c eq "u"} { set cs $vz } elseif {$c eq "l"} { set cs [expr {-$vz}] } else { set cs [expr {abs($vz)}] }
        lappend out [expr {acos(max(-1.0, min(1.0, $cs))) * 57.29577951308232}]
    }
    return $out
}

# Per species and leaflet: the headgroup's angle (P to N against the
# leaflet's outward normal) and the splay of the two chains, their mean and
# sd over the lipid-frames. (MembraneView's angles, head and splay.)
proc ::vmdkit::membrane::_table_orientation {rec} {
    set hv [lmap v [_lists $rec hvec] s [dict get $rec leaf] {_angles $v $s}]
    set rh [_by_species $rec $hv]
    set rs [_by_species $rec [_lists $rec splay]]
    foreach r $rs { set S([lindex $r 0],[lindex $r 1]) [lrange $r 2 4] }
    foreach r $rh { set H([lindex $r 0],[lindex $r 1]) [lrange $r 2 4] }
    set keys {}
    foreach r [concat $rh $rs] { set k "[lindex $r 0],[lindex $r 1]"; if {$k ni $keys} { lappend keys $k } }
    set rows {}
    foreach sp [_species_order $rec] {
        foreach side {upper lower} {
            set k "$sp,$side"
            if {$k ni $keys} continue
            set h {0 "" ""}; set p {0 "" ""}
            if {[info exists H($k)]} { set h $H($k) }
            if {[info exists S($k)]} { set p $S($k) }
            lappend rows [list $sp $side {*}$h {*}$p]
        }
    }
    ::vmdkit::table::from_rows {species leaflet n_head head_angle head_sd n_splay splay splay_sd} $rows
}
proc ::vmdkit::membrane::_species_order {rec} {
    set out {}
    foreach id [dict get $rec lipids] { set sp [lindex $id 0]; if {$sp ni $out} { lappend out $sp } }
    return $out
}

# Per species and leaflet: the mean and sd of each of the geometry's
# values (the chains' end-to-end distances, the radius of gyration, each
# pair's distance), over the lipid-frames.
proc ::vmdkit::membrane::_table_geometry {rec} {
    set gcols [dict get $rec geometry_columns]
    set ng [llength $gcols]
    set G [_lists $rec geometry]
    set cols {species leaflet n}
    set parts {}
    for {set j 0} {$j < $ng} {incr j} {
        lappend cols [lindex $gcols $j] [lindex $gcols $j]_sd
        set vals [lmap g $G {
            set v {}
            for {set i $j} {$i < [llength $g]} {incr i $ng} { lappend v [lindex $g $i] }
            set v
        }]
        foreach r [_by_species $rec $vals] { set V($j,[lindex $r 0],[lindex $r 1]) [lrange $r 2 4] }
    }
    set rows {}
    foreach sp [_species_order $rec] {
        foreach side {upper lower} {
            set row [list $sp $side]
            set n ""; set any 0
            for {set j 0} {$j < $ng} {incr j} {
                if {[info exists V($j,$sp,$side)]} {
                    lassign $V($j,$sp,$side) nj mj sj
                    if {$n eq "" || $j == 2} { set n $nj }
                    lappend row $mj $sj
                    set any 1
                } else {
                    lappend row "" ""
                }
            }
            if {!$any} continue
            lappend rows [linsert $row 2 $n]
        }
    }
    ::vmdkit::table::from_rows $cols $rows
}

# Per species and leaflet: how many lipids of its own leaflet each lipid
# has its head within radius R of, in the plane, over the lipid-frames.
# (MembraneView's neighbours.)
proc ::vmdkit::membrane::_table_neighbours {rec R} {
    set nb [lmap hb [_lists $rec heads] s [dict get $rec leaf] b [dict get $rec box] {
        lassign $b Lp Lq Ln g
        if {$g eq ""} { set g 90.0 }
        _neighbours $hb $s $Lp $Lq [_cell $Lp $Lq $Ln $g] $R
    }]
    set rows [_by_species $rec $nb]
    ::vmdkit::table::from_rows {species leaflet n neighbours sd} $rows
}
# The neighbours of every lipid at a frame ("" for a lipid in the middle):
# cells at least R wide in a rectangular box (MembraneView's
# neighbours_tcl); every pair by the minimum image in an oblique cell.
proc ::vmdkit::membrane::_neighbours {hb leaf Lp Lq ob R} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {$ob eq "" && [::vmdkit::native::_twin neighbours r $hb $leaf $Lp $Lq $R]} { return $r }
    set R2 [expr {$R * $R}]
    set X {}; set Y {}
    foreach {x y z} $hb { lappend X $x; lappend Y $y }
    if {$ob ne ""} {
        set out {}
        set i 0
        foreach x $X y $Y c [split $leaf ""] {
            if {$c ne "u" && $c ne "l"} { lappend out ""; incr i; continue }
            set n 0
            set j 0
            foreach x2 $X y2 $Y c2 [split $leaf ""] {
                if {$j != $i && $c2 eq $c} {
                    lassign [_mio [expr {$x2 - $x}] [expr {$y2 - $y}] 0.0 $ob] dx dy
                    if {$dx * $dx + $dy * $dy <= $R2} { incr n }
                }
                incr j
            }
            lappend out $n
            incr i
        }
        return $out
    }
    set mx [expr {max(1, min(1024, int($Lp / $R)))}]; set my [expr {max(1, min(1024, int($Lq / $R)))}]
    # (since 1.6.0: each cell holds its heads' index and position, the
    # same arithmetic, the same order)
    set XX {}; set YY {}
    set i 0
    foreach x $X y $Y c [split $leaf ""] {
        set x [expr {$x - $Lp * floor($x / $Lp)}]; set y [expr {$y - $Lq * floor($y / $Lq)}]
        lappend XX $x; lappend YY $y
        if {$c eq "u" || $c eq "l"} {
            lappend C($c,[expr {min($my - 1, int($y / $Lq * $my)) * $mx + min($mx - 1, int($x / $Lp * $mx))}]) $i $x $y
        }
        incr i
    }
    foreach side {u l} {
        set G($side) {}
        for {set q 0} {$q < $mx * $my} {incr q} {
            if {[info exists C($side,$q)]} { lappend G($side) $C($side,$q) } else { lappend G($side) {} }
        }
    }
    set hLp [expr {0.5 * $Lp}]; set hLq [expr {0.5 * $Lq}]
    if {$mx >= 3} { set as {-1 0 1} } else { set as {}; for {set a 0} {$a < $mx} {incr a} { lappend as $a } }
    if {$my >= 3} { set bs {-1 0 1} } else { set bs {}; for {set b 0} {$b < $my} {incr b} { lappend bs $b } }
    set out {}
    set i 0
    foreach x $XX y $YY c [split $leaf ""] {
        if {$c ne "u" && $c ne "l"} { lappend out ""; incr i; continue }
        set c0 [expr {min($mx - 1, int($x / $Lp * $mx))}]; set c1 [expr {min($my - 1, int($y / $Lq * $my))}]
        set Gc $G($c)
        set n 0
        foreach b $bs {
            if {$my >= 3} { set gy [expr {($c1 + $b) % $my}] } else { set gy $b }
            foreach a $as {
                if {$mx >= 3} { set gx [expr {($c0 + $a) % $mx}] } else { set gx $a }
                foreach {j x2 y2} [lindex $Gc [expr {$gy * $mx + $gx}]] {
                    if {$j == $i} continue
                    set dx [expr {$x2 - $x}]; set dy [expr {$y2 - $y}]
                    if {$dx > $hLp} { set dx [expr {$dx - $Lp}] } elseif {$dx < -$hLp} { set dx [expr {$dx + $Lp}] }
                    if {$dy > $hLq} { set dy [expr {$dy - $Lq}] } elseif {$dy < -$hLq} { set dy [expr {$dy + $Lq}] }
                    if {$dx * $dx + $dy * $dy <= $R2} { incr n }
                }
            }
        }
        lappend out $n
        incr i
    }
    return $out
}

# The protein at every frame: its centre in the plane, its rotation since
# the first frame analysed (degrees, anticlockwise, followed through ±180),
# and its share of each leaflet's area (the box's less the lipids' Voronoi
# cells; "" without the Voronoi analysis). (MembraneView's prot_rotation.)
proc ::vmdkit::membrane::_table_protein {rec} {
    set pa {}
    if {[dict exists $rec protein_area]} { set pa [dict get $rec protein_area] }
    set rows {}
    set prev ""; set acc 0.0
    set k 0
    foreach f [dict get $rec frames] c [dict get $rec pcentre] a [dict get $rec protein_angle] {
        if {$prev eq ""} {
            set acc $a
        } else {
            set d [expr {$a - $prev}]
            set acc [expr {$acc + $d - 6.283185307179586 * round($d / 6.283185307179586)}]
        }
        set prev $a
        lassign [lindex $pa $k] au al
        if {![llength $pa]} { set au ""; set al "" }
        lappend rows [list $f {*}$c [expr {$acc * 57.29577951308232}] $au $al]
        incr k
    }
    ::vmdkit::table::from_rows [list frame x y rotation area_upper area_lower] $rows
}

# Per species and leaflet: the in-plane distance of the lipids' heads to
# the protein, over the lipid-frames within the reach (analyse -rmax).
proc ::vmdkit::membrane::_table_distances {rec} {
    ::vmdkit::table::from_rows {species leaflet n distance sd} [_by_species $rec [_lists $rec pdist]]
}

# At every frame, per species and leaflet: the mean of its lipids' own
# order (each lipid's terms averaged), and how many lipids.
proc ::vmdkit::membrane::_table_lipid_order {rec} {
    set spl [lmap id [dict get $rec lipids] {lindex $id 0}]
    set species [_species_order $rec]
    set rows {}
    foreach f [dict get $rec frames] vs [_lists $rec order_lipid] s [dict get $rec leaf] {
        array unset A
        foreach v $vs c [split $s ""] sp $spl {
            if {$v eq "" || $c eq "m"} continue
            lappend A($sp,$c) $v
        }
        foreach sp $species {
            foreach c {u l} {
                if {![info exists A($sp,$c)]} continue
                set n [llength $A($sp,$c)]
                lappend rows [list $f $sp [_side $c] $n [expr {[::tcl::mathop::+ 0.0 {*}$A($sp,$c)] / $n}]]
            }
        }
    }
    ::vmdkit::table::from_rows [list frame species leaflet n order] $rows
}

# --- neighbours, pair thickness, the per-lipid quantities, g(r) and enrichment (since 1.5.0) --
# What MembraneView's port found missing in its phase 2 (its ROADMAP, "For
# VMDKit's next release"), from MembraneView (VMD-Membrane-Analysis,
# 2026-10-09), its arithmetic kept, through the port, which had lifted them
# (VMDKit-plugin-projects/MembraneView, lib/core.tcl and lib/results.tcl):
#   core.tcl       protein_selections (-protein auto), vor_every and
#                  surf_every of the pass
#   mapengine.tcl  lvalues (the quantities), lseries, neighbours_tcl,
#                  dprofile, ldist, _histograms
#   contacts.tcl   pair_thickness_tcl (MOSAICS's membrane_thickness)
#   results.tcl    rdf, _rdf_pass, enrichment
# A hexagonal box, which MembraneView takes as rectangular, through the
# oblique cell. A lipid counts in the leaflet it is in at each frame.

namespace eval ::vmdkit::membrane {
    variable analyses; variable perframe; variable perlipid; variable tables; variable needs
    lappend analyses neighbours pair_thickness
    lappend perframe neighbours pair_thickness
    lappend perlipid neighbours pair_thickness
    # the tables of the per-lipid quantities, with options of their own
    variable qtables {series rdf enrichment enrichment_profile profile distribution distribution_summary}
    lappend tables {*}$qtables
    foreach {k v} {series {} rdf heads enrichment protein enrichment_profile protein profile protein
            distribution {} distribution_summary {}} { dict set needs $k $v }
    # each quantity: {analysis record} (MembraneView's lvalues); pair:LABEL
    # for each of -pairs
    variable quantity_specs {
        area {voronoi voronoi} order {order order_lipid} tilt {tilt tilt} height {heads heads}
        splay {orientation splay} chain_length {geometry geometry} rg {geometry geometry}
        distance {protein pdist} neighbours {neighbours neighbours} pair_thickness {pair_thickness pair_thickness}
    }
    # nucleotides of coarse-grained models (Martini: backbone beads BB1
    # BB2 BB3), which VMD's nucleic does not know (MembraneView's topo.tcl)
    variable nucleic_pattern {^([DR]?[ACGTU][35]?|ADE|GUA|CYT|URA|THY)$}
    # the blocks of frames of a profile's standard errors
    variable nblocks 5
}

# The options of the neighbours, the pair thickness and every n-th frame,
# checked: {-nbr_radius R -pair_xy R -vor_every n -surf_every n}.
proc ::vmdkit::membrane::_check_every {call o} {
    set out {}
    foreach k {-nbr_radius -pair_xy} {
        set v [dict get $o $k]
        if {![::vmdkit::num::isnum $v] || $v <= 0 || $v > 1000} {
            _fail USAGE $call "$k is a length in Å, more than 0 and at most 1000, not \"$v\""
        }
        dict set out $k [expr {double([::vmdkit::num::dec $v])}]
    }
    foreach k {-vor_every -surf_every} {
        set v [string trim [dict get $o $k]]
        if {![regexp {^[0-9]+$} $v] || [scan $v %d n] != 1 || $n < 1 || $n > 100000} {
            _fail USAGE $call "$k is a number of frames, 1 to 100000, not \"$v\""
        }
        dict set out $k $n
    }
    return $out
}
# The options kept in the records: a radius when its analysis was asked
# for, every n-th frame when it is not every frame.
proc ::vmdkit::membrane::_note_every {recvar what every} {
    upvar 1 $recvar rec
    if {"neighbours" in $what} { dict set rec options -nbr_radius [dict get $every -nbr_radius] }
    if {"pair_thickness" in $what} { dict set rec options -pair_xy [dict get $every -pair_xy] }
    if {"voronoi" in $what && [dict get $every -vor_every] != 1} { dict set rec options -vor_every [dict get $every -vor_every] }
    if {"surface" in $what && [dict get $every -surf_every] != 1} { dict set rec options -surf_every [dict get $every -surf_every] }
}

# -protein auto: MembraneView's automatic protein (protein_selections).
# VMD's protein and the amino acids of all-atom, Martini and SIRAH proteins
# by residue name, not the lipids; when there is none, a nucleic acid
# (VMD's nucleic, and the residues named as nucleotides that hold a BB2
# bead), its phosphorus or first backbone beads its reference atoms
# (-protref auto). {selection reference}, or {} when there is neither.
proc ::vmdkit::membrane::_protein_auto {m lip pref} {
    variable protein_names; variable nucleic_pattern
    foreach L [dict get $lip lipids] { foreach i [dict get $L atoms] { set own($i) 1 } }
    set text "protein or [_resname_sel $protein_names]"
    set n 0
    foreach i [[::vmdkit::vmd::sel $m $text] get index] { if {![info exists own($i)]} { incr n } }
    if {$n} { return [list $text $pref] }
    set rn {}
    foreach r [lsort -unique [[::vmdkit::vmd::sel $m "name BB2 and not (protein or nucleic)"] get resname]] {
        if {[regexp $nucleic_pattern [string toupper $r]]} { lappend rn $r }
    }
    set text nucleic
    if {[llength $rn]} { set text "nucleic or [_resname_sel $rn]" }
    foreach i [[::vmdkit::vmd::sel $m $text] get index] { if {![info exists own($i)]} { incr n } }
    if {!$n} { return {} }
    if {$pref eq "auto"} { set pref "name P BB BB1" }
    list $text $pref
}

# The pair thickness of every lipid at a frame: the height of the upper of
# two heads above the lower, the other the nearest head of the other
# leaflet within R in the plane (of two as near, the first met; one at
# exactly R counts); "" without one, or for a lipid in the middle. Cells at
# least R wide (at most 1024 along an axis), in a rectangular box as
# MembraneView's pair_thickness_tcl; in an oblique cell along its sides,
# by the minimum image. (MOSAICS's membrane_thickness, as MembraneView has
# it, the heads as the lipids' places.)
proc ::vmdkit::membrane::_pair_thickness {hx hy hz leaf Lp Lq ob R} {
    if {$ob eq ""} { return [_pair_thickness_box $hx $hy $hz $leaf $Lp $Lq $R] }
    set R2 [expr {$R * $R}]
    set cs [split $leaf ""]
    lassign [_grid_cells $hx $hy $cs $Lp $Lq $ob $R] mx my g X Y
    array set G $g
    if {$mx >= 3} { set as {-1 0 1} } else { set as {}; for {set a 0} {$a < $mx} {incr a} { lappend as $a } }
    if {$my >= 3} { set bs {-1 0 1} } else { set bs {}; for {set b 0} {$b < $my} {incr b} { lappend bs $b } }
    set hLp [expr {0.5 * $Lp}]; set hLq [expr {0.5 * $Lq}]
    set out {}
    foreach x $X y $Y z $hz c $cs {
        if {$c ne "u" && $c ne "l"} { lappend out ""; continue }
        if {$c eq "u"} { set o l } else { set o u }
        lassign [_grid_of $x $y $Lp $Lq $ob $mx $my] c0 c1
        set best -1; set bd $R2
        foreach b $bs {
            if {$my >= 3} { set gy [expr {($c1 + $b) % $my}] } else { set gy $b }
            foreach a $as {
                if {$mx >= 3} { set gx [expr {($c0 + $a) % $mx}] } else { set gx $a }
                foreach j [lindex $G($o) [expr {$gy * $mx + $gx}]] {
                    set dx [expr {[lindex $X $j] - $x}]; set dy [expr {[lindex $Y $j] - $y}]
                    if {$ob eq ""} {
                        if {$dx > $hLp} { set dx [expr {$dx - $Lp}] } elseif {$dx < -$hLp} { set dx [expr {$dx + $Lp}] }
                        if {$dy > $hLq} { set dy [expr {$dy - $Lq}] } elseif {$dy < -$hLq} { set dy [expr {$dy + $Lq}] }
                    } else {
                        lassign [_mio $dx $dy 0.0 $ob] dx dy
                    }
                    set d2 [expr {$dx * $dx + $dy * $dy}]
                    if {$d2 < $bd || ($best < 0 && $d2 <= $bd)} { set bd $d2; set best $j }
                }
            }
        }
        if {$best < 0} {
            lappend out ""
        } elseif {$c eq "u"} {
            lappend out [expr {$z - [lindex $hz $best]}]
        } else {
            lappend out [expr {[lindex $hz $best] - $z}]
        }
    }
    return $out
}
# The heads of each leaflet in cells at least R wide: {mx my G X Y}, G(u)
# and G(l) lists of the lipids in each cell (cell (i, j) at j·mx + i), X Y
# the heads wrapped into the box (into the cell: its fractions of the sides
# a and b, for an oblique one).
# The records with each lipid's neighbours and pair thickness added at
# every frame, from their own heads, leaflets and boxes (since 1.6.0): what
# analyse -what {neighbours pair_thickness} keeps, the same numbers, made
# when they are first wanted instead of in the pass (MembraneView counts
# them when asked).
proc ::vmdkit::membrane::extend {rec args} {
    set call "vmdkit membrane extend"
    _check_rec $call $rec
    set o [::vmdkit::opts MEMBRANE $call {-what {neighbours pair_thickness} -nbr_radius 10.0 -pair_xy 6.0} $args]
    set items [dict get $o -what]
    if {[catch {llength $items}] || ![llength $items]} {
        _fail USAGE $call "-what is neighbours, pair_thickness or both, not \"$items\""
    }
    foreach w $items {
        if {$w ni {neighbours pair_thickness}} { _fail USAGE $call "-what is neighbours, pair_thickness or both, not \"$w\"" }
    }
    set every [_check_every $call [dict create -nbr_radius [dict get $o -nbr_radius] -pair_xy [dict get $o -pair_xy] -vor_every 1 -surf_every 1]]
    set what [dict get $rec what]
    if {"heads" ni $what || ![dict exists $rec heads]} {
        _fail VALUE $call "the neighbours and the pair thickness need the analysis \"heads\", which was not asked for (analyse -what)"
    }
    set compact 0
    if {[dict exists $rec compact]} { set compact [dict get $rec compact] }
    set wn [expr {"neighbours" in $items}]; set wpt [expr {"pair_thickness" in $items}]
    set RN {}; set RP {}
    foreach b [dict get $rec box] leaf [dict get $rec leaf] hb [dict get $rec heads] {
        lassign $b Lp Lq Ln g
        set ob [_cell $Lp $Lq $Ln $g]
        set hb [_vals $hb $compact]
        if {$wn} { lappend RN [_keep [_neighbours $hb $leaf $Lp $Lq $ob [dict get $every -nbr_radius]] $compact] }
        if {$wpt} {
            set hx {}; set hy {}; set hz {}
            foreach {x y z} $hb { lappend hx $x; lappend hy $y; lappend hz $z }
            lappend RP [_keep [_pair_thickness $hx $hy $hz $leaf $Lp $Lq $ob [dict get $every -pair_xy]] $compact]
        }
    }
    if {$wn} { dict set rec neighbours $RN }
    if {$wpt} { dict set rec pair_thickness $RP }
    foreach w $items { if {$w ni $what} { lappend what $w } }
    dict set rec what $what
    _note_every rec $items $every
    return $rec
}

# _pair_thickness in a rectangular box (since 1.6.0: each cell holds its
# heads' index and position; the same arithmetic, the same order, so the
# same partner when two are as near).
proc ::vmdkit::membrane::_pair_thickness_box {hx hy hz leaf Lp Lq R} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin pair_thickness r $hx $hy $hz $leaf $Lp $Lq $R]} { return $r }
    set R2 [expr {$R * $R}]
    set cs [split $leaf ""]
    set mx [expr {max(1, min(1024, int($Lp / $R)))}]; set my [expr {max(1, min(1024, int($Lq / $R)))}]
    set X {}; set Y {}
    set i 0
    foreach x $hx y $hy c $cs {
        set x [expr {$x - $Lp * floor($x / $Lp)}]; set y [expr {$y - $Lq * floor($y / $Lq)}]
        lappend X $x; lappend Y $y
        if {$c eq "u" || $c eq "l"} {
            lappend C($c,[expr {min($my - 1, int($y / $Lq * $my)) * $mx + min($mx - 1, int($x / $Lp * $mx))}]) $i $x $y
        }
        incr i
    }
    foreach side {u l} {
        set G($side) {}
        for {set q 0} {$q < $mx * $my} {incr q} {
            if {[info exists C($side,$q)]} { lappend G($side) $C($side,$q) } else { lappend G($side) {} }
        }
    }
    if {$mx >= 3} { set as {-1 0 1} } else { set as {}; for {set a 0} {$a < $mx} {incr a} { lappend as $a } }
    if {$my >= 3} { set bs {-1 0 1} } else { set bs {}; for {set b 0} {$b < $my} {incr b} { lappend bs $b } }
    set hLp [expr {0.5 * $Lp}]; set hLq [expr {0.5 * $Lq}]
    set out {}
    foreach x $X y $Y z $hz c $cs {
        if {$c ne "u" && $c ne "l"} { lappend out ""; continue }
        if {$c eq "u"} { set Go $G(l) } else { set Go $G(u) }
        set c0 [expr {min($mx - 1, int($x / $Lp * $mx))}]; set c1 [expr {min($my - 1, int($y / $Lq * $my))}]
        set best -1; set bd $R2
        foreach b $bs {
            if {$my >= 3} { set gy [expr {($c1 + $b) % $my}] } else { set gy $b }
            foreach a $as {
                if {$mx >= 3} { set gx [expr {($c0 + $a) % $mx}] } else { set gx $a }
                foreach {j x2 y2} [lindex $Go [expr {$gy * $mx + $gx}]] {
                    set dx [expr {$x2 - $x}]; set dy [expr {$y2 - $y}]
                    if {$dx > $hLp} { set dx [expr {$dx - $Lp}] } elseif {$dx < -$hLp} { set dx [expr {$dx + $Lp}] }
                    if {$dy > $hLq} { set dy [expr {$dy - $Lq}] } elseif {$dy < -$hLq} { set dy [expr {$dy + $Lq}] }
                    set d2 [expr {$dx * $dx + $dy * $dy}]
                    if {$d2 < $bd || ($best < 0 && $d2 <= $bd)} { set bd $d2; set best $j }
                }
            }
        }
        if {$best < 0} {
            lappend out ""
        } elseif {$c eq "u"} {
            lappend out [expr {$z - [lindex $hz $best]}]
        } else {
            lappend out [expr {[lindex $hz $best] - $z}]
        }
    }
    return $out
}

proc ::vmdkit::membrane::_grid_cells {hx hy cs Lp Lq ob R} {
    if {$ob eq ""} {
        set mx [expr {max(1, min(1024, int($Lp / $R)))}]; set my [expr {max(1, min(1024, int($Lq / $R)))}]
    } else {
        # (the cell's heights across its sides: its area over each side)
        lassign $ob a bx by
        set mx [expr {max(1, min(1024, int($a * $by / $Lq / $R)))}]; set my [expr {max(1, min(1024, int($by / $R)))}]
    }
    foreach side {u l} { set G($side) [lrepeat [expr {$mx * $my}] {}] }
    set X {}; set Y {}
    set i 0
    foreach x $hx y $hy c $cs {
        if {$ob eq ""} {
            set x [expr {$x - $Lp * floor($x / $Lp)}]; set y [expr {$y - $Lq * floor($y / $Lq)}]
        } else {
            lassign [_frac $x $y $Lp $Lq $ob] fa fb
            lassign [_unfrac [expr {$fa - floor($fa)}] [expr {$fb - floor($fb)}] $Lp $Lq $ob] x y
        }
        lappend X $x; lappend Y $y
        if {$c eq "u" || $c eq "l"} {
            lassign [_grid_of $x $y $Lp $Lq $ob $mx $my] gx gy
            set q [expr {$gy * $mx + $gx}]
            lset G($c) $q [list {*}[lindex $G($c) $q] $i]
        }
        incr i
    }
    list $mx $my [array get G] $X $Y
}
# The cell {i j} of a point wrapped into the box.
proc ::vmdkit::membrane::_grid_of {x y Lp Lq ob mx my} {
    if {$ob eq ""} {
        return [list [expr {min($mx - 1, int($x / $Lp * $mx))}] [expr {min($my - 1, int($y / $Lq * $my))}]]
    }
    lassign [_frac $x $y $Lp $Lq $ob] fa fb
    set fa [expr {$fa - floor($fa)}]; set fb [expr {$fb - floor($fb)}]
    list [expr {min($mx - 1, int($fa * $mx))}] [expr {min($my - 1, int($fb * $my))}]
}

#---------------------------------------------------------------------------
# The per-lipid quantities
#---------------------------------------------------------------------------

proc ::vmdkit::membrane::_check_rec {call rec} {
    if {[catch {dict get $rec kind} k] || $k ne "membrane"} {
        _fail VALUE $call "not the records of a membrane (vmdkit membrane analyse gives them)"
    }
}

# The quantities the records have, in this order: area order tilt height
# splay chain_length rg, pair:LABEL for each of -pairs, distance neighbours
# pair_thickness. (MembraneView's lq_list.)
proc ::vmdkit::membrane::quantities {rec} {
    variable quantity_specs
    _check_rec "vmdkit membrane quantities" $rec
    set what [dict get $rec what]
    set out {}
    dict for {q spec} $quantity_specs {
        lassign $spec an key
        if {$an in $what && [dict exists $rec $key]} { lappend out $q }
        if {$q eq "rg" && "geometry" in $what && [dict exists $rec geometry_columns]} {
            foreach c [lrange [dict get $rec geometry_columns] 3 end] { lappend out pair:$c }
        }
    }
    # (since 1.6.0) the contact counts
    lappend out {*}[_contact_quantities $rec]
    return $out
}

# Quantity q of every lipid at every frame of the records: a list per frame
# of a value per lipid ("" where a lipid has none), an empty list for a
# frame without the quantity's record (Voronoi every n-th frame).
proc ::vmdkit::membrane::values {rec q} {
    set call "vmdkit membrane values"
    _check_rec $call $rec
    _quantity_values $call $rec $q
}
proc ::vmdkit::membrane::_check_quantity {call rec q} {
    variable quantity_specs
    set what [dict get $rec what]
    # (since 1.6.0) the contact counts
    if {[_contact_q $q]} { _contact_col $call $rec $q; return }
    if {[string match pair:* $q]} {
        set lab [string range $q 5 end]
        if {"geometry" ni $what || ![dict exists $rec geometry_columns]} {
            _fail VALUE $call "the quantity \"$q\" needs the analysis \"geometry\", which was not asked for (analyse -what)"
        }
        set pl [lrange [dict get $rec geometry_columns] 3 end]
        if {$lab ni $pl} {
            if {![llength $pl]} { set pl none }
            _fail VALUE $call "no pair \"$lab\" was analysed (analyse -pairs: [join $pl {, }])"
        }
        return
    }
    if {![dict exists $quantity_specs $q]} {
        _fail USAGE $call "there is no quantity \"$q\"; the quantities are [join [dict keys $quantity_specs] {, }] and pair:LABEL"
    }
    lassign [dict get $quantity_specs $q] an key
    if {$an ni $what || ![dict exists $rec $key]} {
        _fail VALUE $call "the quantity \"$q\" needs the analysis \"$an\", which was not asked for (analyse -what)"
    }
}
proc ::vmdkit::membrane::_quantity_values {call rec q} {
    _check_quantity $call $rec $q
    if {[_contact_q $q]} { return [_contact_values $call $rec $q] }
    switch -glob -- $q {
        area { return [_lists $rec voronoi] }
        order { return [_lists $rec order_lipid] }
        tilt { return [_lists $rec tilt] }
        splay { return [_lists $rec splay] }
        distance { return [_lists $rec pdist] }
        neighbours { return [_lists $rec neighbours] }
        pair_thickness { return [_lists $rec pair_thickness] }
        height {
            return [lmap hb [_lists $rec heads] {
                set out {}
                foreach {x y z} $hb { lappend out $z }
                set out
            }]
        }
    }
    # chain_length (the mean of the chains a lipid has), rg, pair:LABEL
    set cols [dict get $rec geometry_columns]
    set w [llength $cols]
    if {$q eq "chain_length"} {
        return [lmap v [_lists $rec geometry] {
            set out {}
            for {set i 0} {$i < [llength $v]} {incr i $w} {
                set a [lindex $v $i]; set c [lindex $v [expr {$i + 1}]]
                if {$a ne "" && $c ne ""} { lappend out [expr {0.5 * ($a + $c)}] } elseif {$a ne ""} { lappend out $a } else { lappend out $c }
            }
            set out
        }]
    }
    if {$q eq "rg"} { set col 2 } else { set col [lsearch -exact $cols [string range $q 5 end]] }
    lmap v [_lists $rec geometry] {
        set out {}
        for {set i $col} {$i < [llength $v]} {incr i $w} { lappend out [lindex $v $i] }
        set out
    }
}

# The records of the frames from first to last (frame numbers, both
# included): MembraneView's analysis window, without reading the frames
# again; the same as table's -frames.
proc ::vmdkit::membrane::window {rec first last} {
    set call "vmdkit membrane window"
    _check_rec $call $rec
    _cut $call $rec [list $first $last] "the window"
}
proc ::vmdkit::membrane::_cut {call rec win {name -frames}} {
    if {[catch {llength $win} nw] || ($nw != 0 && $nw != 2)} {
        _fail USAGE $call "$name is {first last}, the frames of the analysis' window, not \"$win\""
    }
    if {$nw == 0} { return $rec }
    lassign $win a b
    if {![regexp {^[0-9]+$} $a] || ![regexp {^[0-9]+$} $b] || [scan $a %d a] != 1 || [scan $b %d b] != 1 || $a > $b} {
        _fail USAGE $call "$name is {first last}, two frames, the first not after the last, not \"$win\""
    }
    set rec [_window $rec $a $b]
    if {![llength [dict get $rec frames]]} { _fail VALUE $call "no frame of the analysis is within $a to $b" }
    return $rec
}

#---------------------------------------------------------------------------
# The tables of the per-lipid quantities
#---------------------------------------------------------------------------

proc ::vmdkit::membrane::_qtable {call rec what argv} {
    variable needs
    set o [::vmdkit::opts MEMBRANE $call {-frames {} -quantity "" -species * -leaflet both -a * -b * -rmax 20.0
        -dr "" -maxf "" -cut 12.0 -bins 40} $argv]
    set need [dict get $needs $what]
    if {$need ne "" && $need ni [dict get $rec what]} {
        _fail VALUE $call "the $what table needs the analysis \"$need\", which was not asked for (analyse -what)"
    }
    set rec [_cut $call $rec [dict get $o -frames]]
    set leaf [dict get $o -leaflet]
    if {$leaf ni {upper lower both}} { _fail USAGE $call "-leaflet is upper, lower or both, not \"$leaf\"" }
    set leaf [string index $leaf 0]
    foreach k {-species -a -b} { set sp($k) [_species_opt $call $rec $k [dict get $o $k]] }
    set q [dict get $o -quantity]
    if {$what in {series profile distribution distribution_summary} && !($what eq "profile" && $q eq "thickness")} {
        if {$q eq ""} { _fail USAGE $call "the $what table needs -quantity (vmdkit membrane quantities: [join [quantities $rec] {, }])" }
        _check_quantity $call $rec $q
    }
    set cut [_qnum $call -cut [dict get $o -cut] 0 1000]
    switch -- $what {
        series { return [_qt_series $call $rec $q $sp(-species) $leaf] }
        rdf {
            set rmax [_qnum $call -rmax [dict get $o -rmax] 0 1000]
            set dr [_qdefault $o -dr 0.25]
            set dr [_qnum $call -dr $dr 0 $rmax]
            set maxf [_qcount $call -maxf [_qdefault $o -maxf 200] 1 1000000000]
            return [_qt_rdf $rec $sp(-a) $sp(-b) $leaf $rmax $dr $maxf]
        }
        enrichment - enrichment_profile {
            set dr [_qnum $call -dr [_qdefault $o -dr 2.0] 0.1 50 1]
            lassign [_enrichment $rec $leaf $cut $dr] de r prof
            if {$what eq "enrichment"} {
                return [::vmdkit::table::from_rows {species enrichment n_near n} [lmap {s v} $de {list $s {*}$v}]]
            }
            set rows {}
            foreach {s vals} $prof { foreach x $r v $vals { lappend rows [list $s $x $v] } }
            return [::vmdkit::table::from_rows {species r enrichment} $rows]
        }
        profile {
            set dr [_qnum $call -dr [_qdefault $o -dr 2.0] 0.1 50 1]
            if {$q eq "thickness" && $leaf ne "b"} {
                _fail USAGE $call "the profile of the thickness is of both leaflets (-leaflet both), not \"[dict get $o -leaflet]\""
            }
            if {$q eq "thickness" && "heads" ni [dict get $rec what]} {
                _fail VALUE $call "the profile of the thickness needs the analysis \"heads\", which was not asked for (analyse -what)"
            }
            set p [_dprofile $call $rec $q $sp(-species) $leaf $dr]
            lassign [dict get $p bulk] bm be bn
            set rows [lmap x [dict get $p r] m [dict get $p mean] e [dict get $p se] n [dict get $p n] {list $x $m $e $n $bm $be $bn}]
            return [::vmdkit::table::from_rows {r mean se n bulk bulk_se bulk_n} $rows]
        }
        distribution - distribution_summary {
            set nb [_qcount $call -bins [dict get $o -bins] 2 1000]
            set maxf [_qcount $call -maxf [_qdefault $o -maxf 400] 1 1000000000]
            set d [_ldist $call $rec $q $sp(-species) $leaf $nb $maxf $cut]
            set prot [dict exists $rec pdist]
            if {$what eq "distribution_summary"} {
                set rows {}
                foreach reg {all near bulk} {
                    if {$reg ne "all" && !$prot} continue
                    lassign [dict get $d $reg] pct mean sd n
                    lappend rows [list $reg $n $mean $sd]
                }
                return [::vmdkit::table::from_rows {region n mean sd} $rows]
            }
            set pn [lindex [dict get $d near] 0]; set pb [lindex [dict get $d bulk] 0]
            if {!$prot} { set pn [lrepeat $nb ""]; set pb [lrepeat $nb ""] }
            set rows [lmap x [dict get $d x] a [lindex [dict get $d all] 0] n $pn b $pb {list $x $a $n $b}]
            return [::vmdkit::table::from_rows {x all near bulk} $rows]
        }
    }
}
# An option's default when it was not given ("").
proc ::vmdkit::membrane::_qdefault {o k v} {
    if {[dict get $o $k] eq ""} { return $v }
    dict get $o $k
}
# A number more than lo (at least lo when closed) and at most hi.
proc ::vmdkit::membrane::_qnum {call k v lo hi {closed 0}} {
    if {![::vmdkit::num::isnum $v] || ($closed ? $v < $lo : $v <= $lo) || $v > $hi} {
        if {$closed} { set from "at least $lo" } else { set from "more than $lo" }
        _fail USAGE $call "$k is $from and at most $hi, not \"$v\""
    }
    expr {double([::vmdkit::num::dec $v])}
}
# A whole number from lo to hi.
proc ::vmdkit::membrane::_qcount {call k v lo hi} {
    set v [string trim $v]
    if {![regexp {^[0-9]+$} $v] || [scan $v %d n] != 1 || $n < $lo || $n > $hi} {
        _fail USAGE $call "$k is a whole number from $lo to $hi, not \"$v\""
    }
    return $n
}
# A species of the records, or * for every one.
proc ::vmdkit::membrane::_species_opt {call rec k v} {
    if {$v eq "*"} { return $v }
    set sps [_species_order $rec]
    if {$v ni $sps} { _fail VALUE $call "$k: there is no species \"$v\" in the records (they have [join $sps {, }]; * for every one)" }
    return $v
}
# 1 for each lipid of species sp (* every one).
proc ::vmdkit::membrane::_of_species {rec sp} {
    lmap id [dict get $rec lipids] { expr {$sp eq "*" || [lindex $id 0] eq $sp} }
}
# 1 when a lipid's leaflet c is in leaf (u, l, or b for both).
proc ::vmdkit::membrane::_in_leaf {c leaf} {
    if {$leaf eq "b"} { return [expr {$c eq "u" || $c eq "l"}] }
    expr {$c eq $leaf}
}

# At every frame, the mean of quantity q over the lipids of species sp in
# the leaflet: {frame n mean}, mean "" when none has a value. (MembraneView's
# lseries.)
proc ::vmdkit::membrane::_qt_series {call rec q sp leaf} {
    set in [_of_species $rec $sp]
    set rows {}
    foreach f [dict get $rec frames] vs [_quantity_values $call $rec $q] s [dict get $rec leaf] {
        set sum 0.0; set n 0
        foreach v $vs c [split $s ""] u $in {
            if {$v eq "" || !$u || ![_in_leaf $c $leaf]} continue
            set sum [expr {$sum + $v}]; incr n
        }
        if {$n} { lappend rows [list $f $n [expr {$sum / $n}]] } else { lappend rows [list $f 0 ""] }
    }
    ::vmdkit::table::from_rows [list frame n mean] $rows
}

# The lateral radial distribution of the heads of species b around those of
# species a (* every one) in a leaflet, or each leaflet on its own then
# together: {r g}. At most maxf frames, every max(1, nf / maxf)-th; rmax at
# most half the cell's smallest height over the frames (its sides in a
# rectangular box). g = pairs in the shell / (Σ (na nb − nab) / A × the
# shell's area), na nb nab the heads of a, of b and of both at a frame and
# leaflet, A the box's area. (MembraneView's rdf.)
proc ::vmdkit::membrane::_qt_rdf {rec a b leaf rmax dr maxf} {
    set WA [_of_species $rec $a]; set WB [_of_species $rec $b]
    set half 1e300
    foreach bx [dict get $rec box] {
        lassign $bx Lp Lq Ln g
        if {$g eq ""} { set g 90.0 }
        set s 1.0
        if {$g != 90.0} { set s [expr {sin($g * 0.017453292519943295)}] }
        set half [expr {min($half, 0.5 * $Lp * $s, 0.5 * $Lq * $s)}]
    }
    set rmax [expr {min($rmax, $half)}]
    set nb [expr {max(1, int(floor($rmax / $dr)))}]
    set r2max [expr {min($rmax, $nb * $dr) ** 2}]
    set heads [_lists $rec heads]
    set nf [llength $heads]
    set every [expr {max(1, $nf / $maxf)}]
    set H [lrepeat $nb 0]
    set norm 0.0
    if {$leaf eq "b"} { set sides {u l} } else { set sides [list $leaf] }
    for {set k 0} {$k < $nf} {incr k $every} {
        lassign [lindex [dict get $rec box] $k] Lp Lq Ln g
        if {$g eq ""} { set g 90.0 }
        set ob [_cell $Lp $Lq $Ln $g]
        if {$ob eq ""} { set area [expr {$Lp * $Lq}] } else { set area [expr {[lindex $ob 0] * [lindex $ob 2]}] }
        set hb [lindex $heads $k]
        set cs [split [lindex [dict get $rec leaf] $k] ""]
        foreach side $sides {
            set X {}; set Y {}; set A {}; set B {}
            set na 0; set nbb 0; set nab 0
            foreach {x y z} $hb c $cs wa $WA wb $WB {
                if {$c eq $side} {
                    lappend X $x; lappend Y $y; lappend A $wa; lappend B $wb
                    incr na $wa; incr nbb $wb; if {$wa && $wb} { incr nab }
                }
            }
            set pairs [expr {$na * $nbb - $nab}]
            if {$na && $nbb && $pairs > 0} { set norm [expr {$norm + $pairs / $area}] }
            set h [_rdf_pairs $X $Y $A $B $Lp $Lq $ob $rmax $dr $nb $r2max]
            set H [lmap x $H y $h {expr {$x + $y}}]
        }
    }
    set rows {}
    for {set j 0} {$j < $nb} {incr j} {
        set r0 [expr {$j * $dr}]; set r1 [expr {$r0 + $dr}]
        set shell [expr {3.141592653589793 * ($r1 * $r1 - $r0 * $r0)}]
        if {$norm > 0} { set g [expr {[lindex $H $j] / ($norm * $shell)}] } else { set g 0.0 }
        lappend rows [list [expr {$r0 + 0.5 * $dr}] $g]
    }
    ::vmdkit::table::from_rows {r g} $rows
}
# The pairs of heads within rmax at one frame and leaflet, by bin: each
# unordered pair counted [i in a][j in b] + [j in a][i in b] times (the
# ordered pairs a → b). Cells at least rmax wide (1 Å at least), three or
# more along each side: each pair of cells once, the cell itself and four
# of its neighbours, their points shifted across the box's edge; else
# every pair, by the minimum image. (MembraneView's _rdf_pass; in an
# oblique cell along its sides.)
proc ::vmdkit::membrane::_rdf_pairs {X Y A B Lp Lq ob rmax dr nb r2max} {
    set H [lrepeat $nb 0]
    if {$ob eq ""} { set ca $Lp; set bx 0.0; set by $Lq } else { lassign $ob ca bx by }
    set cs [expr {max($rmax, 1.0)}]
    if {$ob eq ""} {
        set nx [expr {max(1, int($Lp / $cs))}]; set ny [expr {max(1, int($Lq / $cs))}]
    } else {
        # (the cell's heights across its sides: its area over each side)
        set nx [expr {max(1, int($ca * $by / $Lq / $cs))}]; set ny [expr {max(1, int($by / $cs))}]
    }
    if {$nx < 3 || $ny < 3} {
        set n [llength $X]
        for {set i 0} {$i < $n} {incr i} {
            set x [lindex $X $i]; set y [lindex $Y $i]; set ai [lindex $A $i]; set bi [lindex $B $i]
            for {set j [expr {$i + 1}]} {$j < $n} {incr j} {
                set w [expr {$ai * [lindex $B $j] + [lindex $A $j] * $bi}]
                if {!$w} continue
                lassign [_mia [expr {[lindex $X $j] - $x}] [expr {[lindex $Y $j] - $y}] 0.0 $Lp $Lq 0.0 $ob] dx dy
                set d2 [expr {$dx * $dx + $dy * $dy}]
                if {$d2 < $r2max} {
                    set k [expr {int(sqrt($d2) / $dr)}]
                    if {$k < $nb} { lset H $k [expr {[lindex $H $k] + $w}] }
                }
            }
        }
        return $H
    }
    # each head's fractions of the sides, in [0, 1), and its cell
    array set G {}
    foreach x $X y $Y wa $A wb $B {
        set fb [expr {$y / $by}]; set fa [expr {($x - $fb * $bx) / $ca}]
        set fa [expr {$fa - floor($fa)}]; set fb [expr {$fb - floor($fb)}]
        lappend G([expr {min($nx - 1, int($fa * $nx))}],[expr {min($ny - 1, int($fb * $ny))}]) $fa $fb $wa $wb
    }
    foreach key [array names G] {
        lassign [split $key ,] gx gy
        set P $G($key)
        set p 4
        foreach {fa fb wa wb} $P {
            foreach {ga gb ua ub} [lrange $P $p end] {
                set w [expr {$wa * $ub + $ua * $wb}]
                if {!$w} continue
                set da [expr {$ga - $fa}]; set db [expr {$gb - $fb}]
                set dx [expr {$da * $ca + $db * $bx}]; set dy [expr {$db * $by}]
                set d2 [expr {$dx * $dx + $dy * $dy}]
                if {$d2 < $r2max} {
                    set k [expr {int(sqrt($d2) / $dr)}]
                    if {$k < $nb} { lset H $k [expr {[lindex $H $k] + $w}] }
                }
            }
            incr p 4
        }
        foreach {oa ob2} {1 0 -1 1 0 1 1 1} {
            set ox [expr {$gx + $oa}]; set oy [expr {$gy + $ob2}]
            set o "[expr {($ox + $nx) % $nx}],[expr {($oy + $ny) % $ny}]"
            if {![info exists G($o)]} continue
            if {$ox >= $nx} { set sa 1.0 } elseif {$ox < 0} { set sa -1.0 } else { set sa 0.0 }
            if {$oy >= $ny} { set sb 1.0 } elseif {$oy < 0} { set sb -1.0 } else { set sb 0.0 }
            set Q $G($o)
            foreach {fa fb wa wb} $P {
                foreach {ga gb ua ub} $Q {
                    set w [expr {$wa * $ub + $ua * $wb}]
                    if {!$w} continue
                    set da [expr {$ga + $sa - $fa}]; set db [expr {$gb + $sb - $fb}]
                    set dx [expr {$da * $ca + $db * $bx}]; set dy [expr {$db * $by}]
                    set d2 [expr {$dx * $dx + $dy * $dy}]
                    if {$d2 < $r2max} {
                        set k [expr {int(sqrt($d2) / $dr)}]
                        if {$k < $nb} { lset H $k [expr {[lindex $H $k] + $w}] }
                    }
                }
            }
        }
    }
    return $H
}

# The enrichment of each species near the protein, in a leaflet or both:
# {de r prof}, de {species {DE n_near n} …} in the species' order, prof
# {species {ratio per bin} …} at the bins' centres r (dr Å up to the
# analysis' -rmax). DE = (the species' share of the lipid-frames within
# cut of the protein) / (its share of the leaflet's), "" without any near;
# a bin's ratio likewise. (MembraneView's enrichment.)
proc ::vmdkit::membrane::_enrichment {rec leaf cut dr} {
    set rmax [dict get $rec options -rmax]
    set cut [expr {min($cut, $rmax)}]
    set nb [expr {int(ceil($rmax / $dr))}]
    set sps [_species_order $rec]
    set lsp [lmap id [dict get $rec lipids] {lindex $id 0}]
    foreach sp $sps { set near($sp) 0; set tot($sp) 0; set sh($sp) [lrepeat $nb 0] }
    set nearall 0; set totall 0; set shall [lrepeat $nb 0]
    foreach v [_lists $rec pdist] s [dict get $rec leaf] {
        foreach d $v t $lsp c [split $s ""] {
            if {$c eq "m" || ($leaf ne "b" && $c ne $leaf)} continue
            incr tot($t); incr totall
            if {$d eq ""} continue
            if {$d <= $cut} { incr near($t); incr nearall }
            set j [expr {int($d / $dr)}]
            if {$j < $nb} {
                lset sh($t) $j [expr {[lindex $sh($t) $j] + 1}]
                lset shall $j [expr {[lindex $shall $j] + 1}]
            }
        }
    }
    set de {}
    foreach sp $sps {
        set e ""
        if {$totall && $nearall && $tot($sp)} {
            set e [expr {(double($near($sp)) / $nearall) / (double($tot($sp)) / $totall)}]
        }
        lappend de $sp [list $e $near($sp) $tot($sp)]
    }
    set r {}
    for {set j 0} {$j < $nb} {incr j} { lappend r [expr {($j + 0.5) * $dr}] }
    set prof {}
    foreach sp $sps {
        set fa 0.0
        if {$totall} { set fa [expr {double($tot($sp)) / $totall}] }
        set row {}
        foreach x $sh($sp) y $shall {
            if {$y > 0 && $fa > 0} { lappend row [expr {(double($x) / $y) / $fa}] } else { lappend row "" }
        }
        lappend prof $sp $row
    }
    list $de $r $prof
}

# Quantity q of the lipids of species sp in a leaflet (u l b) against their
# distance to the protein, in bins of dr Å up to the analysis' -rmax: dict r
# mean se n (per bin: the mean over the lipid-frames, its standard error
# from 5 blocks of frames, "" with fewer than 3 blocks holding any, the
# lipid-frames) and bulk {mean se n} of those beyond -rmax. q thickness: the
# upper leaflet's profile of the heads' heights less the lower's.
# (MembraneView's dprofile.)
proc ::vmdkit::membrane::_dprofile {call rec q sp leaf dr} {
    variable nblocks
    if {$q eq "thickness"} {
        set U [_dprofile $call $rec height $sp u $dr]; set L [_dprofile $call $rec height $sp l $dr]
        set m {}; set se {}; set n {}
        foreach a [dict get $U mean] b [dict get $L mean] ea [dict get $U se] eb [dict get $L se] na [dict get $U n] nb [dict get $L n] {
            if {$a eq "" || $b eq ""} { lappend m "" } else { lappend m [expr {$a - $b}] }
            if {$ea eq "" || $eb eq ""} { lappend se "" } else { lappend se [expr {sqrt($ea * $ea + $eb * $eb)}] }
            lappend n [expr {min($na, $nb)}]
        }
        lassign [dict get $U bulk] ub ue un; lassign [dict get $L bulk] lb le ln
        if {$ub eq "" || $lb eq ""} { set bm "" } else { set bm [expr {$ub - $lb}] }
        if {$ue eq "" || $le eq ""} { set be "" } else { set be [expr {sqrt($ue * $ue + $le * $le)}] }
        return [dict create r [dict get $U r] mean $m se $se n $n bulk [list $bm $be [expr {min($un, $ln)}]]]
    }
    set rmax [dict get $rec options -rmax]
    set nb [expr {int(ceil($rmax / $dr))}]
    # sums and counts per block and bin; the last bin of each block: the bulk
    set w [expr {$nb + 1}]
    set S [lrepeat [expr {$nblocks * $w}] 0.0]; set C [lrepeat [expr {$nblocks * $w}] 0]
    set in [_of_species $rec $sp]
    set pds [_lists $rec pdist]
    set nf [llength $pds]
    set k 0
    foreach pd $pds ls [dict get $rec leaf] v [_quantity_values $call $rec $q] {
        set b0 [expr {($k * $nblocks / $nf) * $w}]
        incr k
        if {![llength $v] || ![llength $pd]} continue
        foreach d $pd c [split $ls ""] val $v use $in {
            if {!$use || $val eq "" || ![_in_leaf $c $leaf]} continue
            if {$d eq ""} { set j $nb } else { set j [expr {min($nb - 1, int($d / $dr))}] }
            set q0 [expr {$b0 + $j}]
            lset S $q0 [expr {[lindex $S $q0] + $val}]; lset C $q0 [expr {[lindex $C $q0] + 1}]
        }
    }
    set r {}; set m {}; set se {}; set n {}
    for {set j 0} {$j <= $nb} {incr j} {
        set s 0.0; set c 0; set bm {}
        for {set b 0} {$b < $nblocks} {incr b} {
            set q0 [expr {$b * $w + $j}]
            set s [expr {$s + [lindex $S $q0]}]; incr c [lindex $C $q0]
            if {[lindex $C $q0] > 0} { lappend bm [expr {[lindex $S $q0] / [lindex $C $q0]}] }
        }
        set mj ""; set ej ""
        if {$c} { set mj [expr {$s / $c}] }
        if {[llength $bm] >= 3} { set ej [expr {[_sd $bm] / sqrt([llength $bm])}] }
        if {$j == $nb} { set bulk [list $mj $ej $c]; break }
        lappend r [expr {($j + 0.5) * $dr}]; lappend m $mj; lappend se $ej; lappend n $c
    }
    dict create r $r mean $m se $se n $n bulk $bulk
}
# The sample sd (n − 1) of a list, 0.0 for fewer than 2.
proc ::vmdkit::membrane::_sd {l} {
    set n [llength $l]
    if {$n < 2} { return 0.0 }
    set mean [expr {[::tcl::mathop::+ 0.0 {*}$l] / $n}]
    set s 0.0
    foreach v $l { set s [expr {$s + ($v - $mean) * ($v - $mean)}] }
    expr {sqrt($s / ($n - 1))}
}

# The distribution of quantity q over the lipids of species sp in a leaflet
# and over at most maxf frames (every ⌈nf / maxf⌉-th): all, near the protein
# (within cut, at most the analysis' -rmax) and the bulk (beyond -rmax);
# dict x (nb bins' centres over all's range) all near bulk, each {percent
# per bin, mean, sd ("" for fewer than 2), n}. (MembraneView's ldist and
# _histograms.)
proc ::vmdkit::membrane::_ldist {call rec q sp leaf nb maxf cut} {
    set in [_of_species $rec $sp]
    set prot [dict exists $rec pdist]
    if {$prot} { set cut [expr {min($cut, [dict get $rec options -rmax])}]; set pds [_lists $rec pdist] }
    set vals [_quantity_values $call $rec $q]
    set nf [llength [dict get $rec leaf]]
    set every [expr {max(1, int(ceil($nf / double($maxf))))}]
    foreach reg {all near bulk} { set V($reg) {} }
    for {set k 0} {$k < $nf} {incr k $every} {
        set v [lindex $vals $k]
        if {![llength $v]} continue
        set pd {}
        if {$prot} { set pd [lindex $pds $k] }
        foreach val $v c [split [lindex [dict get $rec leaf] $k] ""] use $in d $pd {
            if {!$use || $val eq "" || ![_in_leaf $c $leaf]} continue
            lappend V(all) $val
            if {!$prot} continue
            if {$d eq ""} { lappend V(bulk) $val } elseif {$d <= $cut} { lappend V(near) $val }
        }
    }
    if {![llength $V(all)]} { _fail VALUE $call "no lipid has the quantity \"$q\" in these frames" }
    set lo [::tcl::mathfunc::min {*}$V(all)]; set hi [::tcl::mathfunc::max {*}$V(all)]
    if {$hi - $lo < 1e-9} { set lo [expr {$lo - 0.5}]; set hi [expr {$hi + 0.5}] }
    set bw [expr {($hi - $lo) / double($nb)}]
    set x {}
    for {set j 0} {$j < $nb} {incr j} { lappend x [expr {$lo + ($j + 0.5) * $bw}] }
    set out [dict create x $x]
    foreach reg {all near bulk} {
        set h [lrepeat $nb 0]
        foreach v $V($reg) {
            set j [expr {min($nb - 1, int(($v - $lo) / $bw))}]
            lset h $j [expr {[lindex $h $j] + 1}]
        }
        set n [llength $V($reg)]
        set pct [lmap c $h { if {$n} { expr {100.0 * $c / $n} } else { expr {0.0} } }]
        set mean ""; set sd ""
        if {$n} { set mean [expr {[::tcl::mathop::+ 0.0 {*}$V($reg)] / $n}] }
        if {$n > 1} { set sd [_sd $V($reg)] }
        dict set out $reg [list $pct $mean $sd $n]
    }
    return $out
}

# --- density profiles and the leaflets' surfaces (since 1.3.0) ---------------------------------
# MembraneView's density pass (core.tcl density_groups, _electrons,
# _z_of_mass, _density) and its smooth leaflet surfaces (surface.tcl;
# core.tcl _surface_grid, _surfaces), ported with their arithmetic; its
# results.tcl's profiles, potential, peaks, curved areas and curvature. An
# oblique cell in the plane (a hexagonal box) through fractional
# coordinates, which MembraneView does not have.

namespace eval ::vmdkit::membrane {
    # (MembraneView's topo.tcl: water, ions and the amino acids of
    # all-atom, Martini and SIRAH proteins, by residue name)
    variable water_names {W WF PW WN SOL WAT HOH TIP3 TIP4 TIP5 SPC SPCE T3P WT4 WLS}
    variable ion_names {ION NA CL NA+ CL- CLA SOD POT CAL K CA MG ZN LI CS RB BR IOD NaW KW ClW CaX MgX ZnX}
    variable protein_names {ALA ARG ASN ASP CYS GLN GLU GLY HIS HSD HSE HSP HID HIE HIP ILE LEU LYS MET PHE PRO
        SER THR TRP TYR VAL
        sA sR sN sD sDh sC sX sZ sCp sQ sE sEh sG sHd sHe sHp sI sL sK sKa sKm sM sMo sF
        sP sS sSp sT sTp sW sY sYp sYo sV}
    # the leaflets' surfaces: the kernel is cut at this many widths
    variable surf_cut 3.0
    # neighbour index lists of grids, cached
    variable snb
    array set snb {}
    # the density profiles' kinds, in the records' order (MembraneView's)
    variable dkinds {number mass electrons charge}
    # 1/ε0 in V Å per (e/Å): e / (ε0 Å), CODATA 2018 (MembraneView: 180.9512)
    variable coulomb 180.95127390
    # amu/Å³ in g/cm³ (CODATA 2018)
    variable gcm3 1.66053906660
}

# The options of analyse for the profiles and surfaces, checked.
proc ::vmdkit::membrane::_check_extra {call o} {
    set dbin [dict get $o -dbin]
    if {![::vmdkit::num::isnum $dbin] || $dbin < 0.05 || $dbin > 10} {
        _fail USAGE $call "-dbin is the profiles' bin width in Å, from 0.05 to 10, not \"$dbin\""
    }
    set dref [dict get $o -dref]
    if {$dref ni {global local}} { _fail USAGE $call "-dref is global (from the bilayer's centre) or local (from the surfaces' midplane), not \"$dref\"" }
    set sm [dict get $o -smooth]
    if {$sm ni {auto suave}} {
        if {![::vmdkit::num::isnum $sm] || $sm < 2 || $sm > 60} {
            _fail USAGE $call "-smooth is auto, suave or a width of 2 to 60 Å, not \"$sm\""
        }
        set sm [expr {double([::vmdkit::num::dec $sm])}]
    }
    set gr [dict get $o -groups]
    if {[catch {llength $gr} n] || $n % 2} { _fail USAGE $call "-groups is a list of names and selections, a pair each, not \"$gr\"" }
    set seen {}
    foreach {name text} $gr {
        if {![regexp {^[A-Za-z0-9_+.-]([A-Za-z0-9_ +.-]{0,30}[A-Za-z0-9_+.-])?$} $name] || $name in $seen
                || $name in {System Water Ions Lipids Protein Other Heads {Chain ends}}} {
            _fail USAGE $call "-groups: \"$name\" is not a group's name (letters, digits, _ + . -, each once, not a name of the kit's own groups)"
        }
        lappend seen $name
    }
    dict create -dbin [expr {double([::vmdkit::num::dec $dbin])}] -dref $dref -smooth $sm -groups $gr
}

# ## electrons z q ?mass?
# The electrons of an atom: its atomic number less its charge (0 for a
# bead). An atom without an atomic number (z 0 or less: a PSF, where VMD
# has none) takes it from its mass (z_of_mass). (MembraneView's _electrons.)
proc ::vmdkit::membrane::electrons {z q {ms 0.0}} {
    set call "vmdkit membrane electrons"
    foreach v [list $z $q $ms] nm {"the atomic number" "the charge" "the mass"} {
        if {![::vmdkit::num::isnum $v]} { _fail VALUE $call "$nm is a number, not \"$v\"" }
    }
    _electrons $z $q $ms
}
proc ::vmdkit::membrane::_electrons {z q ms} {
    if {$z <= 0} { set z [_z_of_mass $ms] }
    if {$z > 0} { return [expr {$z - double($q)}] }
    return 0.0
}
# The atomic number of an atom of mass ms (the elements of membranes,
# water and ions), or the electrons of a united atom (CH, CH2, CH3); 0 when
# it is none of them (a bead, or masses moved to the hydrogens).
# (MembraneView's _z_of_mass.)
proc ::vmdkit::membrane::_z_of_mass {ms} {
    foreach {m z} {1.008 1 12.011 6 14.007 7 15.999 8 18.998 9 22.990 11 24.305 12 30.974 15 32.06 16
                   35.45 17 39.098 19 40.078 20 65.38 30 13.019 7 14.027 8 15.035 9} {
        if {abs($ms - $m) < 0.012} { return $z }
    }
    return 0
}

# ## groups m lipids ?-protein ""? ?-groups {}?
# The groups of the density profiles, in their order: each {name kind
# atoms}. kind: species (one species of the lipids), part (Water, Ions,
# Lipids, Protein, Other: every atom in one of them), sub (Heads, Chain
# ends) or custom (-groups). (MembraneView's density_groups.)
proc ::vmdkit::membrane::groups {m lip args} {
    set call "vmdkit membrane groups"
    set o [::vmdkit::opts MEMBRANE $call {-protein "" -groups {}} $args]
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    _check_lipids $call $lip
    set gr [dict get [_check_extra $call [dict create -dbin 0.5 -dref global -smooth auto -groups [dict get $o -groups]]] -groups]
    ::vmdkit::vmd::scope {
        set out [_dgroups $call $m $lip [string trim [dict get $o -protein]] $gr]
    }
    lmap g $out {lrange $g 0 2}
}

# The groups, resolved to atoms: {name kind atoms ?from?}, the species
# first (the Lipids group is their sum: from, the species' places).
proc ::vmdkit::membrane::_dgroups {call m lip ptext custom} {
    variable water_names; variable ion_names; variable protein_names
    foreach L [dict get $lip lipids] { foreach i [dict get $L atoms] { set own($i) 1 } }
    set lipidx [lsort -integer [array names own]]
    # the atoms of a selection text not yet taken
    set take [list apply {{m text taken} {
        set s [::vmdkit::vmd::sel $m $text]
        set out {}
        foreach i [$s get index] { if {![info exists ::vmdkit::membrane::_taken($i)]} { lappend out $i } }
        return $out
    }}]
    array unset ::vmdkit::membrane::_taken
    foreach i $lipidx { set ::vmdkit::membrane::_taken($i) 1 }
    set parts {}
    try {
        set w [{*}$take $m "water or [_resname_sel $water_names]" {}]
        foreach i $w { set ::vmdkit::membrane::_taken($i) 1 }
        set ion [{*}$take $m "ion or [_resname_sel $ion_names]" {}]
        foreach i $ion { set ::vmdkit::membrane::_taken($i) 1 }
        if {[llength $w]} { lappend parts [list Water part $w] }
        if {[llength $ion]} { lappend parts [list Ions part $ion] }
        lappend parts [list Lipids part $lipidx]
        # the protein: -protein, else the amino acids (and a nucleic acid
        # when there is none)
        if {$ptext ne ""} {
            if {[catch {{*}$take $m "($ptext)" {}} pr]} { _fail VALUE $call "invalid protein selection \"$ptext\": [_bare $pr]" }
        } else {
            set pr [{*}$take $m "protein or [_resname_sel $protein_names]" {}]
            if {![llength $pr]} { set pr [{*}$take $m "nucleic" {}] }
        }
        if {[llength $pr]} {
            lappend parts [list Protein part $pr]
            foreach i $pr { set ::vmdkit::membrane::_taken($i) 1 }
        }
        set oth [{*}$take $m "all" {}]
        if {[llength $oth]} { lappend parts [list Other part $oth] }
    } finally {
        array unset ::vmdkit::membrane::_taken
    }
    set heads {}; set ends {}
    foreach L [dict get $lip lipids] { lappend heads [dict get $L head]; lappend ends {*}[dict get $L ends] }
    set subs [list [list Heads sub [lsort -integer $heads]]]
    if {[llength $ends]} { lappend subs [list "Chain ends" sub [lsort -integer -unique $ends]] }
    set species {}
    foreach sp [dict get $lip species] {
        set idx {}
        foreach L [dict get $lip lipids] { if {[dict get $L species] eq $sp} { lappend idx {*}[dict get $L atoms] } }
        lappend species [list $sp species [lsort -integer $idx]]
    }
    set cust {}
    foreach {name text} $custom {
        if {$name in [dict get $lip species]} { _fail VALUE $call "-groups: \"$name\" is the name of a species of the lipids" }
        if {[catch {::vmdkit::vmd::sel $m "($text)"} s]} { _fail VALUE $call "-groups: \"$name\": invalid selection \"$text\": [_bare $s]" }
        set idx [$s get index]
        if {![llength $idx]} { _fail VALUE $call "-groups: \"$name\" selects no atom (\"$text\")" }
        lappend cust [list $name custom $idx]
    }
    set from {}
    for {set i 0} {$i < [llength $species]} {incr i} { lappend from $i }
    set out $species
    foreach g $parts {
        if {[lindex $g 0] eq "Lipids"} { lappend g $from }
        lappend out $g
    }
    concat $out $subs $cust
}

# A selection of residue names (quoted when a name is not a plain word).
proc ::vmdkit::membrane::_resname_sel {names} {
    set q {}
    foreach r $names {
        if {[regexp {^[A-Za-z0-9_]+$} $r]} { lappend q $r } else { lappend q "\"$r\"" }
    }
    return "resname [join $q { }]"
}

# The groups' selections and their atoms' classes (atoms of equal mass,
# charge and atomic number): {sel classes weights from big} each, the
# weights {1 mass electrons charge} of each class; classes of more than 400
# atoms (water) in selections of their own, binned by sorting. (The setup
# of MembraneView's density pass.)
proc ::vmdkit::membrane::_dsetup {m groups} {
    set dsels {}
    foreach g $groups {
        lassign $g name kind atoms from
        if {[llength $from]} { lappend dsels [list "" {} {} $from {}]; continue }
        set s [::vmdkit::vmd::sel $m [::vmdkit::vmd::index_text $atoms]]
        set cls {}; set W {}
        array unset CI; array unset CA; array unset CL
        foreach i [$s get index] ms [$s get mass] z [$s get atomicnumber] q [$s get charge] {
            set key [format "%.3f %.4f %d" $ms $q $z]
            if {![info exists CI($key)]} {
                set CI($key) [llength $W]
                lappend W [list 1.0 $ms [_electrons $z $q $ms] $q]
            }
            lappend cls $CI($key)
            lappend CA($CI($key)) $i
            set CL($i) $CI($key)
        }
        set big {}; set small {}; set scls {}
        foreach c [lsort -integer [array names CA]] {
            if {[llength $CA($c)] > 400} {
                lappend big $c [::vmdkit::vmd::sel $m [::vmdkit::vmd::index_text $CA($c)]]
            } else {
                lappend small {*}$CA($c)
            }
        }
        if {[llength $big]} {
            set s ""
            if {[llength $small]} {
                set s [::vmdkit::vmd::sel $m [::vmdkit::vmd::index_text [lsort -integer $small]]]
                foreach i [$s get index] { lappend scls $CL($i) }
            }
            set cls $scls
        }
        lappend dsels [list $s $cls $W {} $big]
    }
    return $dsels
}

# A frame's profiles: per group the four kinds (number, mass, electrons,
# charge) in nb bins, per Å³ (atoms, amu, e, e), one flat list; the bins
# in box-relative height from the bilayer's centre (cz), or from the
# midplane under each atom (mid, a grid mnx × mny). (MembraneView's _density.)
proc ::vmdkit::membrane::_density {dsels f an cz Lp Lq Ln g ob nb mid mnx mny ap aq} {
    set out {}
    set loc [llength $mid]
    if {$ob eq ""} {
        set area [expr {$Lp * $Lq}]
    } else {
        set area [expr {$Lp * $Lq * sin($g * 0.017453292519943295)}]
    }
    set vol [expr {$area * $Ln / $nb}]
    set iL [expr {1.0 / $Ln}]
    # (since 1.7.0: each group's heights read from its selections first,
    # {cls W from small large}: small, {zs ?xs ys?} of its small classes or
    # {}; large, {class {zs ?xs ys?} ...} (xs ys for profiles from the
    # midplane); then the compiled twin, when there is one, the same answer)
    set got {}
    foreach d $dsels {
        lassign $d s cls W from big
        set small {}; set large {}
        if {![llength $from]} {
            if {$s ne ""} {
                $s frame $f
                set small [_dheights $s $an $ap $aq $loc]
            }
            foreach {c bs} $big {
                $bs frame $f
                lappend large $c [_dheights $bs $an $ap $aq $loc]
            }
        }
        lappend got [list $cls $W $from $small $large]
    }
    if {[::vmdkit::native::_twin density r $got $cz $Ln $nb $vol $iL $mid $mnx $mny $Lp $Lq $ob]} { return $r }
    set zero [lrepeat $nb 0.0]
    # (since 1.6.0: VMD's vecscale and vecadd, C, where they are: the same
    # numbers as the loops, the products and the sums in the same order)
    set vec [expr {[llength [info commands vecscale]] && [llength [info commands vecadd]]}]
    set sums {}
    foreach gd $got {
        lassign $gd cls W from small large
        if {[llength $from]} {
            # a group made of others (Lipids: the sum of the species)
            if {$vec && [llength $from] > 1} {
                set prof [vecadd {*}[lmap gi $from {lindex $sums $gi}]]
            } else {
                set prof [lindex $sums [lindex $from 0]]
                foreach gi [lrange $from 1 end] { set prof [lmap a $prof b [lindex $sums $gi] {expr {$a + $b}}] }
            }
            lappend sums $prof
            lappend out {*}$prof
            continue
        }
        set ncls [llength $W]
        set CNT [lrepeat [expr {$ncls * $nb}] 0]
        if {[llength $small]} {
            lassign $small zs xs ys
            if {$loc} { set zs [_above $xs $ys $zs $mid $mnx $mny $Lp $Lq $ob] }
            foreach z $zs c $cls {
                set k [expr {$c * $nb + int(((($z - $cz) * $iL + 0.5) - floor(($z - $cz) * $iL + 0.5)) * $nb) % $nb}]
                lset CNT $k [expr {[lindex $CNT $k] + 1}]
            }
        }
        # large classes: sorted heights, counted between bin edges (bisection)
        foreach {c rd} $large {
            lassign $rd zs xs ys
            if {$loc} { set zs [_above $xs $ys $zs $mid $mnx $mny $Lp $Lq $ob] }
            set Z [lsort -real $zs]
            if {![llength $Z]} continue
            set m0 [expr {int(floor(([lindex $Z 0] - $cz) * $iL + 0.5))}]
            set m1 [expr {int(floor(([lindex $Z end] - $cz) * $iL + 0.5))}]
            set k0 [expr {$c * $nb}]
            for {set mm $m0} {$mm <= $m1} {incr mm} {
                set base [expr {$cz + $Ln * ($mm - 0.5)}]
                set il [lsearch -sorted -real -bisect $Z $base]
                for {set b 0} {$b < $nb} {incr b} {
                    set ih [lsearch -sorted -real -bisect $Z [expr {$base + $Ln * ($b + 1) / $nb}]]
                    if {$ih > $il} { set k [expr {$k0 + $b}]; lset CNT $k [expr {[lindex $CNT $k] + $ih - $il}] }
                    set il $ih
                }
            }
        }
        # the four profiles: each class's counts times its weights
        foreach kind {0 1 2 3} { set K($kind) {} }
        set c 0
        foreach w $W {
            set row [lrange $CNT [expr {$c * $nb}] [expr {$c * $nb + $nb - 1}]]
            incr c
            foreach kind {0 1 2 3} wk $w {
                if {$wk == 0} continue
                set sc [expr {$wk / $vol}]
                if {$vec} {
                    lappend K($kind) [vecscale $sc $row]
                } else {
                    lappend K($kind) [lmap x $row {expr {$sc * $x}}]
                }
            }
        }
        set prof {}
        foreach kind {0 1 2 3} {
            if {![llength $K($kind)]} { lappend prof {*}$zero; continue }
            if {$vec && [llength $K($kind)] > 1} {
                lappend prof {*}[vecadd {*}$K($kind)]
                continue
            }
            set acc [lindex $K($kind) 0]
            foreach r [lrange $K($kind) 1 end] { set acc [lmap a $acc b $r {expr {$a + $b}}] }
            lappend prof {*}$acc
        }
        lappend sums $prof
        lappend out {*}$prof
    }
    return $out
}
# A selection's heights along the normal, and for profiles from the
# midplane its atoms' places in the plane: {zs ?xs ys?}.
proc ::vmdkit::membrane::_dheights {s an ap aq loc} {
    if {$loc} { return [list [$s get $an] [$s get $ap] [$s get $aq]] }
    list [$s get $an]
}

# Heights above a surface h (a grid nx × ny): each point takes the value of
# the node it is in (any periodic image). (MembraneView's Surface::above.)
proc ::vmdkit::membrane::_above {xs ys zs h nx ny Lp Lq ob} {
    set out {}
    if {$ob eq ""} {
        set ix [expr {$nx / double($Lp)}]; set iy [expr {$ny / double($Lq)}]
        foreach x $xs y $ys z $zs {
            lappend out [expr {$z - [lindex $h [expr {(int(floor($y * $iy)) % $ny) * $nx + int(floor($x * $ix)) % $nx}]]}]
        }
        return $out
    }
    lassign $ob a bx by
    foreach x $xs y $ys z $zs {
        set sb [expr {$y / $by}]
        set sa [expr {($x - $sb * $bx) / $a}]
        lappend out [expr {$z - [lindex $h [expr {(int(floor($sb * $ny)) % $ny) * $nx + int(floor($sa * $nx)) % $nx}]]}]
    }
    return $out
}

# ## surfaces: the smoothing width, the grid, the fit
# The width (Å) for n heads on an area (Å²): auto, the heads' mean spacing
# √(A/n); suave, SuAVE's default (about half that); else the number given;
# within 2 to 60 Å. (MembraneView's Surface::sigma.)
proc ::vmdkit::membrane::_sigma {n area how} {
    if {[::vmdkit::num::isnum $how] && $how ni {auto suave}} { return [expr {double($how)}] }
    if {$n < 1 || $area <= 0} { return 8.0 }
    if {$how eq "suave"} {
        set s [expr {4.8350 * pow(100.0 * max(1, $n - 1) / $area, -0.4247)}]
    } else {
        set s [expr {sqrt($area / $n)}]
    }
    expr {max(2.0, min(60.0, $s))}
}
# The nodes along sides of Lp and Lq: about 0.75 widths apart, 6 to 128.
proc ::vmdkit::membrane::_dims {Lp Lq sigma} {
    list [expr {max(6, min(128, int(round($Lp / (0.75 * $sigma)))))}] \
         [expr {max(6, min(128, int(round($Lq / (0.75 * $sigma)))))}]
}
# The grid of the surfaces and their width, from a frame's counting heads
# in the leaflets: {nx ny sigma ?warning?}. (MembraneView's _surface_grid.)
proc ::vmdkit::membrane::_surface_grid {leaf flags Lp Lq g smooth} {
    set nu 0; set nl 0
    foreach s [split $leaf ""] t $flags {
        if {!$t} continue
        if {$s eq "u"} { incr nu } elseif {$s eq "l"} { incr nl }
    }
    if {$g == 90.0} {
        set area [expr {$Lp * $Lq}]
    } else {
        set area [expr {$Lp * $Lq * sin($g * 0.017453292519943295)}]
    }
    set sig [_sigma [expr {0.5 * ($nu + $nl)}] $area $smooth]
    # (a width beyond a quarter of the box would smooth everything away)
    set top [expr {0.25 * min($Lp, $Lq)}]
    set warn ""
    if {$sig > $top} {
        set warn [format "the smoothing width %.1f Å is too large for this box; %.1f Å is used" $sig $top]
        set sig $top
    }
    set out [list {*}[_dims $Lp $Lq $sig] $sig]
    if {$warn ne ""} { lappend out $warn }
    return $out
}

# The smooth surfaces of the two leaflets, through their counting heads:
# {upper lower empty}, heights from the bilayer's centre on the grid; {}
# when a leaflet has fewer than 3. (MembraneView's _surfaces.)
proc ::vmdkit::membrane::_surfaces {hx hy hz leaf flags Lp Lq ob nx ny sigma} {
    foreach k {xu yu zu xl yl zl} { set $k {} }
    foreach x $hx y $hy z $hz s [split $leaf ""] t $flags {
        if {!$t} continue
        if {$s eq "u"} {
            lappend xu $x; lappend yu $y; lappend zu $z
        } elseif {$s eq "l"} {
            lappend xl $x; lappend yl $y; lappend zl $z
        }
    }
    if {[llength $xu] < 3 || [llength $xl] < 3} { return {} }
    if {$ob eq ""} {
        lassign [_sfit $xu $yu $zu $Lp $Lq $nx $ny $sigma] gu eu
        lassign [_sfit $xl $yl $zl $Lp $Lq $nx $ny $sigma] gl el
    } else {
        lassign $ob a bx by b
        set g [expr {atan2($by, $bx) * 57.29577951308232}]
        lassign [_fractions $xu $yu $a $bx $by] fau fbu
        lassign [_fractions $xl $yl $a $bx $by] fal fbl
        lassign [_sfit_oblique $fau $fbu $zu $a $b $g $nx $ny $sigma] gu eu
        lassign [_sfit_oblique $fal $fbl $zl $a $b $g $nx $ny $sigma] gl el
    }
    list $gu $gl [expr {$eu + $el}]
}

# The fractions of points along the cell's sides a and b, in [0, 1).
proc ::vmdkit::membrane::_fractions {xs ys a bx by} {
    set fa {}; set fb {}
    foreach x $xs y $ys {
        set sb [expr {$y / $by}]
        set sa [expr {($x - $sb * $bx) / $a}]
        lappend fa [expr {$sa - floor($sa)}]; lappend fb [expr {$sb - floor($sb)}]
    }
    list $fa $fb
}

# The surface through points (xs ys zs) of a rectangular box Lp × Lq, on
# nx × ny nodes at the cells' centres (node (ix, iy) at iy * nx + ix): the
# mean height of the points weighted by exp(−d²/2σ²), d to each periodic
# image within the cut (kernel regression: SuAVE's fit, made periodic);
# {heights empty}, empty the nodes no point reaches, filled from their
# neighbours. (MembraneView's Surface::fit.)
proc ::vmdkit::membrane::_sfit {xs ys zs Lp Lq nx ny sigma} {
    variable surf_cut
    set cut $surf_cut
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin sfit r $xs $ys $zs $Lp $Lq $nx $ny $sigma $cut]} { return $r }
    set nc [expr {$nx * $ny}]
    set S0 [lrepeat $nc 0.0]; set S1 $S0
    set cx [expr {$Lp / $nx}]; set cy [expr {$Lq / $ny}]
    set kx [expr {int(ceil($cut * $sigma / $cx))}]; set ky [expr {int(ceil($cut * $sigma / $cy))}]
    set ax [expr {0.5 * $cx * $cx / ($sigma * $sigma)}]; set ay [expr {0.5 * $cy * $cy / ($sigma * $sigma)}]
    foreach x $xs y $ys z $zs {
        set fx [expr {$x / $cx - 0.5}]; set fy [expr {$y / $cy - 0.5}]
        set ix [expr {int(floor($fx + 0.5))}]; set iy [expr {int(floor($fy + 0.5))}]
        set wx {}; set qx {}
        for {set a [expr {$ix - $kx}]} {$a <= $ix + $kx} {incr a} {
            set d [expr {$a - $fx}]
            lappend wx [expr {exp(-$ax * $d * $d)}]; lappend qx [expr {$a % $nx}]
        }
        for {set b [expr {$iy - $ky}]} {$b <= $iy + $ky} {incr b} {
            set d [expr {$b - $fy}]
            set wy [expr {exp(-$ay * $d * $d)}]; set wz [expr {$wy * $z}]
            set row [expr {($b % $ny) * $nx}]
            foreach w $wx q $qx {
                set j [expr {$row + $q}]
                lset S0 $j [expr {[lindex $S0 $j] + $wy * $w}]
                lset S1 $j [expr {[lindex $S1 $j] + $wz * $w}]
            }
        }
    }
    _sheights $S0 $S1 $nx $ny
}

# The same in an oblique cell (sides a and b at γ degrees), the points as
# fractions (fa fb) of the sides; the nodes at the cells' centres in those
# fractions, d the distance in the plane.
proc ::vmdkit::membrane::_sfit_oblique {fa fb zs a b g nx ny sigma} {
    variable surf_cut
    set cut $surf_cut
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin sfit_oblique r $fa $fb $zs $a $b $g $nx $ny $sigma $cut]} { return $r }
    set nc [expr {$nx * $ny}]
    set S0 [lrepeat $nc 0.0]; set S1 $S0
    set r [expr {$g * 0.017453292519943295}]
    set cs [expr {cos($r)}]; set sn [expr {sin($r)}]
    set cx [expr {double($a) / $nx}]; set cy [expr {double($b) / $ny}]
    # (the nodes within the cut of a point lie within these steps along a
    # and b: a disc of radius R reaches R / sin γ along each side)
    set kx [expr {int(ceil($cut * $sigma / ($cx * $sn)))}]; set ky [expr {int(ceil($cut * $sigma / ($cy * $sn)))}]
    set k2 [expr {0.5 / ($sigma * $sigma)}]
    foreach sa $fa sb $fb z $zs {
        set fx [expr {$sa * $nx - 0.5}]; set fy [expr {$sb * $ny - 0.5}]
        set ix [expr {int(floor($fx + 0.5))}]; set iy [expr {int(floor($fy + 0.5))}]
        set us {}; set qx {}
        for {set i [expr {$ix - $kx}]} {$i <= $ix + $kx} {incr i} {
            lappend us [expr {($i - $fx) * $cx}]; lappend qx [expr {$i % $nx}]
        }
        for {set j [expr {$iy - $ky}]} {$j <= $iy + $ky} {incr j} {
            set v [expr {($j - $fy) * $cy}]
            set vv [expr {$v * $v}]; set vc [expr {2.0 * $v * $cs}]
            set row [expr {($j % $ny) * $nx}]
            foreach u $us q $qx {
                set w [expr {exp(-$k2 * ($u * $u + $vv + $u * $vc))}]
                set k [expr {$row + $q}]
                lset S0 $k [expr {[lindex $S0 $k] + $w}]
                lset S1 $k [expr {[lindex $S1 $k] + $w * $z}]
            }
        }
    }
    _sheights $S0 $S1 $nx $ny
}

# The heights from the sums of weights (S0) and weighted heights (S1):
# {heights empty}. (The end of MembraneView's Surface::fit.)
proc ::vmdkit::membrane::_sheights {S0 S1 nx ny} {
    set h {}; set empty 0
    foreach s0 $S0 s1 $S1 {
        if {$s0 > 1e-3} { lappend h [expr {$s1 / $s0}] } else { lappend h ""; incr empty }
    }
    if {$empty} { set h [_sfill $h $nx $ny] }
    list $h $empty
}

# Nodes without a value take the mean of their neighbours that have one,
# layer by layer; a surface without any value is flat at 0.
# (MembraneView's Surface::_fill.)
proc ::vmdkit::membrane::_sfill {h nx ny} {
    set nc [expr {$nx * $ny}]
    for {set pass 0} {$pass < $nx + $ny} {incr pass} {
        if {"" ni $h} { return $h }
        set new $h; set filled 0
        for {set q 0} {$q < $nc} {incr q} {
            if {[lindex $h $q] ne ""} continue
            set x [expr {$q % $nx}]; set y [expr {$q / $nx}]
            set s 0.0; set n 0
            foreach {a b} {-1 0 1 0 0 -1 0 1 -1 -1 1 1 -1 1 1 -1} {
                set w [lindex $h [expr {(($y + $b) % $ny) * $nx + ($x + $a) % $nx}]]
                if {$w ne ""} { set s [expr {$s + $w}]; incr n }
            }
            if {$n} { lset new $q [expr {$s / $n}]; incr filled }
        }
        set h $new
        if {!$filled} break
    }
    lmap v $h {if {$v eq ""} {expr {0.0}} else {set v}}
}

# Index lists of the nodes at x+1, x−1, x+2, x−2, y+1, y−1, y+2, y−2 of
# every node (periodic). (MembraneView's Surface::_neighbours.)
proc ::vmdkit::membrane::_sneighbours {nx ny} {
    variable snb
    if {[info exists snb($nx,$ny)]} { return $snb($nx,$ny) }
    foreach k {xp xm xpp xmm yp ym ypp ymm} { set $k {} }
    for {set y 0} {$y < $ny} {incr y} {
        set r [expr {$y * $nx}]
        for {set x 0} {$x < $nx} {incr x} {
            lappend xp [expr {$r + ($x + 1) % $nx}]; lappend xm [expr {$r + ($x - 1) % $nx}]
            lappend xpp [expr {$r + ($x + 2) % $nx}]; lappend xmm [expr {$r + ($x - 2) % $nx}]
            lappend yp [expr {(($y + 1) % $ny) * $nx + $x}]; lappend ym [expr {(($y - 1) % $ny) * $nx + $x}]
            lappend ypp [expr {(($y + 2) % $ny) * $nx + $x}]; lappend ymm [expr {(($y - 2) % $ny) * $nx + $x}]
        }
    }
    if {[array size snb] > 8} { array unset snb }
    set snb($nx,$ny) [list $xp $xm $xpp $xmm $yp $ym $ypp $ymm]
}

# First derivatives along the grid's two directions, nodes dx and dy
# apart: {hx hy} (fourth-order central differences, periodic).
# (MembraneView's Surface::gradient.)
proc ::vmdkit::membrane::_sgradient {h nx ny dx dy} {
    lassign [_sneighbours $nx $ny] xp xm xpp xmm yp ym ypp ymm
    set fx [expr {1.0 / (12.0 * $dx)}]; set fy [expr {1.0 / (12.0 * $dy)}]
    set hx {}; set hy {}
    foreach a $xp b $xm c $xpp d $xmm e $yp f $ym g $ypp i $ymm {
        lappend hx [expr {(8.0 * ([lindex $h $a] - [lindex $h $b]) - [lindex $h $c] + [lindex $h $d]) * $fx}]
        lappend hy [expr {(8.0 * ([lindex $h $e] - [lindex $h $f]) - [lindex $h $g] + [lindex $h $i]) * $fy}]
    }
    list $hx $hy
}

# The slopes in the plane, {hx hy}, of a surface on the grid of a box
# (rectangular, or the oblique cell ob): an oblique cell's derivatives
# along its sides a and b turned into x and y.
proc ::vmdkit::membrane::_slopes {h nx ny Lp Lq ob} {
    if {$ob eq ""} { return [_sgradient $h $nx $ny [expr {$Lp / $nx}] [expr {$Lq / $ny}]] }
    lassign $ob a bx by b
    set sn [expr {$by / $b}]; set cs [expr {$bx / $b}]
    lassign [_sgradient $h $nx $ny [expr {$a / double($nx)}] [expr {$b / double($ny)}]] da db
    set hx $da
    set hy [lmap p $da q $db {expr {($q - $p * $cs) / $sn}}]
    list $hx $hy
}

# The curved area over the box's area of the upper and lower surfaces and
# of their midplane (whose slopes are the mean of theirs): {upper lower
# midplane}, the means of √(1 + hx² + hy²) over the nodes.
# (MembraneView's Surface::area_factors.)
proc ::vmdkit::membrane::_area_factors {zu zl nx ny Lp Lq ob} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin area_factors r $zu $zl $nx $ny $Lp $Lq $ob]} { return $r }
    lassign [_slopes $zu $nx $ny $Lp $Lq $ob] ux uy
    lassign [_slopes $zl $nx $ny $Lp $Lq $ob] lx ly
    set su 0.0; set sl 0.0; set sm 0.0
    foreach a $ux b $uy c $lx d $ly {
        set su [expr {$su + sqrt(1.0 + $a * $a + $b * $b)}]
        set sl [expr {$sl + sqrt(1.0 + $c * $c + $d * $d)}]
        set mx [expr {0.5 * ($a + $c)}]; set my [expr {0.5 * ($b + $d)}]
        set sm [expr {$sm + sqrt(1.0 + $mx * $mx + $my * $my)}]
    }
    set n [expr {double($nx * $ny)}]
    list [expr {$su / $n}] [expr {$sl / $n}] [expr {$sm / $n}]
}

# The mean (H, 1/Å) and Gaussian (K, 1/Å²) curvature of a surface at its
# nodes: {H K}. H = ((1 + hy²) hxx − 2 hx hy hxy + (1 + hx²) hyy) / (2 (1 + hx² + hy²)^(3/2)),
# K = (hxx hyy − hxy²) / (1 + hx² + hy²)², fourth-order periodic
# differences; H positive where the surface is concave towards +normal (a
# valley seen from above). (MembraneView's Surface::curvature; an oblique
# cell's second derivatives along a and b turned into x and y.)
proc ::vmdkit::membrane::_scurvature {h nx ny Lp Lq ob} {
    lassign [_sneighbours $nx $ny] xp xm xpp xmm yp ym ypp ymm
    if {$ob eq ""} {
        set dx [expr {$Lp / $nx}]; set dy [expr {$Lq / $ny}]
        lassign [_sgradient $h $nx $ny $dx $dy] hx hy
        set fxx [expr {1.0 / (12.0 * $dx * $dx)}]; set fyy [expr {1.0 / (12.0 * $dy * $dy)}]
        set fy [expr {1.0 / (12.0 * $dy)}]
        set H {}; set K {}
        foreach v $h p $hx q $hy a $xp b $xm c $xpp d $xmm e $yp f $ym g $ypp i $ymm {
            set hxx [expr {(16.0 * ([lindex $h $a] + [lindex $h $b]) - [lindex $h $c] - [lindex $h $d] - 30.0 * $v) * $fxx}]
            set hyy [expr {(16.0 * ([lindex $h $e] + [lindex $h $f]) - [lindex $h $g] - [lindex $h $i] - 30.0 * $v) * $fyy}]
            set hxy [expr {(8.0 * ([lindex $hx $e] - [lindex $hx $f]) - [lindex $hx $g] + [lindex $hx $i]) * $fy}]
            set w [expr {1.0 + $p * $p + $q * $q}]
            lappend H [expr {((1.0 + $q * $q) * $hxx - 2.0 * $p * $q * $hxy + (1.0 + $p * $p) * $hyy) / (2.0 * $w * sqrt($w))}]
            lappend K [expr {($hxx * $hyy - $hxy * $hxy) / ($w * $w)}]
        }
        return [list $H $K]
    }
    lassign $ob a0 bx by b0
    set sn [expr {$by / $b0}]; set cs [expr {$bx / $b0}]
    set dA [expr {$a0 / double($nx)}]; set dB [expr {$b0 / double($ny)}]
    lassign [_sgradient $h $nx $ny $dA $dB] DA DB
    set fAA [expr {1.0 / (12.0 * $dA * $dA)}]; set fBB [expr {1.0 / (12.0 * $dB * $dB)}]
    set fB [expr {1.0 / (12.0 * $dB)}]
    set H {}; set K {}
    foreach v $h p $DA q $DB a $xp b $xm c $xpp d $xmm e $yp f $ym g $ypp i $ymm {
        set dAA [expr {(16.0 * ([lindex $h $a] + [lindex $h $b]) - [lindex $h $c] - [lindex $h $d] - 30.0 * $v) * $fAA}]
        set dBB [expr {(16.0 * ([lindex $h $e] + [lindex $h $f]) - [lindex $h $g] - [lindex $h $i] - 30.0 * $v) * $fBB}]
        set dAB [expr {(8.0 * ([lindex $DA $e] - [lindex $DA $f]) - [lindex $DA $g] + [lindex $DA $i]) * $fB}]
        # (∂ along a is ∂x; along b, cos γ ∂x + sin γ ∂y)
        set gx $p
        set gy [expr {($q - $p * $cs) / $sn}]
        set hxx $dAA
        set hxy [expr {($dAB - $dAA * $cs) / $sn}]
        set hyy [expr {($dBB - $hxx * $cs * $cs - 2.0 * $hxy * $cs * $sn) / ($sn * $sn)}]
        set w [expr {1.0 + $gx * $gx + $gy * $gy}]
        lappend H [expr {((1.0 + $gy * $gy) * $hxx - 2.0 * $gx * $gy * $hxy + (1.0 + $gx * $gx) * $hyy) / (2.0 * $w * sqrt($w))}]
        lappend K [expr {($hxx * $hyy - $hxy * $hxy) / ($w * $w)}]
    }
    list $H $K
}

# A grid f times finer, by bilinear interpolation between the nodes
# (periodic, in the grid's own steps: also for an oblique cell):
# {values nx*f ny*f}. (MembraneView's Surface::refine.)
proc ::vmdkit::membrane::_refine {h nx ny {f 3}} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin refine r $h $nx $ny $f]} { return $r }
    set NX [expr {$nx * $f}]; set NY [expr {$ny * $f}]
    set cols {}
    for {set i 0} {$i < $NX} {incr i} {
        set fx [expr {($i + 0.5) / $f - 0.5}]
        set a [expr {int(floor($fx))}]
        lappend cols [expr {$a % $nx}] [expr {($a + 1) % $nx}] [expr {$fx - $a}]
    }
    set out {}
    for {set j 0} {$j < $NY} {incr j} {
        set fy [expr {($j + 0.5) / $f - 0.5}]
        set b [expr {int(floor($fy))}]
        set ty [expr {$fy - $b}]; set sy [expr {1.0 - $ty}]
        set b0 [expr {$b % $ny}]; set b1 [expr {($b + 1) % $ny}]
        set r0 [lrange $h [expr {$b0 * $nx}] [expr {$b0 * $nx + $nx - 1}]]
        set r1 [lrange $h [expr {$b1 * $nx}] [expr {$b1 * $nx + $nx - 1}]]
        foreach {a c tx} $cols {
            lappend out [expr {$sy * ((1.0 - $tx) * [lindex $r0 $a] + $tx * [lindex $r0 $c])
                             + $ty * ((1.0 - $tx) * [lindex $r1 $a] + $tx * [lindex $r1 $c])}]
        }
    }
    list $out $NX $NY
}

# ## surface xs ys zs lx ly ?-gamma 90? ?-sigma auto? ?-nx ""? ?-ny ""?
# The smooth surface through points in a periodic cell (sides lx and ly at
# -gamma degrees): dict nx ny sigma heights empty.
proc ::vmdkit::membrane::surface {xs ys zs lx ly args} {
    set call "vmdkit membrane surface"
    set o [::vmdkit::opts MEMBRANE $call {-gamma 90 -sigma auto -nx "" -ny ""} $args]
    if {[llength $xs] != [llength $ys] || [llength $xs] != [llength $zs]} { _fail VALUE $call "xs, ys and zs are lists of the same length" }
    if {![llength $xs]} { _fail VALUE $call "no point" }
    foreach v [concat $xs $ys $zs] { if {![::vmdkit::num::isnum $v]} { _fail VALUE $call "\"$v\" is not a number" } }
    lassign [_plane_cell $call $lx $ly [dict get $o -gamma]] lx ly g ob
    set sm [dict get $o -sigma]
    if {$sm ni {auto suave} && (![::vmdkit::num::isnum $sm] || $sm <= 0 || $sm > 1000)} {
        _fail USAGE $call "-sigma is auto, suave or a width in Å, not \"$sm\""
    }
    if {$g == 90.0} { set area [expr {$lx * $ly}] } else { set area [expr {$lx * $ly * sin($g * 0.017453292519943295)}] }
    if {$sm in {auto suave}} { set sig [_sigma [llength $xs] $area $sm] } else { set sig [expr {double([::vmdkit::num::dec $sm])}] }
    lassign [_dims $lx $ly $sig] nx ny
    foreach k {-nx -ny} {
        set v [dict get $o $k]
        if {$v eq ""} continue
        if {![string is integer -strict $v] || $v < 5 || $v > 1024} { _fail USAGE $call "$k is a number of nodes, 5 to 1024, not \"$v\"" }
        set [string range $k 1 end] [expr {int($v)}]
    }
    set xs [lmap v $xs {::vmdkit::num::dec $v}]; set ys [lmap v $ys {::vmdkit::num::dec $v}]; set zs [lmap v $zs {::vmdkit::num::dec $v}]
    if {$ob eq ""} {
        set xw [lmap x $xs {expr {$x - $lx * floor($x / $lx)}}]
        set yw [lmap y $ys {expr {$y - $ly * floor($y / $ly)}}]
        lassign [_sfit $xw $yw $zs $lx $ly $nx $ny $sig] h e
    } else {
        lassign $ob a bx by
        lassign [_fractions $xs $ys $a $bx $by] fa fb
        lassign [_sfit_oblique $fa $fb $zs $lx $ly $g $nx $ny $sig] h e
    }
    dict create nx $nx ny $ny sigma $sig heights $h empty $e
}

# ## curvature heights nx ny lx ly ?-gamma 90?
# The mean and Gaussian curvature, and the curved area over the cell's, of
# a surface on the nodes of a periodic cell: dict H K area.
proc ::vmdkit::membrane::curvature {h nx ny lx ly args} {
    set call "vmdkit membrane curvature"
    set o [::vmdkit::opts MEMBRANE $call {-gamma 90} $args]
    foreach v [list $nx $ny] {
        if {![string is integer -strict $v] || $v < 5} { _fail VALUE $call "nx and ny are numbers of nodes, at least 5, not \"$v\"" }
    }
    if {[llength $h] != $nx * $ny} { _fail VALUE $call "heights: nx × ny values ([expr {$nx * $ny}]), not [llength $h]" }
    foreach v $h { if {![::vmdkit::num::isnum $v]} { _fail VALUE $call "\"$v\" is not a number" } }
    lassign [_plane_cell $call $lx $ly [dict get $o -gamma]] lx ly g ob
    set h [lmap v $h {::vmdkit::num::dec $v}]
    lassign [_scurvature $h $nx $ny $lx $ly $ob] H K
    lassign [_slopes $h $nx $ny $lx $ly $ob] hx hy
    set s 0.0
    foreach a $hx b $hy { set s [expr {$s + sqrt(1.0 + $a * $a + $b * $b)}] }
    dict create H $H K $K area [expr {$s / ($nx * $ny)}]
}

# A cell in the plane given to surface or curvature: {lx ly γ ob}.
proc ::vmdkit::membrane::_plane_cell {call lx ly g} {
    foreach v [list $lx $ly] {
        if {![::vmdkit::num::isnum $v] || $v <= 0} { _fail VALUE $call "a side of the cell is a length in Å, more than 0, not \"$v\"" }
    }
    if {![::vmdkit::num::isnum $g] || $g <= 0 || $g >= 180 || abs(sin($g * 0.017453292519943295)) < 1e-3} {
        _fail USAGE $call "-gamma is the angle between the cell's sides, more than 0 and less than 180 degrees, not \"$g\""
    }
    set lx [expr {double([::vmdkit::num::dec $lx])}]; set ly [expr {double([::vmdkit::num::dec $ly])}]
    set g [expr {double([::vmdkit::num::dec $g])}]
    if {abs($g - 90.0) <= 1e-3} { return [list $lx $ly 90.0 ""] }
    list $lx $ly $g [_cell $lx $ly 0.0 $g]
}

# ## potential positions rho
# The electrostatic potential (V) across a profile of charge density rho
# (e/Å³) at evenly spaced positions (Å): φ = −(1/ε0) ∫∫ ρ, made periodic
# (the field's mean taken out: no net field across the box) and 0 at the
# box's edges (the mean of the first and last twentieth: water).
# (MembraneView's potential.)
proc ::vmdkit::membrane::potential {zs rho} {
    set call "vmdkit membrane potential"
    if {[llength $zs] != [llength $rho] || [llength $zs] < 2} { _fail VALUE $call "positions and densities are lists of the same length, at least 2" }
    foreach v [concat $zs $rho] { if {![::vmdkit::num::isnum $v]} { _fail VALUE $call "\"$v\" is not a number" } }
    _potential [lmap v $zs {::vmdkit::num::dec $v}] [lmap v $rho {::vmdkit::num::dec $v}]
}
proc ::vmdkit::membrane::_potential {z rho} {
    variable coulomb
    set n [llength $z]
    set dz [expr {([lindex $z end] - [lindex $z 0]) / max(1, $n - 1)}]
    # the field (up to 1/ε0): a running integral less its mean (periodic)
    set E {}; set s 0.0
    foreach r $rho { set s [expr {$s + $r * $dz}]; lappend E $s }
    set Em [expr {[::tcl::mathop::+ 0.0 {*}$E] / $n}]
    set phi {}; set p 0.0
    foreach e $E { set p [expr {$p - ($e - $Em) * $dz}]; lappend phi $p }
    set k [expr {max(1, $n / 20)}]
    set edge [concat [lrange $phi 0 [expr {$k - 1}]] [lrange $phi end-[expr {$k - 1}] end]]
    set ref [expr {[::tcl::mathop::+ 0.0 {*}$edge] / [llength $edge]}]
    lmap p $phi {expr {$coulomb * ($p - $ref)}}
}

# A profile averaged with its mirror (a symmetric bilayer's two halves).
proc ::vmdkit::membrane::_mirror {v} {
    set n [llength $v]
    set out {}
    for {set i 0} {$i < $n} {incr i} { lappend out [expr {0.5 * ([lindex $v $i] + [lindex $v [expr {$n - 1 - $i}]])}] }
    return $out
}

# The distance between the largest values of a profile on each side of 0:
# {distance lower upper}, or {} without both. (MembraneView's peak_distance.)
proc ::vmdkit::membrane::_peaks {z v} {
    set bl ""; set br ""
    foreach x $z y $v {
        if {$x < 0 && ($bl eq "" || $y > [lindex $bl 1])} { set bl [list $x $y] }
        if {$x > 0 && ($br eq "" || $y > [lindex $br 1])} { set br [list $x $y] }
    }
    if {$bl eq "" || $br eq ""} { return {} }
    list [expr {[lindex $br 0] - [lindex $bl 0]}] [lindex $bl 0] [lindex $br 0]
}

# The profiles over the frames: {positions groups profiles}, groups
# {name kind natoms} with System last (the parts summed), profiles a dict
# "name kind" → values in the kit's units (number Å⁻³, mass g/cm³,
# electrons e/Å³, charge e/Å³); the positions from the bilayer's centre,
# the bins scaled to the mean box height. (MembraneView's density.)
proc ::vmdkit::membrane::_profiles {rec} {
    variable dkinds; variable gcm3
    set groups [dict get $rec density_groups]
    set nb [dict get $rec density_bins]
    set ng [llength $groups]
    set c 0
    if {[dict exists $rec compact]} { set c [dict get $rec compact] }
    set nf [llength [dict get $rec density]]
    if {!$nf} { _fail VALUE "vmdkit membrane table" "the records hold no frame of the profiles" }
    set acc [lrepeat [expr {$ng * 4 * $nb}] 0.0]
    foreach b [dict get $rec density] { set acc [lmap a $acc x [_vals $b $c] {expr {$a + $x}}] }
    set sLn 0.0
    foreach bx [dict get $rec box] { set sLn [expr {$sLn + [lindex $bx 2]}] }
    set Ln [expr {$sLn / [llength [dict get $rec box]]}]
    set z {}
    for {set j 0} {$j < $nb} {incr j} { lappend z [expr {(($j + 0.5) / $nb - 0.5) * $Ln}] }
    set P [dict create]
    set sys {}
    foreach kind $dkinds { dict set sys $kind [lrepeat $nb 0.0] }
    set gi 0
    foreach gr $groups {
        lassign $gr name gk
        foreach kind $dkinds ki {0 1 2 3} {
            set o [expr {($gi * 4 + $ki) * $nb}]
            set v [lmap x [lrange $acc $o [expr {$o + $nb - 1}]] {expr {$x / $nf}}]
            dict set P [list $name $kind] $v
            if {$gk eq "part"} { dict set sys $kind [lmap a [dict get $sys $kind] x $v {expr {$a + $x}}] }
        }
        incr gi
    }
    foreach kind $dkinds { dict set P [list System $kind] [dict get $sys $kind] }
    # (mass: amu/Å³ in g/cm³)
    dict for {k v} $P {
        if {[lindex $k 1] eq "mass"} { dict set P $k [lmap x $v {expr {$x * $gcm3}}] }
    }
    set npart 0
    foreach gr $groups { if {[lindex $gr 1] eq "part"} { incr npart [lindex $gr 2] } }
    list $z [concat $groups [list [list System system $npart]]] $P
}

# The density profiles: a row per group (System last) and bin.
proc ::vmdkit::membrane::_table_density {rec sym} {
    lassign [_profiles $rec] z groups P
    set rows {}
    foreach gr $groups {
        set name [lindex $gr 0]
        set cols {}
        foreach kind {number mass charge electrons} {
            set v [dict get $P [list $name $kind]]
            if {$sym} { set v [_mirror $v] }
            lappend cols $v
        }
        foreach x $z n [lindex $cols 0] ms [lindex $cols 1] q [lindex $cols 2] e [lindex $cols 3] {
            lappend rows [list $name $x $n $ms $q $e]
        }
    }
    ::vmdkit::table::from_rows {group position number mass charge electrons} $rows
}

# The electrostatic potential across the membrane, from the whole
# system's charge density.
proc ::vmdkit::membrane::_table_potential {rec sym} {
    lassign [_profiles $rec] z groups P
    set phi [_potential $z [dict get $P {System charge}]]
    if {$sym} { set phi [_mirror $phi] }
    ::vmdkit::table::from_rows {position potential} [lmap x $z p $phi {list $x $p}]
}

# The distance between each profile's peaks on either side of the centre:
# System's electrons give D_HH, Heads' the head-to-head distance. (A
# profile with no value above 0 has no peak.)
proc ::vmdkit::membrane::_table_peaks {rec sym} {
    lassign [_profiles $rec] z groups P
    set rows {}
    foreach gr $groups {
        set name [lindex $gr 0]
        foreach kind {number mass charge electrons} {
            set v [dict get $P [list $name $kind]]
            if {$sym} { set v [_mirror $v] }
            if {[::tcl::mathfunc::max 0.0 {*}$v] <= 0.0} continue
            set pk [_peaks $z $v]
            if {[llength $pk] == 3} { lappend rows [list $name $kind {*}$pk] }
        }
    }
    ::vmdkit::table::from_rows {group kind distance lower upper} $rows
}

# The area of a frame's box in the plane.
proc ::vmdkit::membrane::_box_area {bx} {
    lassign $bx Lp Lq - g
    if {$g eq "" || $g == 90.0} { return [expr {$Lp * $Lq}] }
    expr {$Lp * $Lq * sin($g * 0.017453292519943295)}
}

# The oblique cell of a frame's box, or "" for a rectangular one.
proc ::vmdkit::membrane::_rec_cell {bx} {
    lassign $bx Lp Lq Ln g
    if {$g eq "" || $g == 90.0} { return "" }
    _cell $Lp $Lq $Ln $g
}

# Each frame's curved areas: the midplane's, the upper and lower surfaces'
# (Å²), their excess over the box's area (%), the curved area per lipid
# (both leaflets, each); "" for a frame without surfaces.
proc ::vmdkit::membrane::_table_surfaces {rec} {
    set rows {}
    foreach f [dict get $rec frames] b [dict get $rec box] n [dict get $rec counts] s [dict get $rec surface_area] {
        if {![llength $s]} { lappend rows [list $f "" "" "" "" "" "" "" "" ""]; continue }
        set A [_box_area $b]
        lassign $n nu nl
        lassign $s fu fl fm
        set apl ""; set au ""; set al ""
        if {$nu && $nl} { set apl [expr {$A * ($fu + $fl) / ($nu + $nl)}] }
        if {$nu} { set au [expr {$A * $fu / $nu}] }
        if {$nl} { set al [expr {$A * $fl / $nl}] }
        lappend rows [list $f [expr {$A * $fm}] [expr {$A * $fu}] [expr {$A * $fl}] \
            [expr {100.0 * ($fm - 1.0)}] [expr {100.0 * ($fu - 1.0)}] [expr {100.0 * ($fl - 1.0)}] $apl $au $al]
    }
    set cols [list frame curved_area curved_area_upper curved_area_lower excess excess_upper excess_lower]
    lappend cols curved_apl curved_apl_upper curved_apl_lower
    ::vmdkit::table::from_rows $cols $rows
}

# A frame's heights of one surface (upper, lower, or the midplane: their
# mean), from the bilayer's centre; {} for a frame without surfaces.
proc ::vmdkit::membrane::_surface_heights {rec which k} {
    set c 0
    if {[dict exists $rec compact]} { set c [dict get $rec compact] }
    set b [lindex [dict get $rec surface] $k]
    if {$b eq ""} { return {} }
    set v [_vals $b $c]
    lassign [dict get $rec surface_grid] nx ny
    set nc [expr {$nx * $ny}]
    if {$which eq "upper"} { return [lrange $v 0 [expr {$nc - 1}]] }
    if {$which eq "lower"} { return [lrange $v $nc end] }
    lmap x [lrange $v 0 [expr {$nc - 1}]] y [lrange $v $nc end] {expr {0.5 * ($x + $y)}}
}

# The nodes of the grid in the mean box: {xs ys}.
proc ::vmdkit::membrane::_grid_xy {rec ks} {
    lassign [dict get $rec surface_grid] nx ny
    set sa 0.0; set sb 0.0; set sg 0.0; set n 0
    foreach k $ks {
        lassign [lindex [dict get $rec box] $k] Lp Lq - g
        if {$g eq ""} { set g 90.0 }
        set sa [expr {$sa + $Lp}]; set sb [expr {$sb + $Lq}]; set sg [expr {$sg + $g}]; incr n
    }
    set a [expr {$sa / max(1, $n)}]; set b [expr {$sb / max(1, $n)}]; set g [expr {$sg / max(1, $n)}]
    set xs {}; set ys {}
    if {$g == 90.0} {
        for {set j 0} {$j < $ny} {incr j} {
            for {set i 0} {$i < $nx} {incr i} {
                lappend xs [expr {($i + 0.5) * $a / $nx}]; lappend ys [expr {($j + 0.5) * $b / $ny}]
            }
        }
        return [list $xs $ys]
    }
    set r [expr {$g * 0.017453292519943295}]
    for {set j 0} {$j < $ny} {incr j} {
        for {set i 0} {$i < $nx} {incr i} {
            set fa [expr {($i + 0.5) / $nx}]; set fb [expr {($j + 0.5) / $ny}]
            lappend xs [expr {$fa * $a + $fb * $b * cos($r)}]; lappend ys [expr {$fb * $b * sin($r)}]
        }
    }
    list $xs $ys
}

# The frames that have surfaces, at most maxf of them, evenly spaced
# (fewer for large grids). (MembraneView's curvature's choice.)
proc ::vmdkit::membrane::_surface_frames {rec maxf} {
    lassign [dict get $rec surface_grid] nx ny
    set nc [expr {$nx * $ny}]
    set ks {}
    set k 0
    foreach b [dict get $rec surface] { if {$b ne ""} { lappend ks $k }; incr k }
    if {![llength $ks]} { _fail VALUE "vmdkit membrane table" "no frame of the records has the leaflets' surfaces" }
    set maxf [expr {max(20, min($maxf, 600000 / $nc))}]
    set every [expr {max(1, int(ceil([llength $ks] / double($maxf))))}]
    set use {}
    set i 0
    foreach k $ks { if {$i % $every == 0} { lappend use $k }; incr i }
    return $use
}

# The mean (H) and Gaussian (K) curvature of a surface over the frames:
# dict H K (the maps' means at each node) hist_H hist_K ({centres percent},
# 60 bins over ±5 standard deviations of the first 5 frames) mean_H rms_H
# mean_K rms_K frames sigma use. (MembraneView's curvature.)
proc ::vmdkit::membrane::_curvature_over {rec which maxf} {
    lassign [dict get $rec surface_grid] nx ny sigma
    set nc [expr {$nx * $ny}]
    set use [_surface_frames $rec $maxf]
    set first {}
    set sH 0.0; set sH2 0.0; set sK 0.0; set sK2 0.0; set n 0
    foreach k [lrange $use 0 4] {
        set bx [lindex [dict get $rec box] $k]
        lassign $bx Lp Lq
        set HK [_scurvature [_surface_heights $rec $which $k] $nx $ny $Lp $Lq [_rec_cell $bx]]
        lappend first $HK
        foreach a [lindex $HK 0] b [lindex $HK 1] {
            set sH [expr {$sH + $a}]; set sH2 [expr {$sH2 + $a * $a}]; set sK [expr {$sK + $b}]; set sK2 [expr {$sK2 + $b * $b}]
            incr n
        }
    }
    set nb 60
    set rH [expr {5.0 * sqrt(max(1e-30, $sH2 / $n - ($sH / $n) ** 2))}]
    set rK [expr {5.0 * sqrt(max(1e-30, $sK2 / $n - ($sK / $n) ** 2))}]
    set iH [expr {$nb / (2.0 * $rH)}]; set iK [expr {$nb / (2.0 * $rK)}]
    set hH [lrepeat $nb 0]; set hK $hH
    set mapH [lrepeat $nc 0.0]; set mapK $mapH
    set sH 0.0; set sH2 0.0; set sK 0.0; set sK2 0.0; set n 0
    set i 0
    foreach k $use {
        if {$i < [llength $first]} {
            set HK [lindex $first $i]
        } else {
            set bx [lindex [dict get $rec box] $k]
            lassign $bx Lp Lq
            set HK [_scurvature [_surface_heights $rec $which $k] $nx $ny $Lp $Lq [_rec_cell $bx]]
        }
        incr i
        lassign $HK H K
        set mH {}; set mK {}
        foreach a $H b $K c $mapH d $mapK {
            lappend mH [expr {$c + $a}]; lappend mK [expr {$d + $b}]
            set sH [expr {$sH + $a}]; set sH2 [expr {$sH2 + $a * $a}]; set sK [expr {$sK + $b}]; set sK2 [expr {$sK2 + $b * $b}]
            set j [expr {int(floor(($a + $rH) * $iH))}]
            if {$j >= 0 && $j < $nb} { lset hH $j [expr {[lindex $hH $j] + 1}] }
            set j [expr {int(floor(($b + $rK) * $iK))}]
            if {$j >= 0 && $j < $nb} { lset hK $j [expr {[lindex $hK $j] + 1}] }
        }
        set mapH $mH; set mapK $mK
        incr n $nc
    }
    set nu [llength $use]
    set xH {}; set xK {}
    for {set j 0} {$j < $nb} {incr j} {
        lappend xH [expr {-$rH + ($j + 0.5) / $iH}]; lappend xK [expr {-$rK + ($j + 0.5) / $iK}]
    }
    dict create H [lmap v $mapH {expr {$v / $nu}}] K [lmap v $mapK {expr {$v / $nu}}] \
        hist_H [list $xH [lmap v $hH {expr {100.0 * $v / $n}}]] hist_K [list $xK [lmap v $hK {expr {100.0 * $v / $n}}]] \
        mean_H [expr {$sH / $n}] rms_H [expr {sqrt($sH2 / $n)}] mean_K [expr {$sK / $n}] rms_K [expr {sqrt($sK2 / $n)}] \
        frames $nu sigma $sigma use $use
}

# The curvature maps of a surface, averaged over the frames: x y H K.
proc ::vmdkit::membrane::_table_curvature {rec which maxf} {
    set cv [_curvature_over $rec $which $maxf]
    lassign [_grid_xy $rec [dict get $cv use]] xs ys
    ::vmdkit::table::from_rows {x y H K} [lmap x $xs y $ys h [dict get $cv H] k [dict get $cv K] {list $x $y $h $k}]
}

# The distributions of H and K over the nodes and frames: quantity centre
# percent.
proc ::vmdkit::membrane::_table_curvature_dist {rec which maxf} {
    set cv [_curvature_over $rec $which $maxf]
    set rows {}
    foreach q {H K} {
        lassign [dict get $cv hist_$q] cs ps
        foreach c $cs p $ps { lappend rows [list $q $c $p] }
    }
    ::vmdkit::table::from_rows {quantity centre percent} $rows
}

# For each surface: the frames used, the grid and width, the mean and rms
# of H and K over nodes and frames.
proc ::vmdkit::membrane::_table_curvature_summary {rec maxf} {
    lassign [dict get $rec surface_grid] nx ny
    set rows {}
    foreach which {upper lower midplane} {
        set cv [_curvature_over $rec $which $maxf]
        lappend rows [list $which [dict get $cv frames] [dict get $cv sigma] $nx $ny \
            [dict get $cv mean_H] [dict get $cv rms_H] [dict get $cv mean_K] [dict get $cv rms_K]]
    }
    ::vmdkit::table::from_rows {surface frames sigma nx ny mean_H rms_H mean_K rms_K} $rows
}

# The heights of a surface on its grid, from the bilayer's centre: the
# mean over the frames with surfaces, or one frame's (-frame).
proc ::vmdkit::membrane::_table_surface {rec which one} {
    set ks {}
    set k 0
    foreach f [dict get $rec frames] b [dict get $rec surface] {
        if {$b ne "" && ($one eq "" || $f == $one)} { lappend ks $k }
        incr k
    }
    if {![llength $ks]} {
        if {$one ne ""} { _fail VALUE "vmdkit membrane table" "frame $one has no surfaces in the records" }
        _fail VALUE "vmdkit membrane table" "no frame of the records has the leaflets' surfaces"
    }
    set acc {}
    foreach k $ks {
        set h [_surface_heights $rec $which $k]
        if {![llength $acc]} { set acc $h } else { set acc [lmap a $acc x $h {expr {$a + $x}}] }
    }
    set n [llength $ks]
    lassign [_grid_xy $rec $ks] xs ys
    ::vmdkit::table::from_rows {x y height} [lmap x $xs y $ys h $acc {list $x $y [expr {$h / $n}]}]
}

# --- lipid contacts (since 1.6.0) ---------------------------------------------------------------
# MembraneView's contact analysis (VMD-Membrane-Analysis, 2026-10-09; the
# user's own code), ported with its arithmetic for its port's phase 4 and
# for VMDFlow:
#   contacts.tcl   setup, tally_tcl, _merge, frame, finish, label
#   results.tcl    residue_contacts, free_energy; topo.tcl _tail
# At every frame VMD's own searches (measure contacts, measure hbonds)
# between the lipids and the protein, the water and each other, their pairs
# of atoms tallied by lipid and by the protein's residue. The counts are
# per-lipid quantities here, named as the others (MembraneView's cprot,
# cres, cwat, cwtail, clip, cwith:SPECIES, cinter, hbond, sbridge are
# protein_contacts, protein_residues, water_contacts, tail_water_contacts,
# lipid_contacts, lipid_contacts:SPECIES, interleaflet_contacts, hbonds,
# salt_bridges). A protein's residues are told apart by their insertion
# codes too. The searches see no periodic images: the analysis says so when
# a trajectory is not wrapped, with MembraneView's warnings.

namespace eval ::vmdkit::membrane {
    variable analyses; variable perframe; variable tables; variable needs
    lappend analyses contacts
    lappend perframe contacts contact_residues hbond_residues salt_bridge_residues
    # the tables of the contacts and of a quantity's free energy, with
    # options of their own
    variable ctables {residue_contacts free_energy}
    lappend tables {*}$ctables
    dict set needs residue_contacts contacts
    dict set needs free_energy {}
    # each count: {label unit} (MembraneView's collabel), in its order
    variable contact_specs {
        protein_contacts      {"Contacts with the protein" "atom pairs"}
        protein_residues      {"Protein residues in contact" ""}
        water_contacts        {"Contacts with water" "atom pairs"}
        tail_water_contacts   {"Water at the tails" "atom pairs"}
        lipid_contacts        {"Lipids in contact" ""}
        interleaflet_contacts {"Contacts with the other leaflet" "atom pairs"}
        hbonds                {"Hydrogen bonds with the protein" ""}
        salt_bridges          {"Salt bridges with the protein" ""}
    }
    # the residue tallies of each kind of contact
    variable contact_kinds {contacts contact_residues hbonds hbond_residues salt_bridges salt_bridge_residues}
    # Boltzmann's constant, kJ/(mol K) (MembraneView's)
    variable kB 0.0083144626
}

# The contact options checked: {-contact_cut -hb_cut -hb_angle -sb_cut}.
# (MembraneView's contact_cut, hb_cut, hb_angle, sb_cut and their ranges.)
proc ::vmdkit::membrane::_check_contacts {call o} {
    set out {}
    set c [string trim [dict get $o -contact_cut]]
    if {$c ne "auto"} {
        if {![::vmdkit::num::isnum $c] || $c < 2 || $c > 12} {
            _fail USAGE $call "-contact_cut is auto or a distance from 2 to 12 Å, not \"$c\""
        }
        set c [expr {double([::vmdkit::num::dec $c])}]
    }
    dict set out -contact_cut $c
    foreach {k lo hi unit} {-hb_cut 2.5 4.5 Å -hb_angle 5 60 degrees -sb_cut 2.5 8 Å} {
        set v [dict get $o $k]
        if {![::vmdkit::num::isnum $v] || $v < $lo || $v > $hi} {
            _fail USAGE $call "$k is a number from $lo to $hi $unit, not \"$v\""
        }
        dict set out $k [expr {double([::vmdkit::num::dec $v])}]
    }
    return $out
}

# A hydrogen by its mass, by its name when it has none (the test of
# MembraneView's contacts).
proc ::vmdkit::membrane::_c_hyd {ms nm} {
    if {$ms > 0} { return [expr {$ms < 1.5}] }
    regexp {^[0-9]*H} $nm
}
# An atom other than a hydrogen as the detection tells them (_with_kinds).
proc ::vmdkit::membrane::_c_heavy {nm el ms} {
    set e [string toupper $el]
    if {$e in {"" X}} { return [expr {!([regexp {^[0-9]*H} $nm] && $ms < 3.5)}] }
    expr {$e ne "H"}
}

# A lipid's apolar atoms: its chains; without chains, beads named like
# Martini's tail beads (C1, C2A, D3B ...); else the heavy atoms farther from
# the head than half the farthest one (through bonds, or in space at frame
# f). (MembraneView's topo.tcl _tail, there of a lipid's template.)
proc ::vmdkit::membrane::_c_tail {m l f heavyvar namevar} {
    upvar 1 $heavyvar HEAVY $namevar LNAME
    set out {}
    foreach ch [dict get $l chains] { foreach i $ch { if {$i ni $out} { lappend out $i } } }
    if {[llength $out]} { return [lsort -integer $out] }
    set head [dict get $l head]
    foreach i [dict get $l atoms] {
        if {$i != $head && $HEAVY($i) && [regexp {^([CD][0-9]+[A-Z]?|BC[0-9T][0-9])$} $LNAME($i)]} { lappend out $i }
    }
    if {[llength $out]} { return $out }
    set u [_unit_info $m [dict get $l atoms] $f]
    set idx [dict get $u idx]
    set h [lsearch -exact $idx $head]
    set n [dict get $u n]
    if {[_connected $u]} {
        set dist [lindex [_bfs $u $h] 0]
    } else {
        set X [dict get $u x]; set Y [dict get $u y]; set Z [dict get $u z]
        set dist {}
        for {set p 0} {$p < $n} {incr p} {
            lappend dist [expr {sqrt(([lindex $X $p] - [lindex $X $h]) ** 2 + ([lindex $Y $p] - [lindex $Y $h]) ** 2 +
                                     ([lindex $Z $p] - [lindex $Z $h]) ** 2)}]
        }
    }
    set far [::tcl::mathfunc::max {*}$dist]
    set hyd [dict get $u hyd]
    for {set p 0} {$p < $n} {incr p} {
        if {$p != $h && ![lindex $hyd $p] && [lindex $dist $p] >= 0.5 * $far} { lappend out [lindex $idx $p] }
    }
    return $out
}

# A selection of the atoms listed, or "" for none.
proc ::vmdkit::membrane::_c_sel {m idx} {
    if {![llength $idx]} { return "" }
    ::vmdkit::vmd::sel $m [::vmdkit::vmd::index_text $idx]
}

# The set-up of the contacts' pass: the selections, the lipid of every atom
# (and of its tails' atoms), the protein's residue of each of its atoms,
# the water, the charged groups, the counts kept. A dict (the pass keeps it
# and counts the frames the searches cannot see whole). f: the first frame.
# (MembraneView's Contacts::setup.)
proc ::vmdkit::membrane::_contacts_setup {call m lip ptext extra ap aq an f} {
    variable water_names; variable nucleic_pattern
    set L [dict get $lip lipids]
    set N [llength $L]
    set natoms [molinfo $m get numatoms]
    set cg 0
    dict for {sp md} [dict get $lip models] { if {$md eq "cg"} { set cg 1 } }
    # (auto: 6 Å between beads, 4.5 Å between atoms other than hydrogens)
    set cut [dict get $extra -contact_cut]
    if {$cut eq "auto"} { if {$cg} { set cut 6.0 } else { set cut 4.5 } }
    set lall {}
    foreach l $L { lappend lall {*}[dict get $l atoms] }
    foreach i $lall { set own($i) 1 }
    set LS [::vmdkit::vmd::sel $m [::vmdkit::vmd::index_text $lall]]
    foreach i [$LS get index] ms [$LS get mass] nm [$LS get name] el [$LS get element] {
        set LNAME($i) $nm
        set LHYD($i) [_c_hyd $ms $nm]
        set HEAVY($i) [_c_heavy $nm $el $ms]
    }
    # the lipid of every atom that counts (no hydrogens), and of the atoms of
    # its tails: the chains without their first atom (the carbonyl carbon;
    # a glycerol or amide bead)
    set LA [lrepeat $natoms -1]; set LT $LA
    set latoms {}
    set li 0
    foreach l $L {
        foreach i [dict get $l atoms] { if {$HEAVY($i)} { lset LA $i $li; lappend latoms $i } }
        set roots [lmap ch [dict get $l chains] {lindex $ch 0}]
        foreach i [_c_tail $m $l $f HEAVY LNAME] {
            if {[lindex $LA $i] >= 0 && $i ni $roots && ![regexp {^(GL|AM)[0-9]} $LNAME($i)]} { lset LT $i $li }
        }
        incr li
    }
    set lsel [_c_sel $m $latoms]
    set sels [list $lsel]
    set cols {}
    # the protein: its atoms other than the lipids', and their residues (runs
    # of segname, chain, resid, insertion code and resname)
    set PR [lrepeat $natoms -1]
    set residues {}; set ratoms {}; set pinfo {}
    set psel ""; set nres 1
    if {$ptext ne ""} {
        set PS [::vmdkit::vmd::sel $m $ptext]
        set patoms {}; set prev ""; set r -1
        foreach i [$PS get index] ms [$PS get mass] nm [$PS get name] rid [$PS get resid] rn [$PS get resname] \
                ch [$PS get chain] sg [$PS get segname] ins [$PS get insertion] {
            if {[info exists own($i)]} continue
            set ins [string trim $ins]
            set key "$sg|$ch|$rid|$ins|$rn"
            if {$key ne $prev} { incr r; set prev $key; lappend residues [list $rid $rn $ch $sg $ins] }
            lappend RA($r) $i
            set hyd [_c_hyd $ms $nm]
            lappend pinfo $i $nm $rn $hyd
            if {$hyd} continue
            lset PR $i $r; lappend patoms $i
        }
        for {set k 0} {$k <= $r} {incr k} { lappend ratoms $RA($k) }
        if {[llength $patoms]} {
            set psel [_c_sel $m $patoms]
            lappend sels $psel
            set nres [llength $residues]
            lappend cols protein_contacts protein_residues
        }
    }
    # water: its atoms other than hydrogens, one group
    set WM [lrepeat $natoms -1]
    set watoms {}
    set WS [::vmdkit::vmd::sel $m "water or [_resname_sel $water_names]"]
    foreach i [$WS get index] ms [$WS get mass] nm [$WS get name] {
        if {[info exists own($i)] || [_c_hyd $ms $nm]} continue
        lset WM $i 0; lappend watoms $i
    }
    set wsel [_c_sel $m $watoms]
    if {$wsel ne ""} { lappend sels $wsel; lappend cols water_contacts tail_water_contacts }
    # the lipids with each other
    set species [dict get $lip species]
    lappend cols lipid_contacts
    set bysp [expr {[llength $species] > 1}]
    if {$bysp} { foreach sp $species { lappend cols lipid_contacts:$sp } }
    lappend cols interleaflet_contacts
    # hydrogen bonds and salt bridges with the protein
    set hb 0; set sb 0; set sbcut ""
    foreach k {lipno protno lpos lneg ppos pneg} { set X($k) "" }
    if {$psel ne ""} {
        set lno {}; set anyh 0
        foreach i $lall {
            if {$LHYD($i)} { set anyh 1 } elseif {[regexp {^[0-9]*[NO]} $LNAME($i)]} { lappend lno $i }
        }
        set pno {}
        foreach {i nm rn hyd} $pinfo {
            if {$hyd} { set anyh 1 } elseif {[regexp {^[0-9]*[NO]} $nm]} { lappend pno $i }
        }
        if {!$cg && $anyh && [llength $lno] && [llength $pno]} {
            set hb 1
            set X(lipno) [_c_sel $m $lno]; set X(protno) [_c_sel $m $pno]
            lappend sels $X(lipno) $X(protno)
            lappend cols hbonds
        }
        # the charged groups
        set lpos {}; set lneg {}; set ppos {}; set pneg {}
        if {$cg} {
            foreach i [$LS get index] nm [$LS get name] {
                # (Martini's beads; SIRAH's: choline, ethanolamine and the
                # serine's amine, the phosphate and the serine's carboxylate;
                # NP: the protonated amine of Martini 3's ionizable lipids)
                if {$nm in {NC3 NH3 BCO BPE BPSN NP}} { lappend lpos $i } elseif {[regexp {^(PO[0-9]|P[1-5]|BFO|BPSO)$} $nm]} { lappend lneg $i }
            }
            foreach {i nm rn hyd} $pinfo {
                # a nucleic acid in the protein's place: its phosphate bead
                if {$nm in {BB BB1} && [regexp $nucleic_pattern [string toupper $rn]]} { lappend pneg $i }
                if {$rn in {LYS ARG} && $nm eq "SC2"} { lappend ppos $i } elseif {$rn in {ASP GLU} && $nm eq "SC1"} { lappend pneg $i }
                # SIRAH: the charged end of the side chain
                if {($rn eq "sK" && $nm eq "BCE") || ($rn eq "sR" && $nm in {BNN1 BNN2}) || ($rn eq "sHp" && $nm in {BND BNE})} { lappend ppos $i }
                if {$rn in {sD sE} && $nm in {BOE1 BOE2}} { lappend pneg $i }
            }
            set sbcut $cut
        } else {
            # lipids, from their bonds: an oxygen with one bond on a
            # phosphorus, or on a carbon that has two such (a carboxylate); a
            # nitrogen with four bonds (an ammonium, a choline, the
            # protonated amine of an ionizable lipid)
            foreach i [$LS get index] b [$LS getbonds] { set LB($i) $b }
            foreach i [$LS get index] {
                if {$LHYD($i)} continue
                set nm $LNAME($i)
                if {[regexp {^[0-9]*O} $nm] && [llength $LB($i)] == 1} {
                    set j [lindex $LB($i) 0]
                    if {![info exists LNAME($j)]} continue
                    if {[regexp {^[0-9]*P} $LNAME($j)]} {
                        lappend lneg $i
                    } elseif {[regexp {^[0-9]*C} $LNAME($j)]} {
                        set no 0
                        foreach k $LB($j) { if {[info exists LNAME($k)] && [regexp {^[0-9]*O} $LNAME($k)] && [llength $LB($k)] == 1} { incr no } }
                        if {$no >= 2} { lappend lneg $i }
                    }
                } elseif {[regexp {^[0-9]*N} $nm]} {
                    set nh 0; set nv 0
                    foreach k $LB($i) { if {[info exists LHYD($k)] && $LHYD($k)} { incr nh } else { incr nv } }
                    if {$nh + $nv == 4} { lappend lpos $i }
                }
            }
            foreach {i nm rn hyd} $pinfo {
                if {$hyd} continue
                if {($rn eq "LYS" && $nm eq "NZ") || ($rn eq "ARG" && $nm in {NH1 NH2 NE})} {
                    lappend ppos $i
                } elseif {($rn eq "ASP" && $nm in {OD1 OD2}) || ($rn eq "GLU" && $nm in {OE1 OE2})} {
                    lappend pneg $i
                } elseif {$nm in {OP1 OP2 O1P O2P}} {
                    # a nucleic acid in the protein's place: its phosphate oxygens
                    lappend pneg $i
                }
            }
            set sbcut [dict get $extra -sb_cut]
        }
        if {([llength $lpos] && [llength $pneg]) || ([llength $lneg] && [llength $ppos])} {
            set sb 1
            foreach k {lpos lneg ppos pneg} {
                set X($k) [_c_sel $m [set $k]]
                if {$X($k) ne ""} { lappend sels $X($k) }
            }
            lappend cols salt_bridges
        }
    }
    set lsp [lmap l $L {dict get $l species}]
    dict create N $N cut $cut cg $cg sels $sels lip $lsel prot $psel wat $wsel \
        lipno $X(lipno) protno $X(protno) lpos $X(lpos) lneg $X(lneg) ppos $X(ppos) pneg $X(pneg) \
        LA $LA LT $LT PR $PR WM $WM nres $nres cols $cols bysp $bysp lsp $lsp hb $hb sb $sb sbcut $sbcut \
        hb_cut [dict get $extra -hb_cut] hb_angle [dict get $extra -hb_angle] \
        ip [lsearch -exact {x y z} $ap] iq [lsearch -exact {x y z} $aq] in [lsearch -exact {x y z} $an] \
        residues $residues ratoms $ratoms unwrapped 0 split 0 frames 0
}

# Pairs of atoms (the two lists of measure contacts or hbonds) counted by
# the groups of their atoms: {groupA groupB pairs ...}, by increasing group.
# MA, MB: the group of each atom (-1 none); nb: the groups of B; sym: both
# lists are lipids (pairs inside a lipid left out, each pair of lipids
# once). (MembraneView's tally_tcl.)
proc ::vmdkit::membrane::_ctally {A B MA MB nb sym} {
    set C [dict create]
    foreach a $A b $B {
        set ga [lindex $MA $a]; set gb [lindex $MB $b]
        if {$ga < 0 || $gb < 0} continue
        if {$sym} {
            if {$ga == $gb} continue
            if {$ga > $gb} { set t $ga; set ga $gb; set gb $t }
        }
        dict incr C [expr {$ga * $nb + $gb}]
    }
    set out {}
    foreach k [lsort -integer [dict keys $C]] { lappend out [expr {$k / $nb}] [expr {$k % $nb}] [dict get $C $k] }
    return $out
}
# Two tallies as one (the counts of a pair of groups in both added).
# (MembraneView's _merge.)
proc ::vmdkit::membrane::_ctally_merge {T1 T2 nb} {
    if {![llength $T2]} { return $T1 }
    if {![llength $T1]} { return $T2 }
    set C [dict create]
    foreach {a b n} [concat $T1 $T2] { dict incr C [expr {$a * $nb + $b}] $n }
    set out {}
    foreach k [lsort -integer [dict keys $C]] { lappend out [expr {$k / $nb}] [expr {$k % $nb}] [dict get $C $k] }
    return $out
}

# The contacts of frame f (leaf: each lipid's leaflet there; hz: the heads'
# heights from the centre; Lp Lq g: the cell in the plane): {counts
# residues hbonds salt-bridges}, the counts a value a column a lipid (lipid
# by lipid), the others tallies {lipid residue pairs ...}; packed with
# compact (4 bytes a value). (MembraneView's Contacts::frame.)
proc ::vmdkit::membrane::_contacts_frame {ctvar f leaf Lp Lq g hz compact} {
    upvar 1 $ctvar CT
    foreach s [dict get $CT sels] { $s frame $f }
    set N [dict get $CT N]; set cut [dict get $CT cut]
    set cols [dict get $CT cols]
    foreach c $cols { set C($c) [lrepeat $N 0.0] }
    set cres ""; set hres ""; set sres ""
    dict incr CT frames
    # the searches see no periodic images: a trajectory not wrapped into
    # the box, or a bilayer the box cuts in two along its normal, loses
    # contacts (the cell's extent in the plane: an oblique one's too)
    set lsel [dict get $CT lip]
    lassign [measure minmax $lsel] lo hi
    set ep $Lp; set eq $Lq
    if {$g != 90.0} {
        set r [expr {$g * 0.017453292519943295}]
        set ep [expr {$Lp + abs($Lq * cos($r))}]; set eq [expr {$Lq * sin($r)}]
    }
    set hmax 0.0
    foreach z $hz { if {abs($z) > $hmax} { set hmax [expr {abs($z)}] } }
    set ip [dict get $CT ip]; set iq [dict get $CT iq]; set in [dict get $CT in]
    if {[lindex $hi $ip] - [lindex $lo $ip] > 1.5 * $ep || [lindex $hi $iq] - [lindex $lo $iq] > 1.5 * $eq} {
        dict incr CT unwrapped
    } elseif {[lindex $hi $in] - [lindex $lo $in] > 2.0 * $hmax + 15.0} {
        dict incr CT split
    }
    set LA [dict get $CT LA]
    set prot [dict get $CT prot]; set nres [dict get $CT nres]
    if {$prot ne ""} {
        lassign [measure contacts $cut $lsel $prot] A B
        set T [_ctally $A $B $LA [dict get $CT PR] $nres 0]
        set cp $C(protein_contacts); set cr $C(protein_residues)
        foreach {l r n} $T { lset cp $l [expr {[lindex $cp $l] + $n}]; lset cr $l [expr {[lindex $cr $l] + 1.0}] }
        set C(protein_contacts) $cp; set C(protein_residues) $cr
        set cres $T
    }
    set wat [dict get $CT wat]
    if {$wat ne ""} {
        lassign [measure contacts $cut $lsel $wat] A B
        set WM [dict get $CT WM]
        set cw $C(water_contacts)
        foreach {l r n} [_ctally $A $B $LA $WM 1 0] { lset cw $l [expr {double($n)}] }
        set C(water_contacts) $cw
        set cw $C(tail_water_contacts)
        foreach {l r n} [_ctally $A $B [dict get $CT LT] $WM 1 0] { lset cw $l [expr {double($n)}] }
        set C(tail_water_contacts) $cw
    }
    # the lipids with each other: lipids in contact (by species), atom pairs
    # with lipids of the other leaflet
    lassign [measure contacts $cut $lsel] A B
    set cl $C(lipid_contacts); set ci $C(interleaflet_contacts)
    set bysp [dict get $CT bysp]; set lsp [dict get $CT lsp]
    foreach {i j n} [_ctally $A $B $LA $LA $N 1] {
        lset cl $i [expr {[lindex $cl $i] + 1.0}]; lset cl $j [expr {[lindex $cl $j] + 1.0}]
        if {$bysp} {
            set a lipid_contacts:[lindex $lsp $j]; set b lipid_contacts:[lindex $lsp $i]
            lset C($a) $i [expr {[lindex $C($a) $i] + 1.0}]; lset C($b) $j [expr {[lindex $C($b) $j] + 1.0}]
        }
        set si [string index $leaf $i]; set sj [string index $leaf $j]
        if {$si ne $sj && $si ne "m" && $sj ne "m"} {
            lset ci $i [expr {[lindex $ci $i] + $n}]; lset ci $j [expr {[lindex $ci $j] + $n}]
        }
    }
    set C(lipid_contacts) $cl; set C(interleaflet_contacts) $ci
    if {[dict get $CT hb]} {
        # lipid donors to protein acceptors, and the other way
        set PR [dict get $CT PR]
        set hc [dict get $CT hb_cut]; set ha [dict get $CT hb_angle]
        lassign [measure hbonds $hc $ha [dict get $CT lipno] [dict get $CT protno]] D Ac H
        set T [_ctally $D $Ac $LA $PR $nres 0]
        lassign [measure hbonds $hc $ha [dict get $CT protno] [dict get $CT lipno]] D Ac H
        set T [_ctally_merge $T [_ctally $Ac $D $LA $PR $nres 0] $nres]
        set hv $C(hbonds)
        foreach {l r n} $T { lset hv $l [expr {[lindex $hv $l] + $n}] }
        set C(hbonds) $hv
        set hres $T
    }
    if {[dict get $CT sb]} {
        set PR [dict get $CT PR]
        set sc [dict get $CT sbcut]
        set T {}
        if {[dict get $CT lpos] ne "" && [dict get $CT pneg] ne ""} {
            lassign [measure contacts $sc [dict get $CT lpos] [dict get $CT pneg]] A B
            set T [_ctally $A $B $LA $PR $nres 0]
        }
        if {[dict get $CT lneg] ne "" && [dict get $CT ppos] ne ""} {
            lassign [measure contacts $sc [dict get $CT lneg] [dict get $CT ppos]] A B
            set T [_ctally_merge $T [_ctally $A $B $LA $PR $nres 0] $nres]
        }
        # (a lipid and a residue: one salt bridge, however many atoms)
        set sv $C(salt_bridges)
        foreach {l r n} $T { lset sv $l [expr {[lindex $sv $l] + 1.0}] }
        set C(salt_bridges) $sv
        set sres $T
    }
    # lipid by lipid, column by column
    set out {}
    set lists [lmap c $cols {set C($c)}]
    for {set l 0} {$l < $N} {incr l} { foreach v $lists { lappend out [lindex $v $l] } }
    if {$compact} {
        foreach k {cres hres sres} { set $k [binary format i* [set $k]] }
    }
    list [_keep $out $compact] $cres $hres $sres
}

# After the pass: the records' keys of the contacts, and what the user has
# to know. (MembraneView's Contacts::finish and its cinfo.)
proc ::vmdkit::membrane::_contacts_end {CT} {
    set w {}
    set u [dict get $CT unwrapped]; set s [dict get $CT split]; set nf [dict get $CT frames]
    if {$u} {
        lappend w "contacts: in $u of $nf frames the lipids spread over more than the box: the trajectory is not wrapped into it. VMD's contact search sees no periodic images, so contacts are missed; wrap the trajectory first (pbc wrap -all -compound residue)"
    }
    if {$s} {
        lappend w "contacts: in $s of $nf frames the box cuts the bilayer in two along its normal. VMD's contact search sees no periodic images, so the contacts between the two halves (with the other leaflet, with a protein across the edge) are missed; centre the membrane in the box first (pbc wrap -all -compound residue -center com -centersel <the lipids>)"
    }
    set sbcut ""
    if {[dict get $CT sb]} { set sbcut [dict get $CT sbcut] }
    set info [dict create cut [dict get $CT cut] beads [dict get $CT cg] protein [expr {[dict get $CT prot] ne ""}] \
        water [expr {[dict get $CT wat] ne ""}] hbonds [dict get $CT hb] hb_cut [dict get $CT hb_cut] \
        hb_angle [dict get $CT hb_angle] salt_bridges [dict get $CT sb] sb_cut $sbcut \
        residues [dict get $CT residues] residue_atoms [dict get $CT ratoms]]
    dict create contact_columns [dict get $CT cols] contact_info $info contact_warnings $w
}

# 1 when q names a contact count (whether the records have it or not).
proc ::vmdkit::membrane::_contact_q {q} {
    variable contact_specs
    expr {[dict exists $contact_specs $q] || [string match lipid_contacts:* $q]}
}
# The contact counts of the records, in their order ({} without contacts).
proc ::vmdkit::membrane::_contact_quantities {rec} {
    if {"contacts" ni [dict get $rec what] || ![dict exists $rec contact_columns]} { return {} }
    dict get $rec contact_columns
}
# The column of count q in the records; an error when it was not analysed.
proc ::vmdkit::membrane::_contact_col {call rec q} {
    if {"contacts" ni [dict get $rec what] || ![dict exists $rec contact_columns]} {
        _fail VALUE $call "the quantity \"$q\" needs the analysis \"contacts\", which was not asked for (analyse -what)"
    }
    set cols [dict get $rec contact_columns]
    set c [lsearch -exact $cols $q]
    if {$c < 0} {
        _fail VALUE $call "the contacts analysed have no \"$q\": they have [join $cols {, }] (a protein, water, several species, hydrogens and charged groups each add theirs)"
    }
    return $c
}
# Count q of every lipid at every frame: a list per frame of a value per
# lipid.
proc ::vmdkit::membrane::_contact_values {call rec q} {
    set c [_contact_col $call $rec $q]
    set w [llength [dict get $rec contact_columns]]
    lmap v [_lists $rec contacts] {
        set out {}
        for {set i $c} {$i < [llength $v]} {incr i $w} { lappend out [lindex $v $i] }
        set out
    }
}
# {label unit analysis} of a count, for the maps (MembraneView's label).
proc ::vmdkit::membrane::_contact_mq_info {call rec q} {
    variable contact_specs
    _contact_col $call $rec $q
    if {[dict exists $contact_specs $q]} {
        lassign [dict get $contact_specs $q] label unit
    } else {
        set label "[string range $q 15 end] lipids in contact"; set unit ""
    }
    list $label $unit contacts
}
# Count q of every lipid at the records' frame k (1e30 where none), for the
# maps.
proc ::vmdkit::membrane::_contact_mq_values {rec q k} {
    set cols [dict get $rec contact_columns]
    set c [lsearch -exact $cols $q]
    set w [llength $cols]
    set cp 0
    if {[dict exists $rec compact]} { set cp [dict get $rec compact] }
    set v [_mq_raw [lindex [dict get $rec contacts] $k] $cp]
    set out {}
    for {set i $c} {$i < [llength $v]} {incr i $w} { lappend out [lindex $v $i] }
    return $out
}

# The tables of the contacts and of a quantity's free energy.
proc ::vmdkit::membrane::_ctable {call rec what argv} {
    variable needs
    set o [::vmdkit::opts MEMBRANE $call {-frames {} -kind contacts -species * -leaflet both -maxf "" -quantity ""
        -bins 50 -temperature 303.15} $argv]
    set need [dict get $needs $what]
    if {$need ne "" && $need ni [dict get $rec what]} {
        _fail VALUE $call "the $what table needs the analysis \"$need\", which was not asked for (analyse -what)"
    }
    set rec [_cut $call $rec [dict get $o -frames]]
    set leaf [dict get $o -leaflet]
    if {$leaf ni {upper lower both}} { _fail USAGE $call "-leaflet is upper, lower or both, not \"$leaf\"" }
    set leaf [string index $leaf 0]
    set sp [_species_opt $call $rec -species [dict get $o -species]]
    if {$what eq "residue_contacts"} {
        variable contact_kinds
        set kind [dict get $o -kind]
        if {![dict exists $contact_kinds $kind]} {
            _fail USAGE $call "-kind is contacts, hbonds or salt_bridges, not \"$kind\""
        }
        set maxf [_qcount $call -maxf [_qdefault $o -maxf 1000] 1 1000000000]
        return [_table_residue_contacts $call $rec $kind $sp $leaf $maxf]
    }
    set q [dict get $o -quantity]
    if {$q eq ""} { _fail USAGE $call "the $what table needs -quantity (vmdkit membrane quantities: [join [quantities $rec] {, }])" }
    _check_quantity $call $rec $q
    set nb [_qcount $call -bins [dict get $o -bins] 2 1000]
    set maxf [_qcount $call -maxf [_qdefault $o -maxf 400] 1 1000000000]
    set T [_qnum $call -temperature [dict get $o -temperature] 1 10000 1]
    _table_free_energy $call $rec $q $sp $leaf $nb $maxf $T
}

# The protein's residues and the lipids (kind contacts, hbonds or
# salt_bridges; the lipids of species sp, * all; in leaflet leaf, u l or b
# for both), over at most maxf frames evenly spaced: a row a residue, its
# occupancy (the share of the frames in which a lipid was at it), the
# lipids and the atom pairs (hydrogen bonds) a frame, the enrichment (the
# share of sp among the lipids at the residue over its share among the
# lipids; "" where none came) and the frames used. (MembraneView's
# residue_contacts.)
proc ::vmdkit::membrane::_table_residue_contacts {call rec kind sp leaf maxf} {
    variable contact_kinds
    set ci [dict get $rec contact_info]
    if {![dict get $ci protein]} {
        _fail VALUE $call "the residue_contacts table needs contacts with a protein, and none was analysed (analyse -protein)"
    }
    if {$kind eq "hbonds" && ![dict get $ci hbonds]} {
        _fail VALUE $call "hydrogen bonds: the system has no hydrogens (or is coarse-grained)"
    }
    if {$kind eq "salt_bridges" && ![dict get $ci salt_bridges]} {
        _fail VALUE $call "salt bridges: no charged groups were found on both sides"
    }
    set key [dict get $contact_kinds $kind]
    set cp 0
    if {[dict exists $rec compact]} { set cp [dict get $rec compact] }
    set pres [dict get $ci residues]
    set nr [llength $pres]
    set N [llength [dict get $rec lipids]]
    set insp [_of_species $rec $sp]
    set nin 0
    foreach u $insp { incr nin $u }
    set tallies [dict get $rec $key]
    set leafs [dict get $rec leaf]
    set nf [llength $tallies]
    set every [expr {max(1, int(ceil($nf / double($maxf))))}]
    set OCC [lrepeat $nr 0]; set NL [lrepeat $nr 0]; set NP [lrepeat $nr 0]; set NA [lrepeat $nr 0]
    set used 0; set lsel 0; set lall 0
    for {set k 0} {$k < $nf} {incr k $every} {
        incr used
        set ls [lindex $leafs $k]
        # the lipids of the leaflet, and those of the species, in this frame
        if {$leaf eq "b"} {
            incr lall $N; incr lsel $nin
        } else {
            foreach c [split $ls ""] u $insp { if {$c eq $leaf} { incr lall; incr lsel $u } }
        }
        set T [lindex $tallies $k]
        if {$cp} { binary scan $T i* T }
        array unset seen
        foreach {l r n} $T {
            if {$leaf ne "b" && [string index $ls $l] ne $leaf} continue
            lset NA $r [expr {[lindex $NA $r] + 1}]
            if {![lindex $insp $l]} continue
            lset NL $r [expr {[lindex $NL $r] + 1}]; lset NP $r [expr {[lindex $NP $r] + $n}]
            set seen($r) 1
        }
        foreach r [array names seen] { lset OCC $r [expr {[lindex $OCC $r] + 1}] }
    }
    set share 0.0
    if {$lall} { set share [expr {double($lsel) / $lall}] }
    set rows {}
    set i 0
    foreach res $pres o $OCC a $NL p $NP b $NA {
        lassign $res rid rn ch sg ins
        set e ""
        if {$b > 0 && $share > 0} { set e [expr {(double($a) / $b) / $share}] }
        lappend rows [list $i $rid $rn $ch $sg [expr {double($o) / $used}] [expr {double($a) / $used}] \
            [expr {double($p) / $used}] $e $used $ins]
        incr i
    }
    ::vmdkit::table::from_rows {residue resid resname chain segname occupancy lipids pairs enrichment frames insertion} $rows
}

# The free energy of a per-lipid quantity from its distribution over the
# lipids (of a leaflet, a species) and the frames: F = −kT ln(P / Pmax) at
# temperature T (K), in kJ/mol, "" for an empty bin; percent, the share of
# the values in each bin. (MembraneView's free_energy.)
proc ::vmdkit::membrane::_table_free_energy {call rec q sp leaf nb maxf T} {
    variable kB
    set d [_ldist $call $rec $q $sp $leaf $nb $maxf 0.0]
    lassign [dict get $d all] pct mean sd n
    set kT [expr {$kB * $T}]
    set pmax [::tcl::mathfunc::max {*}$pct]
    set rows {}
    foreach x [dict get $d x] p $pct {
        set F ""
        if {$p > 0} { set F [expr {0.0 - $kT * log($p / $pmax)}] }
        lappend rows [list $x $p $F]
    }
    ::vmdkit::table::from_rows {x percent free_energy} $rows
}

# --- maps of per-lipid quantities (since 1.5.0) -------------------------------------------------
# MembraneView's stamping engine (lib/mapengine.tcl), ported for its phase 3
# and for VMDFlow's map nodes: every lipid puts its value on the grid points
# within a radius of its head; a point's value in a frame is the mean of the
# lipids that reach it; the map is the mean over the frames, with their
# standard deviation, a standard error from 5 blocks of frames and the frames
# in which a lipid reached each point. From records only (no VMD).
#   stamp_radius, _map_maxf, lipid_map, stamp_tcl, qmap, qmap_info,
#   _significant, _blank, _region_expr (as _in_region), check_map,
#   map_region, map_diff, rdist, _histograms; the quantities of lvalues and
#   the places of frame_xy
# Its arithmetic is kept for a rectangular box. An oblique cell (a hexagonal
# box), which MembraneView computes as if it were rectangular, goes through
# the cell's fractions here. The per-lipid quantities have the names of
# quantities (MembraneView's e2e, pdist, nbr, pthick are chain_length,
# distance, neighbours, pair_thickness), the neighbours and the pair
# thickness read from their records. The mapping atoms (MOSAICS's
# selection cards): since 1.6.0, at the end of this section.

namespace eval ::vmdkit::membrane {
    # the kinds of maps made of several, then the per-lipid quantities: each
    # {label unit analysis-needed} (MembraneView's lq and qmap_info)
    variable map_kinds {thickness midplane upper lower density enrich tiltdir}
    variable map_info {
        thickness {"Thickness" "Å" heads}
        midplane  {"Midplane height" "Å" heads}
        upper     {"Upper leaflet height" "Å" heads}    lower {"Lower leaflet height" "Å" heads}
        density   {"Density" "lipids/nm²" heads}
        enrich    {"Enrichment" "" heads}
        tiltdir   {"Mean lipid axis: angle from the normal" "°" orientation}
        area      {"Area per lipid" "Å²" voronoi}
        order     {"Order ⟨S⟩" "" order}
        tilt      {"Lipid tilt" "°" tilt}
        splay     {"Chain splay" "°" orientation}
        height    {"Head height" "Å" heads}
        chain_length {"Chain length (end to end)" "Å" geometry}
        chain1    {"Chain 1 (end to end)" "Å" geometry}
        chain2    {"Chain 2 (end to end)" "Å" geometry}
        rg        {"Radius of gyration" "Å" geometry}
        neighbours {"Neighbours" "" neighbours}
        distance  {"Distance to the protein" "Å" protein}
        pair_thickness {"Pair thickness" "Å" pair_thickness}
        one       {"one" "" heads}
        axisx     {"axisx" "" orientation}
        axisy     {"axisy" "" orientation}
        axisz     {"axisz" "" orientation}
    }
    # blocks of frames for the standard error; the most frames of a map; the
    # grid points all the stamps of a map visit with -maxf auto (MembraneView's
    # Tcl engine: a few seconds); the most grid points one stamp may cover
    variable map_nblocks 5
    variable map_maxf 2000
    variable map_work 2.0e6
    variable stamp_points 20000
}

# A map of per-lipid quantity or kind `kind` over the records' frames.
# (MembraneView's get qmap.)
proc ::vmdkit::membrane::map {rec kind args} {
    set call "vmdkit membrane map"
    _map_rec $call $rec
    set o [::vmdkit::opts MEMBRANE $call {-leaflet u -species * -mode box -cell 2.0 -radius auto -significance 0.4
        -maxf auto -frames {} -stamps auto} $args]
    lassign [_map_opts $call $rec $o] leaf sp mode
    # (since 1.6.0) what stamps: the heads, or the mapping atoms (a key of
    # this copy of the records, read by _lipid_map and _map_maxf)
    set by [_map_stamps $call $rec [dict get $o -stamps]]
    dict set rec map_use $by
    set cell [dict get $o -cell]
    if {![::vmdkit::num::isnum $cell] || $cell < 0.25 || $cell > 50} {
        _fail USAGE $call "-cell is the grid's cell, 0.25 to 50 Å, not \"$cell\""
    }
    set cell [expr {double([::vmdkit::num::dec $cell])}]
    set chi [dict get $o -significance]
    if {![::vmdkit::num::isnum $chi] || $chi < 0 || $chi > 1} {
        _fail USAGE $call "-significance is 0 to 1 (a share of the mean sampling), not \"$chi\""
    }
    set chi [expr {double([::vmdkit::num::dec $chi])}]
    variable map_kinds
    if {$kind ni $map_kinds} { _mq_info $call $rec $kind }
    if {$kind eq "tiltdir" && "orientation" ni [dict get $rec what]} {
        _fail VALUE $call "the map of tiltdir needs the analysis \"orientation\", which was not asked for (analyse -what)"
    }
    set rec [_map_window $call $rec [dict get $o -frames]]
    set r [_stamp_radius $call $rec [dict get $o -radius]]
    set maxf [_map_maxf $call $rec [dict get $o -maxf] $r $cell]
    set m [_qmap $call $rec $kind $leaf $sp $mode $cell $r $chi $maxf]
    dict set m leaflet $leaf
    dict set m species $sp
    return $m
}

# Records checked for maps: a membrane's, with the heads' places.
proc ::vmdkit::membrane::_map_rec {call rec} {
    if {[catch {dict get $rec kind} k] || $k ne "membrane"} {
        _fail VALUE $call "not the records of a membrane (vmdkit membrane analyse gives them)"
    }
    if {![dict exists $rec what] || "heads" ni [dict get $rec what]} {
        _fail VALUE $call "maps need the analysis \"heads\" (the lipids' places), which was not asked for (analyse -what)"
    }
}

# The options a map and a distribution share, checked: {leaflet species mode}.
proc ::vmdkit::membrane::_map_opts {call rec o} {
    set leaf [dict get $o -leaflet]
    if {$leaf ni {u l b}} { _fail USAGE $call "-leaflet is u, l or b (both), not \"$leaf\"" }
    set sp [dict get $o -species]
    set have [lsort -unique [lmap id [dict get $rec lipids] {lindex $id 0}]]
    if {$sp ne "*" && $sp ni $have} { _fail VALUE $call "the records have no species \"$sp\" (they have [join $have {, }])" }
    set mode [dict get $o -mode]
    if {$mode ni {box centred protein}} { _fail USAGE $call "-mode is box, centred or protein, not \"$mode\"" }
    if {$mode ne "box" && "protein" ni [dict get $rec what]} {
        _fail VALUE $call "a map centred on the protein or fixed on it needs the analysis \"protein\", which was not asked for (analyse -what)"
    }
    list $leaf $sp $mode
}

# The records of the window -frames {first last} ({}: all).
proc ::vmdkit::membrane::_map_window {call rec win} {
    if {[catch {llength $win} nw] || ($nw != 0 && $nw != 2)} {
        _fail USAGE $call "-frames is {first last}, the frames of the analysis' window, not \"$win\""
    }
    if {$nw == 0} { return $rec }
    lassign $win a b
    if {![string is integer -strict $a] || ![string is integer -strict $b] || $a > $b} {
        _fail USAGE $call "-frames is {first last}, two frames, the first not after the last, not \"$win\""
    }
    set rec [_window $rec $a $b]
    if {![llength [dict get $rec frames]]} { _fail VALUE $call "no frame of the analysis is within $a to $b" }
    return $rec
}

# {label unit analysis} of a per-lipid quantity of these records; an error
# when there is none, or when its analysis was not asked for.
proc ::vmdkit::membrane::_mq_info {call rec q} {
    variable map_info; variable map_kinds
    if {[_contact_q $q]} { return [_contact_mq_info $call $rec $q] }
    if {[dict exists $map_info $q]} {
        set info [dict get $map_info $q]
    } elseif {[string match pair:* $q]} {
        set lab [string range $q 5 end]
        if {"geometry" ni [dict get $rec what]} {
            _fail VALUE $call "the map of $q needs the analysis \"geometry\", which was not asked for (analyse -what)"
        }
        set gc [lrange [_dget $rec geometry_columns] 3 end]
        if {$lab ni $gc} { _fail VALUE $call "the records have no pair \"$lab\" (analyse -pairs gave: [join $gc {, }])" }
        set info [list "Distance $lab" "Å" geometry]
    } else {
        _fail USAGE $call "there is no map \"$q\"; the maps are [join [concat [dict keys $map_info] pair:LABEL] {, }]"
    }
    set need [lindex $info 2]
    if {$need ni [dict get $rec what]} {
        _fail VALUE $call "the map of $q needs the analysis \"$need\", which was not asked for (analyse -what)"
    }
    return $info
}

# A record's value of a frame as numbers, 1e30 where none (MembraneView's NA).
proc ::vmdkit::membrane::_mq_raw {b compact} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin mq_raw r $b $compact]} { return $r }
    if {$compact} { binary scan $b f* v; return $v }
    lmap x $b {if {[::vmdkit::num::blank $x]} {list 1e30} else {set x}}
}

# The value of quantity q for every lipid at the records' frame k (1e30 where
# a lipid has none). mode: the frame of a map (the lipid axis' components are
# turned with the protein in its frame). (MembraneView's lvalues.)
proc ::vmdkit::membrane::_mq_values {rec q k mode} {
    if {[_contact_q $q]} { return [_contact_mq_values $rec $q $k] }
    # (since 1.7.0: the compiled twin of the quantities it reads, when there
    # is one; the same answer)
    if {$q in {area order tilt splay distance neighbours pair_thickness height axisx axisy axisz}
        && [::vmdkit::native::_twin mq_values r $rec $q $k $mode]} { return $r }
    set c 0
    if {[dict exists $rec compact]} { set c [dict get $rec compact] }
    switch -glob -- $q {
        one { return [lrepeat [llength [dict get $rec lipids]] 1.0] }
        area - order - tilt - splay - distance - neighbours - pair_thickness {
            set key [dict get {area voronoi order order_lipid tilt tilt splay splay distance pdist neighbours neighbours
                pair_thickness pair_thickness} $q]
            return [_mq_raw [lindex [dict get $rec $key] $k] $c]
        }
        height {
            set out {}
            foreach {x y z} [_mq_raw [lindex [dict get $rec heads] $k] $c] { lappend out $z }
            return $out
        }
        axisx - axisy - axisz {
            # the lipid axis (tails to head); z along the leaflet's outward
            # normal; x, y in the frame of the map
            set cs 1.0; set sn 0.0
            if {$mode eq "protein"} {
                set a [lindex [dict get $rec protein_angle] $k]
                set cs [expr {cos($a)}]; set sn [expr {sin($a)}]
            }
            set out {}
            foreach {x y nz} [_mq_raw [lindex [dict get $rec axis] $k] $c] s [split [lindex [dict get $rec leaf] $k] ""] {
                if {abs($x) + abs($y) + abs($nz) == 0 || $x > 1e29} { lappend out 1e30; continue }
                switch -- $q {
                    axisx { lappend out [expr {$x * $cs + $y * $sn}] }
                    axisy { lappend out [expr {-$x * $sn + $y * $cs}] }
                    axisz { if {$s eq "l"} { lappend out [expr {-$nz}] } else { lappend out $nz } }
                }
            }
            return $out
        }
        default {
            # the geometry: chain1 chain2 rg and the pairs' labels
            set cols [dict get $rec geometry_columns]
            set w [llength $cols]
            set v [_mq_raw [lindex [dict get $rec geometry] $k] $c]
            set out {}
            if {$q eq "chain_length"} {
                # the mean of the chains a lipid has
                for {set i 0} {$i < [llength $v]} {incr i $w} {
                    set a [lindex $v $i]; set b [lindex $v [expr {$i + 1}]]
                    if {$a < 1e29 && $b < 1e29} {
                        lappend out [expr {0.5 * ($a + $b)}]
                    } elseif {$a < 1e29} {
                        lappend out $a
                    } else {
                        lappend out $b
                    }
                }
                return $out
            }
            if {[string match pair:* $q]} { set q [string range $q 5 end] }
            for {set i [lsearch -exact $cols $q]} {$i < [llength $v]} {incr i $w} { lappend out [lindex $v $i] }
            return $out
        }
    }
}

# The record a quantity's frames are told by (it has the frame or not).
proc ::vmdkit::membrane::_mq_key {q} {
    if {[_contact_q $q]} { return contacts }
    switch -glob -- $q {
        area { return voronoi }
        order { return order_lipid }
        tilt { return tilt }
        splay - axisx - axisy - axisz { return axis }
        distance { return pdist }
        neighbours { return neighbours }
        pair_thickness { return pair_thickness }
        chain_length - chain1 - chain2 - rg - pair:* { return geometry }
        default { return heads }
    }
}

# The mean cell of the records in the plane: {a b γ}.
proc ::vmdkit::membrane::_mean_cell {rec} {
    set sa 0.0; set sb 0.0; set sg 0.0; set n 0
    foreach bx [dict get $rec box] {
        lassign $bx a b - g
        if {$g eq ""} { set g 90.0 }
        set sa [expr {$sa + $a}]; set sb [expr {$sb + $b}]; set sg [expr {$sg + $g}]; incr n
    }
    list [expr {$sa / $n}] [expr {$sb / $n}] [expr {$sg / $n}]
}

# 1 when a frame of the records has a box that is not rectangular.
proc ::vmdkit::membrane::_any_oblique {rec} {
    foreach bx [dict get $rec box] {
        set g [lindex $bx 3]
        if {$g ne "" && $g != 90.0} { return 1 }
    }
    return 0
}

# The stamping radius: a number, or auto: half the mean spacing of the
# lipids of a leaflet (MOSAICS's r = sqrt(APL) / 2). (MembraneView's
# stamp_radius; the box's area a b sin γ.)
proc ::vmdkit::membrane::_stamp_radius {call rec radius} {
    if {$radius ne "auto"} {
        if {![::vmdkit::num::isnum $radius] || $radius <= 0} {
            _fail USAGE $call "-radius is the stamping radius, a distance in Å more than 0, or auto, not \"$radius\""
        }
        return [expr {double([::vmdkit::num::dec $radius])}]
    }
    set A 0.0; set n 0.0
    foreach bx [dict get $rec box] nl [dict get $rec counts] {
        set A [expr {$A + [_box_area $bx]}]
        set n [expr {$n + 0.5 * ([lindex $nl 0] + [lindex $nl 1])}]
    }
    if {$n > 0} { return [expr {0.5 * sqrt($A / $n)}] }
    return 4.0
}

# The frames a map is made of at most: a number, or auto: as many as keep
# the work (stamps times the grid points of a stamp of radius r on cells of
# `cell`) within what the Tcl engine does in a few seconds; 2000 at most.
# (MembraneView's _map_maxf.)
proc ::vmdkit::membrane::_map_maxf {call rec maxf r cell} {
    variable map_maxf; variable map_work
    if {$maxf ne "auto"} {
        if {![string is integer -strict $maxf] || $maxf < 1 || $maxf > 10000000} {
            _fail USAGE $call "-maxf is a number of frames, 1 or more, or auto, not \"$maxf\""
        }
        return [expr {int($maxf)}]
    }
    set stamps [expr {max(1, [llength [dict get $rec lipids]])}]
    if {[_dget $rec map_use] eq "atoms"} { set stamps [expr {max(1, [llength [dict get $rec map_owner]])}] }
    set npts [expr {max(1.0, 3.141592653589793 * max($r, 0.71 * $cell) ** 2 / ($cell * $cell))}]
    expr {max(5, min($map_maxf, int($map_work / ($stamps * $npts))))}
}

# The map of per-lipid quantity q in leaflet leaf (u l b) for the lipids of
# species sp (* all), in a frame (box centred protein), on a grid of about
# `cell` Å, each lipid stamping within r Å of its head; at most maxf frames,
# evenly spaced. dict:
#   mode nx ny x0 y0 dx dy gamma   the grid: point (i, j) at x0 + (i + 0.5) dx
#                    + (j + 0.5) dy cos γ, y0 + (j + 0.5) dy sin γ (γ 90 but
#                    in an oblique cell's box and centred maps; dx, dy along
#                    its sides)
#   Lp Lq R radius frames   the mean box, the disc of a protein-fixed map
#   mean sd se rho cnt      per grid point (row by row): the mean over the
#                    frames, their sd, the standard error, the frames a lipid
#                    reached it, the stamps there ("" where never reached)
#   stamps points           the stamps made, and the grid points one covers
# (MembraneView's lipid_map.)
proc ::vmdkit::membrane::_lipid_map {call rec q leaf sp mode cell r maxf} {
    variable map_nblocks; variable stamp_points
    set lips [dict get $rec lipids]
    set N [llength $lips]
    lassign [_mean_cell $rec] Lp Lq g
    set obl [_any_oblique $rec]
    if {$obl} {
        set gr [expr {$g * 0.017453292519943295}]
        set bx [expr {$Lq * cos($gr)}]; set by [expr {$Lq * sin($gr)}]
        set R [expr {0.5 * sqrt(min($Lp * $Lp, $Lq * $Lq, ($Lp + $bx) ** 2 + $by * $by, ($Lp - $bx) ** 2 + $by * $by))}]
    } else {
        set g 90.0
        set R [expr {0.5 * min($Lp, $Lq)}]
    }
    set gamma 90.0
    if {$mode eq "protein"} {
        set nx [expr {max(4, 2 * int(round($R / $cell)))}]; set ny $nx
        set x0 [expr {-$R}]; set y0 [expr {-$R}]
        set dx [expr {2.0 * $R / $nx}]; set dy $dx
    } else {
        set nx [expr {max(4, int(round($Lp / $cell)))}]; set ny [expr {max(4, int(round($Lq / $cell)))}]
        set dx [expr {$Lp / $nx}]; set dy [expr {$Lq / $ny}]
        set x0 0.0; set y0 0.0
        if {$obl} {
            set gamma $g
            # (centred: the protein at the origin, in the middle of the cell)
            if {$mode eq "centred"} { set x0 [expr {-0.5 * ($Lp + $bx)}]; set y0 [expr {-0.5 * $by}] }
        } elseif {$mode eq "centred"} {
            set x0 [expr {-0.5 * $Lp}]; set y0 [expr {-0.5 * $Lq}]
        }
    }
    if {$nx * $ny > 1000000} { _fail USAGE $call "a map of $nx × $ny points is too large: take a larger -cell" }
    # (every stamp reaches at least one grid point)
    set r [expr {max($r, 0.71 * max($dx, $dy))}]
    set sg 1.0
    if {$gamma != 90.0} {
        set cg [expr {cos($gamma * 0.017453292519943295)}]
        set sg [expr {sin($gamma * 0.017453292519943295)}]
        set r [expr {max($r, 0.5 * sqrt($dx * $dx + $dy * $dy + 2.0 * $dx * $dy * abs($cg)))}]
    }
    # a stamp wider than half the box would meet itself through the edge;
    # one of very many grid points would never end
    if {$r > $R} { _fail USAGE $call [format "a stamping radius of %g Å is more than half the box (%.1f Å)" $r $R] }
    set npts [expr {3.141592653589793 * $r * $r / ($dx * $dy * $sg)}]
    if {$npts > $stamp_points} {
        _fail USAGE $call [format "a stamp of radius %g Å on cells of %.3g Å covers %.0f grid points (at most %d): take a larger -cell or a smaller -radius" \
            $r $dx $npts $stamp_points]
    }
    # the frames that have the quantity, at most maxf of them
    set key [_mq_key $q]
    set recs [dict get $rec $key]
    set have {}
    set k 0
    foreach b $recs {
        if {$b ne ""} { lappend have $k }
        incr k
    }
    if {![llength $have]} { _fail VALUE $call "no frame of the records has [lindex [_mq_info $call $rec $q] 0]" }
    set every [expr {max(1, int(ceil([llength $have] / double($maxf))))}]
    set use {}
    set i 0
    foreach k $have { if {$i % $every == 0} { lappend use $k }; incr i }
    set in {}
    foreach id $lips {
        if {$sp eq "*" || [lindex $id 0] eq $sp} { lappend in 1 } else { lappend in 0 }
    }
    set c 0
    if {[dict exists $rec compact]} { set c [dict get $rec compact] }
    if {[_dget $rec map_use] eq "atoms"} {
        # (since 1.6.0) the mapping atoms stamp, each its share of its lipid
        lassign [_map_by_atoms $rec $q $use $mode $in $c] heads leafs vals in
    } else {
        set heads [lmap k $use {_mq_raw [lindex [dict get $rec heads] $k] $c}]
        set leafs [lmap k $use {lindex [dict get $rec leaf] $k}]
        set vals [lmap k $use {_mq_values $rec $q $k $mode}]
    }
    set boxes [lmap k $use {lindex [dict get $rec box] $k}]
    set pcs {}; set als {}
    if {$mode ne "box"} {
        set pcs [lmap k $use {lindex [dict get $rec pcentre] $k}]
        set als [lmap k $use {lindex [dict get $rec protein_angle] $k}]
    }
    if {$obl && $mode ne "protein"} {
        lassign [_stamp_ob $heads $leafs $vals $boxes $pcs $in $leaf $mode $nx $ny $Lp $bx $by $r $map_nblocks] S S2 RHO CNT SB RB NPT NST
    } else {
        lassign [_stamp $heads $leafs $vals $boxes $pcs $als $in $leaf $mode $nx $ny $x0 $y0 $dx $dy $Lp $Lq $r $map_nblocks] S S2 RHO CNT SB RB NPT NST
    }
    set G [expr {$nx * $ny}]
    # a protein-fixed map: only the disc that every frame covers
    if {$mode eq "protein"} {
        set q0 0
        for {set j 0} {$j < $ny} {incr j} {
            set yy [expr {$y0 + ($j + 0.5) * $dy}]
            for {set i 0} {$i < $nx} {incr i} {
                set xx [expr {$x0 + ($i + 0.5) * $dx}]
                if {$xx * $xx + $yy * $yy > $R * $R} { lset RHO $q0 0.0 }
                incr q0
            }
        }
    }
    lassign [_map_stats $S $S2 $RHO $SB $RB $G $map_nblocks] mean sd se
    set rho {}
    foreach n $RHO { if {$n > 0} { lappend rho $n } else { lappend rho "" } }
    set points 0.0
    if {$NST} { set points [expr {double($NPT) / $NST}] }
    dict create mode $mode nx $nx ny $ny x0 $x0 y0 $y0 dx $dx dy $dy gamma $gamma Lp $Lp Lq $Lq R $R radius $r frames [llength $use] \
        mean $mean sd $sd se $se rho $rho cnt $CNT stamps $NST points $points
}

# The mean, sd and standard error at each grid point, from the sums: the
# standard error from the means of the blocks of frames that reached the
# point (three or more), else from the frames. (MembraneView's lipid_map.)
proc ::vmdkit::membrane::_map_stats {S S2 RHO SB RB G nblocks} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin map_stats r $S $S2 $RHO $SB $RB $G $nblocks]} { return $r }
    set mean {}; set sd {}; set se {}
    set q0 0
    foreach s $S s2 $S2 n $RHO {
        if {$n <= 0} { lappend mean ""; lappend sd ""; lappend se ""; incr q0; continue }
        lappend mean [expr {$s / $n}]
        set d ""
        if {$n > 1} { set d [expr {sqrt(max(0.0, ($s2 - $s * $s / $n) / ($n - 1)))}] }
        lappend sd $d
        set bm {}
        for {set b 0} {$b < $nblocks} {incr b} {
            set rb [lindex $RB [expr {$b * $G + $q0}]]
            if {$rb > 0} { lappend bm [expr {[lindex $SB [expr {$b * $G + $q0}]] / $rb}] }
        }
        if {[llength $bm] >= 3} {
            lappend se [expr {[_msd_sample $bm] / sqrt([llength $bm])}]
        } elseif {$d eq ""} {
            lappend se ""
        } else {
            lappend se [expr {$d / sqrt($n)}]
        }
        incr q0
    }
    list $mean $sd $se
}

# The sample standard deviation (n − 1) of a list; 0 for fewer than two.
# (MembraneView's Results::sd.)
proc ::vmdkit::membrane::_msd_sample {l} {
    set n [llength $l]
    if {$n < 2} { return 0.0 }
    set m [expr {[::tcl::mathop::+ 0.0 {*}$l] / $n}]
    set s 0.0
    foreach v $l { set s [expr {$s + ($v - $m) * ($v - $m)}] }
    expr {sqrt($s / ($n - 1))}
}
# The mean of a list, "" for none.
proc ::vmdkit::membrane::_mmean {l} {
    set n [llength $l]
    if {!$n} { return "" }
    expr {[::tcl::mathop::+ 0.0 {*}$l] / $n}
}

# The sums of a map, frame by frame: {S S2 RHO CNT SB RB NPT NST}, the first
# six each a list over the grid points (SB, RB: over the blocks, then the
# points); NPT: the grid points within r of the heads that stamped (on the
# grid or not); NST: the stamps.
#   heads leafs vals boxes pcs als: one entry per frame (heads: x y z each
#   lipid; vals: 1e30 for none)
#   in: 1 for a lipid that counts; leaf: u, l or b
# A rectangular box, and every map fixed on the protein. (MembraneView's
# stamp_tcl, its arithmetic kept; an oblique cell's minimum image added for
# the protein's frame.)
proc ::vmdkit::membrane::_stamp {heads leafs vals boxes pcs als in leaf mode nx ny x0 y0 dx dy Lp Lq r nblocks} {
    # (since 1.7.0: the compiled twin, _stamp_frame's sums with it; the same answer)
    if {[::vmdkit::native::_twin stamp r $heads $leafs $vals $boxes $pcs $als $in $leaf $mode $nx $ny $x0 $y0 $dx $dy $Lp $Lq $r $nblocks]} { return $r }
    set G [expr {$nx * $ny}]
    set S [lrepeat $G 0.0]; set S2 $S; set RHO $S; set CNT $S
    set SB [lrepeat [expr {$nblocks * $G}] 0.0]; set RB $SB
    set W [lrepeat $G 0]; set FS [lrepeat $G 0.0]
    # (since 1.6.0: weights other than 0 and 1, the mapping atoms' shares of
    # their lipids; the counts are then their sums)
    set WS $FS; set weighted 0
    foreach u $in { if {$u != 0 && $u != 1} { set weighted 1; break } }
    set r2 [expr {$r * $r}]
    set nu [llength $heads]
    set periodic [expr {$mode ne "protein"}]
    set npt 0; set nst 0
    set fi 0
    foreach h $heads ls $leafs v $vals box $boxes pc $pcs al $als {
        set blk [expr {$fi * $nblocks / $nu}]
        incr fi
        if {![llength $v]} continue
        lassign $box Bp Bq Bn Bg
        set ob ""
        if {$Bg ne "" && $Bg != 90.0} { set ob [_cell $Bp $Bq $Bn $Bg] }
        set ox 0.0; set oy 0.0; set cs 1.0; set sn 0.0
        if {$mode eq "centred"} {
            lassign $pc cx cy
            set ox [expr {$cx / $Bp - 0.5}]; set oy [expr {$cy / $Bq - 0.5}]
        } elseif {$mode eq "protein"} {
            lassign $pc cx cy
            set cs [expr {cos($al)}]; set sn [expr {sin($al)}]
        }
        set touched {}
        foreach {x y z} $h c [split $ls ""] val $v use $in {
            if {!$use || $val > 1e29} continue
            if {$leaf eq "b"} {
                if {$c ne "u" && $c ne "l"} continue
            } elseif {$c ne $leaf} continue
            # the head in the frame of the map, from the grid's corner
            if {$mode eq "protein"} {
                set ex [expr {$x - $cx}]; set ey [expr {$y - $cy}]
                if {$ob eq ""} {
                    set ex [expr {$ex - $Bp * round($ex / $Bp)}]; set ey [expr {$ey - $Bq * round($ey / $Bq)}]
                } else {
                    lassign [_mio $ex $ey 0.0 $ob] ex ey
                }
                set gu [expr {$ex * $cs + $ey * $sn - $x0}]; set gv [expr {-$ex * $sn + $ey * $cs - $y0}]
            } else {
                set fx [expr {$x / $Bp - $ox}]; set fy [expr {$y / $Bq - $oy}]
                set gu [expr {($fx - floor($fx)) * $Lp}]; set gv [expr {($fy - floor($fy)) * $Lq}]
            }
            # the grid points within r of it
            set i0 [expr {int(ceil(($gu - $r) / $dx - 0.5))}]; set i1 [expr {int(floor(($gu + $r) / $dx - 0.5))}]
            set j0 [expr {int(ceil(($gv - $r) / $dy - 0.5))}]; set j1 [expr {int(floor(($gv + $r) / $dy - 0.5))}]
            incr nst
            for {set j $j0} {$j <= $j1} {incr j} {
                set ey [expr {($j + 0.5) * $dy - $gv}]
                set rowok 1
                if {$periodic} {
                    set row [expr {($j % $ny) * $nx}]
                } elseif {$j < 0 || $j >= $ny} {
                    set rowok 0
                } else {
                    set row [expr {$j * $nx}]
                }
                for {set i $i0} {$i <= $i1} {incr i} {
                    set ex [expr {($i + 0.5) * $dx - $gu}]
                    if {$ex * $ex + $ey * $ey > $r2} continue
                    incr npt
                    if {!$rowok} continue
                    if {$periodic} {
                        set q [expr {$row + $i % $nx}]
                    } elseif {$i < 0 || $i >= $nx} {
                        continue
                    } else {
                        set q [expr {$row + $i}]
                    }
                    set w [lindex $W $q]
                    if {!$w} { lappend touched $q }
                    lset W $q [expr {$w + 1}]
                    lset FS $q [expr {[lindex $FS $q] + $val}]
                    if {$weighted} { lset WS $q [expr {[lindex $WS $q] + $use}] }
                }
            }
        }
        _stamp_frame $touched $blk $G
    }
    list $S $S2 $RHO $CNT $SB $RB $npt $nst
}

# A frame's value at each point reached, the mean of its lipids, added to
# the sums of the caller (_stamp, _stamp_ob), and the frame's counts cleared.
proc ::vmdkit::membrane::_stamp_frame {touched blk G} {
    upvar 1 S S S2 S2 RHO RHO CNT CNT SB SB RB RB W W FS FS WS WS weighted weighted
    set b0 [expr {$blk * $G}]
    foreach q $touched {
        set w [lindex $W $q]
        set f [expr {[lindex $FS $q] / $w}]
        lset S $q [expr {[lindex $S $q] + $f}]
        lset S2 $q [expr {[lindex $S2 $q] + $f * $f}]
        lset RHO $q [expr {[lindex $RHO $q] + 1.0}]
        if {$weighted} {
            lset CNT $q [expr {[lindex $CNT $q] + [lindex $WS $q]}]
            lset WS $q 0.0
        } else {
            lset CNT $q [expr {[lindex $CNT $q] + $w}]
        }
        set qb [expr {$b0 + $q}]
        lset SB $qb [expr {[lindex $SB $qb] + $f}]
        lset RB $qb [expr {[lindex $RB $qb] + 1.0}]
        lset W $q 0; lset FS $q 0.0
    }
}

# _stamp in an oblique cell (a hexagonal box), for maps in the box and
# centred: the heads by their fractions of each frame's cell, placed in the
# mean cell (sides a along x, and bx by); grid point (i, j) at the fractions
# ((i + 0.5)/nx, (j + 0.5)/ny), the points within r found through the
# fractions (|Δa| ≤ r / (a sin γ), |Δb| ≤ r / (b sin γ)), the distance in
# the plane.
proc ::vmdkit::membrane::_stamp_ob {heads leafs vals boxes pcs in leaf mode nx ny a bx by r nblocks} {
    # (since 1.7.0: the compiled twin, _stamp_frame's sums with it; the same answer)
    if {[::vmdkit::native::_twin stamp_ob r $heads $leafs $vals $boxes $pcs $in $leaf $mode $nx $ny $a $bx $by $r $nblocks]} { return $r }
    set G [expr {$nx * $ny}]
    set S [lrepeat $G 0.0]; set S2 $S; set RHO $S; set CNT $S
    set SB [lrepeat [expr {$nblocks * $G}] 0.0]; set RB $SB
    set W [lrepeat $G 0]; set FS [lrepeat $G 0.0]
    # (since 1.6.0: weights other than 0 and 1, the mapping atoms' shares of
    # their lipids; the counts are then their sums)
    set WS $FS; set weighted 0
    foreach u $in { if {$u != 0 && $u != 1} { set weighted 1; break } }
    set r2 [expr {$r * $r}]
    set b [expr {hypot($bx, $by)}]
    set sg [expr {$by / $b}]
    set ra [expr {$r / ($a * $sg)}]; set rb [expr {$r / ($b * $sg)}]
    set nu [llength $heads]
    set npt 0; set nst 0
    set fi 0
    foreach h $heads ls $leafs v $vals box $boxes pc $pcs {
        set blk [expr {$fi * $nblocks / $nu}]
        incr fi
        if {![llength $v]} continue
        lassign $box Bp Bq Bn Bg
        set ob ""
        if {$Bg ne "" && $Bg != 90.0} { set ob [_cell $Bp $Bq $Bn $Bg] }
        set ox 0.0; set oy 0.0
        if {$mode eq "centred"} {
            lassign [_frac {*}$pc $Bp $Bq $ob] pa pb
            set ox [expr {$pa - 0.5}]; set oy [expr {$pb - 0.5}]
        }
        set touched {}
        foreach {x y z} $h c [split $ls ""] val $v use $in {
            if {!$use || $val > 1e29} continue
            if {$leaf eq "b"} {
                if {$c ne "u" && $c ne "l"} continue
            } elseif {$c ne $leaf} continue
            lassign [_frac $x $y $Bp $Bq $ob] fa fb
            set fa [expr {$fa - $ox}]; set fb [expr {$fb - $oy}]
            set fa [expr {$fa - floor($fa)}]; set fb [expr {$fb - floor($fb)}]
            set i0 [expr {int(ceil(($fa - $ra) * $nx - 0.5))}]; set i1 [expr {int(floor(($fa + $ra) * $nx - 0.5))}]
            set j0 [expr {int(ceil(($fb - $rb) * $ny - 0.5))}]; set j1 [expr {int(floor(($fb + $rb) * $ny - 0.5))}]
            incr nst
            for {set j $j0} {$j <= $j1} {incr j} {
                set db [expr {($j + 0.5) / $ny - $fb}]
                set ey [expr {$db * $by}]; set eb [expr {$db * $bx}]
                set row [expr {($j % $ny) * $nx}]
                for {set i $i0} {$i <= $i1} {incr i} {
                    set ex [expr {(($i + 0.5) / $nx - $fa) * $a + $eb}]
                    if {$ex * $ex + $ey * $ey > $r2} continue
                    incr npt
                    set q [expr {$row + $i % $nx}]
                    set w [lindex $W $q]
                    if {!$w} { lappend touched $q }
                    lset W $q [expr {$w + 1}]
                    lset FS $q [expr {[lindex $FS $q] + $val}]
                    if {$weighted} { lset WS $q [expr {[lindex $WS $q] + $use}] }
                }
            }
        }
        _stamp_frame $touched $blk $G
    }
    list $S $S2 $RHO $CNT $SB $RB $npt $nst
}

# 1 for the grid points reached in at least chi times the mean number of
# frames. (MembraneView's _significant.)
proc ::vmdkit::membrane::_significant {rho chi} {
    set s 0.0; set n 0
    foreach v $rho { if {![::vmdkit::num::blank $v]} { set s [expr {$s + $v}]; incr n } }
    if {!$n} { return [lrepeat [llength $rho] 0] }
    set thr [expr {$chi * $s / $n}]
    lmap v $rho {if {[::vmdkit::num::blank $v]} {list 0} else {expr {$v >= $thr}}}
}
# The mean, sd, se and rho of a map, the points not significant blanked.
proc ::vmdkit::membrane::_blank {m chi} {
    set ok [_significant [dict get $m rho] $chi]
    set out {}
    foreach key {mean sd se rho} { lappend out [lmap v [dict get $m $key] o $ok {if {$o} {set v} else {list}}] }
    return $out
}
# sqrt(a² + b²) times f, "" where either is "".
proc ::vmdkit::membrane::_quad {a b {f 1.0}} {
    if {[::vmdkit::num::blank $a] || [::vmdkit::num::blank $b]} { return "" }
    expr {$f * sqrt($a * $a + $b * $b)}
}

# The map of a kind: the per-lipid quantities, and what is made of several:
#   thickness midplane upper lower   from the head heights of the leaflets
#   density                          lipids per nm² (of a species)
#   enrich                           a species' share over its share in the leaflet
#   tiltdir                          the mean lipid axis: its angle from the
#                                    normal, and its direction in the plane
# dict: kind label unit, the grid as _lipid_map's, values sd se rho ("" where
# a point is not significant: reached in fewer than chi times the mean
# number of frames), phi mag (tiltdir: the mean axis' direction in the
# plane, degrees anticlockwise from x, and its length), stamps points.
# (MembraneView's qmap.)
proc ::vmdkit::membrane::_qmap {call rec kind leaf sp mode cell r chi maxf} {
    variable map_info
    if {[dict exists $map_info $kind]} {
        lassign [dict get $map_info $kind] label unit
    } else {
        lassign [_mq_info $call $rec $kind] label unit
    }
    set extra {}
    switch -- $kind {
        thickness - midplane {
            set U [_lipid_map $call $rec height u $sp $mode $cell $r $maxf]
            set L [_lipid_map $call $rec height l $sp $mode $cell $r $maxf]
            set base $U
            set su [_significant [dict get $U rho] $chi]; set sl [_significant [dict get $L rho] $chi]
            set vals {}; set sd {}; set se {}; set rho {}
            foreach a [dict get $U mean] b [dict get $L mean] da [dict get $U sd] db [dict get $L sd] \
                    ea [dict get $U se] eb [dict get $L se] ra [dict get $U rho] rb [dict get $L rho] ok1 $su ok2 $sl {
                if {!$ok1 || !$ok2} { lappend vals ""; lappend sd ""; lappend se ""; lappend rho ""; continue }
                if {$kind eq "thickness"} {
                    lappend vals [expr {$a - $b}]
                    lappend sd [_quad $da $db]; lappend se [_quad $ea $eb]
                } else {
                    lappend vals [expr {0.5 * ($a + $b)}]
                    lappend sd [_quad $da $db 0.5]; lappend se [_quad $ea $eb 0.5]
                }
                lappend rho [expr {min($ra, $rb)}]
            }
            if {$kind eq "midplane"} {
                # heights from their mean (undulations)
                set m [_mmean [lsearch -all -inline -not -exact $vals ""]]
                if {$m ne ""} { set vals [lmap v $vals {if {[::vmdkit::num::blank $v]} {list} else {expr {$v - $m}}}] }
            }
        }
        upper - lower {
            if {$kind eq "upper"} { set side u } else { set side l }
            set base [_lipid_map $call $rec height $side $sp $mode $cell $r $maxf]
            lassign [_blank $base $chi] vals sd se rho
        }
        density - enrich {
            if {$leaf ni {u l}} { _fail USAGE $call "the $kind map is of one leaflet: -leaflet u or l" }
            set base [_lipid_map $call $rec one $leaf * $mode $cell $r $maxf]
            if {$sp eq "*"} { set A $base } else { set A [_lipid_map $call $rec one $leaf $sp $mode $cell $r $maxf] }
            set ok [_significant [dict get $base rho] $chi]
            set rho [lmap v [dict get $base rho] o $ok {if {$o} {set v} else {list}}]
            set sd [lrepeat [llength $ok] ""]; set se $sd
            set ca [dict get $A cnt]; set cb [dict get $base cnt]
            if {$kind eq "density"} {
                # lipids per frame over the area a stamp covers (its grid
                # points, on average: the map then adds up to the lipids), per nm²
                set pa [expr {[dict get $base dx] * [dict get $base dy]}]
                if {[dict get $base gamma] != 90.0} { set pa [expr {$pa * sin([dict get $base gamma] * 0.017453292519943295)}] }
                set f [expr {100.0 / ([dict get $base frames] * max(1.0, [dict get $base points]) * $pa)}]
                set vals [lmap a $ca o $ok {if {$o} {expr {$a * $f}} else {list}}]
            } else {
                set ta [::tcl::mathop::+ 0.0 {*}$ca]; set tb [::tcl::mathop::+ 0.0 {*}$cb]
                set vals {}
                foreach a $ca b $cb o $ok {
                    if {$o && $b > 0 && $ta > 0} { lappend vals [expr {($a / $b) / ($ta / $tb)}] } else { lappend vals "" }
                }
            }
        }
        tiltdir {
            if {$leaf ni {u l}} { _fail USAGE $call "the tilt direction is of one leaflet: -leaflet u or l" }
            set X [_lipid_map $call $rec axisx $leaf $sp $mode $cell $r $maxf]
            set Y [_lipid_map $call $rec axisy $leaf $sp $mode $cell $r $maxf]
            set Z [_lipid_map $call $rec axisz $leaf $sp $mode $cell $r $maxf]
            set base $X
            set ok [_significant [dict get $X rho] $chi]
            set vals {}; set phi {}; set mag {}
            foreach a [dict get $X mean] b [dict get $Y mean] c [dict get $Z mean] o $ok {
                if {!$o} { lappend vals ""; lappend phi ""; lappend mag ""; continue }
                set m [expr {sqrt($a * $a + $b * $b + $c * $c)}]
                if {$m < 1e-12} { lappend vals ""; lappend phi ""; lappend mag ""; continue }
                lappend vals [expr {acos(max(-1.0, min(1.0, $c / $m))) * 57.29577951308232}]
                set p [expr {atan2($b, $a) * 57.29577951308232}]
                if {$p < 0} { set p [expr {$p + 360.0}] }
                lappend phi $p
                lappend mag $m
            }
            set rho [lmap v [dict get $X rho] o $ok {if {$o} {set v} else {list}}]
            set sd [lrepeat [llength $ok] ""]; set se $sd
            set extra [list phi $phi mag $mag]
        }
        default {
            set base [_lipid_map $call $rec $kind $leaf $sp $mode $cell $r $maxf]
            lassign [_blank $base $chi] vals sd se rho
        }
    }
    set out [dict create kind $kind label $label unit $unit]
    foreach key {mode nx ny x0 y0 dx dy gamma Lp Lq R radius frames} { dict set out $key [dict get $base $key] }
    dict set out values $vals
    dict set out sd $sd; dict set out se $se; dict set out rho $rho
    foreach {key v} $extra { dict set out $key $v }
    dict set out stamps [dict get $base stamps]
    dict set out points [dict get $base points]
    return $out
}

# A map as map gives them (a dict with its grid and one value per grid
# point), or an error that says what is wrong with it: maps come back from
# scripts. (MembraneView's check_map.)
proc ::vmdkit::membrane::_check_map {call m} {
    set what "not a map (vmdkit membrane map gives them)"
    if {[catch {dict size $m}]} { _fail VALUE $call $what }
    foreach key {nx ny x0 y0 dx dy values} { if {![dict exists $m $key]} { _fail VALUE $call "$what: it has no $key" } }
    foreach key {nx ny} {
        set v [dict get $m $key]
        if {![string is integer -strict $v] || $v < 1 || $v > 1000000} { _fail VALUE $call "$what: $key is \"[string range $v 0 20]\"" }
    }
    foreach key {x0 y0 dx dy} {
        set v [dict get $m $key]
        if {![::vmdkit::num::isnum $v] || ($key in {dx dy} && $v <= 0)} { _fail VALUE $call "$what: $key is \"[string range $v 0 20]\"" }
    }
    if {[dict exists $m gamma]} {
        set v [dict get $m gamma]
        if {![::vmdkit::num::isnum $v] || $v <= 0 || $v >= 180} { _fail VALUE $call "$what: gamma is \"[string range $v 0 20]\"" }
    }
    set n [expr {[dict get $m nx] * [dict get $m ny]}]
    if {$n > 1000000 || [catch {llength [dict get $m values]} k] || $k != $n} { _fail VALUE $call "$what: its values are not one per grid point" }
    foreach key {sd se rho} {
        if {[dict exists $m $key] && ([catch {llength [dict get $m $key]} k] || ($k != 0 && $k != $n))} {
            _fail VALUE $call "$what: its $key are not one per grid point"
        }
    }
    foreach v [dict get $m values] {
        if {![::vmdkit::num::blank $v] && ![::vmdkit::num::isnum $v]} { _fail VALUE $call "$what: a value is \"[string range $v 0 20]\"" }
    }
}

# The grid points' places of a map, row by row: {xs ys}.
proc ::vmdkit::membrane::_map_xy {m} {
    foreach key {nx ny x0 y0 dx dy} { set $key [dict get $m $key] }
    set g 90.0
    if {[dict exists $m gamma]} { set g [dict get $m gamma] }
    set xs {}; set ys {}
    if {$g == 90.0} {
        for {set j 0} {$j < $ny} {incr j} {
            set yy [expr {$y0 + ($j + 0.5) * $dy}]
            for {set i 0} {$i < $nx} {incr i} { lappend xs [expr {$x0 + ($i + 0.5) * $dx}]; lappend ys $yy }
        }
        return [list $xs $ys]
    }
    set cg [expr {cos($g * 0.017453292519943295)}]; set sg [expr {sin($g * 0.017453292519943295)}]
    for {set j 0} {$j < $ny} {incr j} {
        set yy [expr {$y0 + ($j + 0.5) * $dy * $sg}]
        set xb [expr {$x0 + ($j + 0.5) * $dy * $cg}]
        for {set i 0} {$i < $nx} {incr i} { lappend xs [expr {$xb + ($i + 0.5) * $dx}]; lappend ys $yy }
    }
    list $xs $ys
}

# A map, or a distribution of map_inregion, as a table of the kit: a map's grid
# point a row, x y value sd se rho (and phi mag for tiltdir); a
# distribution's bin a row, centre percent_in percent_out.
proc ::vmdkit::membrane::map_table {m} {
    set call "vmdkit membrane map_table"
    if {![catch {dict size $m}] && [dict exists $m x] && [dict exists $m in] && [dict exists $m out] && ![dict exists $m nx]} {
        set rows {}
        foreach c [dict get $m x] a [lindex [dict get $m in] 0] b [lindex [dict get $m out] 0] { lappend rows [list $c $a $b] }
        return [::vmdkit::table::from_rows {centre percent_in percent_out} $rows]
    }
    _check_map $call $m
    lassign [_map_xy $m] xs ys
    set n [llength $xs]
    set cols {x y value sd se rho}
    set lists [list $xs $ys [dict get $m values]]
    foreach key {sd se rho} {
        set v {}
        if {[dict exists $m $key]} { set v [dict get $m $key] }
        if {![llength $v]} { set v [lrepeat $n ""] }
        lappend lists $v
    }
    if {[dict exists $m phi] && [dict exists $m mag]} {
        lappend cols phi mag
        lappend lists [dict get $m phi] [dict get $m mag]
    }
    set rows {}
    for {set q 0} {$q < $n} {incr q} { lappend rows [lmap l $lists {lindex $l $q}] }
    ::vmdkit::table::from_rows $cols $rows
}

# A region of a map, checked: {shape a b c ?d?} with numbers.
#   {rect x0 y0 x1 y1}   {disc x y r}   {ring x y r0 r1}
# (MembraneView's _region_expr.)
proc ::vmdkit::membrane::_region {call region} {
    set usage "a region is {rect x0 y0 x1 y1}, {disc x y r} or {ring x y r0 r1}, not \"[string range $region 0 40]\""
    if {[catch {llength $region} n]} { _fail USAGE $call $usage }
    set shape [lindex $region 0]
    if {![dict exists {rect 5 disc 4 ring 5} $shape] || $n != [dict get {rect 5 disc 4 ring 5} $shape]} { _fail USAGE $call $usage }
    set v {}
    foreach x [lrange $region 1 end] {
        if {![::vmdkit::num::isnum $x]} { _fail USAGE $call $usage }
        lappend v [expr {double([::vmdkit::num::dec $x])}]
    }
    lassign $v a b c d
    switch -- $shape {
        rect { return [list rect [expr {min($a, $c)}] [expr {max($a, $c)}] [expr {min($b, $d)}] [expr {max($b, $d)}]] }
        disc {
            if {$c <= 0} { _fail USAGE $call "a region: the radius of a disc is more than 0" }
            return [list disc $a $b [expr {$c * $c}]]
        }
        ring {
            if {$c < 0 || $d <= $c} { _fail USAGE $call "a region: a ring is {ring x y r0 r1} with 0 ≤ r0 < r1" }
            return [list ring $a $b [expr {$d * $d}] [expr {$c * $c}]]
        }
    }
}
# 1 when the point (xx, yy) is in a region _region checked.
proc ::vmdkit::membrane::_in_region {reg xx yy} {
    lassign $reg shape a b c d
    switch -- $shape {
        rect { return [expr {$xx >= $a && $xx <= $b && $yy >= $c && $yy <= $d}] }
        disc { return [expr {($xx - $a) * ($xx - $a) + ($yy - $b) * ($yy - $b) <= $c}] }
        ring {
            set e [expr {($xx - $a) * ($xx - $a) + ($yy - $b) * ($yy - $b)}]
            return [expr {$e <= $c && $e >= $d}]
        }
    }
}

# The mean of a map over a region: dict mean (of the significant points
# inside), sd (among them), n (points), area (Å², of these points).
# (MembraneView's map_region.)
proc ::vmdkit::membrane::map_region {m region} {
    set call "vmdkit membrane map_region"
    set reg [_region $call $region]
    _check_map $call $m
    lassign [_map_xy $m] xs ys
    set vs {}
    foreach v [dict get $m values] xx $xs yy $ys {
        if {[::vmdkit::num::blank $v] || ![_in_region $reg $xx $yy]} continue
        lappend vs $v
    }
    set pa [expr {[dict get $m dx] * [dict get $m dy]}]
    if {[dict exists $m gamma] && [dict get $m gamma] != 90.0} { set pa [expr {$pa * sin([dict get $m gamma] * 0.017453292519943295)}] }
    set sd ""
    if {[llength $vs] > 1} { set sd [_msd_sample $vs] }
    dict create mean [_mmean $vs] sd $sd n [llength $vs] area [expr {[llength $vs] * $pa}]
}

# The difference of two maps on the same grid, a minus b: a map like map's,
# blank where either is; the errors add in quadrature. (MembraneView's
# map_diff.)
proc ::vmdkit::membrane::map_diff {a b} {
    set call "vmdkit membrane map_diff"
    _check_map $call $a; _check_map $call $b
    foreach m [list $a $b] {
        foreach key {mode kind label frames sd se rho} {
            if {![dict exists $m $key]} { _fail VALUE $call "not a map (vmdkit membrane map gives them): it has no $key" }
        }
        foreach key {sd se rho} {
            foreach v [dict get $m $key] {
                if {![::vmdkit::num::blank $v] && ![::vmdkit::num::isnum $v]} { _fail VALUE $call "not a map: one of its $key is \"[string range $v 0 20]\"" }
            }
        }
        if {![string is integer -strict [dict get $m frames]]} { _fail VALUE $call "not a map: its frames are \"[string range [dict get $m frames] 0 20]\"" }
    }
    foreach key {mode nx ny x0 y0 dx dy gamma} {
        set va 90.0; set vb 90.0
        if {[dict exists $a $key]} { set va [dict get $a $key] }
        if {[dict exists $b $key]} { set vb [dict get $b $key] }
        if {$va ne $vb} { _fail VALUE $call "the two maps are not on the same grid (their $key differ): the same -mode, -cell and box" }
    }
    set n [expr {[dict get $a nx] * [dict get $a ny]}]
    foreach m {a b} {
        foreach key {sd se rho} {
            set $m$key [dict get [set $m] $key]
            if {![llength [set $m$key]]} { set $m$key [lrepeat $n ""] }
        }
    }
    set vals {}; set se {}; set sd {}; set rho {}
    foreach va [dict get $a values] vb [dict get $b values] ea $ase eb $bse da $asd db $bsd ra $arho rb $brho {
        if {[::vmdkit::num::blank $va] || [::vmdkit::num::blank $vb]} { lappend vals ""; lappend se ""; lappend sd ""; lappend rho ""; continue }
        lappend vals [expr {$va - $vb}]
        lappend se [_quad $ea $eb]
        lappend sd [_quad $da $db]
        if {[::vmdkit::num::blank $ra] || [::vmdkit::num::blank $rb]} { lappend rho "" } else { lappend rho [expr {min($ra, $rb)}] }
    }
    set out $a
    foreach key {phi mag} { if {[dict exists $out $key]} { dict unset out $key } }
    dict set out kind "[dict get $a kind]-[dict get $b kind]"
    dict set out label "[dict get $a label] − [dict get $b label]"
    dict set out values $vals; dict set out se $se; dict set out sd $sd; dict set out rho $rho
    dict set out frames [expr {min([dict get $a frames], [dict get $b frames])}]
    return $out
}

# The heads of the records' frame k where a map in a frame (box centred
# protein) places them: {xs ys}. (MembraneView's frame_xy; an oblique cell
# through its fractions.)
proc ::vmdkit::membrane::_frame_xy {rec k mode cellm} {
    set c 0
    if {[dict exists $rec compact]} { set c [dict get $rec compact] }
    set h [_mq_raw [lindex [dict get $rec heads] $k] $c]
    lassign [lindex [dict get $rec box] $k] Bp Bq Bn Bg
    set ob ""
    if {$Bg ne "" && $Bg != 90.0} { set ob [_cell $Bp $Bq $Bn $Bg] }
    lassign $cellm Lp Lq g
    set xs {}; set ys {}
    if {$mode eq "protein"} {
        lassign [lindex [dict get $rec pcentre] $k] cx cy
        set al [lindex [dict get $rec protein_angle] $k]
        set cs [expr {cos($al)}]; set sn [expr {sin($al)}]
        foreach {x y z} $h {
            set ex [expr {$x - $cx}]; set ey [expr {$y - $cy}]
            if {$ob eq ""} {
                set ex [expr {$ex - $Bp * round($ex / $Bp)}]; set ey [expr {$ey - $Bq * round($ey / $Bq)}]
            } else {
                lassign [_mio $ex $ey 0.0 $ob] ex ey
            }
            lappend xs [expr {$ex * $cs + $ey * $sn}]; lappend ys [expr {-$ex * $sn + $ey * $cs}]
        }
        return [list $xs $ys]
    }
    set h0 0.0
    if {$mode eq "centred"} { set h0 0.5 }
    if {$ob eq "" && $g == 90.0} {
        set ox 0.0; set oy 0.0
        if {$mode eq "centred"} {
            lassign [lindex [dict get $rec pcentre] $k] cx cy
            set ox [expr {$cx / $Bp - 0.5}]; set oy [expr {$cy / $Bq - 0.5}]
        }
        foreach {x y z} $h {
            set fx [expr {$x / $Bp - $ox}]; set fy [expr {$y / $Bq - $oy}]
            lappend xs [expr {($fx - floor($fx) - $h0) * $Lp}]; lappend ys [expr {($fy - floor($fy) - $h0) * $Lq}]
        }
        return [list $xs $ys]
    }
    set mob [_cell $Lp $Lq 0.0 $g]
    set ox 0.0; set oy 0.0
    if {$mode eq "centred"} {
        lassign [_frac {*}[lindex [dict get $rec pcentre] $k] $Bp $Bq $ob] pa pb
        set ox [expr {$pa - 0.5}]; set oy [expr {$pb - 0.5}]
    }
    foreach {x y z} $h {
        lassign [_frac $x $y $Bp $Bq $ob] fa fb
        set fa [expr {$fa - $ox}]; set fb [expr {$fb - $oy}]
        lassign [_unfrac [expr {$fa - floor($fa) - $h0}] [expr {$fb - floor($fb) - $h0}] $Lp $Lq $mob] xx yy
        lappend xs $xx; lappend ys $yy
    }
    list $xs $ys
}

# The distribution of quantity q over the lipids (of a leaflet, a species)
# and frames, inside and outside a region of a frame (box centred protein):
# dict x (bin centres), in, out: each {percent-per-bin mean sd n}.
# (MembraneView's get inregion, rdist.)
proc ::vmdkit::membrane::map_inregion {rec q region args} {
    set call "vmdkit membrane map_inregion"
    _map_rec $call $rec
    set reg [_region $call $region]
    set o [::vmdkit::opts MEMBRANE $call {-leaflet u -species * -mode protein -bins 40 -maxf 400 -frames {}} $args]
    lassign [_map_opts $call $rec $o] leaf sp mode
    _mq_info $call $rec $q
    set nb [dict get $o -bins]
    if {![string is integer -strict $nb] || $nb < 2 || $nb > 1000} { _fail USAGE $call "-bins is 2 to 1000, not \"$nb\"" }
    set maxf [dict get $o -maxf]
    if {![string is integer -strict $maxf] || $maxf < 1} { _fail USAGE $call "-maxf is a number of frames, 1 or more, not \"$maxf\"" }
    set rec [_map_window $call $rec [dict get $o -frames]]
    set in {}
    foreach id [dict get $rec lipids] {
        if {$sp eq "*" || [lindex $id 0] eq $sp} { lappend in 1 } else { lappend in 0 }
    }
    set cellm [_mean_cell $rec]
    if {![_any_oblique $rec]} { lset cellm 2 90.0 }
    set nf [llength [dict get $rec frames]]
    set every [expr {max(1, int(ceil($nf / double($maxf))))}]
    set key [_mq_key $q]
    set Vin {}; set Vout {}
    for {set k 0} {$k < $nf} {incr k $every} {
        if {[lindex [dict get $rec $key] $k] eq ""} continue
        set v [_mq_values $rec $q $k $mode]
        lassign [_frame_xy $rec $k $mode $cellm] xs ys
        foreach val $v c [split [lindex [dict get $rec leaf] $k] ""] use $in xx $xs yy $ys {
            if {!$use || $val > 1e29} continue
            if {$leaf eq "b"} {
                if {$c ne "u" && $c ne "l"} continue
            } elseif {$c ne $leaf} continue
            if {[_in_region $reg $xx $yy]} { lappend Vin $val } else { lappend Vout $val }
        }
    }
    set all [concat $Vin $Vout]
    if {![llength $all]} { _fail VALUE $call "no lipid has [lindex [_mq_info $call $rec $q] 0] in these frames" }
    _histograms $all $nb [list in $Vin out $Vout]
}

# Histograms of several sets of values over the range of `all`: dict x (bin
# centres) and, per set, {percent-per-bin mean sd n}. (MembraneView's
# _histograms.)
proc ::vmdkit::membrane::_histograms {all nb sets} {
    set lo [::tcl::mathfunc::min {*}$all]; set hi [::tcl::mathfunc::max {*}$all]
    if {$hi - $lo < 1e-9} { set lo [expr {$lo - 0.5}]; set hi [expr {$hi + 0.5}] }
    set bw [expr {($hi - $lo) / double($nb)}]
    set x {}
    for {set j 0} {$j < $nb} {incr j} { lappend x [expr {$lo + ($j + 0.5) * $bw}] }
    set out [dict create x $x]
    foreach {name vals} $sets {
        set h [lrepeat $nb 0]
        foreach v $vals {
            set j [expr {min($nb - 1, int(($v - $lo) / $bw))}]
            lset h $j [expr {[lindex $h $j] + 1}]
        }
        set n [llength $vals]
        if {$n} { set pc [lmap c $h {expr {100.0 * $c / $n}}] } else { set pc [lrepeat $nb 0.0] }
        set sd ""
        if {$n > 1} { set sd [_msd_sample $vals] }
        dict set out $name [list $pc [_mmean $vals] $sd $n]
    }
    return $out
}

# --- the maps' mapping atoms: MOSAICS's selection cards (since 1.6.0) --------------------------
# MembraneView's map_atoms option and its card command (lib/core.tcl
# read_card and _map_atoms, lib/mapengine.tcl has_map_atoms, _map_shares,
# svalues): the lipids placed on a map by atoms named for each species (or
# MOSAICS's own choice, "mosaics"), each atom stamping its lipid's value
# (its own height, for the heights) and counting as its share of the lipid
# (1 / its lipid's mapping atoms) in the densities. The analysis keeps each
# frame's positions of those atoms (map_points, as the heads: in the plane
# wrapped into the box, along the normal from the centre); a map takes
# them as its stamps (map -stamps). Found missing by MembraneView's port,
# phase 3.

namespace eval ::vmdkit::membrane {
    variable perframe
    lappend perframe map_points
    # MOSAICS's recommended mapping atoms, the first a lipid has all of: the
    # carbons of the glycerol esters, or their coarse-grained beads (the
    # amide and acyl carbons of a sphingolipid). (MembraneView's presets.)
    variable map_presets {{C21 C31} {GL1 GL2} {BE1 BE2} {AM1 AM2} {C2S C1F}}
}

# A MOSAICS selection card read as data, line by line (never evaluated):
# {species {atom …} …}. The mapping atoms are in the columns headed #map…
# (#map, #map_1, #mapping_atom); without such a column, they are the atoms
# listed in the file a row names (an enrichment card's .crd, next to the
# card), or the row's last column. (MembraneView's membraneview card.)
proc ::vmdkit::membrane::card {file} {
    set call "vmdkit membrane card"
    if {![file isfile $file]} { _fail VALUE $call "there is no selection card \"$file\"" }
    if {[file size $file] > 1000000} { _fail VALUE $call "\"$file\" is too large for a selection card (more than 1 MB)" }
    set txt [::vmdkit::files::read_text $file]
    set cols {}
    set out [dict create]
    foreach line [split $txt \n] {
        set tok [regexp -all -inline {\S+} $line]
        if {![llength $tok]} continue
        if {[string index [lindex $tok 0] 0] eq "#"} {
            # the header: the columns of the mapping atoms
            if {![llength $cols]} {
                set i 0
                foreach h $tok { if {[string match "#map*" $h]} { lappend cols $i }; incr i }
            }
            continue
        }
        set sp [lindex $tok 0]
        set atoms {}
        if {[llength $cols]} {
            foreach c $cols { if {$c > 0 && $c < [llength $tok]} { lappend atoms [lindex $tok $c] } }
        } elseif {[string match *.crd [lindex $tok end]]} {
            # the atoms of the file named, which sits next to the card
            set f2 [file join [file dirname $file] [file tail [lindex $tok end]]]
            if {![file isfile $f2] || [file size $f2] > 1000000} {
                _fail VALUE $call "the card \"$file\" names \"[lindex $tok end]\", which is not next to it"
            }
            foreach l2 [split [::vmdkit::files::read_text $f2] \n] {
                set tk [regexp -all -inline {\S+} $l2]
                if {[llength $tk] && [string index [lindex $tk 0] 0] ne "#"} { lappend atoms [lindex $tk 0] }
            }
        } elseif {[llength $tok] > 1} {
            lappend atoms [lindex $tok end]
        }
        foreach a $atoms {
            if {![dict exists $out $sp] || $a ni [dict get $out $sp]} { dict lappend out $sp $a }
        }
    }
    if {![dict size $out]} { _fail VALUE $call "no lipid type with mapping atoms in \"$file\"" }
    return $out
}

# -map_atoms checked: head, mosaics, or {species {atom …} …}, one to eight
# atoms a species. (MembraneView's configure -map_atoms.)
proc ::vmdkit::membrane::_check_map_atoms {call v} {
    if {$v in {head mosaics}} { return $v }
    if {[catch {dict size $v} n] || $n == 0} {
        _fail USAGE $call "-map_atoms is head, mosaics, or {species {atom …} …} (a selection card: vmdkit membrane card), not \"$v\""
    }
    dict for {sp names} $v {
        if {![regexp {^[A-Za-z0-9'*_+-]{1,10}$} $sp] || [catch {llength $names} k] || $k < 1 || $k > 8} {
            _fail USAGE $call "-map_atoms: for each species, one to eight atom names (not \"$sp\": \"$names\")"
        }
        foreach a $names {
            if {![regexp {^[A-Za-z0-9'*_+-]{1,8}$} $a]} { _fail USAGE $call "-map_atoms: \"$a\" is not an atom name" }
        }
    }
    return $v
}

# The atoms that place each lipid on a map: {atoms names warnings}, atoms
# a list of atom indices for each lipid, names {species {name …} …} (head
# for a species placed by its heads), warnings for the atoms a species
# lacks. A lipid with none of the atoms named keeps its head.
# (MembraneView's _map_atoms.)
proc ::vmdkit::membrane::_map_atoms {m lip spec} {
    variable map_presets
    set L [dict get $lip lipids]
    set all {}
    foreach l $L { lappend all {*}[dict get $l atoms] }
    set S [::vmdkit::vmd::sel $m [::vmdkit::vmd::index_text [lsort -integer -unique $all]]]
    foreach i [$S get index] nm [$S get name] { set NM($i) $nm }
    set out {}; set names [dict create]; set nohit [dict create]
    foreach l $L {
        set sp [dict get $l species]
        array unset IDX
        foreach i [dict get $l atoms] { lappend IDX($NM($i)) $i }
        set want {}
        if {$spec eq "mosaics"} {
            foreach pr $map_presets {
                set have 1
                foreach n $pr { if {![info exists IDX($n)]} { set have 0; break } }
                if {$have} { set want $pr; break }
            }
        } elseif {[dict exists $spec $sp]} {
            set want [dict get $spec $sp]
        }
        set ids {}; set used {}
        foreach n $want {
            if {[info exists IDX($n)]} { lappend ids {*}$IDX($n); lappend used $n } else { dict set nohit $sp $n 1 }
        }
        if {![llength $ids]} { set ids [list [dict get $l head]]; set used head }
        lappend out $ids
        if {![dict exists $names $sp]} { dict set names $sp $used }
    }
    set warn {}
    dict for {sp miss} $nohit {
        lappend warn "lipids of $sp have no atom [join [dict keys $miss] {, }] (a lipid with none of the atoms named is placed by its head)"
    }
    list $out $names $warn
}

# The mapping atoms of a frame, x y z each: in the plane wrapped into the
# box (an oblique cell's through its fractions), along the normal from the
# centre cz by the minimum image; as _basic places the heads.
proc ::vmdkit::membrane::_map_points {P Q Z MP Lp Lq Ln cz ob} {
    # (since 1.7.0: the compiled twin, when there is one; the same answer)
    if {[::vmdkit::native::_twin map_points r $P $Q $Z $MP $Lp $Lq $Ln $cz $ob]} { return $r }
    set out {}
    if {$ob ne ""} { lassign $ob a bx by }
    foreach p $MP {
        set x [lindex $P $p]; set y [lindex $Q $p]
        if {$ob eq ""} {
            set x [expr {$x - $Lp * floor($x / $Lp)}]
            set y [expr {$y - $Lq * floor($y / $Lq)}]
        } else {
            set sb [expr {$y / $by}]
            set sa [expr {($x - $sb * $bx) / $a}]
            set sa [expr {$sa - floor($sa)}]; set sb [expr {$sb - floor($sb)}]
            set x [expr {$sa * $a + $sb * $bx}]; set y [expr {$sb * $by}]
        }
        set d [expr {[lindex $Z $p] - $cz}]
        if {$Ln > 0} { set d [expr {$d - $Ln * round($d / $Ln)}] }
        lappend out $x $y $d
    }
    return $out
}

# What stamps a map: heads, or atoms (the records' mapping atoms); auto:
# the atoms when the records have them.
proc ::vmdkit::membrane::_map_stamps {call rec v} {
    set have [expr {[dict exists $rec map_owner] && [llength [dict get $rec map_owner]]}]
    switch -- $v {
        auto { if {$have} { return atoms } else { return heads } }
        heads { return heads }
        atoms {
            if {!$have} { _fail VALUE $call "the records have no mapping atoms (analyse -map_atoms: a selection card, or mosaics)" }
            return atoms
        }
    }
    _fail USAGE $call "-stamps is auto, heads or atoms, not \"$v\""
}

# The stamps of the records' frames `use` by the mapping atoms: {points
# leafs vals in}, as _lipid_map gives the heads', each atom its lipid's
# leaflet and value (height: its own), `in` each atom's share of its lipid
# (0 for a lipid left out). (MembraneView's lipid_map with map atoms.)
proc ::vmdkit::membrane::_map_by_atoms {rec q use mode inl c} {
    set mo [dict get $rec map_owner]
    foreach o $mo { incr nown($o) }
    set in [lmap o $mo { if {[lindex $inl $o]} { expr {1.0 / $nown($o)} } else { expr {0} } }]
    set pts [lmap k $use {_mq_raw [lindex [dict get $rec map_points] $k] $c}]
    set leafs [lmap k $use {
        set ls [lindex [dict get $rec leaf] $k]
        join [lmap o $mo {string index $ls $o}] ""
    }]
    set vals {}
    foreach k $use h $pts {
        if {$q eq "height"} {
            set v {}
            foreach {x y z} $h { lappend v $z }
            lappend vals $v
        } else {
            set lv [_mq_values $rec $q $k $mode]
            if {![llength $lv]} { lappend vals {}; continue }
            lappend vals [lmap o $mo {lindex $lv $o}]
        }
    }
    list $pts $leafs $vals $in
}

package provide vmdkit::membrane 1.9.0
