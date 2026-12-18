# vmdkit::network — residues as a network. A graph is a dict: node ->
# {neighbour weight ...}, undirected (each edge in both nodes), weights
# being lengths (1, or −ln|correlation|). From it: betweenness (Brandes;
# each pair of nodes counted once), closeness (Wasserman and Faust, for
# graphs in pieces) and communities (Louvain modularity, deterministic).
# A residue is its chain, segname, resid and insertion code: 184A and 184
# are two nodes, next to each other in sequence.
# From the first VMDFlow (Net in network.tcl), unchanged in its
# arithmetic. docs/modules/network.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::table 1.9

namespace eval ::vmdkit::network {
    namespace export {[a-z]*}
    namespace ensemble create
}

proc ::vmdkit::network::_has {t name} { expr {$name in [dict get $t cols]} }

# An error of the procedures below, named after the call made.
proc ::vmdkit::network::_named {call msg opts} {
    set code [dict get $opts -errorcode]
    if {[lrange $code 0 1] eq {VMDKIT NETWORK}} { throw $code "$call: $msg" }
    return -options $opts $msg
}

proc ::vmdkit::network::_options {call pairs corr argv} {
    if {![::vmdkit::table::is $pairs]} { ::vmdkit::fail {NETWORK VALUE} $call "the pairs are not a table" }
    set o [::vmdkit::opts NETWORK $call {-correlations "" -min 0.75 -skip 1 -progress ""} $argv]
    if {[dict get $o -correlations] ne "" && ![::vmdkit::table::is [dict get $o -correlations]]} {
        ::vmdkit::fail {NETWORK VALUE} $call "-correlations is not a table"
    }
    set min [dict get $o -min]
    if {![::vmdkit::num::isnum $min] || [::vmdkit::num::dec $min] < 0 || [::vmdkit::num::dec $min] > 1} {
        ::vmdkit::fail {NETWORK USAGE} $call "-min is a fraction of the frames, 0 to 1, not \"$min\""
    }
    dict set o -min [::vmdkit::num::dec $min]
    if {[catch {::vmdkit::num::whole [dict get $o -skip] -min 0} skip]} {
        ::vmdkit::fail {NETWORK USAGE} $call "-skip is a whole number of 0 or more, not \"[dict get $o -skip]\""
    }
    dict set o -skip $skip
    return $o
}

#---------------------------------------------------------------------------
# The public commands
#---------------------------------------------------------------------------

# The network of residues in contact: from a table of residue pairs
# (chain_a segname_a resid_a insertion_a resname_a, the same with _b, and
# fraction: the share of the frames in contact; chain, segname, insertion
# and resname may be missing), pairs in contact at least -min of the frames
# (0.75), neighbours in sequence (-skip residues apart or closer, in one
# chain and segment; 1 by default) left out; with -correlations (a table
# chain_a segname_a resid_a insertion_a chain_b segname_b resid_b
# insertion_b correlation), an edge weighs −ln|correlation| (the dynamical
# network) and pairs without a correlation are left out. A dict: nodes
# (key -> {chain segname resid insertion resname}), edges (a table
# chain_a … resname_b fraction weight) and adj (the graph).
proc ::vmdkit::network::graph {pairs args} {
    set call "vmdkit network graph"
    set o [_options $call $pairs "" $args]
    try {
        lassign [_graph $pairs [dict get $o -correlations] [dict get $o -min] [dict get $o -skip]] nodes edges adj
    } on error {msg opts} { _named $call $msg $opts }
    dict create nodes $nodes edges [_edges $edges] adj $adj
}
proc ::vmdkit::network::_edges {rows} {
    set cols {chain_a segname_a resid_a insertion_a resname_a chain_b segname_b resid_b insertion_b resname_b fraction weight}
    set data [lrepeat [llength $cols] {}]
    foreach r $rows { set i 0; foreach v $r { lset data $i end+1 $v; incr i } }
    dict create kind table cols $cols data $data
}

# The residue network's measures, as the first VMDFlow's Residue network
# gave them: a dict: table (a row per residue: chain segname resid
# insertion resname degree betweenness closeness community) and edges. The
# options as graph's. An error when no pair is in contact that often (or,
# with correlations, none of those pairs has one).
proc ::vmdkit::network::residues {pairs args} {
    set call "vmdkit network residues"
    set o [_options $call $pairs "" $args]
    set corr [dict get $o -correlations]
    try {
        lassign [_graph $pairs $corr [dict get $o -min] [dict get $o -skip]] nodes edges adj
        if {![dict size $adj]} {
            # (pairs in contact, but none of them among the correlations: said)
            if {$corr ne "" && [dict size [lindex [_graph $pairs "" [dict get $o -min] [dict get $o -skip]] 2]]} {
                throw {VMDKIT NETWORK VALUE} "none of the residue pairs in contact has a correlation: the correlations are of other residues (choose the same residues for both)"
            }
            throw {VMDKIT NETWORK VALUE} "no pair of residues is in contact at least [::vmdkit::num::fmt [dict get $o -min]] of the frames"
        }
        lassign [_centrality $adj [dict get $o -progress]] bc cl
        set cm [_communities $adj]
    } on error {msg opts} { _named $call $msg $opts }
    set rows {}
    dict for {k lab} $nodes {
        set deg 0; set b 0.0; set c 0.0; set m 0
        if {[dict exists $adj $k]} { set deg [dict size [dict get $adj $k]] }
        if {[dict exists $bc $k]} { set b [dict get $bc $k] }
        if {[dict exists $cl $k]} { set c [dict get $cl $k] }
        if {[dict exists $cm $k]} { set m [dict get $cm $k] }
        lappend rows [list {*}$lab $deg $b $c $m]
    }
    set cols {chain segname resid insertion resname degree betweenness closeness community}
    set data [lrepeat [llength $cols] {}]
    foreach r $rows { set i 0; foreach v $r { lset data $i end+1 $v; incr i } }
    dict create table [dict create kind table cols $cols data $data] edges [_edges $edges]
}

# Betweenness and closeness of every node of a graph, from one
# shortest-path search per node: a dict {betweenness closeness}, each a
# dict by node. Betweenness (Brandes): the shortest paths between other
# nodes through it, each pair counted once. Closeness (Wasserman and Faust,
# for graphs in pieces): (r − 1) / Σd over the r − 1 nodes it reaches,
# times (r − 1) / (n − 1): a node of a stray pair is not as close as a hub.
proc ::vmdkit::network::centrality {adj args} {
    set o [::vmdkit::opts NETWORK "vmdkit network centrality" {-progress ""} $args]
    _check "vmdkit network centrality" $adj
    lassign [_centrality $adj [dict get $o -progress]] bc cl
    dict create betweenness $bc closeness $cl
}
proc ::vmdkit::network::betweenness {adj args} {
    set o [::vmdkit::opts NETWORK "vmdkit network betweenness" {-progress ""} $args]
    _check "vmdkit network betweenness" $adj
    lindex [_centrality $adj [dict get $o -progress]] 0
}
proc ::vmdkit::network::closeness {adj} {
    _check "vmdkit network closeness" $adj
    lindex [_centrality $adj ""] 1
}

# Communities of a graph that make the modularity high (Louvain: nodes moved
# to the neighbouring community that gains most, in node order, until none
# moves; then communities joined as nodes, again), an edge's affinity
# being exp(−length). A dict by node: 1, 2 … in node order.
proc ::vmdkit::network::communities {adj} {
    _check "vmdkit network communities" $adj
    _communities $adj
}

# A graph: a dict of dicts of lengths (numbers).
proc ::vmdkit::network::_check {call adj} {
    if {[catch {dict size $adj}]} { ::vmdkit::fail {NETWORK VALUE} $call "the graph is not a dict of node -> {neighbour length …}" }
    dict for {v nb} $adj {
        if {[catch {dict size $nb}]} { ::vmdkit::fail {NETWORK VALUE} $call "the neighbours of \"$v\" are not a dict of neighbour -> length" }
        dict for {u w} $nb {
            if {![::vmdkit::num::isnum $w] || [::vmdkit::num::dec $w] < 0} {
                ::vmdkit::fail {NETWORK VALUE} $call "the edge from \"$v\" to \"$u\" has the length \"$w\", not a number of 0 or more"
            }
        }
    }
}

#---------------------------------------------------------------------------
# The computations (from the first VMDFlow)
#---------------------------------------------------------------------------

# From Contacts' residue pairs (chain_a segname_a resid_a insertion_a
# resname_a chain_b segname_b resid_b insertion_b resname_b ... fraction)
# and, optionally, a Correlated motions table: {nodes edges adj} with nodes:
# key -> {chain segname resid insertion resname}, edges: rows {chain_a
# segname_a resid_a insertion_a resname_a chain_b segname_b resid_b
# insertion_b resname_b fraction weight}. A residue is its chain, segname,
# resid and insertion code (a table without chain, segname or insertion:
# those empty).
proc ::vmdkit::network::_graph {pairs corr min skip} {
    set sfx ""
    foreach {a b} {a b d a} {
        if {[_has $pairs resid_$a] && [_has $pairs resid_$b]} { set sfx [list $a $b]; break }
    }
    if {$sfx eq ""} { throw {VMDKIT NETWORK VALUE} "the pairs table needs resid_a and resid_b (Contacts' residue pairs)" }
    if {![_has $pairs fraction]} { throw {VMDKIT NETWORK VALUE} "the pairs table needs a fraction column (Contacts' residue pairs)" }
    lassign $sfx a b
    set get [_rows_of $pairs [list chain_$a segname_$a resid_$a insertion_$a resname_$a chain_$b segname_$b resid_$b insertion_$b resname_$b fraction]]
    # the correlations by pair of residues
    set C [dict create]
    if {$corr ne ""} {
        foreach c {resid_a resid_b correlation} {
            if {![_has $corr $c]} { throw {VMDKIT NETWORK VALUE} "the correlations table needs $c (Correlated motions)" }
        }
        foreach row [_rows_of $corr {chain_a segname_a resid_a insertion_a chain_b segname_b resid_b insertion_b correlation}] {
            lassign $row x g i ix y h j jx v
            foreach r [list $i $j] { if {![::vmdkit::num::isnum $r]} { throw {VMDKIT NETWORK VALUE} "a resid that is not a number (\"$r\")" } }
            set k "[key $x $g $i $ix] [key $y $h $j $jx]"
            if {[dict exists $C $k]} {
                throw {VMDKIT NETWORK VALUE} "the correlations name the pair [_name $x $g $i $ix] [_name $y $h $j $jx] twice: choose one atom per residue (name CA)"
            }
            if {![::vmdkit::num::isnum $v]} { throw {VMDKIT NETWORK VALUE} "a correlation that is not a number (\"$v\")" }
            dict set C $k $v
        }
    }
    set nodes [dict create]; set edges {}; set adj [dict create]
    foreach row $get {
        lassign $row c1 g1 r1 x1 n1 c2 g2 r2 x2 n2 fr
        foreach r [list $r1 $r2] { if {![::vmdkit::num::isnum $r]} { throw {VMDKIT NETWORK VALUE} "a resid that is not a number (\"$r\")" } }
        set k1 [key $c1 $g1 $r1 $x1]; set k2 [key $c2 $g2 $r2 $x2]
        if {$k1 eq $k2} continue
        if {![::vmdkit::num::isnum $fr]} { throw {VMDKIT NETWORK VALUE} "a fraction that is not a number (\"$fr\")" }
        # (neighbours by their resids: 184A and 184 are next to each other)
        if {$skip > 0 && $c1 eq $c2 && $g1 eq $g2 && abs([::vmdkit::num::dec $r1] - [::vmdkit::num::dec $r2]) <= $skip} continue
        if {$fr < $min} continue
        if {[dict exists $adj $k1 $k2]} continue
        set w 1.0
        if {$corr ne ""} {
            set v ""
            foreach k [list "$k1 $k2" "$k2 $k1"] { if {[dict exists $C $k]} { set v [dict get $C $k]; break } }
            if {$v eq ""} continue
            set av [expr {abs($v)}]
            if {$av < 1e-6} continue
            set w [expr {max(1e-6, -log(min(1.0, $av)))}]
        }
        dict set nodes $k1 [list $c1 $g1 $r1 $x1 $n1]; dict set nodes $k2 [list $c2 $g2 $r2 $x2 $n2]
        dict set adj $k1 $k2 $w; dict set adj $k2 $k1 $w
        lappend edges [list $c1 $g1 $r1 $x1 $n1 $c2 $g2 $r2 $x2 $n2 $fr $w]
    }
    list $nodes $edges $adj
}
# A residue's key (one word: chain, segname, resid — decimal — and its
# insertion code when it has one: A::184:A), and its name in a message.
proc ::vmdkit::network::key {chain seg resid {ins ""}} {
    set k "$chain:$seg:[::vmdkit::num::dec $resid]"
    # (a code as VMD gives it, a space for none, is no code)
    set ins [string trim $ins]
    if {$ins ne ""} { append k ":$ins" }
    string map {" " _} $k
}
proc ::vmdkit::network::_name {chain seg resid {ins ""}} {
    set n $resid[string trim $ins]
    if {$seg ne ""} { set n $seg:$n } elseif {$chain ne ""} { set n $chain:$n }
    return $n
}

# Rows of chosen columns (a column the table has not: empty values).
proc ::vmdkit::network::_rows_of {t cols} {
    set n [::vmdkit::table::_nrows $t]
    set data [lmap c $cols {
        set i [lsearch -exact [dict get $t cols] $c]
        if {$i >= 0} { lindex [dict get $t data] $i } else { lrepeat $n "" }
    }]
    set out {}
    for {set i 0} {$i < $n} {incr i} { lappend out [lmap d $data { lindex $d $i }] }
    return $out
}

# A binary heap of {distance node} in a list variable.
proc ::vmdkit::network::_push {hv d v} {
    upvar 1 $hv h
    lappend h [list $d $v]
    set i [expr {[llength $h] - 1}]
    while {$i > 0} {
        set p [expr {($i - 1) / 2}]
        if {[lindex $h $p 0] <= [lindex $h $i 0]} break
        set tmp [lindex $h $p]; lset h $p [lindex $h $i]; lset h $i $tmp
        set i $p
    }
}
proc ::vmdkit::network::_pop {hv} {
    upvar 1 $hv h
    set top [lindex $h 0]
    set last [lindex $h end]
    set h [lrange $h 0 end-1]
    set n [llength $h]
    if {$n} {
        lset h 0 $last
        set i 0
        while 1 {
            set l [expr {2 * $i + 1}]; set r [expr {$l + 1}]; set m $i
            if {$l < $n && [lindex $h $l 0] < [lindex $h $m 0]} { set m $l }
            if {$r < $n && [lindex $h $r 0] < [lindex $h $m 0]} { set m $r }
            if {$m == $i} break
            set tmp [lindex $h $m]; lset h $m [lindex $h $i]; lset h $i $tmp
            set i $m
        }
    }
    return $top
}

# Shortest paths from s: {dist sigma preds order} (Dijkstra; ties within 1e-9).
proc ::vmdkit::network::_paths {adj s} {
    set dist [dict create $s 0.0]; set sigma [dict create $s 1.0]; set preds [dict create]
    set done [dict create]; set order {}
    set h {}
    _push h 0.0 $s
    while {[llength $h]} {
        lassign [_pop h] d v
        if {[dict exists $done $v]} continue
        dict set done $v 1
        lappend order $v
        dict for {w wt} [dict get $adj $v] {
            set nd [expr {$d + $wt}]
            if {![dict exists $dist $w] || $nd < [dict get $dist $w] - 1e-9} {
                dict set dist $w $nd
                dict set sigma $w [dict get $sigma $v]
                dict set preds $w [list $v]
                _push h $nd $w
            } elseif {abs($nd - [dict get $dist $w]) <= 1e-9 && ![dict exists $done $w]} {
                dict set sigma $w [expr {[dict get $sigma $w] + [dict get $sigma $v]}]
                dict lappend preds $w $v
            }
        }
    }
    list $dist $sigma $preds $order
}

# Betweenness and closeness of every node, from one shortest-path search per
# node: {betweenness closeness}, dicts by node. tick: a command called {i n}.
# Betweenness (Brandes): the shortest paths between other nodes through it,
# each pair counted once. Closeness (Wasserman and Faust, for graphs in
# pieces): (r − 1) / Σd, the distances to the r − 1 nodes it reaches, times
# (r − 1) / (n − 1): a node of a stray pair is not as close as a hub.
proc ::vmdkit::network::_centrality {adj progress} {
    set bc [dict create]; set cl [dict create]
    foreach v [dict keys $adj] { dict set bc $v 0.0 }
    set n [dict size $adj]
    set i 0
    foreach s [dict keys $adj] {
        lassign [_paths $adj $s] dist sigma preds order
        set delta [dict create]
        foreach w [lreverse $order] {
            if {[dict exists $delta $w]} { set dw [dict get $delta $w] } else { set dw 0.0 }
            if {[dict exists $preds $w]} {
                foreach v [dict get $preds $w] {
                    set add [expr {[dict get $sigma $v] / [dict get $sigma $w] * (1.0 + $dw)}]
                    if {[dict exists $delta $v]} { set dv [dict get $delta $v] } else { set dv 0.0 }
                    dict set delta $v [expr {$dv + $add}]
                }
            }
            if {$w ne $s} { dict set bc $w [expr {[dict get $bc $w] + $dw}] }
        }
        set sum 0.0
        dict for {k d} $dist { set sum [expr {$sum + $d}] }
        set r [dict size $dist]
        dict set cl $s [expr {$r > 1 && $sum > 0 && $n > 1 ? ($r - 1) / $sum * ($r - 1) / double($n - 1) : 0.0}]
        ::vmdkit::tick $progress [incr i] $n
    }
    list [dict map {k v} $bc { expr {$v / 2.0} }] $cl
}

# Communities that make the modularity high (Louvain: nodes moved to the
# neighbouring community that gains most, in node order, until none moves;
# then communities joined as nodes, again), an edge's affinity being
# exp(−length). Numbered 1, 2 … in node order.
proc ::vmdkit::network::_communities {adj} {
    set nodes [dict keys $adj]
    # the graph of the current level: ids 0..n-1, weights w(i,j) both ways
    set W [dict create]
    set i 0; set id [dict create]
    foreach v $nodes { dict set id $v $i; incr i }
    dict for {v nb} $adj {
        dict for {u len} $nb { dict set W [dict get $id $v] [dict get $id $u] [expr {exp(-$len)}] }
    }
    set n [llength $nodes]
    set member [lmap v $nodes { dict get $id $v }]    ;# node -> its level-node
    while 1 {
        lassign [_louvain_level $W $n] comm moved
        if {!$moved} break
        # renumber, map the nodes, aggregate
        set num [dict create]
        foreach c $comm { if {![dict exists $num $c]} { dict set num $c [dict size $num] } }
        set member [lmap m $member { dict get $num [lindex $comm $m] }]
        set W2 [dict create]
        dict for {a nb} $W {
            set ca [dict get $num [lindex $comm $a]]
            dict for {b w} $nb {
                set cb [dict get $num [lindex $comm $b]]
                if {[dict exists $W2 $ca $cb]} { set w0 [dict get $W2 $ca $cb] } else { set w0 0.0 }
                dict set W2 $ca $cb [expr {$w0 + $w}]
            }
        }
        set W $W2
        set n [dict size $num]
    }
    set out [dict create]; set num [dict create]
    foreach v $nodes m $member {
        if {![dict exists $num $m]} { dict set num $m [expr {[dict size $num] + 1}] }
        dict set out $v [dict get $num $m]
    }
    return $out
}

# One level of Louvain's local moves: {community of each node, moved?}.
proc ::vmdkit::network::_louvain_level {W n} {
    set k {}; set m2 0.0
    for {set i 0} {$i < $n} {incr i} {
        set s 0.0
        if {[dict exists $W $i]} { dict for {j w} [dict get $W $i] { set s [expr {$s + $w}] } }
        lappend k $s
        set m2 [expr {$m2 + $s}]
    }
    if {$m2 <= 0} { return [list [lmap i [_iota $n] { set i }] 0] }
    set comm [_iota $n]
    set tot $k
    set any 0
    for {set pass 0} {$pass < 100} {incr pass} {
        set moved 0
        for {set i 0} {$i < $n} {incr i} {
            set ci [lindex $comm $i]; set ki [lindex $k $i]
            lset tot $ci [expr {[lindex $tot $ci] - $ki}]
            set kin [dict create $ci 0.0]
            if {[dict exists $W $i]} {
                dict for {j w} [dict get $W $i] {
                    if {$j == $i} continue
                    set cj [lindex $comm $j]
                    if {[dict exists $kin $cj]} { set k0 [dict get $kin $cj] } else { set k0 0.0 }
                    dict set kin $cj [expr {$k0 + $w}]
                }
            }
            set best $ci
            set bg [expr {[dict get $kin $ci] - [lindex $tot $ci] * $ki / $m2}]
            foreach c [lsort -integer [dict keys $kin]] {
                set g [expr {[dict get $kin $c] - [lindex $tot $c] * $ki / $m2}]
                if {$g > $bg + 1e-12} { set bg $g; set best $c }
            }
            lset comm $i $best
            lset tot $best [expr {[lindex $tot $best] + $ki}]
            if {$best != $ci} { set moved 1; set any 1 }
        }
        if {!$moved} break
    }
    list $comm $any
}
proc ::vmdkit::network::_iota {n} { set out {}; for {set i 0} {$i < $n} {incr i} { lappend out $i }; return $out }

package provide vmdkit::network 1.9.0
