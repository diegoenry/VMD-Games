# vmdkit::features — tables of features reduced and clustered: principal
# components (PCA), TICA, VAMP, k-means. A feature table has a row per
# frame (per system and frame for a set of systems) and a column of
# numbers per feature (a distance, an angle's sine and cosine …); the
# columns that name rows (frame, system, resid …) are kept and never taken
# as features. TICA and VAMP pair rows a lag apart within each system.
# From the first VMDFlow (Table::features, pca, tica, vamp, kmeans in
# features.tcl), unchanged in its arithmetic; VAMP as deeptime computes it
# (Wu & Noé 2020), checked against numpy.
# docs/modules/features.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::table 1.9
package require vmdkit::linalg 1.9

namespace eval ::vmdkit::features {
    namespace export {[a-z]*}
    namespace ensemble create
}

proc ::vmdkit::features::_col {call t name} {
    set i [lsearch -exact [dict get $t cols] $name]
    if {$i < 0} { ::vmdkit::fail {FEATURES VALUE} $call "the table has no column \"$name\" (it has: [join [dict get $t cols] {, }])" }
    lindex [dict get $t data] $i
}
proc ::vmdkit::features::_new {cols data} { dict create kind table cols $cols data $data }
proc ::vmdkit::features::_from_rows {cols rows} {
    set data [lrepeat [llength $cols] {}]
    foreach r $rows {
        set i 0
        foreach v $r { lset data $i end+1 $v; incr i }
    }
    _new $cols $data
}
proc ::vmdkit::features::_iota {n} { set out {}; for {set i 0} {$i < $n} {incr i} { lappend out $i }; return $out }
proc ::vmdkit::features::_numeric_columns {t} {
    set out {}
    foreach c [dict get $t cols] d [dict get $t data] { if {[::vmdkit::table::_numbers $d]} { lappend out $c } }
    return $out
}
# The options every command takes: the table checked, the feature columns
# there, the counts whole numbers.
proc ::vmdkit::features::_begin {call t argv spec} {
    if {![::vmdkit::table::is $t]} { ::vmdkit::fail {FEATURES VALUE} $call "the table is not a table" }
    set o [::vmdkit::opts FEATURES $call $spec $argv]
    foreach c [dict get $o -columns] { _col $call $t $c }
    foreach {k min} {-k 1 -lag 1 -iterations 1 -seed 0} {
        if {![dict exists $o $k]} continue
        if {[catch {::vmdkit::num::whole [dict get $o $k] -min $min} w]} {
            ::vmdkit::fail {FEATURES USAGE} $call "$k is a whole number of $min or more, not \"[dict get $o $k]\""
        }
        dict set o $k $w
    }
    foreach k {-angles -scale} {
        if {[dict exists $o $k] && ![string is boolean -strict [dict get $o $k]]} {
            ::vmdkit::fail {FEATURES USAGE} $call "$k is 0 or 1, not \"[dict get $o $k]\""
        }
    }
    return $o
}
# An error of linalg met on the way, named after this call.
proc ::vmdkit::features::_named {call msg opts} {
    set code [dict get $opts -errorcode]
    if {[lrange $code 0 1] eq {VMDKIT LINALG}} { throw [list VMDKIT FEATURES {*}[lrange $code 2 end]] "$call: $msg" }
    return -options $opts $msg
}

#---------------------------------------------------------------------------
# The public commands
#---------------------------------------------------------------------------

# The features of a table as rows of numbers: a dict {names rows ids}: the
# feature columns (-columns, else every column of numbers that does not
# name rows; -angles 1: each, in degrees, its sine and cosine), a row of
# values per row of the table, and the columns naming rows.
proc ::vmdkit::features::matrix {t args} {
    set call "vmdkit features matrix"
    set o [_begin $call $t $args {-columns {} -angles 0}]
    lassign [_features $call $t [dict get $o -columns] [dict get $o -angles]] names X ids
    dict create names $names rows $X ids $ids
}

# Principal components of the feature columns. A dict: projections (the
# rows' coordinates pc1 … pck, after the columns naming rows), components
# (each one's eigenvalue, share of the variance and cumulative share),
# loadings (each feature's weight in each component), dimensions (the
# features, the participation ratio (Σλ)²/Σλ², and how many components hold
# 90 and 95 % of the variance). -k (3), -scale 1 (each feature divided by
# its standard deviation first), -angles 1 (features in degrees: sine and
# cosine). Fewer rows than features (atoms' coordinates): through the
# rows' Gram matrix, n × n instead of d × d.
proc ::vmdkit::features::pca {t args} {
    set call "vmdkit features pca"
    set o [_begin $call $t $args {-columns {} -k 3 -scale 0 -angles 0 -progress ""}]
    try {
        lassign [_pca $call $t [dict get $o -columns] [dict get $o -k] [dict get $o -scale] [dict get $o -angles] [dict get $o -progress]] p c l d
    } on error {msg opts} { _named $call $msg $opts }
    dict create projections $p components $c loadings $l dimensions $d
}

# TICA: the combinations of features that change most slowly, from the
# covariances of rows -lag apart (1) within each system (equilibrium
# assumed: C0 and Ct symmetrised). A dict: projections (tic1 … tick),
# components (each one's eigenvalue, its autocorrelation at the lag, and
# implied timescale −lag / ln|λ| in rows), note ("" or what whitening left
# out). -k (2), -angles 1.
proc ::vmdkit::features::tica {t args} {
    set call "vmdkit features tica"
    set o [_begin $call $t $args {-columns {} -k 2 -lag 1 -angles 0 -progress ""}]
    try {
        lassign [_tica $call $t [dict get $o -columns] [dict get $o -k] [dict get $o -lag] [dict get $o -angles] [dict get $o -progress]] p c note
    } on error {msg opts} { _named $call $msg $opts }
    dict create projections $p components $c note $note
}

# VAMP (Wu & Noé 2020, as deeptime computes it): the singular value
# decomposition of the Koopman matrix K = C00^-½ C0t Ctt^-½ from rows -lag
# apart (1) within each system, equilibrium not assumed. A dict:
# projections (sf1 … sfk: (x − mean of x(t)) · u), components (singular
# value σ, implied timescale −lag / ln σ, share of the kinetic variance
# Σσ², cumulative), scores (VAMP-1 and VAMP-2 of the k kept, 1 + Σσ and
# 1 + Σσ²; VAMP-2 of every component; the components for 90 and 95 % of
# the kinetic variance; features, rank, pairs, lag), note ("" or why some
# singular values are 1 whatever the frames do). -k (2), -angles 1.
proc ::vmdkit::features::vamp {t args} {
    set call "vmdkit features vamp"
    set o [_begin $call $t $args {-columns {} -k 2 -lag 1 -angles 0 -progress ""}]
    try {
        lassign [_vamp $call $t [dict get $o -columns] [dict get $o -k] [dict get $o -lag] [dict get $o -angles] [dict get $o -progress]] p c s note
    } on error {msg opts} { _named $call $msg $opts }
    dict create projections $p components $c scores $s note $note
}

# k-means on the feature columns, deterministic (k-means++ seeding from a
# fixed pseudo-random sequence, -seed 1): a dict: table (the table with a
# column cluster, 1 … k by first appearance), centres (each cluster's size
# and centre). -k (3), -iterations (at most 100).
proc ::vmdkit::features::kmeans {t args} {
    set call "vmdkit features kmeans"
    set o [_begin $call $t $args {-columns {} -k 3 -seed 1 -iterations 100 -progress ""}]
    try {
        lassign [_kmeans $call $t [dict get $o -columns] [dict get $o -k] [dict get $o -seed] [dict get $o -iterations] [dict get $o -progress]] tab cen
    } on error {msg opts} { _named $call $msg $opts }
    dict create table $tab centres $cen
}

#---------------------------------------------------------------------------
# The computations (from the first VMDFlow)
#---------------------------------------------------------------------------

# The feature columns of t (the given ones, else every numeric column that
# does not name rows) and its rows of values; angles (degrees) become
# their sine and cosine. {names matrix idcols}
proc ::vmdkit::features::_features {call t cols angles} {
    if {![llength $cols]} {
        set cols [lmap c [_numeric_columns $t] { if {[::vmdkit::table::is_id $c]} continue; set c }]
        # a column of numbers with a few empty cells (a pivot's gaps) is not
        # left out without a word
        foreach c [dict get $t cols] {
            if {$c in $cols || [::vmdkit::table::is_id $c]} continue
            set vals [_col $call $t $c]
            set nn 0
            foreach v $vals { if {[::vmdkit::num::isnum $v]} { incr nn } }
            if {$nn && $nn + [llength [lsearch -all -exact $vals ""]] == [llength $vals]} {
                ::vmdkit::fail {FEATURES VALUE} $call "column \"$c\" has empty cells: fill them (or name the features with -columns)"
            }
        }
        if {![llength $cols]} { ::vmdkit::fail {FEATURES VALUE} $call "the table has no numeric column to take as features" }
    }
    set data {}
    foreach c $cols {
        set v [_col $call $t $c]
        foreach x $v { if {![::vmdkit::num::isnum $x]} { ::vmdkit::fail {FEATURES VALUE} $call "column \"$c\" has a value that is not a number (\"$x\")" } }
        # (decimal: a cell 010 made by hand is ten)
        lappend data [lmap x $v { ::vmdkit::num::dec $x }]
    }
    set names $cols
    if {$angles} {
        set rad [expr {acos(-1) / 180.0}]
        set names {}; set d2 {}
        foreach c $cols v $data {
            lappend names sin_$c cos_$c
            lappend d2 [lmap x $v { expr {sin($x * $rad)} }] [lmap x $v { expr {cos($x * $rad)} }]
        }
        set data $d2
    }
    set X [::vmdkit::linalg::_transpose $data]
    if {[llength $X] < 2} { ::vmdkit::fail {FEATURES VALUE} $call "at least two rows are needed" }
    set ids [lmap c [dict get $t cols] { if {![::vmdkit::table::is_id $c] || $c in $cols} continue; set c }]
    list $names $X $ids
}

# The id columns of t with more columns after them.
proc ::vmdkit::features::_with_ids {t ids names cols} {
    # (list, not concat: concat gives numbers a text form, as large again)
    _new [list {*}$ids {*}$names] [list {*}[lmap c $ids { _col "" $t $c }] {*}$cols]
}

# The power of two nearest each feature's largest distance from m (1 for a
# feature that does not vary). Dividing by it is exact; it puts features
# of any units alike before their covariances (a slow feature a millionth
# the size of the others is not taken for a direction of no variance), and
# keeps their products from overflowing or underflowing.
proc ::vmdkit::features::_scales {X m} {
    set big [lrepeat [llength $m] 0.0]
    foreach r $X { set big [lmap b $big x $r u $m { expr {max($b, abs($x - $u))} }] }
    lmap b $big { ::vmdkit::linalg::_power_of_two $b }
}
# A component's coordinates (and the component) signed so that the row
# farthest from 0 (the first of equals) is positive: {proj u}. Taken from
# the rows, not the component's weights: with features that are
# combinations of others the weights are not unique, the rows are.
proc ::vmdkit::features::_signed {proj u} {
    set big 0.0; set neg 0
    foreach x $proj { if {abs($x) > $big} { set big [expr {abs($x)}]; set neg [expr {$x < 0}] } }
    if {$neg} { return [list [lmap x $proj { expr {-$x} }] [lmap x $u { expr {-$x} }]] }
    return [list $proj $u]
}
# A note when whitening left directions out (r of d kept), else "".
proc ::vmdkit::features::_dropped_note {r d} {
    if {$r >= $d} { return "" }
    return "[expr {$d - $r}] of the $d feature directions carry no variance of their own (a feature constant, or a combination of others): left out ($r kept)"
}

# Principal components of the feature columns: {projections components
# loadings}: the rows' coordinates pc1..pck (after the id columns), each
# component's eigenvalue, fraction of the variance and cumulative
# fraction, and each feature's weight in each component. scale: features
# divided by their standard deviation first.
proc ::vmdkit::features::_pca {call t cols k scale angles progress} {
    lassign [_features $call $t $cols $angles] names X ids
    set d [llength $names]
    set n [llength $X]
    set k [expr {min($k, $d)}]
    set m [::vmdkit::linalg::_means $X]
    set sd [lrepeat $d 1.0]
    if {$scale} {
        # (the variances alone: not the whole covariance)
        set sd [lrepeat $d 0.0]
        foreach r $X { set sd [lmap a $sd x $r u $m { expr {$a + ($x - $u) ** 2} }] }
        # a feature that does not vary (its SD round-off) stays 0, not a unit
        set sd [lmap v $sd u $m {
            set v [expr {$v / max(1, $n - 1)}]
            expr {$v > 0 && sqrt($v) > 1e-12 * max(1.0, abs($u)) ? sqrt($v) : Inf}
        }]
    }
    set Z [lmap r $X { lmap x $r u $m s $sd { expr {($x - $u) / $s} } }]
    # every eigenvalue (for the dimensions), the vectors of the k largest
    # only (LA::eigtop: a tenth of the work of all of them)
    set f [expr {1.0 / ($n - 1)}]
    if {$n < $d} {
        # fewer rows than features (atoms' coordinates): the rows' Gram
        # matrix Z Zᵀ/(n − 1) has the same eigenvalues, n × n instead of d × d;
        # each component v = Zᵀ u / sqrt((n − 1) λ)
        set G [lmap r [::vmdkit::linalg::_gram $Z [::vmdkit::part $progress 0.0 0.4]] { lmap c $r { expr {$c * $f} } }]
        lassign [::vmdkit::linalg::_eigtop $G [expr {min($k, $n)}] [::vmdkit::part $progress 0.4 0.9]] vals us
        set Zt [::vmdkit::linalg::_transpose $Z]
        set vecs {}
        # (centred, n rows span n − 1 directions at most: the last eigenvalue
        # is 0 but for round-off, and so is any of features that do not vary)
        set lim [expr {1e-12 * max(0.0, [lindex $vals 0])}]
        set kk [expr {min($k, $n - 1)}]
        for {set i 0} {$i < $kk} {incr i} {
            set l [lindex $vals $i]
            if {$l <= $lim} break
            set u [lindex $us $i]
            set c [expr {1.0 / sqrt(($n - 1) * $l)}]
            set v [lmap row $Zt { expr {[::vmdkit::linalg::_dot $row $u] * $c} }]
            set len [expr {sqrt([::vmdkit::linalg::_dot $v $v])}]
            set v [lmap x $v { expr {$x / $len} }]
            # (the sign eigsym gives: its largest component positive, the first of two as large)
            set big 0.0
            foreach x $v { if {abs($x) > abs($big) * (1 + 1e-12) + 1e-300} { set big $x } }
            if {$big < 0} { set v [lmap x $v { expr {-$x} }] }
            lappend vecs $v
        }
        if {![llength $vecs]} { ::vmdkit::fail {FEATURES VALUE} $call "the features do not vary" }
        set k [llength $vecs]
        set vals [lmap l $vals { if {$l <= $lim} { set l 0.0 } else { set l } }]
    } else {
        set C [lmap r [::vmdkit::linalg::_gram [::vmdkit::linalg::_transpose $Z] [::vmdkit::part $progress 0.0 0.4]] { lmap c $r { expr {$c * $f} } }]
        lassign [::vmdkit::linalg::_eigtop $C $k [::vmdkit::part $progress 0.4 0.95]] vals vecs
        # (no more components than directions the rows span: n − 1, and none
        # whose variance is round-off)
        set lim [expr {1e-12 * max(0.0, [lindex $vals 0])}]
        set kk 0
        foreach l $vals { if {$l <= $lim || $kk >= $n - 1} break; incr kk }
        if {!$kk} { ::vmdkit::fail {FEATURES VALUE} $call "the features do not vary" }
        set k [expr {min($k, $kk)}]
        set vals [lmap l $vals { if {$l <= $lim} { set l 0.0 } else { set l } }]
    }
    set total 0.0; set sq 0.0
    foreach v $vals { set v [expr {max(0.0, $v)}]; set total [expr {$total + $v}]; set sq [expr {$sq + $v * $v}] }
    set proj {}
    for {set i 0} {$i < $k} {incr i} {
        set v [lindex $vecs $i]
        lappend proj [lmap r $Z { ::vmdkit::linalg::_dot $r $v }]
    }
    set comp {}; set cum 0.0
    for {set i 0} {$i < $k} {incr i} {
        set f [expr {$total > 0 ? max(0.0, [lindex $vals $i]) / $total : 0.0}]
        set cum [expr {$cum + $f}]
        lappend comp [list [expr {$i + 1}] [lindex $vals $i] $f $cum]
    }
    # how many dimensions the motion takes: the participation ratio
    # (Σλ)²/Σλ², and the components that hold 90 % and 95 % of the variance
    # (of every component, not only the k kept)
    set pr ""
    if {$sq > 0} { set pr [expr {$total * $total / $sq}] }
    set c90 ""; set c95 ""; set cum 0.0; set i 0
    foreach v $vals {
        incr i
        if {$total <= 0} break
        set cum [expr {$cum + max(0.0, $v) / $total}]
        if {$c90 eq "" && $cum >= 0.9 - 1e-12} { set c90 $i }
        if {$c95 eq "" && $cum >= 0.95 - 1e-12} { set c95 $i; break }
    }
    set pcs [lmap i [_iota $k] { expr {"pc[expr {$i + 1}]"} }]
    set load [list $names]
    for {set i 0} {$i < $k} {incr i} { lappend load [lindex $vecs $i] }
    list [_with_ids $t $ids $pcs $proj] \
        [_from_rows {component eigenvalue variance cumulative} $comp] \
        [_new [concat feature $pcs] $load] \
        [_from_rows {quantity value} [list [list features $d] [list participation_ratio $pr] \
            [list components_90 $c90] [list components_95 $c95]]]
}

# TICA: the combinations of features that change most slowly, from the
# covariances of rows lag apart (within each system): {projections
# components} with tic1..tick and each component's eigenvalue (its
# autocorrelation at the lag) and implied timescale, −lag / ln|λ|, in rows.
# How far below 1 an autocorrelation (TICA's |λ|) or a squared singular
# value (VAMP's σ²) is within rounding: (N + d + m) ε, ε = 2^-52, from N
# pairs (the covariances, sums over them), d features (the whitening) and
# m directions kept (the m × m eigenproblem), about ε a term each. Such a
# value cannot be told from 1, and its timescale, −lag / ln|λ| ≥ lag / ((N
# + d + m) ε) (4.5e15 / (N + d + m) lags: longer than any data of fewer
# than 6.7e7 pairs), is not determined: left empty, as for 1.
proc ::vmdkit::features::_unsure {N d m} { expr {($N + $d + $m) * 2.0 ** -52} }

proc ::vmdkit::features::_tica {call t cols k lag angles progress} {
    lassign [_features $call $t $cols $angles] names X ids
    if {$lag < 1} { ::vmdkit::fail {FEATURES VALUE} $call "the lag must be at least 1" }
    set d [llength $names]
    # pairs (a, b) = (x(t), x(t + lag)) within each system, and how many
    # pairs each row is in (0, 1 or 2: once as a, once as b)
    set A {}; set B {}; set wts [lrepeat [llength $X] 0]
    foreach {g idx} [::vmdkit::table::_groups $t [expr {("system" in [dict get $t cols]) ? "system" : ""}]] {
        for {set i 0} {$i + $lag < [llength $idx]} {incr i} {
            set ia [lindex $idx $i]; set ib [lindex $idx [expr {$i + $lag}]]
            lappend A [lindex $X $ia]; lappend B [lindex $X $ib]
            lset wts $ia [expr {[lindex $wts $ia] + 1}]; lset wts $ib [expr {[lindex $wts $ib] + 1}]
        }
    }
    if {[llength $A] < 2} { ::vmdkit::fail {FEATURES VALUE} $call "too few rows for a lag of $lag (at least [expr {$lag + 2}] rows in a system)" }
    # (with as many features as pairs, some combination repeats itself exactly
    # a lag later: a component of autocorrelation 1 that means nothing)
    if {$d >= [llength $A]} {
        ::vmdkit::fail {FEATURES VALUE} $call "TICA needs more pairs of rows a lag apart ([llength $A]) than features ($d[expr {$angles ? ": each angle is two, its sine and cosine" : ""}]): take fewer columns, or more frames"
    }
    set m [::vmdkit::linalg::_means [concat $A $B]]
    # C0 = Σ (a aᵀ + b bᵀ) / 2(N − 1) and Ct = Σ (a bᵀ + b aᵀ) / 2(N − 1),
    # rows centred, each pair of features once (both are symmetric). A row
    # in two pairs counts twice in C0: each row once, weighted (n rows, not
    # 2N). (Checked against TICA at 50 digits: as accurate as before. Ct
    # from Σ (a + b)(a + b)ᵀ − C0's sum would be faster still, but lost a
    # digit: kept as the pairs' products.)
    set N [llength $A]
    set f [expr {0.5 / ($N - 1)}]
    # (each feature divided by a power of two near its size: _scales)
    set sc [_scales $X $m]
    set Y [::vmdkit::linalg::_transpose [lmap r $X w $wts {
        if {!$w} continue
        set q [expr {sqrt($w)}]
        lmap x $r u $m s $sc { expr {($x - $u) / $s * $q} }
    }]]
    set C0 [lmap r [::vmdkit::linalg::_gram $Y [::vmdkit::part $progress 0.0 0.2]] { lmap c $r { expr {$c * $f} } }]
    set Ac [::vmdkit::linalg::_transpose [lmap r $A { lmap x $r u $m s $sc { expr {($x - $u) / $s} } }]]
    set Bc [::vmdkit::linalg::_transpose [lmap r $B { lmap x $r u $m s $sc { expr {($x - $u) / $s} } }]]
    set Ct [lmap r [::vmdkit::linalg::_gram2 $Ac $Bc [::vmdkit::part $progress 0.2 0.4]] { lmap c $r { expr {$c * $f} } }]
    unset Y Ac Bc
    # whiten C0 (directions of no variance dropped: every vector needed),
    # then diagonalise Ct there (the k largest only)
    lassign [::vmdkit::linalg::_eigsym $C0 [::vmdkit::part $progress 0.4 0.8]] s U
    set smax [lindex $s 0]
    set W {}
    foreach si $s u $U { if {$si > 1e-10 * $smax && $si > 0} { lappend W [lmap x $u { expr {$x / sqrt($si)} }] } }
    if {![llength $W]} { ::vmdkit::fail {FEATURES VALUE} $call "the features do not vary" }
    set note [_dropped_note [llength $W] $d]
    set Wt $W                                   ;# r × d: rows are whitened directions
    set M [::vmdkit::linalg::_congruent $Wt $Ct [::vmdkit::part $progress 0.8 0.85]]
    set k [expr {min($k, [llength $M])}]
    lassign [::vmdkit::linalg::_eigtop $M $k [::vmdkit::part $progress 0.85 0.95]] lam V
    set proj {}; set comp {}
    set Xc [lmap r $X { lmap x $r u $m { expr {$x - $u} } }]
    for {set i 0} {$i < $k} {incr i} {
        # the component in feature space: Wᵀ v, back in the features' units,
        # signed by its rows (_signed)
        set v [lindex $V $i]
        set tic [lrepeat $d 0.0]
        foreach w $Wt c $v { set tic [lmap a $tic b $w { expr {$a + $c * $b} }] }
        set tic [lmap a $tic s $sc { expr {$a / $s} }]
        lassign [_signed [lmap r $Xc { ::vmdkit::linalg::_dot $r $tic }] $tic] pr tic
        lappend proj $pr
        set l [lindex $lam $i]
        set ts ""
        if {abs($l) > 0 && 1.0 - abs($l) > [_unsure $N $d [llength $M]]} { set ts [expr {-$lag / log(abs($l))}] }
        lappend comp [list [expr {$i + 1}] $l $ts]
    }
    set tics [lmap i [_iota $k] { expr {"tic[expr {$i + 1}]"} }]
    list [_with_ids $t $ids $tics $proj] [_from_rows {component eigenvalue timescale} $comp] $note
}

# VAMP (Wu & Noé 2020, as deeptime's VAMP computes it): the singular value
# decomposition of the Koopman matrix K = C00^-½ C0t Ctt^-½ from rows lag
# apart (within each system), equilibrium not assumed (TICA assumes it).
# {projections components score}: the rows' coordinates on the left
# singular functions sf1..sfk, (x − mean of x(t)) · u; each component's
# singular value σ, implied timescale −lag / ln σ (in rows) and share of the
# kinetic variance Σσ²; and the scores: VAMP-1 and VAMP-2 of the k kept
# (score1, score2), 1 + Σσ and 1 + Σσ² (the 1: the constant function,
# which removing the means takes out), VAMP-2 of every component
# (score2_all), and how many components hold 90 and 95 % of the kinetic
# variance. A note (or "") when the features are too many for the pairs.
proc ::vmdkit::features::_vamp {call t cols k lag angles progress} {
    lassign [_features $call $t $cols $angles] names X ids
    if {$lag < 1} { ::vmdkit::fail {FEATURES VALUE} $call "the lag must be at least 1" }
    if {$k < 1} { ::vmdkit::fail {FEATURES VALUE} $call "at least one component" }
    set d [llength $names]
    # pairs (a, b) = (x(t), x(t + lag)) within each system
    set A {}; set B {}
    foreach {g idx} [::vmdkit::table::_groups $t [expr {("system" in [dict get $t cols]) ? "system" : ""}]] {
        for {set i 0} {$i + $lag < [llength $idx]} {incr i} {
            lappend A [lindex $X [lindex $idx $i]]; lappend B [lindex $X [lindex $idx [expr {$i + $lag}]]]
        }
    }
    set N [llength $A]
    if {$N < 2} { ::vmdkit::fail {FEATURES VALUE} $call "too few rows for a lag of $lag (at least [expr {$lag + 2}] rows in a system)" }
    # (with as many features as pairs, the features a lag later are a
    # combination of those before: singular values of 1 that mean nothing)
    if {$d >= $N} {
        ::vmdkit::fail {FEATURES VALUE} $call "VAMP needs more pairs of rows a lag apart ($N) than features ($d[expr {$angles ? ": each angle is two, its sine and cosine" : ""}]): take fewer columns, or more frames"
    }
    # C00, C0t and Ctt, each half of the pairs centred on its own mean,
    # divided by N (deeptime: no Bessel correction; K does not depend on it)
    set m0 [::vmdkit::linalg::_means $A]; set mt [::vmdkit::linalg::_means $B]
    # (each feature divided by a power of two near its size: _scales; K
    # and its singular values do not change)
    set sc [_scales $X [::vmdkit::linalg::_means $X]]
    set Ac [::vmdkit::linalg::_transpose [lmap r $A { lmap x $r u $m0 s $sc { expr {($x - $u) / $s} } }]]
    set Bc [::vmdkit::linalg::_transpose [lmap r $B { lmap x $r u $mt s $sc { expr {($x - $u) / $s} } }]]
    unset A B
    set f [expr {1.0 / $N}]
    set C00 [lmap r [::vmdkit::linalg::_gram $Ac [::vmdkit::part $progress 0.0 0.15]] { lmap c $r { expr {$c * $f} } }]
    set Ctt [lmap r [::vmdkit::linalg::_gram $Bc [::vmdkit::part $progress 0.15 0.3]] { lmap c $r { expr {$c * $f} } }]
    set C0t [lmap r [::vmdkit::linalg::_cross $Ac $Bc [::vmdkit::part $progress 0.3 0.55]] { lmap c $r { expr {$c * $f} } }]
    unset Ac Bc
    # whiten each: C^-½ by its eigenvectors, directions of no variance
    # dropped (eigenvalues below 1e-10 of the largest, as TICA; deeptime
    # drops those below 1e-6, in the features' units)
    set Wh {}
    foreach C [list $C00 $Ctt] p [list [::vmdkit::part $progress 0.55 0.7] [::vmdkit::part $progress 0.7 0.85]] {
        lassign [::vmdkit::linalg::_eigsym $C $p] s U
        set smax [lindex $s 0]
        set W {}
        foreach si $s u $U { if {$si > 1e-10 * $smax && $si > 0} { lappend W [lmap x $u { expr {$x / sqrt($si)} }] } }
        if {![llength $W]} { ::vmdkit::fail {FEATURES VALUE} $call "the features do not vary" }
        lappend Wh $W
    }
    lassign $Wh W0 Wt
    # K = W0 C0t Wtᵀ (r0 × rt), and its singular values and left vectors
    # from K Kᵀ (every value, the k vectors)
    set P [::vmdkit::linalg::_cross $W0 [::vmdkit::linalg::_transpose $C0t]]
    set K [::vmdkit::linalg::_cross $P $Wt]
    set nsv [expr {min([llength $W0], [llength $Wt])}]
    # centred, x(t) and x(t + lag) over N pairs lie in N − 1 dimensions:
    # r0 + rt directions there share at least r0 + rt − (N − 1), each a
    # singular value of 1 whatever the frames do
    set notes [list [_dropped_note [llength $W0] $d]]
    set shared [expr {min([llength $W0] + [llength $Wt] - ($N - 1), $nsv)}]
    if {$shared > 0} {
        lappend notes "$d features (at x(t) [llength $W0] directions, at x(t + lag) [llength $Wt]) for $N pairs of rows: at least $shared singular value[expr {$shared > 1 ? "s are" : " is"}] 1 whatever the frames do (the two sets of directions meet in the N − 1 dimensions of N pairs; no timescale): take fewer features, or more frames"
    }
    set note [::join [lmap n $notes { if {$n eq ""} continue; set n }] "; "]
    set k [expr {min($k, $nsv)}]
    lassign [::vmdkit::linalg::_eigtop [::vmdkit::linalg::_gram $K] $k [::vmdkit::part $progress 0.85 0.95]] lam V
    set sv [lmap l [lrange $lam 0 [expr {$nsv - 1}]] { expr {sqrt(max(0.0, $l))} }]
    # (those forced to 1 are 1, not 1 ± 1e-15: no timescale of 1e15 rows)
    for {set i 0} {$i < $shared} {incr i} { lset sv $i 1.0 }
    set all2 0.0; set all1 0.0
    foreach s $sv { set all2 [expr {$all2 + $s * $s}]; set all1 [expr {$all1 + $s}] }
    # the left singular functions in feature space, u = W0ᵀ a, each signed
    # by its rows (_signed); the rows' coordinates on them
    set proj {}; set comp {}
    set Xc [lmap r $X { lmap x $r u $m0 { expr {$x - $u} } }]
    set cum 0.0; set kept1 0.0; set kept2 0.0
    for {set i 0} {$i < $k} {incr i} {
        set a [lindex $V $i]
        set u [lrepeat $d 0.0]
        foreach w $W0 c $a { set u [lmap x $u y $w { expr {$x + $c * $y} }] }
        # (back in the features' units)
        set u [lmap x $u s $sc { expr {$x / $s} }]
        lassign [_signed [lmap r $Xc { ::vmdkit::linalg::_dot $r $u }] $u] pr u
        lappend proj $pr
        set s [lindex $sv $i]
        set kv ""; set cv ""
        if {$all2 > 0} {
            set kv [expr {$s * $s / $all2}]
            set cum [expr {$cum + $kv}]
            set cv $cum
        }
        set ts ""
        if {$s > 0 && 1.0 - $s * $s > [_unsure $N $d [llength $K]]} { set ts [expr {-$lag / log($s)}] }
        lappend comp [list [expr {$i + 1}] $s $ts $kv $cv]
        set kept1 [expr {$kept1 + $s}]; set kept2 [expr {$kept2 + $s * $s}]
    }
    # how many components hold 90 and 95 % of the kinetic variance (of
    # every component; deeptime's var_cutoff: the first whose cumulative
    # share reaches it)
    set c90 ""; set c95 ""
    if {$all2 > 0} {
        set run 0.0; set i 0
        foreach s $sv {
            incr i
            set run [expr {$run + $s * $s}]
            if {$c90 eq "" && $run / $all2 >= 0.9} { set c90 $i }
            if {$c95 eq "" && $run / $all2 >= 0.95} { set c95 $i; break }
        }
    }
    set sfs [lmap i [_iota $k] { expr {"sf[expr {$i + 1}]"} }]
    set kin ""
    if {$all2 > 0} { set kin [expr {$kept2 / $all2}] }
    list [_with_ids $t $ids $sfs $proj] \
        [_from_rows {component singular_value timescale kinetic_variance cumulative} $comp] \
        [_from_rows {quantity value} [list [list score1 [expr {1.0 + $kept1}]] [list score2 [expr {1.0 + $kept2}]] \
            [list score2_all [expr {1.0 + $all2}]] [list kinetic_variance $kin] [list components_90 $c90] \
            [list components_95 $c95] [list features $d] [list rank $nsv] [list pairs $N] [list lag $lag]]] \
        $note
}

# k-means on feature columns: {table centres}: the table with a column
# cluster (1 … k, by first appearance), and each cluster's size and centre.
# Deterministic: k-means++ seeding from a fixed pseudo-random sequence.
proc ::vmdkit::features::_kmeans {call t cols k seed iterations progress} {
    lassign [_features $call $t $cols 0] names X ids
    set n [llength $X]
    if {$k < 1} { ::vmdkit::fail {FEATURES VALUE} $call "at least one cluster" }
    if {$k > $n} { ::vmdkit::fail {FEATURES VALUE} $call "[::vmdkit::table::_n $k cluster] for [::vmdkit::table::_n $n row]" }
    if {$iterations < 1} { ::vmdkit::fail {FEATURES VALUE} $call "at least one iteration" }
    set state [expr {($seed * 2654435761) % 4294967296}]
    set rnd [list apply {{sv} { upvar 1 $sv st; set st [expr {(1664525 * $st + 1013904223) % 4294967296}]; expr {$st / 4294967296.0} }}]
    set d2 [list apply {{a b} { set s 0.0; foreach x $a y $b { set s [expr {$s + ($x - $y) ** 2}] }; set s }}]
    # seeding: the first centre at random, then each far from those chosen
    # (each row's distance to its nearest centre kept up to date)
    set centres [list [lindex $X [expr {int([{*}$rnd state] * $n)}]]]
    set ds [lmap x $X { {*}$d2 $x [lindex $centres 0] }]
    while {[llength $centres] < $k} {
        set tot 0.0
        foreach v $ds { set tot [expr {$tot + $v}] }
        if {$tot <= 0} {
            # every row on a centre already: fewer distinct points than k
            ::vmdkit::fail {FEATURES VALUE} $call "the rows have fewer than $k distinct places: ask for fewer clusters"
        }
        set r [expr {[{*}$rnd state] * $tot}]
        set acc 0.0; set pick [expr {$n - 1}]
        set i 0
        foreach v $ds { set acc [expr {$acc + $v}]; if {$acc >= $r && $v > 0} { set pick $i; break }; incr i }
        set c [lindex $X $pick]
        lappend centres $c
        set ds [lmap v $ds x $X { expr {min($v, [{*}$d2 $x $c])} }]
    }
    set assign [lrepeat $n -1]
    for {set it 0} {$it < $iterations} {incr it} {
        set changed 0
        set i 0
        foreach x $X {
            set best 0; set bd Inf
            set j 0
            foreach c $centres { set dd [{*}$d2 $x $c]; if {$dd < $bd} { set bd $dd; set best $j }; incr j }
            if {[lindex $assign $i] != $best} { lset assign $i $best; set changed 1 }
            incr i
        }
        if {!$changed} break
        set new {}
        for {set j 0} {$j < $k} {incr j} {
            set members [lsearch -all -exact $assign $j]
            if {![llength $members]} { lappend new [lindex $centres $j]; continue }
            lappend new [::vmdkit::linalg::_means [lmap i $members { lindex $X $i }]]
        }
        set centres $new
    }
    # numbered by first appearance
    set num [dict create]
    foreach a $assign { if {![dict exists $num $a]} { dict set num $a [expr {[dict size $num] + 1}] } }
    set labels [lmap a $assign { dict get $num $a }]
    set rows {}
    dict for {a c} $num {
        lappend rows [list $c [llength [lsearch -all -exact $assign $a]] {*}[lindex $centres $a]]
    }
    list [::vmdkit::table::_with_column $call $t cluster $labels] [_from_rows [concat cluster size $names] [lsort -integer -index 0 $rows]]
}

package provide vmdkit::features 1.9.0
