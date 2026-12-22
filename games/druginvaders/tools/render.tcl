# Renders the pictures of the proteins and drugs, for make_art.py, inside VMD without a
# window, from the repository's folder (VMD does not say where a script is):
#   OUT=<a new folder> vmd -dispdev text -startup /dev/null -e games/druginvaders/tools/render.tcl
# Each is rendered twice, on black and on white: what differs between the two is what is
# see-through. The entries are in tools/pdb/.
# ONLY="abl er" renders those alone.

proc fail {msg} { puts "FAILED $msg"; quit }
proc entry_file {pdb} {
    set file [file join games druginvaders tools pdb $pdb.pdb]
    if {[file exists $file]} { return $file }
    fail "no $pdb.pdb: start VMD in the repository's folder"
}
set ALT "(altloc '' or altloc A)"
axes location Off
display projection Orthographic
display depthcue off
display shadows on
display ambientocclusion on
display aoambient 0.75
display aodirect 0.55
display resize 768 768
color scale method BWR

# The atoms chosen: centred, longest side across, flattest side to the eye. How far they reach.
proc face {mol text} {
    set sel [atomselect $mol $text]
    set all [atomselect $mol all]
    if {![$sel num]} { fail "nothing is \"$text\"" }
    lassign [measure inertia $sel] com axes
    set spread {}
    foreach axis $axes {
        set sum 0.0
        foreach p [$sel get {x y z}] { set d [vecdot [vecsub $p $com] $axis]; set sum [expr {$sum + $d*$d}] }
        lappend spread [list $sum $axis]
    }
    set spread [lsort -real -decreasing -index 0 $spread]
    set u [vecnorm [lindex $spread 0 1]]
    set v [vecnorm [lindex $spread 1 1]]
    set turn [list [concat $u 0] [concat $v 0] [concat [veccross $u $v] 0] {0 0 0 1}]
    $all move [transmult $turn [transoffset [vecinvert $com]]]
    lassign [measure minmax $sel] lo hi
    $all moveby [vecscale -0.5 [vecadd $lo $hi]]
    set reach 0.0
    foreach q [concat {*}[$sel get {x y}]] { set reach [expr {max($reach, abs($q))}] }
    $sel delete
    $all delete
    return $reach
}

proc shoot {name reach pad} {
    foreach mol [molinfo list] { molinfo $mol set center_matrix [list [transidentity]]; molinfo $mol set rotate_matrix [list [transidentity]] }
    scale to [expr {1.42 / ($reach + $pad)}]
    foreach {bg colour} {b black w white} {
        color Display Background $colour
        display update
        render TachyonInternal [file join $::env(OUT) ${name}_$bg.tga]
    }
    puts "PICTURE $name"
}

proc rep {mol style colour text material} {
    mol representation {*}$style
    mol color {*}$colour
    mol selection $text
    mol material $material
    mol addrep $mol
}
proc bare {mol} { while {[molinfo $mol get numreps] > 0} { mol delrep 0 $mol } }

# A mutant laid on the first form, whose residues are numbered by off less; how far it reaches.
proc lie_on {mol text first} {
    lassign $first pdb prot off
    set ref [mol new [entry_file $pdb] waitfor all]
    face $ref "($prot) and $::ALT"
    set a {}
    set b {}
    foreach m [list $mol $ref] t [list $text "($prot) and $::ALT"] d [list $off 0] {
        set sel [atomselect $m "$t and name CA"]
        foreach r [$sel get resid] i [$sel get index] { dict set at($m) [expr {$r - $d}] $i }
        $sel delete
    }
    foreach r [dict keys $at($mol)] { if {[dict exists $at($ref) $r]} { lappend a [dict get $at($mol) $r]; lappend b [dict get $at($ref) $r] } }
    # (in the order of the atoms, which is that of the residues in both)
    set sa [atomselect $mol "index [lsort -integer $a]"]
    set sb [atomselect $ref "index [lsort -integer $b]"]
    set all [atomselect $mol all]
    $all move [measure fit $sa $sb]
    puts "FIT $pdb [llength $a] residues, [format %.2f [measure rmsd $sa $sb]] A"
    set sel [atomselect $mol $text]
    set reach 0.0
    foreach q [concat {*}[$sel get {x y}]] { set reach [expr {max($reach, abs($q))}] }
    foreach x [list $sa $sb $all $sel] { $x delete }
    mol delete $ref
    return $reach
}

# name, entry, protein, drug, colour (rgb), and for a mutant its residue and its first form
set LIST {
    {abl 1IEP "protein and chain A" "resname STI and chain A" {1.0 0.56 0.16}}
    {hivpr 1HSG "protein" "resname MK1" {0.25 0.88 0.36}}
    {er 3ERT "protein" "resname OHT" {1.0 0.62 0.70}}
    {a2a 3RFM "protein" "resname CFF" {0.26 0.80 0.85}}
    {na 2QWK "protein" "resname G39" {0.98 0.86 0.24}}
    {dhfr 1RG7 "protein" "resname MTX" {0.95 0.30 0.28}}
    {pde5 1UDT "protein" "resname VIA" {0.90 0.92 0.98}}
    {ache 1EVE "protein" "resname E20" {0.80 0.42 0.98}}
    {egfr 1M17 "protein and resid 672 to 964" "resname AQ4" {0.40 0.62 1.0}}
    {na1 3TI6 "protein and chain A" "" {0.98 0.86 0.24}}
    {ablm 3IK3 "protein and chain A" "resname 0LI and chain A" {0.98 0.30 0.16} 315 {1IEP "protein and chain A" 0}}
    {nam 3CKZ "protein and chain A" "resname ZMR and chain A" {1.0 0.55 0.10} 274 {3TI6 "protein and chain A" 0}}
    {egfrm 6JX0 "protein and chain A" "resname YY3 and chain A and resid 1101" {0.62 0.38 1.0} 790 {1M17 "protein and resid 672 to 964" 24}}
}
material add PLastic copy AOChalky
material change specular PLastic 0.35
material change shininess PLastic 0.55
material change outline PLastic 1.2
material change outlinewidth PLastic 0.5
set only {}
if {[info exists ::env(ONLY)]} { set only $::env(ONLY) }
foreach one $LIST {
    lassign $one name pdb prot drug rgb mutant first
    if {[llength $only] && $name ni $only} continue
    set mol [mol new [entry_file $pdb] waitfor all]
    color change rgb 20 {*}$rgb
    set text "($prot) and $ALT"
    if {$first ne ""} { set reach [lie_on $mol $text $first] } else { set reach [face $mol $text] }
    bare $mol
    rep $mol {NewCartoon 0.42 24 4.2 0} {ColorID 20} $text PLastic
    if {$mutant ne ""} { color change rgb 21 1.0 0.15 0.35; rep $mol {VDW 1.3 24} {ColorID 21} "$text and resid $mutant and not backbone" PLastic }
    shoot p_$name $reach 2.0
    if {$drug ne ""} {
        set text "($drug) and $ALT"
        set reach [face $mol $text]
        bare $mol
        # (not white: the background is)
        color Element C silver
        color change rgb 6 0.93 0.95 1.0
        rep $mol {Licorice 0.5 24 24} Element "$text and noh" PLastic
        shoot d_$name $reach 1.0
    }
    mol delete $mol
}
puts "PICTURES DONE"
quit
