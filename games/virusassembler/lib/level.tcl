# virusassembler::level — level files (pure Tcl; docs/levels.md describes them).
#
# A level is gzipped JSON: the shell's capsomers, who is beside whom, the net, the
# protein, and the words about it. Coordinates are whole tenths of an Å. A file is
# data: it is checked to the last number before anything is made of it, and never
# evaluated.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::json
package require vmdkit::files
package require virusassembler::vec 0.1

namespace eval ::virusassembler::level {
    variable FORMAT "virus-assembler level"
    variable VERSION 1
    variable LARGEST 40000000  ;# bytes, unpacked
    variable MOST 2000         ;# capsomers
    variable WHOLE {^(-?(0|[1-9]\d{0,5})( -?(0|[1-9]\d{0,5}))*)?$}
    variable FOLDER [file join [file dirname [file dirname [file normalize [info script]]]] levels]
}

proc ::virusassembler::level::Fail {text} { return -code error -errorcode {VIRUSASSEMBLER VALUE} $text }

# The levels that come with the game, in order.
proc ::virusassembler::level::shipped {} {
    variable FOLDER
    lsort [glob -nocomplain -directory $FOLDER *.level]
}

# --- writing --------------------------------------------------------------------------------------

proc ::virusassembler::level::Whole {numbers by} { lmap x $numbers {expr {round($x * $by)}} }
proc ::virusassembler::level::Tenths {points} { vmdkit json str [Whole [concat {*}$points] 10] }

proc ::virusassembler::level::Chains {chains} {
    vmdkit json strs [lmap c $chains {
        set m {}
        set k 0
        foreach x [dict get $c matrix] {
            if {[incr k] % 4} { set x [format %.6f $x] } else { set x [format %.3f $x] }
            # (no −0)
            if {$x == 0} { set x [string trimleft $x -] }
            lappend m $x
        }
        join [concat [dict get $c capsomer] [dict get $c shape] $m]
    }]
}

# A level written: from {name T entry paper about pace par depth centres sizes nb
# normals outlines net open shapes chains ?then?}, shapes lists of points, chains
# {capsomer shape matrix}; then {name entry paper from to chains}, the α carbons
# both states have, and where the second has each chain.
proc ::virusassembler::level::write_level {level file} {
    variable FORMAT
    variable VERSION
    set caps {}
    foreach c [dict get $level centres] n [dict get $level sizes] u [dict get $level normals] nb [dict get $level nb] o [dict get $level outlines] {
        lappend caps [vmdkit json obj [list ring $n centre [Tenths [list $c]] normal [vmdkit json str [Whole $u 10000]] \
            neighbours [vmdkit json str $nb] outline [Tenths $o]]]
    }
    set said [list format [vmdkit json str $FORMAT] version $VERSION]
    foreach k {name T entry paper about} { lappend said $k [vmdkit json str [dict get $level $k]] }
    foreach k {pace par} { lappend said $k [dict get $level $k] }
    lappend said depth [Whole [list [dict get $level depth]] 10] open [vmdkit json str [dict get $level open]] \
        capsomers [vmdkit json arr $caps] net [vmdkit json strs [lmap p [dict get $level net] {Whole $p 1000}]] \
        shapes [vmdkit json arr [lmap s [dict get $level shapes] {Tenths $s}]] chains [Chains [dict get $level chains]]
    if {[dict exists $level then]} {
        set t [dict get $level then]
        set more {}
        foreach k {name entry paper} { lappend more $k [vmdkit json str [dict get $t $k]] }
        foreach k {from to} { lappend more $k [vmdkit json arr [lmap s [dict get $t $k] {Tenths $s}]] }
        lappend more chains [Chains [dict get $t chains]]
        lappend said then [vmdkit json obj $more]
    }
    vmdkit files write_bytes $file [zlib gzip [encoding convertto utf-8 "[vmdkit json obj $said]\n"] -level 9] -by "Virus Assembler" -note 0 -replace 1
}

# --- reading --------------------------------------------------------------------------------------

# A level's file as the game uses it: what write_level was given, with n, ring,
# centre, normal, outline, net, body (the capsomers built already), chains a list
# for each capsomer of {shape matrix}, spacing, sha and file.
proc ::virusassembler::level::load_level {file} {
    set text [Unpacked $file]
    if {[catch {vmdkit json parse $text} said]} { Fail "[file tail $file]: not a level: $said" }
    if {[catch {Checked $said} level opts]} {
        if {[lindex [dict get $opts -errorcode] 0] eq "VIRUSASSEMBLER"} { Fail "[file tail $file]: $level" }
        Fail "[file tail $file]: not a level of this game: $level"
    }
    dict set level file [file normalize $file]
    dict set level sha [string range [vmdkit files sha256_text $text] 0 15]
    return $level
}

proc ::virusassembler::level::Unpacked {file} {
    variable LARGEST
    if {[catch {open $file rb} ch]} { Fail "[file tail $file]: it cannot be read" }
    try {
        if {[read $ch 2] ne "\x1f\x8b"} { Fail "[file tail $file]: not a level (they are gzipped)" }
        seek $ch 0
        if {[catch {
            zlib push gunzip $ch
            set bytes [read $ch [expr {$LARGEST + 1}]]
        } why]} { Fail "[file tail $file]: damaged: $why" }
    } finally { catch {close $ch} }
    if {[string length $bytes] > $LARGEST} { Fail "[file tail $file]: too large for a level" }
    if {[catch {encoding convertfrom utf-8 $bytes} text]} { Fail "[file tail $file]: its text is not UTF-8" }
    return $text
}

# A field's text; a list of whole numbers, a multiple of so many, divided by by.
proc ::virusassembler::level::Text {d key {most 200}} {
    if {![dict exists $d $key]} { Fail "it has no $key" }
    set t [dict get $d $key]
    if {$t eq "" || [string length $t] > $most || ($most <= 200 && [regexp {[[:cntrl:]]} $t])} { Fail "its $key is not a $key" }
    return $t
}
proc ::virusassembler::level::Numbers {text what {of 1} {by 1}} {
    variable WHOLE
    if {![regexp $WHOLE $text]} { Fail "a number of its $what is not one" }
    if {[llength $text] % $of} { Fail "its $what end in the middle" }
    if {$by == 1} { return [lrange $text 0 end] }
    lmap x $text {expr {$x / double($by)}}
}
proc ::virusassembler::level::Points {text what {by 10}} {
    set out {}
    foreach {x y z} [Numbers $text $what 3 $by] { lappend out [list $x $y $z] }
    return $out
}

proc ::virusassembler::level::Placed {texts capsomers shapes what} {
    set out [lrepeat $capsomers {}]
    foreach t $texts {
        set c [lindex $t 0]; set s [lindex $t 1]; set m [lrange $t 2 end]
        if {![string is integer -strict $c] || $c < 0 || $c >= $capsomers} { Fail "a chain of its $what is in no capsomer" }
        if {![string is integer -strict $s] || $s < 0 || $s >= $shapes} { Fail "a chain of its $what has a shape that is not there" }
        if {[llength $m] != 12} { Fail "a chain of its $what has no place" }
        foreach x $m { if {![regexp {^-?\d{1,6}\.\d{1,8}$} $x]} { Fail "a number of its $what is not one" } }
        foreach {a b d - e f g - h i j -} $m break
        foreach {u v w x y z one} [list $a $b $d $a $b $d 1 $e $f $g $e $f $g 1 $h $i $j $h $i $j 1 $a $b $d $e $f $g 0 $a $b $d $h $i $j 0 $e $f $g $h $i $j 0] {
            # (old entries' matrices are right to a thousandth)
            if {abs($u * $x + $v * $y + $w * $z - $one) > 5e-3} { Fail "a chain of its $what is not just turned and moved" }
        }
        if {[::virusassembler::vec::dot [::virusassembler::vec::cross [list $a $b $d] [list $e $f $g]] [list $h $i $j]] < 0} { Fail "a chain of its $what is turned inside out" }
        lset out $c [concat [lindex $out $c] [list [list $s $m]]]
    }
    return $out
}

# What a parsed file says, checked.
proc ::virusassembler::level::Checked {said} {
    variable FORMAT
    variable VERSION
    variable MOST
    if {[catch {dict get $said format} format] || $format ne $FORMAT} { Fail "not a level of this game" }
    if {[dict get $said version] ne $VERSION} { Fail "a level of version [string range [dict get $said version] 0 20]; this game reads version $VERSION" }
    set level [dict create name [Text $said name 80] T "" entry [Text $said entry 20] paper [Text $said paper] about [Text $said about 4000]]
    if {[dict get $said T] ne ""} { dict set level T [Text $said T 10] }
    foreach {k least most} {pace 0.001 100 par 1 100000} {
        set v [dict get $said $k]
        if {![regexp {^\d{1,6}(\.\d{1,6})?$} $v] || $v < $least || $v > $most} { Fail "its $k is [string range $v 0 20]" }
        dict set level $k $v
    }
    if {![string is integer -strict [dict get $level par]]} { Fail "its par is not a number of pieces" }
    set depth [Numbers [dict get $said depth] depth]
    if {[llength $depth] != 1 || $depth < 10 || $depth > 100000} { Fail "its depth is not one" }
    dict set level depth [expr {$depth / 10.0}]

    # the capsomers
    set caps [dict get $said capsomers]
    set n [llength $caps]
    if {$n < 4 || $n > $MOST} { Fail "it has $n capsomers" }
    foreach k {ring centre normal nb outline} { set $k {} }
    foreach c $caps {
        set r [dict get $c ring]
        if {$r ni {5 6}} { Fail "a ring of [string range $r 0 20] chains" }
        lappend ring $r
        lappend centre {*}[Points [dict get $c centre] centres]
        lappend normal {*}[Points [dict get $c normal] normals 10000]
        lappend nb [Numbers [dict get $c neighbours] neighbours]
        lappend outline [Points [dict get $c outline] outlines]
    }
    if {[llength $centre] != $n || [llength $normal] != $n} { Fail "its capsomers are not all in one place" }
    foreach u $normal { if {abs([::virusassembler::vec::len $u] - 1) > 0.01} { Fail "one of its normals is no direction" } }
    foreach r $ring mine $nb {
        # (the pieces go by the neighbours alone)
        if {[llength $mine] != $r} { Fail "a ring of $r with [llength $mine] neighbours: such a shell cannot be a level yet" }
    }
    Closed $nb $outline $n
    dict set level n $n
    foreach k {ring centre normal nb outline} { dict set level $k [set $k] }

    # the net
    set net [lmap p [dict get $said net] {Numbers $p net 2 1000}]
    if {[llength $net] != $n} { Fail "its net has [llength $net] faces for $n capsomers" }
    foreach p $net mine $nb { if {[llength $p] != 2 * [llength $mine]} { Fail "a face of its net has the wrong number of sides" } }
    dict set level net $net

    # what is to be built
    set open [Numbers [dict get $said open] "sites to build"]
    if {![llength $open]} { Fail "there is nothing to build in it" }
    foreach c $open { if {$c < 0 || $c >= $n} { Fail "a site to build that is not there" } }
    if {[llength [lsort -unique -integer $open]] != [llength $open]} { Fail "a site to build is there twice" }
    dict set level open [lsort -integer $open]
    set body {}
    for {set c 0} {$c < $n} {incr c} { if {$c ni $open} { lappend body $c } }
    dict set level body $body

    # the protein
    set shapes [lmap s [dict get $said shapes] {Points $s shapes}]
    if {![llength $shapes] || 0 in [lmap s $shapes {expr {[llength $s] > 0}}]} { Fail "it has no protein" }
    dict set level shapes $shapes
    set chains [Placed [dict get $said chains] $n [llength $shapes] chains]
    if {{} in $chains} { Fail "a capsomer has no chains" }
    dict set level chains $chains
    if {[dict exists $said then]} {
        set t [dict get $said then]
        set then [dict create name [Text $t name 80] entry [Text $t entry 20] paper [Text $t paper]]
        foreach k {from to} { dict set then $k [lmap s [dict get $t $k] {Points $s "second state"}] }
        if {[llength [dict get $then from]] != [llength $shapes]} { Fail "its second state does not go with its first" }
        dict set then chains [Placed [dict get $t chains] $n [llength [dict get $then to]] "second state"]
        if {[lmap c $chains {llength $c}] ne [lmap c [dict get $then chains] {llength $c}]} { Fail "its second state has other chains" }
        foreach mine $chains other [dict get $then chains] {
            foreach a $mine b $other {
                if {[llength [lindex [dict get $then from] [lindex $a 0]]] != [llength [lindex [dict get $then to] [lindex $b 0]]]} { Fail "its second state has other residues" }
            }
        }
        dict set level then $then
    }

    # how far apart neighbours are
    set sum 0.0; set k 0
    foreach c $centre mine $nb { foreach j $mine { set sum [expr {$sum + [::virusassembler::vec::dist $c [lindex $centre $j]]}]; incr k } }
    dict set level spacing [expr {$sum / $k}]
    return $level
}

# The neighbours make a closed surface of triangles.
proc ::virusassembler::level::Closed {nb outline n} {
    set i 0; set edges 0
    foreach mine $nb o $outline {
        set k [llength $mine]
        if {$k < 3 || [llength [lsort -unique $mine]] != $k} { Fail "a capsomer's neighbours are not neighbours" }
        if {[llength $o] != $k} { Fail "an outline has the wrong number of corners" }
        foreach a $mine b [concat [lrange $mine 1 end] [lrange $mine 0 0]] {
            if {$a < 0 || $a >= $n || $a == $i} { Fail "a neighbour that is not there" }
            if {$i ni [lindex $nb $a]} { Fail "a neighbour that has not this one for a neighbour" }
            if {$b ni [lindex $nb $a]} { Fail "its neighbours are not in order round it" }
            incr edges
        }
        incr i
    }
    # (each edge has two triangles, each triangle three edges)
    if {$n - $edges / 2 + $edges / 3 != 2} { Fail "its neighbours make no closed shell" }
}

# --- its protein ----------------------------------------------------------------------------------

# A capsomer's α carbons, Å.
# (vec::moved written out, and no lassign, which VMD makes slow: the cone has 271 656
# of them, and all are made when it is opened.)
proc ::virusassembler::level::points {level capsomer} {
    set shapes [dict get $level shapes]
    set out {}
    foreach chain [lindex [dict get $level chains] $capsomer] {
        foreach {a b c s d e f t g h i u} [lindex $chain 1] break
        foreach p [lindex $shapes [lindex $chain 0]] {
            foreach {x y z} $p break
            lappend out [list [expr {$a * $x + $b * $y + $c * $z + $s}] [expr {$d * $x + $e * $y + $f * $z + $t}] [expr {$g * $x + $h * $y + $i * $z + $u}]]
        }
    }
    return $out
}

# The two states of a level that has them: for each chain, capsomer after
# capsomer, {its points first, its points then}.
proc ::virusassembler::level::states {level} {
    set then [dict get $level then]
    set out {}
    foreach mine [dict get $level chains] other [dict get $then chains] {
        foreach a $mine b $other {
            lappend out [list [lmap p [lindex [dict get $then from] [lindex $a 0]] {::virusassembler::vec::moved [lindex $a 1] $p}] \
                [lmap p [lindex [dict get $then to] [lindex $b 0]] {::virusassembler::vec::moved [lindex $b 1] $p}]]
        }
    }
    return $out
}

package provide virusassembler::level 0.1.0
