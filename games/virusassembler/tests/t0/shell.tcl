# T0 · a shell from its coordinates (lib/shell.tcl): rings, neighbours, the closed
# surface, the net, the chains that are alike, two states of one shell.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests lattices.tcl]
package require virusassembler::shell
testkit begin shell
set S ::virusassembler::shell
set V ::virusassembler::vec
set data [file join $::plugintest::root tests data]
proc edges {nb} { expr {[tcl::mathop::+ {*}[lmap n $nb {llength $n}]] / 2} }

# --- by hand
lassign [vatest::t1] c1 n1
set L [${S}::lattice $c1 $n1]
testkit same "shell_t1_by_hand: 12 corners, 5 neighbours each, 30 edges" [list [llength [dict get $L nb]] [lsort -unique [lmap n [dict get $L nb] {llength $n}]] [edges [dict get $L nb]]] {12 5 30}
lassign [vatest::t3] c3 n3
set L3 [${S}::lattice $c3 $n3]
set kinds [dict create 55 0 56 0 66 0]
set i 0
foreach n [dict get $L3 nb] { foreach j $n { if {$j > $i} { dict incr kinds [lindex $n3 $i][lindex $n3 $j] } }; incr i }
testkit same "shell_t3_by_hand: 60 edges between five and six, 30 between six and six" $kinds {55 0 56 60 66 30}

# round each capsomer anticlockwise, once
proc rounds {centres L} {
    set worst 0.0; set back 0
    set i 0
    foreach nb [dict get $L nb] n [dict get $L normals] {
        set c [lindex $centres $i]
        set sum 0.0
        foreach a $nb b [concat [lrange $nb 1 end] [list [lindex $nb 0]]] {
            set u [::virusassembler::vec::flat [::virusassembler::vec::sub [lindex $centres $a] $c] $n]
            set v [::virusassembler::vec::flat [::virusassembler::vec::sub [lindex $centres $b] $c] $n]
            set t [expr {atan2([::virusassembler::vec::dot [::virusassembler::vec::cross $u $v] $n], [::virusassembler::vec::dot $u $v])}]
            if {$t <= 0} { incr back }
            set sum [expr {$sum + $t}]
        }
        set worst [expr {max($worst, abs($sum - 2 * acos(-1)))}]
        if {[lindex $nb 0] != [lindex [lsort -integer $nb] 0]} { incr back }
        if {[::virusassembler::vec::dot $n $c] <= 0} { incr back }
        incr i
    }
    list $back [expr {$worst < 1e-6}]
}
testkit same "shell_order: T = 1: anticlockwise from outside, from the lowest number, once round" [rounds $c1 $L] {0 1}
testkit same "shell_order: T = 3" [rounds $c3 $L3] {0 1}

# refused
testkit err "shell_refused: a ring missing" { ${S}::lattice [lrange $c3 1 end] [lrange $n3 1 end] } "*" {VIRUSASSEMBLER VALUE*}
set torus {}
for {set a 0} {$a < 12} {incr a} { for {set b 0} {$b < 6} {incr b} {
    set u [expr {($a + 0.5 * ($b % 2)) * acos(-1) / 6}]; set v [expr {$b * acos(-1) / 3}]
    lappend torus [list [expr {(60 + 16 * cos($v)) * cos($u)}] [expr {(60 + 16 * cos($v)) * sin($u)}] [expr {16 * sin($v)}]]
} }
testkit err "shell_refused: a ring of hexagons is no shell" { ${S}::lattice $torus [lrepeat 72 6] } "*" {VIRUSASSEMBLER VALUE*}

# the outlines: each corner is the same point for the three capsomers that meet there
set corners [dict create]
set i 0
foreach o [${S}::outline $L3 $c3] {
    set nb [lindex [dict get $L3 nb] $i]
    foreach p $o a $nb b [concat [lrange $nb 1 end] [list [lindex $nb 0]]] { dict lappend corners [lsort -integer [list $i $a $b]] $p }
    incr i
}
set far 0.0
dict for {t ps} $corners { foreach p [lrange $ps 1 end] { set far [expr {max($far, [${V}::dist $p [lindex $ps 0]])}] } }
testkit same "shell_outline: 60 corners, three capsomers at each" [list [dict size $corners] [lsort -unique [lmap p [dict values $corners] {llength $p}]] [expr {$far < 1e-9}]] {60 3 1}
set off 0.0
dict for {t ps} $corners { set off [expr {max($off, abs([${V}::len [lindex $ps 0]] - 100))}] }
testkit near "shell_outline: on the sphere" $off 0 1.0

# the net
proc overlap {A B} {
    foreach {P Q} [list $A $B $B $A] {
        set k [expr {[llength $P] / 2}]
        for {set i 0} {$i < $k} {incr i} {
            lassign [lrange $P [expr {2 * $i}] [expr {2 * $i + 1}]] x0 y0
            set j [expr {($i + 1) % $k}]
            lassign [lrange $P [expr {2 * $j}] [expr {2 * $j + 1}]] x1 y1
            set out 1
            foreach {x y} $Q { if {($x1 - $x0) * ($y - $y0) - ($y1 - $y0) * ($x - $x0) > 1e-6} { set out 0; break } }
            if {$out} { return 0 }
        }
    }
    return 1
}
proc area {P} { set s 0.0; foreach {x0 y0} $P {x1 y1} [concat [lrange $P 2 end] [lrange $P 0 1]] { set s [expr {$s + ($x0 * $y1 - $x1 * $y0) / 2}] }; return $s }
foreach {name L_} [list "T = 1" $L "T = 3" $L3] {
    set net [${S}::net [dict get $L_ nb]]
    set n [llength $net]; set over 0; set joined 0
    for {set i 0} {$i < $n} {incr i} {
        for {set j [expr {$i + 1}]} {$j < $n} {incr j} { if {[overlap [lindex $net $i] [lindex $net $j]]} { incr over } }
        # its edge k lies on the neighbour k's, for those the net keeps joined
        set nb [lindex [dict get $L_ nb] $i]; set A [lindex $net $i]; set k 0
        foreach j $nb {
            set B [lindex $net $j]; set m [lsearch -integer [lindex [dict get $L_ nb] $j] $i]
            set na [expr {[llength $A] / 2}]; set nn [expr {[llength $B] / 2}]
            set e [list [lindex $A [expr {2 * $k}]] [lindex $A [expr {2 * $k + 1}]] [lindex $A [expr {2 * (($k + 1) % $na)}]] [lindex $A [expr {2 * (($k + 1) % $na) + 1}]]]
            set f [list [lindex $B [expr {2 * (($m + 1) % $nn)}]] [lindex $B [expr {2 * (($m + 1) % $nn) + 1}]] [lindex $B [expr {2 * $m}]] [lindex $B [expr {2 * $m + 1}]]]
            if {[tcl::mathfunc::max {*}[lmap x $e y $f {expr {abs($x - $y)}}]] < 1e-6} { incr joined }
            incr k
        }
    }
    testkit same "shell_net: $name: nothing overlaps" $over 0
    testkit check "shell_net: $name: held together ([expr {$joined / 2}] edges joined, [expr {$n - 1}] at least)" {$joined / 2 >= $n - 1}
    set five 1.7204774; set six 2.5980762
    set want [tcl::mathop::+ {*}[lmap x [dict get $L_ nb] { if {[llength $x] == 5} { set five } else { set six } }]]
    testkit near "shell_net: $name: its area, anticlockwise" [tcl::mathop::+ {*}[lmap P $net {area $P}]] $want 1e-4
}

# a mirror, a turn
set mirror [${S}::lattice [lmap p $c3 { lassign $p x y z; list [expr {-$x}] $y $z }] $n3]
set turned [${S}::lattice [lmap p $c3 { lassign $p x y z; list $y $z $x }] $n3]
testkit same "shell_pair: a shell onto itself, 60 ways" [llength [${S}::pairs [dict get $L3 nb] [dict get $turned nb]]] 60

# --- the entries
set e [${S}::read_entry [file join $data 3DKT_ca.pdb.gz]]
testkit same "shell_entry_3DKT: its chains and matrices" [list [llength [dict keys [dict get $e chains]]] [llength [dict get $e mats]]] {20 6}
set X [${S}::copies $e]
testkit same "shell_entry_3DKT: 60 copies of 264 residues, the cargo left out" [list [llength [dict get $X xyz]] [llength [dict get $X resids]]] {60 264}
set R [${S}::rings $X]
testkit same "shell_entry_3DKT: twelve rings of five" [lmap r $R {llength $r}] [lrepeat 12 5]
set M [${S}::model $e]
testkit same "shell_entry_3DKT: the whole model" [list [llength [dict get $M centres]] [llength [dict get $M shapes]] [llength [dict get $M chains]] [edges [dict get $M nb]]] {12 1 60 30}
set e [${S}::read_entry [file join $data 1CWP_ca.pdb.gz]]
set M [${S}::model $e]
testkit same "shell_entry_1CWP: 32 rings, 12 of five, 180 chains, two of the three alike" [list [llength [dict get $M centres]] [llength [lsearch -all -exact [dict get $M sizes] 5]] [llength [dict get $M shapes]] [llength [dict get $M chains]] [edges [dict get $M nb]]] {32 12 2 180 90}
testkit near "shell_entry_1CWP: centred" [${V}::len [${V}::mean [dict get $M centres]]] 0 1e-6
# each chain put back from its shape and matrix, where the entry has it
# (exactly, or within 1 Å rms when it is another's shape)
set worst 0.0; set exact 0
set at [dict get $M middle]
foreach ch [lrange [dict get $M chains] 0 end] {
    set ch [dict get $ch]
    set pts [${S}::placed [lindex [dict get $M shapes] [dict get $ch shape]] [dict get $ch matrix]]
    lassign [dict get $ch from] name m
    set sum 0.0
    foreach p [dict values [dict get $e chains $name]] q $pts {
        set real [${V}::sub [${V}::moved [lindex [dict get $e mats] $m] $p] $at]
        set sum [expr {$sum + [${V}::dist $real $q] ** 2}]
    }
    set rms [expr {sqrt($sum / [llength $pts])}]
    set worst [expr {max($worst, $rms)}]
    if {$rms < 1e-6} { incr exact }
}
testkit check "shell_distinct: every chain where the entry has it ($exact exactly, the others within [format %.2f $worst] Å rms)" {$worst < 1.0 && $exact == 120}

# chains alike are stored once: the same chain moved
set a [dict get $e chains A]
set move {0.36 0.48 -0.8 12.0 -0.8 0.6 0.0 -3.0 0.48 0.64 0.6 5.0}
set b [dict map {k p} $a {${V}::moved $move $p}]
lassign [${S}::fit [dict values $a] [dict values $b]] got rms
testkit near "shell_fit: a move found again" [tcl::mathfunc::max {*}[lmap x $got y $move {expr {abs($x - $y)}}]] 0 1e-6
testkit near "shell_fit: nothing left over" $rms 0 1e-6

# two states
set A [dict values $a]
set B {}
set k 0
foreach p $A { lappend B [${V}::moved $move [${V}::add $p [list [expr {1.5 * sin($k / 20.0)}] 0.0 [expr {cos($k / 30.0)}]]]]; incr k }
set t [${S}::tween $A $B 5]
proc far {P Q} { tcl::mathfunc::max {*}[lmap p $P q $Q {::virusassembler::vec::dist $p $q}] }
testkit same "shell_tween: from the one state to the other" [list [llength $t] [expr {[far [lindex $t 0] $A] < 0.01}] [expr {[far [lindex $t end] $B] < 0.01}]] {5 1 1}
# (its inner loop is written out, for speed: the same numbers as said with vec's own
# procedures, to the last digit)
proc tween_said {A B steps} {
    set V ::virusassembler::vec
    set move [lindex [::virusassembler::shell::fit $A $B] 0]
    lassign [${V}::turn_of $move] axis angle
    set p [${V}::mean $A]; set q [${V}::mean $B]
    set inv [${V}::back [lreplace [lreplace [lreplace $move 3 3 0.0] 7 7 0.0] 11 11 0.0]]
    set from [lmap a $A { ${V}::sub $a $p }]
    set rest [lmap a $from b $B { ${V}::sub [${V}::moved $inv [${V}::sub $b $q]] $a }]
    set out {}
    for {set k 0} {$k < $steps} {incr k} {
        set u [expr {$k / double($steps - 1)}]
        set m [${V}::turning $axis [expr {$u * $angle}]]
        foreach i {3 7 11} v [${V}::addscaled $p [${V}::sub $q $p] $u] { lset m $i $v }
        lappend out [lmap a $from r $rest { ${V}::moved $m [${V}::addscaled $a $r $u] }]
    }
    return $out
}
testkit same "shell_tween: turned by its share, bent by its share, exactly" [expr {$t eq [tween_said $A $B 5]}] 1
set worst 0.0
foreach P $t { for {set i 1} {$i < 60} {incr i} {
    set d [${V}::dist [lindex $P $i] [lindex $P [expr {$i - 1}]]]
    set d0 [${V}::dist [lindex $A $i] [lindex $A [expr {$i - 1}]]]; set d1 [${V}::dist [lindex $B $i] [lindex $B [expr {$i - 1}]]]
    set worst [expr {max($worst, $d / max($d0, $d1) - 1, 1 - $d / min($d0, $d1))}]
} }
testkit check "shell_tween: its bonds kept on the way (within [format %.1f [expr {100 * $worst}]]%)" {$worst < 0.08}
testkit done -min 27
