# virusassembler::shell — a virus shell found in the coordinates of its protein
# (pure Tcl; the level maker's geometry).
#
# Written for this game from the geometry alone (docs/decisions/0002):
#
#   rings       in a ring of five or six chains, some residue of each chain is
#               near its axis: the copies of that residue come together in fives
#               and sixes, far from all the others;
#   neighbours  a ring of n has n neighbours, the nearest; together they make a
#               closed surface of triangles, or it is no shell;
#   outlines    three rings meet at a point of the surface;
#   net         the surface opened along a tree of its edges and laid flat.
#
# Lengths are ångström. Copies, rings and capsomers are numbered from 0.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::linalg
package require virusassembler::vec 0.1

namespace eval ::virusassembler::shell {
    variable EVERY 5           ;# one residue in so many is tried for the rings
    variable REACH 70.0        ;# Å: copies farther apart are never of one ring
    variable CLEAR 1.5         ;# the least ratio between out of the ring and in it
    variable ALIKE 1.0         ;# Å rms: chains nearer than this are one shape
}

proc ::virusassembler::shell::Fail {text} { return -code error -errorcode {VIRUSASSEMBLER VALUE} $text }

# --- reading ------------------------------------------------------------------------------------

# An entry's first model: {chains {name {resid {x y z} …} …} mats {12 numbers …}},
# the α carbons and the matrices that build the shell, from a PDB or mmCIF file,
# gzipped or not. An mmCIF entry must hold every chain itself.
proc ::virusassembler::shell::read_entry {file {progress ""}} {
    set ch [open $file rb]
    try {
        set head [read $ch 2]
        seek $ch 0
        if {$head eq "\x1f\x8b"} { zlib push gunzip $ch }
        fconfigure $ch -encoding iso8859-1 -translation auto
        set first [gets $ch]
        if {[string match "data_*" $first]} { return [ReadCif $ch $progress] }
        return [ReadPdb $ch $first]
    } finally { close $ch }
}

proc ::virusassembler::shell::ReadPdb {ch line} {
    set chains [dict create]; set rows [dict create]; set other 0
    while 1 {
        switch -- [string range $line 0 5] {
            "ATOM  " - HETATM {
                if {[string range $line 12 15] eq " CA " && [string index $line 16] in {{ } A}} {
                    set name [string index $line 21]
                    scan [string range $line 22 25] %d res
                    if {![dict exists $chains $name $res]} {
                        dict set chains $name $res [list [expr {double([string trim [string range $line 30 37]])}] \
                            [expr {double([string trim [string range $line 38 45]])}] [expr {double([string trim [string range $line 46 53]])}]]
                    }
                }
            }
            "REMARK" {
                # (the first assembly's only)
                if {[regexp {^REMARK 350 BIOMOLECULE: *(\d+)} $line -> k] && $k > 1} { set other 1 }
                if {!$other && [regexp {^REMARK 350   BIOMT([123]) +(\d+) +(.*)$} $line -> row k rest]} { dict set rows $k $row [lmap x $rest {expr {double($x)}}] }
            }
            ENDMDL { break }
        }
        if {[gets $ch line] < 0} { break }
    }
    set mats {}
    dict for {k r} $rows { lappend mats [concat [dict get $r 1] [dict get $r 2] [dict get $r 3]] }
    if {![llength $mats]} { set mats [list $::virusassembler::vec::SAME] }
    if {![dict size $chains]} { Fail "no α carbons in it" }
    dict create chains $chains mats $mats
}

proc ::virusassembler::shell::ReadCif {ch progress} {
    set chains [dict create]; set columns {}; set n 0
    while {[gets $ch line] >= 0} {
        if {[string match "_atom_site.*" $line]} {
            lappend columns [string range [string trim $line] 11 end]
            continue
        }
        if {![string match "ATOM*" $line] && ![string match "HETATM*" $line]} {
            if {[llength $columns] && [dict size $chains]} { break }
            continue
        }
        if {![llength $columns]} { continue }
        if {$n == 0} {
            foreach {k name} {atom label_atom_id alt label_alt_id chain label_asym_id res label_seq_id x Cartn_x y Cartn_y z Cartn_z model pdbx_PDB_model_num} {
                set at($k) [lsearch -exact $columns $name]
            }
        }
        if {([incr n] & 65535) == 0} { vmdkit tick $progress $n [expr {$n + 65536}] }
        set t [regexp -all -inline {\S+} $line]
        if {[lindex $t $at(atom)] ne "CA" || [lindex $t $at(alt)] ni {. A}} { continue }
        if {$at(model) >= 0 && [lindex $t $at(model)] ne "1"} { continue }
        set res [lindex $t $at(res)]
        if {![string is integer -strict $res]} { continue }
        dict set chains [lindex $t $at(chain)] $res [list [expr {double([lindex $t $at(x)])}] [expr {double([lindex $t $at(y)])}] [expr {double([lindex $t $at(z)])}]]
    }
    if {![dict size $chains]} { Fail "no α carbons in it" }
    dict create chains $chains mats [list $::virusassembler::vec::SAME]
}

# Every copy of the shell's chains: {xyz {copy → points} who {copy → {chain matrix}}
# resids}. The shell's chains are those at least half as long as the longest; the
# points, the α carbons of the residues all of them have.
proc ::virusassembler::shell::copies {entry} {
    set chains [dict get $entry chains]
    set most 0
    dict for {name c} $chains { set most [expr {max($most, [dict size $c])}] }
    set names {}; set common ""
    dict for {name c} $chains {
        if {2 * [dict size $c] < $most} { continue }
        lappend names $name
        if {$common eq ""} { set common [dict keys $c]; continue }
        set common [lmap r $common { if {![dict exists $c $r]} { continue }; set r }]
    }
    if {[llength $common] < 20} { Fail "its chains have only [llength $common] residues in common: they are not copies of one protein" }
    set common [lsort -integer $common]
    set xyz {}; set who {}
    set m 0
    foreach mat [dict get $entry mats] {
        foreach name $names {
            set c [dict get $chains $name]
            lappend xyz [lmap r $common { ::virusassembler::vec::moved $mat [dict get $c $r] }]
            lappend who [list $name $m]
        }
        incr m
    }
    dict create xyz $xyz who $who resids $common
}

# --- rings --------------------------------------------------------------------------------------

# The rings of copies: lists of five or six copies each, in the order of their first.
proc ::virusassembler::shell::rings {copies {progress ""}} {
    variable EVERY
    variable CLEAR
    set xyz [dict get $copies xyz]
    set n [llength [dict get $copies resids]]
    set best {0 {}}
    for {set r 0} {$r < $n} {incr r $EVERY} {
        vmdkit tick $progress $r $n
        set got [Gather [lmap p $xyz {lindex $p $r}]]
        if {[lindex $got 0] > [lindex $best 0]} { set best $got }
    }
    vmdkit tick $progress $n $n
    if {[lindex $best 0] < $CLEAR} { Fail "no rings of five and six chains found" }
    return [lindex $best 1]
}

# Points gathered into fives and sixes by their distances alone: {ratio groups},
# the ratio between the nearest of different groups and the widest joint in one;
# {0 {}} when they do not gather so.
proc ::virusassembler::shell::Gather {points} {
    variable REACH
    set cells [dict create]
    set i 0
    foreach p $points {
        dict lappend cells [lmap x $p {expr {int(floor($x / $REACH))}}] $i
        incr i
    }
    set pairs {}
    dict for {cell mine} $cells {
        lassign $cell a b c
        foreach da {-1 0 1} { foreach db {-1 0 1} { foreach dc {-1 0 1} {
            set key [list [expr {$a + $da}] [expr {$b + $db}] [expr {$c + $dc}]]
            if {![dict exists $cells $key]} { continue }
            foreach j [dict get $cells $key] {
                set q [lindex $points $j]
                foreach i $mine {
                    if {$i >= $j} { break }
                    set d [::virusassembler::vec::dist [lindex $points $i] $q]
                    if {$d < $REACH} { lappend pairs [list $d $i $j] }
                }
            }
        } } }
    }
    set n [llength $points]
    for {set i 0} {$i < $n} {incr i} { set group($i) $i; set in($i) $i }
    # joined nearest first: in fives and sixes all of them at some moment, or not
    set good 0; set last 0.0; set best 0; set out {}
    foreach pair [lsort -real -index 0 $pairs] {
        lassign $pair d i j
        set g $group($i); set h $group($j)
        if {$g == $h} { continue }
        if {$good == $n && $d / max($last, 1e-6) > $best} {
            set best [expr {$d / max($last, 1e-6)}]
            set out [lmap k [lsort -integer [array names in]] { set in($k) }]
        }
        set a [llength $in($g)]; set b [llength $in($h)]
        if {$a + $b > 6} { break }
        foreach k [list $a $b] { if {$k in {5 6}} { incr good -$k } }
        if {$a + $b in {5 6}} { incr good [expr {$a + $b}] }
        foreach k $in($h) { set group($k) $g }
        set in($g) [lsort -integer [concat $in($g) $in($h)]]
        unset in($h)
        set last $d
    }
    if {$good == $n && $REACH / max($last, 1e-6) > $best && $out eq ""} {
        set best [expr {$REACH / max($last, 1e-6)}]
        set out [lmap k [lsort -integer [array names in]] { set in($k) }]
    }
    if {$out eq ""} { return {0 {}} }
    list $best [lsort -integer -index 0 $out]
}

# --- the surface --------------------------------------------------------------------------------

# Who is beside whom: {nb normals} of rings with these centres and sizes. A ring
# of n has the n nearest for neighbours, in order round it, anticlockwise seen
# from outside, starting at the lowest number.
proc ::virusassembler::shell::lattice {centres sizes} {
    set near {}
    set i 0
    foreach c $centres n $sizes {
        set ds {}
        set j 0
        foreach q $centres { if {$j != $i} { lappend ds [list [::virusassembler::vec::dist $c $q] $j] }; incr j }
        lappend near [lmap x [lrange [lsort -real -index 0 $ds] 0 [expr {$n - 1}]] {lindex $x 1}]
        incr i
    }
    set i 0; set edges 0; set corners 0
    foreach mine $near {
        foreach j $mine {
            if {$i ni [lindex $near $j]} { Fail "ring $i has ring $j beside it, but not the other way round: they make no shell" }
            incr edges
            foreach k $mine { if {$i < $j && $j < $k && $k in [lindex $near $j]} { incr corners } }
        }
        incr i
    }
    set euler [expr {[llength $centres] - $edges / 2 + $corners}]
    if {$euler != 2} { Fail "its rings make no closed shell (V − E + F = $euler, not 2)" }
    set middle [::virusassembler::vec::mean $centres]
    set nb {}; set normals {}
    foreach c $centres mine $near {
        # which way is out: from the middle first, then across the neighbours' ring
        set out [::virusassembler::vec::unit [::virusassembler::vec::sub $c $middle]]
        foreach pass {1 2} {
            set mine [Round $c $out $mine $centres]
            set sum {0.0 0.0 0.0}
            foreach a $mine b [concat [lrange $mine 1 end] [lrange $mine 0 0]] {
                set sum [::virusassembler::vec::add $sum [::virusassembler::vec::cross \
                    [::virusassembler::vec::sub [lindex $centres $a] $c] [::virusassembler::vec::sub [lindex $centres $b] $c]]]
            }
            set out [::virusassembler::vec::unit $sum]
        }
        set at [lsearch -integer $mine [lindex [lsort -integer $mine] 0]]
        lappend nb [concat [lrange $mine $at end] [lrange $mine 0 [expr {$at - 1}]]]
        lappend normals $out
    }
    dict create nb $nb normals $normals
}

# Rings in order of their angle round c, anticlockwise about out.
proc ::virusassembler::shell::Round {c out mine centres} {
    set u [::virusassembler::vec::unit [::virusassembler::vec::flat [::virusassembler::vec::sub [lindex $centres [lindex $mine 0]] $c] $out]]
    set v [::virusassembler::vec::cross $out $u]
    set by {}
    foreach j $mine {
        set d [::virusassembler::vec::sub [lindex $centres $j] $c]
        lappend by [list [expr {atan2([::virusassembler::vec::dot $d $v], [::virusassembler::vec::dot $d $u])}] $j]
    }
    lmap x [lsort -real -index 0 $by] {lindex $x 1}
}

# Each capsomer's outline: for each two successive neighbours the point where the
# three meet, on the surface (above the middle of their centres by the sagitta).
proc ::virusassembler::shell::outline {lattice centres} {
    set normals [dict get $lattice normals]
    set corner [dict create]
    set out {}
    set i 0
    foreach nb [dict get $lattice nb] {
        set mine {}
        foreach a $nb b [concat [lrange $nb 1 end] [lrange $nb 0 0]] {
            set key [lsort -integer [list $i $a $b]]
            if {![dict exists $corner $key]} {
                set m [::virusassembler::vec::mean [lmap k $key {lindex $centres $k}]]
                set n [::virusassembler::vec::unit [::virusassembler::vec::mean [lmap k $key {lindex $normals $k}]]]
                set up 0.0
                foreach k $key {
                    set theta [expr {acos(min(1.0, [::virusassembler::vec::dot $n [lindex $normals $k]]))}]
                    set up [expr {$up + [::virusassembler::vec::dist $m [lindex $centres $k]] * tan($theta / 2) / 3}]
                }
                dict set corner $key [::virusassembler::vec::addscaled $m $n $up]
            }
            lappend mine [dict get $corner $key]
        }
        lappend out $mine
        incr i
    }
    return $out
}

# --- the net ------------------------------------------------------------------------------------

# The surface laid flat: each capsomer a regular polygon {x y …} of side 1,
# anticlockwise, its edge k (from corner k to the next) toward its neighbour k.
# Opened breadth first, from the capsomer and at the turn that leave the smallest
# drawing three wide and two high, nothing lying over anything else.
proc ::virusassembler::shell::net {nb} {
    set n [llength $nb]
    set best ""
    for {set t 0} {$t < min($n, 24)} {incr t} {
        set flat [Unfold $nb [expr {$t * $n / min($n, 24)}]]
        if {[Overlaps $flat]} { continue }
        for {set deg 0} {$deg < 180} {incr deg 5} {
            set turned [Turned $flat [expr {$deg * acos(-1) / 180}]]
            set xs [lsort -real [concat {*}[lmap p $turned { set k 0; lmap x $p { if {[incr k] % 2 == 0} { continue }; set x } }]]]
            set ys [lsort -real [concat {*}[lmap p $turned { set k 0; lmap x $p { if {[incr k] % 2} { continue }; set x } }]]]
            set size [expr {max(([lindex $xs end] - [lindex $xs 0]) / 1.5, [lindex $ys end] - [lindex $ys 0])}]
            if {$best eq "" || $size < [lindex $best 0] - 1e-9} { set best [list $size $turned] }
        }
    }
    if {$best eq ""} { Fail "its surface does not open flat without lying over itself" }
    lindex $best 1
}

proc ::virusassembler::shell::Unfold {nb root} {
    set at [dict create $root [::virusassembler::vec::polygon [llength [lindex $nb $root]] 0.0 0.0 1.0 0.0]]
    set todo [list $root]
    while {[llength $todo]} {
        set todo [lassign $todo a]
        set mine [dict get $at $a]
        set k 0
        foreach b [lindex $nb $a] {
            set next [expr {($k + 1) % ([llength $mine] / 2)}]
            if {![dict exists $at $b]} {
                # b's edge toward a runs the other way along a's edge k
                set p [::virusassembler::vec::polygon [llength [lindex $nb $b]] {*}[lrange $mine [expr {2 * $next}] [expr {2 * $next + 1}]] \
                    {*}[lrange $mine [expr {2 * $k}] [expr {2 * $k + 1}]]]
                set j [lsearch -integer [lindex $nb $b] $a]
                set cut [expr {[llength $p] - 2 * $j}]
                dict set at $b [concat [lrange $p $cut end] [lrange $p 0 [expr {$cut - 1}]]]
                lappend todo $b
            }
            incr k
        }
    }
    set out {}
    for {set i 0} {$i < [llength $nb]} {incr i} { lappend out [dict get $at $i] }
    return $out
}

proc ::virusassembler::shell::Turned {flat angle} {
    set c [expr {cos($angle)}]; set s [expr {sin($angle)}]
    lmap p $flat {
        set q {}
        foreach {x y} $p { lappend q [expr {$c * $x - $s * $y}] [expr {$s * $x + $c * $y}] }
        set q
    }
}

# Whether any two polygons lie over each other (touching is not).
proc ::virusassembler::shell::Overlaps {flat} {
    set mid {}
    foreach p $flat {
        set sx 0.0; set sy 0.0
        foreach {x y} $p { set sx [expr {$sx + $x}]; set sy [expr {$sy + $y}] }
        set k [expr {[llength $p] / 2}]
        lappend mid [list [expr {$sx / $k}] [expr {$sy / $k}]]
    }
    set n [llength $flat]
    for {set i 0} {$i < $n} {incr i} {
        lassign [lindex $mid $i] x y
        for {set j [expr {$i + 1}]} {$j < $n} {incr j} {
            lassign [lindex $mid $j] u v
            if {abs($x - $u) > 2.0 || abs($y - $v) > 2.0} { continue }
            if {![Apart [lindex $flat $i] [lindex $flat $j]] && ![Apart [lindex $flat $j] [lindex $flat $i]]} { return 1 }
        }
    }
    return 0
}

# Whether one side of polygon p has all of q on its outer side.
proc ::virusassembler::shell::Apart {p q} {
    set x0 [lindex $p end-1]; set y0 [lindex $p end]
    foreach {x1 y1} $p {
        set apart 1
        foreach {x y} $q {
            if {($x1 - $x0) * ($y - $y0) - ($y1 - $y0) * ($x - $x0) > 1e-6} { set apart 0; break }
        }
        if {$apart} { return 1 }
        set x0 $x1; set y0 $y1
    }
    return 0
}

# --- chains alike -------------------------------------------------------------------------------

# The rigid move that brings points A best onto B, and the rms distance left:
# {12 numbers, Å}. (The largest eigenvector of Horn's matrix is its quaternion.)
proc ::virusassembler::shell::fit {A B} {
    set p [::virusassembler::vec::mean $A]; set q [::virusassembler::vec::mean $B]
    foreach k {xx xy xz yx yy yz zx zy zz} { set s($k) 0.0 }
    foreach a $A b $B {
        foreach {x y z} $a break; foreach {u v w} $b break
        set x [expr {$x - [lindex $p 0]}]; set y [expr {$y - [lindex $p 1]}]; set z [expr {$z - [lindex $p 2]}]
        set s(xx) [expr {$s(xx) + $x * $u}]; set s(xy) [expr {$s(xy) + $x * $v}]; set s(xz) [expr {$s(xz) + $x * $w}]
        set s(yx) [expr {$s(yx) + $y * $u}]; set s(yy) [expr {$s(yy) + $y * $v}]; set s(yz) [expr {$s(yz) + $y * $w}]
        set s(zx) [expr {$s(zx) + $z * $u}]; set s(zy) [expr {$s(zy) + $z * $v}]; set s(zz) [expr {$s(zz) + $z * $w}]
    }
    set e [expr {$s(yz) - $s(zy)}]; set f [expr {$s(zx) - $s(xz)}]; set g [expr {$s(xy) - $s(yx)}]
    set N [list \
        [list [expr {$s(xx) + $s(yy) + $s(zz)}] $e $f $g] \
        [list $e [expr {$s(xx) - $s(yy) - $s(zz)}] [expr {$s(xy) + $s(yx)}] [expr {$s(zx) + $s(xz)}]] \
        [list $f [expr {$s(xy) + $s(yx)}] [expr {-$s(xx) + $s(yy) - $s(zz)}] [expr {$s(yz) + $s(zy)}]] \
        [list $g [expr {$s(zx) + $s(xz)}] [expr {$s(yz) + $s(zy)}] [expr {-$s(xx) - $s(yy) + $s(zz)}]]]
    lassign [lindex [vmdkit linalg eigsym $N] 1 0] a b c d
    set R [list [expr {$a * $a + $b * $b - $c * $c - $d * $d}] [expr {2 * ($b * $c - $a * $d)}] [expr {2 * ($b * $d + $a * $c)}] 0.0 \
        [expr {2 * ($b * $c + $a * $d)}] [expr {$a * $a - $b * $b + $c * $c - $d * $d}] [expr {2 * ($c * $d - $a * $b)}] 0.0 \
        [expr {2 * ($b * $d - $a * $c)}] [expr {2 * ($c * $d + $a * $b)}] [expr {$a * $a - $b * $b - $c * $c + $d * $d}] 0.0]
    set t [::virusassembler::vec::sub $q [::virusassembler::vec::moved $R $p]]
    set m [lreplace [lreplace [lreplace $R 3 3 [lindex $t 0]] 7 7 [lindex $t 1]] 11 11 [lindex $t 2]]
    set sum 0.0
    foreach a $A b $B { set sum [expr {$sum + [::virusassembler::vec::dist [::virusassembler::vec::moved $m $a] $b] ** 2}] }
    list $m [expr {sqrt($sum / [llength $A])}]
}

# The points of a shape where its matrix puts them.
proc ::virusassembler::shell::placed {shape matrix} { lmap p $shape { ::virusassembler::vec::moved $matrix $p } }

# The whole shell of an entry, its middle at the origin: {centres sizes nb normals
# shapes resids chains middle}. shapes: each different chain's α carbons once;
# resids: their residues' numbers; chains: for each copy {capsomer shape matrix
# from}, in the capsomers' order.
proc ::virusassembler::shell::model {entry {progress ""}} {
    set copies [copies $entry]
    set rings [rings $copies [vmdkit part $progress 0.0 0.7]]
    set xyz [dict get $copies xyz]; set who [dict get $copies who]
    set centres [lmap r $rings { ::virusassembler::vec::mean [lmap c $r { ::virusassembler::vec::mean [lindex $xyz $c] }] }]
    set middle [::virusassembler::vec::mean $centres]
    set centres [lmap c $centres { ::virusassembler::vec::sub $c $middle }]
    set sizes [lmap r $rings {llength $r}]
    set lattice [lattice $centres $sizes]
    # (what the nets and the pieces need is settled: the chains now)
    set names [lsort -unique [lmap w $who {lindex $w 0}]]
    lassign [Distinct [dict get $entry chains] $names [vmdkit part $progress 0.7 0.95]] shapes resids of
    set chains {}
    set i 0
    foreach r $rings {
        foreach c $r {
            lassign [lindex $who $c] name m
            lassign [dict get $of $name] shape move
            set mat [::virusassembler::vec::compose [lindex [dict get $entry mats] $m] $move]
            foreach k {3 7 11} v $middle { set mat [lreplace $mat $k $k [expr {[lindex $mat $k] - $v}]] }
            lappend chains [dict create capsomer $i shape $shape matrix $mat from [lindex $who $c]]
        }
        incr i
    }
    vmdkit tick $progress 1 1
    dict create centres $centres sizes $sizes nb [dict get $lattice nb] normals [dict get $lattice normals] \
        shapes $shapes resids $resids chains $chains middle $middle
}

# The different ones among chains: {shapes resids of}, of: name → {shape move}.
proc ::virusassembler::shell::Distinct {chains names progress} {
    variable ALIKE
    set shapes {}; set resids {}; set marks {}; set of [dict create]
    set done 0
    foreach name $names {
        vmdkit tick $progress [incr done] [llength $names]
        set rs [lsort -integer [dict keys [dict get $chains $name]]]
        set pts [lmap r $rs { dict get $chains $name $r }]
        # (a few distances within it first: most chains differ already there)
        set n [llength $pts]
        set mark {}
        foreach {a b} {0.0 0.99 0.1 0.6 0.3 0.8 0.2 0.45 0.5 0.95} {
            lappend mark [::virusassembler::vec::dist [lindex $pts [expr {int($a * $n)}]] [lindex $pts [expr {int($b * $n)}]]]
        }
        set found ""
        set k 0
        foreach shape $shapes other $marks numbers $resids {
            if {$numbers eq $rs && [tcl::mathfunc::max {*}[lmap x $mark y $other {expr {abs($x - $y)}}]] < 3 * $ALIKE} {
                lassign [fit $shape $pts] move rms
                if {$rms < $ALIKE} { set found [list $k $move]; break }
            }
            incr k
        }
        if {$found eq ""} {
            set found [list $k $::virusassembler::vec::SAME]
            lappend shapes $pts; lappend resids $rs; lappend marks $mark
        }
        dict set of $name $found
    }
    list $shapes $resids $of
}

# --- two states of one shell ----------------------------------------------------------------------

# Every way to lay shell A's lattice onto B's, the hand kept: lists of B's
# capsomers in A's order.
proc ::virusassembler::shell::pairs {A B} {
    set out {}
    set root 0
    foreach n $A { if {[llength $n] == 5} { break }; incr root }
    if {$root >= [llength $A]} { set root 0 }
    if {[llength $A] != [llength $B]} { return {} }
    for {set b 0} {$b < [llength $B]} {incr b} {
        if {[llength [lindex $B $b]] != [llength [lindex $A $root]]} { continue }
        for {set s 0} {$s < [llength [lindex $B $b]]} {incr s} {
            set m [Walk $A $B $root $b $s]
            if {$m ne ""} { lappend out $m }
        }
    }
    return $out
}

proc ::virusassembler::shell::Walk {A B a b s} {
    set to [dict create $a $b]; set line [dict create $a [list 0 $s]]
    set todo [list $a]
    while {[llength $todo]} {
        set todo [lassign $todo x]
        set y [dict get $to $x]
        set p [lindex $A $x]; set q [lindex $B $y]
        set k [llength $p]
        if {[llength $q] != $k} { return "" }
        lassign [dict get $line $x] i j
        for {set t 0} {$t < $k} {incr t} {
            set u [lindex $p [expr {($i + $t) % $k}]]; set v [lindex $q [expr {($j + $t) % $k}]]
            if {[dict exists $to $u]} {
                if {[dict get $to $u] != $v} { return "" }
                continue
            }
            dict set to $u $v
            dict set line $u [list [lsearch -integer [lindex $A $u] $x] [lsearch -integer [lindex $B $v] $y]]
            lappend todo $u
        }
    }
    if {[llength [lsort -unique [dict values $to]]] != [llength $A]} { return "" }
    set out {}
    for {set x 0} {$x < [llength $A]} {incr x} { lappend out [dict get $to $x] }
    return $out
}

# The points of a chain on its way from A to B in so many steps, the first A, the
# last B: turned about its middle by its share of the whole turn, and bent by its
# share of what the turn leaves.
proc ::virusassembler::shell::tween {A B steps} {
    lassign [fit $A $B] move
    lassign [::virusassembler::vec::turn_of $move] axis angle
    set p [::virusassembler::vec::mean $A]; set q [::virusassembler::vec::mean $B]
    set R [lreplace [lreplace [lreplace $move 3 3 0.0] 7 7 0.0] 11 11 0.0]
    set inv [::virusassembler::vec::back $R]
    set from [lmap a $A { ::virusassembler::vec::sub $a $p }]
    set rest [lmap a $from b $B { ::virusassembler::vec::sub [::virusassembler::vec::moved $inv [::virusassembler::vec::sub $b $q]] $a }]
    set out {}
    for {set k 0} {$k < $steps} {incr k} {
        set u [expr {$k / double($steps - 1)}]
        set m [::virusassembler::vec::turning $axis [expr {$u * $angle}]]
        set c [::virusassembler::vec::addscaled $p [::virusassembler::vec::sub $q $p] $u]
        foreach i {3 7 11} v $c { set m [lreplace $m $i $i $v] }
        # (vec::moved of vec::addscaled, written out: this is done for every point at every
        # step, while a game is played)
        foreach {m1 m2 m3 m4 m5 m6 m7 m8 m9 m10 m11 m12} $m break
        set now {}
        foreach a $from r $rest {
            foreach {ax ay az} $a break; foreach {rx ry rz} $r break
            set x [expr {$ax + $u * $rx}]; set y [expr {$ay + $u * $ry}]; set z [expr {$az + $u * $rz}]
            lappend now [list [expr {$m1 * $x + $m2 * $y + $m3 * $z + $m4}] [expr {$m5 * $x + $m6 * $y + $m7 * $z + $m8}] [expr {$m9 * $x + $m10 * $y + $m11 * $z + $m12}]]
        }
        lappend out $now
    }
    return $out
}

package provide virusassembler::shell 0.1.0
