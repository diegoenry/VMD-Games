# vmdkit::plan — what a plot of a table should be. A table's columns say
# what it holds: frame (a time series), resid and its chain and resname (one
# value per residue), resid_a and resid_b (per pair of residues), frame_a
# and frame_b (per pair of frames), phi and psi (a Ramachandran plot), bin
# (a histogram), system (one line per system), pc1 and pc2 (projections),
# free_energy (a surface or a profile) … guess makes a plot from them;
# resolve completes the choices a user made (x, y, kind, colour, series)
# with it. axis places the rows along an axis: residues in stretches
# (chains, and runs without a long gap) one after the other, labelled with
# their resids (184A in its own place); text values as categories. A
# window draws what these say; a plugin checks its settings with them.
# From the first VMDFlow (Plan in plotplan.tcl), unchanged in what it
# decides. docs/modules/plan.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::table 1.9

namespace eval ::vmdkit::plan {
    # residues left empty between two stretches on an axis
    variable chain_gap 8
    namespace export {[a-z]*}
    namespace ensemble create
}

proc ::vmdkit::plan::_has {t name} { expr {$name in [dict get $t cols]} }
proc ::vmdkit::plan::_col {t name} {
    set i [lsearch -exact [dict get $t cols] $name]
    if {$i < 0} { throw {VMDKIT PLAN VALUE} "the table has no column \"$name\" (it has: [join [dict get $t cols] {, }])" }
    lindex [dict get $t data] $i
}
proc ::vmdkit::plan::_table {call t} {
    if {![::vmdkit::table::is $t]} { ::vmdkit::fail {PLAN VALUE} $call "the table is not a table" }
}
proc ::vmdkit::plan::_named {call msg opts} {
    set code [dict get $opts -errorcode]
    if {[lrange $code 0 1] eq {VMDKIT PLAN}} { throw $code "$call: $msg" }
    return -options $opts $msg
}

#---------------------------------------------------------------------------
# The public commands that check what they are given
#---------------------------------------------------------------------------

# The plot a table asks for: a dict {x ys kind value series limits why}:
# kind lines, points, bars or map; value the column a map is coloured by;
# series the column whose values are lines of their own (system); limits
# {xmin xmax ymin ymax} ("" for the data's); why, in words.
proc ::vmdkit::plan::guess {t} {
    set call "vmdkit plan guess"
    _table $call $t
    try { _guess $t } on error {msg opts} { _named $call $msg $opts }
}

# The plot drawn from a user's choices: -x, -ys (a list), -kind (auto,
# lines, points, bars, map, density: since 1.2.0, the points of x and the
# first y as their kernel density, vmdkit stats kde2d), -value (the column a
# map is coloured by; of a density, its points' weights, or none),
# -series (a column; none: no series), -limits {xmin xmax ymin ymax};
# what is not chosen comes from the table's own plot (guess). Returns the
# dict guess does; an error says what does not fit.
proc ::vmdkit::plan::resolve {t args} {
    set call "vmdkit plan resolve"
    _table $call $t
    set o [::vmdkit::opts PLAN $call {-x "" -ys {} -kind auto -value "" -series "" -limits {"" "" "" ""}} $args]
    if {[dict get $o -kind] ni [list auto {*}[kinds]]} {
        ::vmdkit::fail {PLAN USAGE} $call "-kind is auto, [::join [lrange [kinds] 0 end-1] {, }] or [lindex [kinds] end], not \"[dict get $o -kind]\""
    }
    if {[catch {llength [dict get $o -limits]} nl] || $nl != 4} {
        ::vmdkit::fail {PLAN USAGE} $call "-limits is {xmin xmax ymin ymax}, each a number or {}"
    }
    set choice [dict create]
    foreach k {x ys kind value series limits} { dict set choice $k [dict get $o -$k] }
    try { _resolve $t $choice } on error {msg opts} { _named $call $msg $opts }
}

# The kinds of plot a plan may have, in order (since 1.2.0; a later
# release may add to them).
proc ::vmdkit::plan::kinds {} { return {lines points bars map density} }

# Where each row goes along an axis for column col: a dict, of type number
# {type pos}, category {type pos labels {pos label …}} or residue {type
# pos stretches {{name lo hi offset} …} marks names chaincol namecol inscol
# several compact labels}. -compact 1 (for maps): only the residues
# present, one after the other.
proc ::vmdkit::plan::axis {t col args} {
    set call "vmdkit plan axis"
    _table $call $t
    set o [::vmdkit::opts PLAN $call {-compact 0} $args]
    if {![string is boolean -strict [dict get $o -compact]]} { ::vmdkit::fail {PLAN USAGE} $call "-compact is 0 or 1" }
    try { _axis $t $col [dict get $o -compact] } on error {msg opts} { _named $call $msg $opts }
}

# Ticks for an axis from lo to hi: "auto" (nice numbers), or the places:
# along stretches of residues nice resids within each; the residues of a
# compact axis and categories each (a plot keeps every k-th when they do
# not fit). -n: about how many.
proc ::vmdkit::plan::ticks {ax lo hi args} {
    set call "vmdkit plan ticks"
    set o [::vmdkit::opts PLAN $call {-n 6} $args]
    if {[catch {::vmdkit::num::whole [dict get $o -n] -min 1} n]} { ::vmdkit::fail {PLAN USAGE} $call "-n is a whole number of 1 or more" }
    foreach v [list $lo $hi] { if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {PLAN USAGE} $call "lo and hi are numbers, not \"$v\"" } }
    _ticks $ax [::vmdkit::num::dec $lo] [::vmdkit::num::dec $hi] $n
}

#---------------------------------------------------------------------------
# The rest (from the first VMDFlow)
#---------------------------------------------------------------------------

proc ::vmdkit::plan::is_residue {col} { regexp {^(resid|residue)(_[a-z])?$} $col }

# name when the columns have it, else the first (a name as it is: never
# through expr, where 01 is 1).
proc ::vmdkit::plan::_prefer {name cols} {
    if {$name in $cols} { return $name }
    lindex $cols 0
}

# The numeric columns holding values (not naming rows); some cells may be
# empty (a glycine's C-beta): they are not drawn.
proc ::vmdkit::plan::values_of {t} {
    lmap c [::vmdkit::table::numeric_columns $t -empty 1] { if {[::vmdkit::table::is_id $c]} continue; set c }
}

# The series column: system when the table has several systems.
proc ::vmdkit::plan::series_of {t} {
    if {[_has $t system] && [llength [lsort -unique [_col $t system]]] > 1} {
        return system
    }
    return ""
}

# For a residue column: the columns naming its chain, residue and insertion
# code ({chain resname insertion} for resid, {chain_a resname_a insertion_a}
# for resid_a …; "" when absent; no insertion code for residue, VMD's index).
proc ::vmdkit::plan::partners {t col} {
    set suf ""
    regexp {^(?:resid|residue)(_[a-z])?$} $col -> suf
    # the chain, or the segment when it tells more residues apart
    set chain ""; set most 0
    foreach c [list chain$suf segname$suf] {
        if {![_has $t $c]} continue
        set k [llength [lsort -unique [_col $t $c]]]
        if {$k > $most} { set chain $c; set most $k }
    }
    set name ""
    if {[_has $t resname$suf]} { set name resname$suf }
    set ins ""
    if {[string match resid* $col] && [_has $t insertion$suf]} { set ins insertion$suf }
    list $chain $name $ins
}

proc ::vmdkit::plan::_guess {t} {
    set cols [dict get $t cols]
    if {![llength $cols]} { throw {VMDKIT PLAN VALUE} "the table has no columns" }
    set num [::vmdkit::table::numeric_columns $t -empty 1]
    set vals [values_of $t]
    set series [series_of $t]
    set out [dict create x "" ys {} kind lines value "" series $series limits {"" "" "" ""} why ""]
    if {![::vmdkit::table::_nrows $t]} { throw {VMDKIT PLAN VALUE} "the table has no rows" }
    # quantities each of its own kind (a surface's entropy, PCA's dimensions):
    # no one axis for them
    if {"quantity" in $cols && "value" in $cols} {
        throw {VMDKIT PLAN VALUE} "quantities of different kinds: no plot of them together"
    }
    # Backbone geometry's issues: lengths, angles, ω and contour values
    if {"issue" in $cols && "value" in $cols && "ideal" in $cols} {
        throw {VMDKIT PLAN VALUE} "issues of different kinds (lengths, angles, ω, contour values): no plot of them together"
    }
    # from one class to another (Secondary structure): a map of the probabilities
    if {"from" in $cols && "to" in $cols && "probability" in $num} {
        return [dict merge $out [dict create x from ys to kind map value probability series "" why "from class to class"]]
    }
    # basins of a free-energy surface: the population of each
    if {"basin" in $num && "population" in $num && "dg" in $num} {
        return [dict merge $out [dict create x basin ys population kind bars series "" why "the population of each basin"]]
    }
    # the sites of a density map: how much each holds
    if {"site" in $num && "integral" in $num && "peak" in $num} {
        return [dict merge $out [dict create x site ys integral kind bars why "how much each site of the map holds"]]
    }
    # entropies per residue (Entropy, of angles): along the residues
    set ents [lmap c $num { if {![string match *_entropy $c]} continue; set c }]
    if {[llength $ents] && ("residue" in $num || "resid" in $num)} {
        set x [expr {"resid" in $num ? "resid" : "residue"}]
        return [dict merge $out [dict create x $x ys [lrange $ents 0 5] kind lines why "entropy per residue"]]
    }
    if {[llength $ents] && [lindex $cols 0] ni $num} {
        return [dict merge $out [dict create x [lindex $cols 0] ys [lrange $ents 0 5] kind bars why "entropy per [lindex $cols 0]"]]
    }
    # the shape of the atoms (Radius of gyration): its anisotropy over the frames
    if {"frame" in $num && "anisotropy" in $num && "r1" in $num} {
        return [dict merge $out [dict create x frame ys anisotropy kind lines why "the relative shape anisotropy over the frames"]]
    }
    # free energies: a surface over two columns, or a profile along one
    if {"free_energy" in $num} {
        set axes [lmap c $num { if {$c in {count probability free_energy basin}} continue; set c }]
        if {[llength $axes] >= 2} {
            return [dict merge $out [dict create x [lindex $axes 0] ys [lindex $axes 1] kind map value free_energy series "" \
                why "a free-energy surface"]]
        }
        if {[llength $axes] == 1} {
            return [dict merge $out [dict create x [lindex $axes 0] ys free_energy kind lines why "a free-energy profile"]]
        }
    }
    # a radial distribution: g(r) along r (without a box, the coordination)
    if {"r" in $num && "coordination" in $num} {
        if {"g" in $num} { set y g } else { set y coordination }
        return [dict merge $out [dict create x r ys $y kind lines why "the radial distribution"]]
    }
    # steered MD: free energy along the pull (Jarzynski), the force along each
    # pull, the largest force of each pull
    if {"dg" in $num && "dg_cumulant" in $num && "work_mean" in $num} {
        set x [lindex $cols 0]
        return [dict merge $out [dict create x $x ys {work_mean dg dg_cumulant} kind lines series "" why "the free energy along the pull"]]
    }
    if {"pulled" in $num && "force" in $num && "work" in $num} {
        return [dict merge $out [dict create x pulled ys force kind lines why "the force along the pull"]]
    }
    # rupture forces against loading rates: each pull and its fit; the fitted force
    if {"log10_rate" in $num && "rupture" in $num && "fit" in $num} {
        return [dict merge $out [dict create x log10_rate ys {rupture fit} kind points why "the rupture forces and their fit"]]
    }
    if {"log10_rate" in $num && "force" in $num} {
        return [dict merge $out [dict create x log10_rate ys force kind lines why "the fitted rupture force"]]
    }
    if {"rupture" in $num && "loading_rate" in $num} {
        set x [expr {[_has $t pull] ? "pull" : "loading_rate"}]
        return [dict merge $out [dict create x $x ys rupture kind bars series "" why "the largest force of each pull"]]
    }
    # projections on components: the first two against each other (a point per row)
    foreach {a b} {pc1 pc2 tic1 tic2 sf1 sf2} {
        if {$a in $num && $b in $num} {
            set sr $series
            if {$sr eq "" && [_has $t cluster]} { set sr cluster }
            if {$sr eq "" && [_has $t basin]} { set sr basin }
            return [dict merge $out [dict create x $a ys $b kind points series $sr why "the first two components"]]
        }
    }
    # components: their share (or eigenvalue, singular value) as bars (not
    # the component number against itself: TICA's drew that until 2026-11-04)
    set cv [lmap c $vals { if {$c eq "component"} continue; set c }]
    if {"component" in $num && [llength $cv]} {
        set y [_prefer variance $cv]
        return [dict merge $out [dict create x component ys $y kind bars why "per component"]]
    }
    # frames against frames: a map (pairwise RMSD)
    if {"frame_a" in $num && "frame_b" in $num && [llength $vals]} {
        return [dict merge $out [dict create x frame_a ys frame_b kind map value [lindex $vals 0] series "" \
            why "per pair of frames"]]
    }
    # residues against residues: a map (contacts, hydrogen bonds)
    foreach {a b} {resid_d resid_a resid_a resid_b} {
        if {$a in $num && $b in $num && [llength $vals]} {
            set v [_prefer fraction $vals]
            return [dict merge $out [dict create x $a ys $b kind map value $v series "" why "per pair of residues"]]
        }
    }
    # backbone angles: a Ramachandran plot
    if {"phi" in $num && "psi" in $num} {
        return [dict merge $out [dict create x phi ys psi kind points limits {-180 180 -180 180} why "phi against psi"]]
    }
    set rescol ""
    foreach c {resid residue} { if {$c in $num} { set rescol $c; break } }
    # residues at each frame: a map (secondary structure); of several
    # systems, the first (the map says so)
    if {"frame" in $num && $rescol ne "" && [llength $vals]} {
        return [dict merge $out [dict create x frame ys $rescol kind map value [lindex $vals 0] \
            why "per residue and frame"]]
    }
    # over the frames: lines
    if {"frame" in $num} {
        if {![llength $vals] && "cluster" in $num} {
            return [dict merge $out [dict create x frame ys cluster kind points why "cluster of each frame"]]
        }
        set ys [lrange $vals 0 5]
        # (contacts and residue pairs are counts; the density per residue apart)
        if {"density" in $ys && "contacts" in $ys} { set ys [lsearch -all -inline -not -exact $ys density] }
        if {![llength $ys]} { set ys [lrange [lsearch -all -inline -not -exact $num frame] 0 0] }
        return [dict merge $out [dict create x frame ys $ys kind lines why "over the frames"]]
    }
    # one value per residue (or atom): bars, lines when many
    foreach c [list $rescol index] {
        if {$c eq "" || $c ni $num || ![llength $vals]} continue
        set ys [lrange $vals 0 5]
        if {$series eq ""} { set groups 1 } else { set groups [llength [lsort -unique [_col $t $series]]] }
        set kind [expr {[llength $ys] == 1 && [::vmdkit::table::_nrows $t] <= 400 && $groups == 1 ? "bars" : "lines"}]
        return [dict merge $out [dict create x $c ys $ys kind $kind why [expr {$c eq "index" ? "per atom" : "per residue"}]]]
    }
    # a histogram
    if {"bin" in $num} {
        if {"count" in $num} { set y count } else { set y [lindex $vals 0] }
        return [dict merge $out [dict create x bin ys $y kind bars why "counts per bin"]]
    }
    # clusters
    if {"cluster" in $num && [llength $vals]} {
        set y [_prefer fraction $vals]
        return [dict merge $out [dict create x cluster ys $y kind bars why "per cluster"]]
    }
    # fitted parameters, each in its own unit: no one axis for them
    if {"parameter" in $cols && "value" in $cols && "unit" in $cols} {
        throw {VMDKIT PLAN VALUE} "fitted parameters, each in its own unit: no plot of them together"
    }
    # names in the first column: bars, one per name (Statistics)
    set first [lindex $cols 0]
    if {$first ni $num && $first ne "system" && [llength $vals]} {
        set y [_prefer mean $vals]
        return [dict merge $out [dict create x $first ys $y kind bars why "per $first"]]
    }
    if {$first eq "system" && [llength $cols] > 1 && [lindex $cols 1] ni $num && [llength $vals]} {
        set y [_prefer mean $vals]
        return [dict merge $out [dict create x [lindex $cols 1] ys $y kind bars why "per [lindex $cols 1]"]]
    }
    # a row per system of numbers each of its own kind (Summary row): bars of
    # the first, per system
    if {$first eq "system" && [llength $vals]} {
        set sys [_col $t system]
        if {[llength [lsort -unique $sys]] == [llength $sys]} {
            return [dict merge $out [dict create x system ys [lindex $vals 0] kind bars series "" why "a row per system: choose the value in Y"]]
        }
    }
    # anything else: the first numeric column against the next
    if {![llength $num]} { throw {VMDKIT PLAN VALUE} "the table has no numeric column to plot" }
    # (a list of names: Atom coordinates' atoms, a table of residues alone)
    if {![llength $vals]} { throw {VMDKIT PLAN VALUE} "the table names rows but holds no values to plot" }
    set x [lindex $num 0]
    set others [lsearch -all -inline -not -exact $num $x]
    # (a count of rows, n, last: a value is what the table is about)
    set vs [lmap c $others { if {$c in {n count}} continue; set c }]
    if {[llength $vs]} { set others $vs }
    set ys [lrange $others 0 0]
    if {![llength $ys]} { throw {VMDKIT PLAN VALUE} "the table has no other numeric column to plot against $x" }
    dict merge $out [dict create x $x ys $ys kind lines why ""]
}

# How rows are drawn when x is chosen: bars along residues, bins or names
# (when few), points of phi, lines otherwise.
proc ::vmdkit::plan::kind_for {t x ys} {
    set num [::vmdkit::table::numeric_columns $t]
    if {$x ni $num} { return bars }
    if {$x eq "bin"} { return bars }
    if {$x eq "phi" || $x eq "psi"} { return points }
    if {[is_residue $x] || $x eq "index"} {
        return [expr {[llength $ys] == 1 && [::vmdkit::table::_nrows $t] <= 400 ? "bars" : "lines"}]
    }
    return lines
}

# The plot drawn from a user's choices (empty: chosen from the table):
#   choice: x ys kind (auto lines points bars map density) value series (none: no
#   series) limits {xmin xmax ymin ymax}
# Returns {x ys kind value series limits why}; an error says what does not fit.
proc ::vmdkit::plan::_resolve {t choice} {
    set c [dict merge {x "" ys {} kind auto value "" series "" limits {"" "" "" ""}} $choice]
    # the table's own plot, when it has one: an x and y chosen do without it
    if {[catch {_guess $t} g]} {
        if {[dict get $c x] eq "" || ![llength [dict get $c ys]]} { throw {VMDKIT PLAN VALUE} $g }
        set g [dict create x "" ys {} kind lines value "" series [series_of $t] limits {"" "" "" ""} why ""]
    }
    set cols [dict get $t cols]
    set num [::vmdkit::table::numeric_columns $t -empty 1]
    foreach k {x value series} {
        set v [dict get $c $k]
        if {$v ne "" && !($k eq "series" && $v eq "none") && ![_has $t $v]} {
            throw {VMDKIT PLAN VALUE} "the table has no column \"$v\" (it has: [join $cols {, }])"
        }
    }
    foreach y [dict get $c ys] {
        if {![_has $t $y]} { throw {VMDKIT PLAN VALUE} "the table has no column \"$y\" (it has: [join $cols {, }])" }
        if {$y ni $num} { throw {VMDKIT PLAN VALUE} "column \"$y\" is not numeric" }
    }
    set x [dict get $c x]
    set ys [dict get $c ys]
    set kind [dict get $c kind]
    set same [expr {$x eq "" || $x eq [dict get $g x]}]
    if {$x eq ""} { set x [dict get $g x] }
    if {![llength $ys]} {
        if {$same && ($kind eq "auto" || ($kind eq "map") == ([dict get $g kind] eq "map"))} {
            set ys [dict get $g ys]
        } else {
            set ys [lrange [lmap v [values_of $t] { if {$v eq $x || $v eq [dict get $c value]} continue; set v }] 0 5]
            if {![llength $ys]} { set ys [lrange [lsearch -all -inline -not -exact $num $x] 0 0] }
        }
    }
    if {![llength $ys]} { throw {VMDKIT PLAN VALUE} "the table has no numeric column to plot against $x" }
    if {$kind eq "auto"} {
        if {$same && $ys eq [dict get $g ys]} { set kind [dict get $g kind] } else { set kind [kind_for $t $x $ys] }
    }
    set value [dict get $c value]
    if {$kind eq "map"} {
        set ys [lrange $ys 0 0]
        if {$value eq "" && $same && [dict get $g kind] eq "map" && [dict get $g ys] eq $ys} { set value [dict get $g value] }
        if {$value eq ""} {
            set rest [lmap v [values_of $t] { if {$v eq $x || $v in $ys} continue; set v }]
            set value [lindex $rest 0]
        }
        if {$value eq ""} { throw {VMDKIT PLAN VALUE} "a map needs a column to colour its cells by (-value)" }
        if {$value ni $num} { throw {VMDKIT PLAN VALUE} "column \"$value\" is not numeric" }
    }
    # a density of two columns' points (since 1.2.0): value, if any, their weights
    if {$kind eq "density"} {
        set ys [lrange $ys 0 0]
        if {$x ni $num} { throw {VMDKIT PLAN VALUE} "a density is of two columns of numbers: \"$x\" is not one" }
        if {$x eq [lindex $ys 0]} { throw {VMDKIT PLAN VALUE} "a density is of two columns, not of \"$x\" against itself" }
        if {$value ne "" && $value ni $num} { throw {VMDKIT PLAN VALUE} "column \"$value\" is not numeric" }
    }
    set series [dict get $c series]
    if {$series eq ""} {
        # the table's own series (the systems; the clusters of projections), else its systems
        if {$same && [dict get $g series] ne ""} { set series [dict get $g series] } else { set series [series_of $t] }
    } elseif {$series eq "none"} { set series "" }
    # no limits given (four empty values, however written): the table's own
    set limits [dict get $c limits]
    if {[string trim [::join $limits ""]] eq "" && $same && [dict get $g kind] eq $kind} { set limits [dict get $g limits] }
    set why ""
    if {$same} { set why [dict get $g why] }
    dict create x $x ys $ys kind $kind value $value series $series limits $limits why $why
}

#---------------------------------------------------------------------------
# Axes
#---------------------------------------------------------------------------

# Where each row goes along an axis for column col:
#   {type number pos {...}}
#   {type category pos {...} labels {pos label ...}}
#   {type residue pos {...} stretches {{name lo hi offset} ...} marks {...} names {...} ...}
# Residues go in stretches: each chain, and within a chain each run of
# resids without a long gap (more than max_gap missing), one after the other
# with a small gap between them, labelled with their resids. compact (for
# maps): only the residues present, one after the other. A residue with an
# insertion code (184A) takes a place of its own, in the chain's order (by
# VMD's residue index when the table has it, else as the rows come), and
# moves those after it on by one: a stretch holding such residues has its
# marks ({place resid code} of each residue; "" for the other stretches).
proc ::vmdkit::plan::_axis {t col compact} {
    variable chain_gap
    set vals [_col $t $col]
    # (systems are names, also 001 … 010: a category each, named as written)
    if {![::vmdkit::table::numeric $t $col] || $col eq "system"} {
        set where [dict create]
        set pos {}
        foreach v $vals {
            if {![dict exists $where $v]} { dict set where $v [dict size $where] }
            lappend pos [dict get $where $v]
        }
        set labels {}
        # (a number among the names, as the tables show it: 0.448, not
        # 0.44826605461809316; a value never through expr's ?:)
        dict for {v p} $where {
            if {$col ne "system" && [::vmdkit::num::isnum $v]} { set lab [::vmdkit::num::fmt [::vmdkit::num::dec $v]] } else { set lab $v }
            lappend labels $p $lab
        }
        return [dict create type category pos $pos labels $labels]
    }
    if {![is_residue $col]} { return [dict create type number pos $vals] }
    lassign [partners $t $col] chaincol namecol inscol
    if {$chaincol eq ""} { set chains [lrepeat [llength $vals] ""] } else { set chains [_col $t $chaincol] }
    if {$namecol eq ""} { set names [lrepeat [llength $vals] ""] } else { set names [_col $t $namecol] }
    # (resids as numbers: 10 and 10.0 are one residue)
    set vals [lmap v $vals { if {[::vmdkit::num::isnum $v]} { ::vmdkit::num::fmt [::vmdkit::num::dec $v] } else { set v } }]
    # insertion codes: chain,resid -> its codes in order ("" for none), for
    # the resids that have one
    set codes [lrepeat [llength $vals] ""]
    set variants [dict create]
    if {$inscol ne ""} {
        set codes [lmap x [_col $t $inscol] { string trim $x }]
        set coded [dict create]
        foreach v $vals ch $chains x $codes { if {$x ne ""} { dict set coded $ch,$v 1 } }
        if {[dict size $coded]} {
            set rix ""
            if {$col eq "resid" && [_has $t residue] && [::vmdkit::table::numeric $t residue]} { set rix [_col $t residue] }
            set first [dict create]
            set i 0
            foreach v $vals ch $chains x $codes {
                if {[dict exists $coded $ch,$v]} {
                    if {$rix eq ""} { set at $i } else { set at [lindex $rix $i] }
                    if {![dict exists $first $ch,$v,$x] || $at < [dict get $first $ch,$v,$x]} { dict set first $ch,$v,$x $at }
                    if {![dict exists $variants $ch,$v]} {
                        dict set variants $ch,$v [list $x]
                    } elseif {$x ni [dict get $variants $ch,$v]} {
                        dict set variants $ch,$v [linsert [dict get $variants $ch,$v] end $x]
                    }
                }
                incr i
            }
            dict for {k cs} $variants {
                if {[llength $cs] < 2} continue
                set byat [lmap x $cs { list [dict get $first $k,$x] $x }]
                dict set variants $k [lmap p [lsort -real -index 0 $byat] { lindex $p 1 }]
            }
        }
    }
    # each chain's resids, chains in the order they first appear
    set res [dict create]
    foreach v $vals ch $chains { dict set res $ch $v 1 }
    set several [expr {[dict size $res] > 1}]
    set stretches {}; set marks {}
    set place [dict create]       ;# chain,resid,code -> position
    set labels [dict create]      ;# position -> resid and code (compact)
    set end ""
    dict for {ch rs} $res {
        set rs [lsort -real [dict keys $rs]]
        if {$several} { set name $ch } else { set name "" }
        if {$compact} {
            if {$end eq ""} { set lo 0 } else { set lo [expr {$end + 2}] }
            set p $lo
            foreach r $rs {
                if {[dict exists $variants $ch,$r]} { set cs [dict get $variants $ch,$r] } else { set cs {{}} }
                foreach x $cs { dict set place $ch,$r,$x $p; dict set labels $p "[::vmdkit::num::fmt $r]$x"; incr p }
            }
            lappend stretches [list $name $lo [expr {$p - 1}] ""]
            lappend marks ""
            set end [expr {$p - 1}]
            continue
        }
        set gap [expr {[max_gap] + 1}]
        set run {}
        foreach r [concat $rs [list ""]] {
            if {$r ne "" && (![llength $run] || $r - [lindex $run end] <= $gap)} { lappend run $r; continue }
            # a stretch of the run: from its first resid on, by one; a
            # residue with an insertion code moves those after it by one
            set first [lindex $run 0]
            if {$end eq ""} { set o 0 } else { set o [expr {$end + $chain_gap - $first}] }
            set s 0; set mk {}; set coded 0
            foreach q $run {
                if {[dict exists $variants $ch,$q]} { set cs [dict get $variants $ch,$q]; set coded 1 } else { set cs {{}} }
                set k 0
                foreach x $cs {
                    set p [expr {$q + $o + $s + $k}]
                    dict set place $ch,$q,$x $p
                    lappend mk [list $p $q $x]
                    incr k
                }
                incr s [expr {$k - 1}]
            }
            set hi [expr {[lindex $run end] + $o + $s}]
            lappend stretches [list $name [expr {$first + $o}] $hi $o]
            if {$coded} { lappend marks $mk } else { lappend marks "" }
            set end $hi
            set run [list $r]
        }
    }
    set pos [lmap v $vals ch $chains x $codes { dict get $place $ch,$v,$x }]
    dict create type residue pos $pos stretches $stretches marks $marks names $names chaincol $chaincol namecol $namecol \
        inscol $inscol several $several compact $compact labels $labels
}

# The longest run of missing resids drawn as it is along an axis; a longer
# one starts a new stretch.
proc ::vmdkit::plan::max_gap {} { return 20 }

# The label of a position on an axis: the resid (not its offset) and its
# insertion code, a category's name, or the number.
proc ::vmdkit::plan::label_of {ax p} {
    switch -- [dict get $ax type] {
        category {
            set r [expr {round($p)}]
            if {abs($p - $r) < 1e-6 && [dict exists [dict get $ax labels] $r]} { return [dict get $ax labels $r] }
            return ""
        }
        residue {
            if {[dict get $ax compact]} {
                set r [expr {round($p)}]
                if {abs($p - $r) < 1e-6 && [dict exists [dict get $ax labels] $r]} { return [dict get $ax labels $r] }
                return ""
            }
            # the stretch holding p (they follow one another: a binary search)
            set sts [dict get $ax stretches]
            set a 0; set b [expr {[llength $sts] - 1}]
            while {$a <= $b} {
                set mid [expr {($a + $b) / 2}]
                lassign [lindex $sts $mid] name lo hi o
                if {$p < $lo - 0.5} { set b [expr {$mid - 1}] } elseif {$p > $hi + 0.5} { set a [expr {$mid + 1}] } else {
                    set mk ""
                    if {[dict exists $ax marks]} { set mk [lindex [dict get $ax marks] $mid] }
                    if {![llength $mk]} { return [::vmdkit::num::fmt [expr {$p - $o}]] }
                    return [_mark_label $mk $p]
                }
            }
            return ""
        }
    }
    ::vmdkit::num::fmt $p
}

# Along a stretch with marks ({place resid code}, in order): the label at
# place p (a residue's resid and code; between residues, the resid missing
# there), and the place of resid r (its residue without a code first).
proc ::vmdkit::plan::_mark_label {mk p} {
    set a 0; set b [expr {[llength $mk] - 1}]; set at 0
    while {$a <= $b} {
        set mid [expr {($a + $b) / 2}]
        if {[lindex $mk $mid 0] <= $p + 1e-6} { set at $mid; set a [expr {$mid + 1}] } else { set b [expr {$mid - 1}] }
    }
    lassign [lindex $mk $at] q r x
    if {abs($p - $q) < 1e-6} { return "[::vmdkit::num::fmt $r]$x" }
    ::vmdkit::num::fmt [expr {$r + ($p - $q)}]
}
proc ::vmdkit::plan::_mark_place {mk r} {
    set best ""; set before ""
    foreach m $mk {
        lassign $m q rr x
        if {$rr == $r} {
            if {![llength $best] || $x eq ""} { set best [list $q] }
        } elseif {$rr < $r} {
            set before $m
        }
    }
    if {[llength $best]} { return [lindex $best 0] }
    if {![llength $before]} { return [expr {[lindex $mk 0 0] - ([lindex $mk 0 1] - $r)}] }
    lassign $before q rr
    expr {$q + ($r - $rr)}
}

# Ticks for an axis from lo to hi: nice numbers ("auto"); along stretches of
# residues, nice resids within each; the residues of a compact axis and
# categories each (the plot keeps every k-th when they do not fit).
proc ::vmdkit::plan::_ticks {ax lo hi n} {
    switch -- [dict get $ax type] {
        category { return [dict keys [dict get $ax labels]] }
        residue {
            if {[dict get $ax compact]} { return [dict keys [dict get $ax labels]] }
            set sts [dict get $ax stretches]
            set mks [lrepeat [llength $sts] ""]
            if {[dict exists $ax marks]} { set mks [dict get $ax marks] }
            if {[llength $sts] == 1 && [lindex $sts 0 3] == 0 && ![llength [lindex $mks 0]]} { return auto }
            set out {}
            set span [expr {max(1.0, double($hi - $lo))}]
            foreach st $sts mk $mks {
                lassign $st name slo shi o
                set k [expr {max(2, int(round($n * ($shi - $slo + 1) / $span)))}]
                set these {}
                if {[llength $mk]} {
                    # (residues with insertion codes: resids at their places)
                    foreach r [_whole_ticks [lindex $mk 0 1] [lindex $mk end 1] $k] {
                        set q [_mark_place $mk $r]
                        if {$q >= $slo && $q <= $shi} { lappend these $q }
                    }
                } else {
                    foreach r [_whole_ticks [expr {$slo - $o}] [expr {$shi - $o}] $k] {
                        if {$r + $o >= $slo && $r + $o <= $shi} { lappend these [expr {$r + $o}] }
                    }
                }
                # at least two per stretch: its ends
                if {[llength $these] < 2} { set these [lsort -unique -real [list $slo $shi]] }
                lappend out {*}$these
            }
            return $out
        }
    }
    if {$lo == -180 && $hi == 180} { return {-180 -90 0 90 180} }
    return auto
}

# About n round whole numbers from lo to hi (resids).
proc ::vmdkit::plan::_whole_ticks {lo hi n} {
    set span [expr {double($hi - $lo)}]
    if {$span <= 0} { return [list $lo] }
    set raw [expr {$span / max(1, $n)}]
    set mag [expr {pow(10, floor(log10($raw)))}]
    set f [expr {$raw / $mag}]
    if {$f < 1.5} { set s 1 } elseif {$f < 3} { set s 2 } elseif {$f < 7} { set s 5 } else { set s 10 }
    set step [expr {max(1, int(round($s * $mag)))}]
    set out {}
    for {set r [expr {int(ceil($lo / double($step))) * $step}]} {$r <= $hi} {incr r $step} { lappend out $r }
    return $out
}

# The row i described along an axis ("ALA 345 PROT", "GLY 184A A", or the value).
proc ::vmdkit::plan::row_label {t ax col i} {
    set v [lindex [_col $t $col] $i]
    if {[dict get $ax type] ne "residue"} {
        # (systems are names, also 001 … 010: as written, as the axis labels them;
        # the first VMDFlow failed on 008 here)
        if {$col eq "system"} { return "$col $v" }
        return "$col [::vmdkit::num::fmt $v]"
    }
    if {[dict exists $ax inscol] && [dict get $ax inscol] ne ""} {
        append v [string trim [lindex [_col $t [dict get $ax inscol]] $i]]
    }
    set name [lindex [dict get $ax names] $i]
    if {$name eq ""} { set out "$col $v" } else { set out "$name $v" }
    if {[dict get $ax chaincol] ne ""} {
        set ch [lindex [_col $t [dict get $ax chaincol]] $i]
        if {$ch ne ""} { append out " $ch" }
    }
    return $out
}

# Where lines break along the rows (indices into idx, the rows of one
# series in order): along residues, at a gap or a new chain.
proc ::vmdkit::plan::runs {ax idx} {
    set pos [dict get $ax pos]
    # in the order of the axis (a sorted table's rows are not; lsort keeps ties in order)
    set idx [lmap x [lsort -real -index 0 [lmap i $idx { list [lindex $pos $i] $i }]] { lindex $x 1 }]
    if {[dict get $ax type] ne "residue"} { return [list $idx] }
    set out {}; set cur {}
    set last ""
    foreach i $idx {
        set p [lindex $pos $i]
        if {$last ne "" && ($p - $last > 1.5 || $p < $last)} { lappend out $cur; set cur {} }
        lappend cur $i
        set last $p
    }
    if {[llength $cur]} { lappend out $cur }
    return $out
}

# The rows of each series, in order: {label {i ...} ...}; one "" series
# when there is none.
proc ::vmdkit::plan::groups {t series} {
    set n [::vmdkit::table::_nrows $t]
    if {$series eq ""} {
        set all {}
        for {set i 0} {$i < $n} {incr i} { lappend all $i }
        return [list "" $all]
    }
    set out [dict create]
    set i 0
    foreach v [_col $t $series] { dict lappend out $v $i; incr i }
    return $out
}

package provide vmdkit::plan 1.9.0
