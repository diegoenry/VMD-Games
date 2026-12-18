# vmdkit::linalg — small, exact-minded linear algebra for tables of
# features: matrices are lists of rows. Symmetric eigensolvers (every
# eigenvector, or only the k largest), Gram products, congruences, linear
# solves, Levenberg–Marquardt. Enough for principal components, TICA and
# VAMP on hundreds of features, in plain Tcl 8.6 and 9.
# From the first VMDFlow (LA in linalg.tcl), unchanged in its arithmetic:
# EISPACK's tred2 and tql2 (eigsym), LAPACK's dsytrd, dsterf, dstein and
# dormtr (eigtop). The public commands check what they are given (shapes,
# numbers made decimal) and call the procedures after them with "_", which
# the kit's own packages may call on matrices they built.
# docs/modules/linalg.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9

namespace eval ::vmdkit::linalg {
    # a vector of eigtop whose residual |A v − λ v| is above this share of
    # |A| sends eigtop to eigsym's answer (a guard, never seen to act)
    variable eigtop_tol 1e-9
    namespace export {[a-z]*}
    namespace ensemble create
}

#---------------------------------------------------------------------------
# What the public commands are given
#---------------------------------------------------------------------------

# A count and its noun, for messages: "1 value", "2 values".
proc ::vmdkit::linalg::_n {n noun} {
    if {$n == 1} { return "1 $noun" }
    return "$n ${noun}s"
}

# A vector of numbers, made decimal (010 is ten): its values.
proc ::vmdkit::linalg::_vector {call v {what "the vector"}} {
    if {[catch {llength $v}]} { ::vmdkit::fail {LINALG VALUE} $call "$what is not a list" }
    lmap x $v {
        if {![::vmdkit::num::isnum $x]} { ::vmdkit::fail {LINALG VALUE} $call "$what holds \"$x\", which is not a number" }
        ::vmdkit::num::dec $x
    }
}

# A matrix: rows of numbers, all as long (none: the empty matrix), made
# decimal. shape: any, square or symmetric.
proc ::vmdkit::linalg::_matrix {call A {shape any} {what "the matrix"}} {
    if {[catch {llength $A} n]} { ::vmdkit::fail {LINALG VALUE} $call "$what is not a list of rows" }
    set out {}
    set m ""
    set i 0
    foreach r $A {
        incr i
        if {[catch {llength $r} len]} { ::vmdkit::fail {LINALG VALUE} $call "row $i of $what is not a list" }
        if {$m eq ""} {
            set m $len
            if {!$m} { ::vmdkit::fail {LINALG VALUE} $call "row 1 of $what is empty" }
        } elseif {$len != $m} {
            ::vmdkit::fail {LINALG VALUE} $call "row $i of $what has $len values, row 1 $m"
        }
        lappend out [lmap x $r {
            if {![::vmdkit::num::isnum $x]} { ::vmdkit::fail {LINALG VALUE} $call "row $i of $what holds \"$x\", which is not a number" }
            ::vmdkit::num::dec $x
        }]
    }
    if {$shape in {square symmetric} && $n && $m != $n} {
        ::vmdkit::fail {LINALG VALUE} $call "$what is not square ($n rows of $m)"
    }
    if {$shape eq "symmetric" && $n} {
        set big [_largest $out]
        for {set i 0} {$i < $n} {incr i} {
            for {set j 0} {$j < $i} {incr j} {
                set a [lindex $out $i $j]; set b [lindex $out $j $i]
                if {abs($a - $b) > 1e-10 * $big} {
                    ::vmdkit::fail {LINALG VALUE} $call "$what is not symmetric (row [expr {$i + 1}], column [expr {$j + 1}] holds [::vmdkit::num::fmt $a], row [expr {$j + 1}], column [expr {$i + 1}] [::vmdkit::num::fmt $b])"
                }
            }
        }
    }
    return $out
}

# A whole number from min up.
proc ::vmdkit::linalg::_whole {call v what {min 0}} {
    if {[catch {::vmdkit::num::whole $v -min $min} w]} {
        ::vmdkit::fail {LINALG USAGE} $call "$what is a whole number of $min or more, not \"$v\""
    }
    return $w
}

# An error of the procedures below, named after the call made.
proc ::vmdkit::linalg::_named {call msg opts} {
    set code [dict get $opts -errorcode]
    if {[lrange $code 0 1] eq {VMDKIT LINALG}} { throw $code "$call: $msg" }
    return -options $opts $msg
}

#---------------------------------------------------------------------------
# The computations (from the first VMDFlow)
#---------------------------------------------------------------------------

proc ::vmdkit::linalg::_zeros {n m} { lrepeat $n [lrepeat $m 0.0] }
proc ::vmdkit::linalg::_identity {n} {
    set I [_zeros $n $n]
    for {set i 0} {$i < $n} {incr i} { lset I $i $i 1.0 }
    return $I
}
proc ::vmdkit::linalg::_transpose {A} {
    set n [llength $A]; set m [llength [lindex $A 0]]
    set T {}
    for {set j 0} {$j < $m} {incr j} { lappend T [lmap r $A { lindex $r $j }] }
    return $T
}
proc ::vmdkit::linalg::_matmul {A B} {
    set Bt [_transpose $B]
    lmap r $A { lmap c $Bt { _dot $r $c } }
}

# The mean of each column of rows X.
proc ::vmdkit::linalg::_means {X} {
    set n [llength $X]
    set m [lrepeat [llength [lindex $X 0]] 0.0]
    foreach r $X { set m [lmap a $m b $r { expr {$a + $b}}] }
    lmap a $m { expr {$a / $n} }
}

# Eigenvalues and eigenvectors of a symmetric matrix: {values vectors},
# values decreasing, vectors one list each, each with its largest component
# positive (a fixed sign). Householder reduction to tridiagonal form, then
# QL with implicit shifts (EISPACK's tred2 and tql2): O(n^3), stable, and
# as accurate for matrices of small entries as for large ones.
proc ::vmdkit::linalg::_eigsym {A {tick ""}} {
    set n [llength $A]
    if {$n == 0} { return {{} {}} }
    if {$n == 1} { return [list [list [lindex $A 0 0]] {{1.0}}] }
    # V: the matrix, flattened (row-major), made into the eigenvectors;
    # scaled by a power of two to entries near 1 (exact): entries of 1e-160
    # gave products below the smallest double, and eigenvalues 5e-4 off
    set two [_power_of_two [_largest $A]]
    set V {}
    foreach r $A { foreach x $r { lappend V [expr {double($x) / $two}] } }
    set d [lrepeat $n 0.0]; set e [lrepeat $n 0.0]
    for {set j 0} {$j < $n} {incr j} { lset d $j [lindex $V [expr {($n - 1) * $n + $j}]] }
    # tred2
    for {set i [expr {$n - 1}]} {$i > 0} {incr i -1} {
        if {$tick ne ""} { {*}$tick [expr {$n - $i}] [expr {2 * $n}] }
        set scale 0.0; set h 0.0
        for {set k 0} {$k < $i} {incr k} { set scale [expr {$scale + abs([lindex $d $k])}] }
        if {$scale == 0.0} {
            lset e $i [lindex $d [expr {$i - 1}]]
            for {set j 0} {$j < $i} {incr j} {
                lset d $j [lindex $V [expr {($i - 1) * $n + $j}]]
                lset V [expr {$i * $n + $j}] 0.0
                lset V [expr {$j * $n + $i}] 0.0
            }
        } else {
            for {set k 0} {$k < $i} {incr k} {
                set dk [expr {[lindex $d $k] / $scale}]
                lset d $k $dk
                set h [expr {$h + $dk * $dk}]
            }
            set f [lindex $d [expr {$i - 1}]]
            set g [expr {sqrt($h)}]
            if {$f > 0} { set g [expr {-$g}] }
            lset e $i [expr {$scale * $g}]
            set h [expr {$h - $f * $g}]
            lset d [expr {$i - 1}] [expr {$f - $g}]
            for {set j 0} {$j < $i} {incr j} { lset e $j 0.0 }
            for {set j 0} {$j < $i} {incr j} {
                set f [lindex $d $j]
                lset V [expr {$j * $n + $i}] $f
                set g [expr {[lindex $e $j] + [lindex $V [expr {$j * $n + $j}]] * $f}]
                for {set k [expr {$j + 1}]} {$k <= $i - 1} {incr k} {
                    set vkj [lindex $V [expr {$k * $n + $j}]]
                    set g [expr {$g + $vkj * [lindex $d $k]}]
                    lset e $k [expr {[lindex $e $k] + $vkj * $f}]
                }
                lset e $j $g
            }
            set f 0.0
            for {set j 0} {$j < $i} {incr j} {
                lset e $j [expr {[lindex $e $j] / $h}]
                set f [expr {$f + [lindex $e $j] * [lindex $d $j]}]
            }
            set hh [expr {$f / ($h + $h)}]
            for {set j 0} {$j < $i} {incr j} { lset e $j [expr {[lindex $e $j] - $hh * [lindex $d $j]}] }
            for {set j 0} {$j < $i} {incr j} {
                set f [lindex $d $j]; set g [lindex $e $j]
                for {set k $j} {$k <= $i - 1} {incr k} {
                    set idx [expr {$k * $n + $j}]
                    lset V $idx [expr {[lindex $V $idx] - ($f * [lindex $e $k] + $g * [lindex $d $k])}]
                }
                lset d $j [lindex $V [expr {($i - 1) * $n + $j}]]
                lset V [expr {$i * $n + $j}] 0.0
            }
        }
        lset d $i $h
    }
    for {set i 0} {$i < $n - 1} {incr i} {
        lset V [expr {($n - 1) * $n + $i}] [lindex $V [expr {$i * $n + $i}]]
        lset V [expr {$i * $n + $i}] 1.0
        set h [lindex $d [expr {$i + 1}]]
        if {$h != 0.0} {
            for {set k 0} {$k <= $i} {incr k} { lset d $k [expr {[lindex $V [expr {$k * $n + $i + 1}]] / $h}] }
            for {set j 0} {$j <= $i} {incr j} {
                set g 0.0
                for {set k 0} {$k <= $i} {incr k} { set g [expr {$g + [lindex $V [expr {$k * $n + $i + 1}]] * [lindex $V [expr {$k * $n + $j}]]}] }
                for {set k 0} {$k <= $i} {incr k} {
                    set idx [expr {$k * $n + $j}]
                    lset V $idx [expr {[lindex $V $idx] - $g * [lindex $d $k]}]
                }
            }
        }
        for {set k 0} {$k <= $i} {incr k} { lset V [expr {$k * $n + $i + 1}] 0.0 }
    }
    for {set j 0} {$j < $n} {incr j} {
        lset d $j [lindex $V [expr {($n - 1) * $n + $j}]]
        lset V [expr {($n - 1) * $n + $j}] 0.0
    }
    lset V [expr {($n - 1) * $n + $n - 1}] 1.0
    lset e 0 0.0
    # (the vectors as rows from here: each QL sweep's rotations applied a
    # row at a time, in tql2's order and arithmetic: the same numbers, a
    # third of the time)
    set Z {}
    for {set k 0} {$k < $n} {incr k} { lappend Z [lrange $V [expr {$k * $n}] [expr {$k * $n + $n - 1}]] }
    unset V
    # tql2
    for {set i 1} {$i < $n} {incr i} { lset e [expr {$i - 1}] [lindex $e $i] }
    lset e [expr {$n - 1}] 0.0
    set f 0.0; set tst1 0.0
    set eps 2.220446049250313e-16
    for {set l 0} {$l < $n} {incr l} {
        if {$tick ne ""} { {*}$tick [expr {$n + $l}] [expr {2 * $n}] }
        set tst1 [expr {max($tst1, abs([lindex $d $l]) + abs([lindex $e $l]))}]
        set m $l
        while {$m < $n} {
            if {abs([lindex $e $m]) <= $eps * $tst1} break
            incr m
        }
        if {$m == $n} { set m [expr {$n - 1}] }
        if {$m > $l} {
            set iter 0
            while 1 {
                if {[incr iter] > 60} { throw {VMDKIT LINALG STATE} "the eigenvalues did not converge" }
                set g [lindex $d $l]
                set p [expr {([lindex $d [expr {$l + 1}]] - $g) / (2.0 * [lindex $e $l])}]
                set r [expr {hypot($p, 1.0)}]
                if {$p < 0} { set r [expr {-$r}] }
                lset d $l [expr {[lindex $e $l] / ($p + $r)}]
                lset d [expr {$l + 1}] [expr {[lindex $e $l] * ($p + $r)}]
                set dl1 [lindex $d [expr {$l + 1}]]
                set h [expr {$g - [lindex $d $l]}]
                for {set i [expr {$l + 2}]} {$i < $n} {incr i} { lset d $i [expr {[lindex $d $i] - $h}] }
                set f [expr {$f + $h}]
                set p [lindex $d $m]
                set c 1.0; set c2 $c; set c3 $c
                set el1 [lindex $e [expr {$l + 1}]]
                set s 0.0; set s2 0.0
                set cs {}; set ss {}
                for {set i [expr {$m - 1}]} {$i >= $l} {incr i -1} {
                    set c3 $c2; set c2 $c; set s2 $s
                    set g [expr {$c * [lindex $e $i]}]
                    set h [expr {$c * $p}]
                    set r [expr {hypot($p, [lindex $e $i])}]
                    lset e [expr {$i + 1}] [expr {$s * $r}]
                    set s [expr {[lindex $e $i] / $r}]
                    set c [expr {$p / $r}]
                    set p [expr {$c * [lindex $d $i] - $s * $g}]
                    lset d [expr {$i + 1}] [expr {$h + $s * ($c * $g + $s * [lindex $d $i])}]
                    lappend cs $c; lappend ss $s
                }
                set Z [_rotate_rows $Z $l $m $cs $ss]
                set p [expr {-$s * $s2 * $c3 * $el1 * [lindex $e $l] / $dl1}]
                lset e $l [expr {$s * $p}]
                lset d $l [expr {$c * $p}]
                if {abs([lindex $e $l]) <= $eps * $tst1} break
            }
        }
        lset d $l [expr {[lindex $d $l] + $f}]
        lset e $l 0.0
    }
    # values decreasing; vectors (columns of Z) with their largest component positive
    set pairs {}
    set j 0
    foreach vec [_transpose $Z] {
        set big 0.0
        foreach x $vec { if {abs($x) > abs($big) * (1 + 1e-12) + 1e-300} { set big $x } }
        if {$big < 0} { set vec [lmap x $vec { expr {-$x} }] }
        lappend pairs [list [lindex $d $j] $vec]
        incr j
    }
    set pairs [lsort -real -decreasing -index 0 $pairs]
    list [lmap p $pairs { expr {[lindex $p 0] * $two} }] [lmap p $pairs { lindex $p 1 }]
}

# eigsym's vectors (rows) after one QL sweep: the rotations (c, s) of
# columns i and i + 1, for i = m − 1 down to l, each row in one pass
# (tql2's arithmetic, element by element).
proc ::vmdkit::linalg::_rotate_rows {Z l m cs ss} {
    set before [expr {$l - 1}]; set after [expr {$m + 1}]
    lmap row $Z {
        set seg [lrange $row $l $m]
        set cur [lindex $seg end]
        set out {}
        foreach x [lreverse [lrange $seg 0 end-1]] c $cs s $ss {
            lappend out [expr {$s * $x + $c * $cur}]
            set cur [expr {$c * $x - $s * $cur}]
        }
        lappend out $cur
        concat [lrange $row 0 $before] [lreverse $out] [lrange $row $after end]
    }
}

# The largest |entry| of A; the power of two nearest a number (1 for 0):
# dividing by it is exact.
proc ::vmdkit::linalg::_largest {A} {
    set big 0.0
    foreach r $A { foreach x $r { if {abs($x) > $big} { set big [expr {abs($x)}] } } }
    return $big
}
proc ::vmdkit::linalg::_power_of_two {x} {
    if {$x == 0.0} { return 1.0 }
    expr {2.0 ** round(log($x) / log(2.0))}
}

# Every eigenvalue of a symmetric matrix, and the eigenvectors of the k
# largest only: {values vectors}, values decreasing, k vectors as eigsym
# gives them (unit length, largest component positive). Householder
# reduction to tridiagonal form keeping the reflections (not their matrix),
# the eigenvalues by QL, each vector by inverse iteration on the
# tridiagonal matrix (close eigenvalues' vectors kept orthogonal), taken
# back through the reflections: LAPACK's dsytrd, dsterf, dstein and
# dormtr. About a tenth of eigsym's work: eigsym forms every vector. A
# vector whose residual |A v − λ v| is more than eigtop_tol of |A| (never
# seen; a guard): eigsym's answer instead.
proc ::vmdkit::linalg::_eigtop {A k {tick ""}} {
    set n [llength $A]
    set k [expr {max(0, min($k, $n))}]
    if {$n <= 2} {
        lassign [_eigsym $A] vals vecs
        return [list $vals [lrange $vecs 0 [expr {$k - 1}]]]
    }
    # entries scaled near 1, by a power of two (exact; no underflow in the
    # reflections)
    set big [_largest $A]
    if {$big == 0.0} { return [list [lrepeat $n 0.0] [lrange [_identity $n] 0 [expr {$k - 1}]]] }
    set big [_power_of_two $big]
    set B [lmap r $A { lmap x $r { expr {double($x) / $big} } }]
    lassign [_tridiag $B $tick] d e H
    set vals [lsort -real -decreasing [_tql $d $e]]
    if {[catch {_top_vectors $B $d $e $H $vals $k} vecs]} {
        # (the guard: every vector formed, as eigsym does)
        lassign [_eigsym $A] vals vecs
        return [list $vals [lrange $vecs 0 [expr {$k - 1}]]]
    }
    list [lmap v $vals { expr {$v * $big} }] $vecs
}

# Householder reduction of a symmetric matrix (rows, full) to tridiagonal
# form: {d e H}: the diagonal, the off-diagonal (e(i) joins i and i + 1;
# the last 0) and the reflections, H(j) = {tau u} acting on entries j + 1 …
# ({} where the column was reduced already). tick: given (work done, work).
proc ::vmdkit::linalg::_tridiag {A tick} {
    set n [llength $A]
    set d {}; set e {}; set H {}
    set work [expr {double($n) ** 3}]
    for {set j 0} {$j < $n - 2} {incr j} {
        if {$tick ne ""} { {*}$tick [expr {$work - double($n - $j) ** 3}] $work }
        set row0 [lindex $A 0]
        lappend d [lindex $row0 0]
        set alpha [lindex $row0 1]
        set rest [lrange $row0 2 end]
        set B [lmap r [lrange $A 1 end] { lrange $r 1 end }]
        set xn [_dot $rest $rest]
        if {$xn == 0.0} {
            lappend e $alpha; lappend H {}
        } else {
            # H x = beta e1, H = I − tau u uᵀ, u(0) = 1
            set beta [expr {sqrt($alpha * $alpha + $xn)}]
            if {$alpha > 0} { set beta [expr {-$beta}] }
            set tau [expr {($beta - $alpha) / $beta}]
            set f [expr {1.0 / ($alpha - $beta)}]
            set u [concat 1.0 [lmap x $rest { expr {$x * $f} }]]
            lappend e $beta
            # B ← H B H = B − u wᵀ − w uᵀ, w = p − (tau/2)(pᵀu) u, p = tau B u
            set p [lmap r $B { expr {$tau * [_dot $r $u]} }]
            set c [expr {-0.5 * $tau * [_dot $p $u]}]
            set w [lmap x $p y $u { expr {$x + $c * $y} }]
            set B [lmap r $B ui $u wi $w { lmap a $r x $u y $w { expr {$a - $ui * $y - $wi * $x} } }]
            lappend H [list $tau $u]
        }
        set A $B
    }
    if {$n >= 2} {
        lappend d [lindex $A 0 0] [lindex $A 1 1]
        lappend e [lindex $A 0 1] 0.0
    } else {
        lappend d [lindex $A 0 0]; lappend e 0.0
    }
    list $d $e $H
}

# The eigenvalues of the tridiagonal matrix (d, e): QL with implicit shifts,
# no vectors (EISPACK's tql1; eigsym's tql2 without its rotations). Unsorted.
proc ::vmdkit::linalg::_tql {d e} {
    set n [llength $d]
    set f 0.0; set tst1 0.0
    set eps 2.220446049250313e-16
    for {set l 0} {$l < $n} {incr l} {
        set tst1 [expr {max($tst1, abs([lindex $d $l]) + abs([lindex $e $l]))}]
        set m $l
        while {$m < $n} {
            if {abs([lindex $e $m]) <= $eps * $tst1} break
            incr m
        }
        if {$m == $n} { set m [expr {$n - 1}] }
        if {$m > $l} {
            set iter 0
            while 1 {
                if {[incr iter] > 60} { throw {VMDKIT LINALG STATE} "the eigenvalues did not converge" }
                set g [lindex $d $l]
                set p [expr {([lindex $d [expr {$l + 1}]] - $g) / (2.0 * [lindex $e $l])}]
                set r [expr {hypot($p, 1.0)}]
                if {$p < 0} { set r [expr {-$r}] }
                lset d $l [expr {[lindex $e $l] / ($p + $r)}]
                lset d [expr {$l + 1}] [expr {[lindex $e $l] * ($p + $r)}]
                set dl1 [lindex $d [expr {$l + 1}]]
                set h [expr {$g - [lindex $d $l]}]
                for {set i [expr {$l + 2}]} {$i < $n} {incr i} { lset d $i [expr {[lindex $d $i] - $h}] }
                set f [expr {$f + $h}]
                set p [lindex $d $m]
                set c 1.0; set c2 $c; set c3 $c
                set el1 [lindex $e [expr {$l + 1}]]
                set s 0.0; set s2 0.0
                for {set i [expr {$m - 1}]} {$i >= $l} {incr i -1} {
                    set c3 $c2; set c2 $c; set s2 $s
                    set g [expr {$c * [lindex $e $i]}]
                    set h [expr {$c * $p}]
                    set r [expr {hypot($p, [lindex $e $i])}]
                    lset e [expr {$i + 1}] [expr {$s * $r}]
                    set s [expr {[lindex $e $i] / $r}]
                    set c [expr {$p / $r}]
                    set p [expr {$c * [lindex $d $i] - $s * $g}]
                    lset d [expr {$i + 1}] [expr {$h + $s * ($c * $g + $s * [lindex $d $i])}]
                }
                set p [expr {-$s * $s2 * $c3 * $el1 * [lindex $e $l] / $dl1}]
                lset e $l [expr {$s * $p}]
                lset d $l [expr {$c * $p}]
                if {abs([lindex $e $l]) <= $eps * $tst1} break
            }
        }
        lset d $l [expr {[lindex $d $l] + $f}]
        lset e $l 0.0
    }
    return $d
}

# The eigenvectors of B (scaled, its tridiagonal form d, e, H) for the k
# largest of vals: inverse iteration on T − σI (LU with row exchanges),
# a vector orthogonal to those of eigenvalues within 1e-3 |T| before it
# (Gram–Schmidt, as dstein), then back through the reflections. An error
# when a vector is not one to round-off (eigtop then forms them all).
proc ::vmdkit::linalg::_top_vectors {B d e H vals k} {
    variable eigtop_tol
    set n [llength $d]
    set eps 2.220446049250313e-16
    set tn 0.0; set ep 0.0
    foreach di $d ei $e { set tn [expr {max($tn, abs($di) + abs($ei) + $ep)}]; set ep [expr {abs($ei)}] }
    set state 12345
    set out {}; set group {}; set prev 0.0; set sig 0.0
    for {set j 0} {$j < $k} {incr j} {
        set lam [lindex $vals $j]
        if {$j == 0 || $prev - $lam > 1e-3 * $tn} {
            set group {}; set sig $lam
        } else {
            # (shifts kept apart, as dstein: each a different singular system)
            set sig [expr {min($lam, $sig - 10 * $eps * max(abs($lam), $tn))}]
        }
        set prev $lam
        set y [_inverse_iteration $d $e $sig $lam $tn $group state]
        lappend group $y
        set v [_reflect_back $H $y]
        set len [expr {sqrt([_dot $v $v])}]
        set v [lmap x $v { expr {$x / $len} }]
        set r [lmap row $B x $v { expr {[_dot $row $v] - $lam * $x} }]
        if {!(sqrt([_dot $r $r]) <= $eigtop_tol * $tn)} { error "eigenvector $j not right to round-off" }
        set big 0.0
        foreach x $v { if {abs($x) > abs($big) * (1 + 1e-12) + 1e-300} { set big $x } }
        if {$big < 0} { set v [lmap x $v { expr {-$x} }] }
        lappend out $v
    }
    return $out
}

# A unit eigenvector of the tridiagonal (d, e) for the eigenvalue lam, by
# inverse iteration with the shift sig, orthogonal to the vectors of group.
proc ::vmdkit::linalg::_inverse_iteration {d e sig lam tn group statevar} {
    upvar 1 $statevar state
    set n [llength $d]
    set eps 2.220446049250313e-16
    set tiny [expr {$eps * $tn}]
    # T − σI = P L U (dgttrf): a diagonal, two above it, the multipliers
    set a [lmap x $d { expr {$x - $sig} }]
    set du [lrange $e 0 end-1]; set dl $du
    set du2 [lrepeat [expr {max(0, $n - 2)}] 0.0]
    set swap [lrepeat $n 0]
    for {set i 0} {$i < $n - 1} {incr i} {
        set ai [lindex $a $i]; set li [lindex $dl $i]
        if {abs($ai) >= abs($li)} {
            if {$ai != 0.0} { set fct [expr {$li / $ai}] } else { set fct 0.0 }
            lset dl $i $fct
            lset a [expr {$i + 1}] [expr {[lindex $a [expr {$i + 1}]] - $fct * [lindex $du $i]}]
        } else {
            set fct [expr {$ai / $li}]
            lset a $i $li; lset dl $i $fct
            set t [lindex $du $i]
            lset du $i [lindex $a [expr {$i + 1}]]
            lset a [expr {$i + 1}] [expr {$t - $fct * [lindex $a [expr {$i + 1}]]}]
            if {$i < $n - 2} {
                lset du2 $i [lindex $du [expr {$i + 1}]]
                lset du [expr {$i + 1}] [expr {-$fct * [lindex $du [expr {$i + 1}]]}]
            }
            lset swap $i 1
        }
    }
    # (a pivot of round-off: the size of round-off, its sign kept)
    set a [lmap x $a {
        if {abs($x) < $tiny} { if {$x < 0} { expr {-$tiny} } else { set tiny } } else { set x }
    }]
    # a start from a fixed pseudo-random sequence
    set x {}
    for {set i 0} {$i < $n} {incr i} {
        set state [expr {(1664525 * $state + 1013904223) % 4294967296}]
        lappend x [expr {2.0 * $state / 4294967296.0 - 1.0}]
    }
    set ok 0
    for {set it 0} {$it < 8} {incr it} {
        # (scaled first: a solve with pivots of round-off grows the vector by 1/eps)
        set m 0.0
        foreach v $x { if {abs($v) > $m} { set m [expr {abs($v)}] } }
        set x [lmap v $x { expr {$v / $m * $eps} }]
        for {set i 0} {$i < $n - 1} {incr i} {
            if {[lindex $swap $i]} {
                set t [lindex $x $i]
                lset x $i [lindex $x [expr {$i + 1}]]
                lset x [expr {$i + 1}] [expr {$t - [lindex $dl $i] * [lindex $x $i]}]
            } else {
                lset x [expr {$i + 1}] [expr {[lindex $x [expr {$i + 1}]] - [lindex $dl $i] * [lindex $x $i]}]
            }
        }
        set i [expr {$n - 1}]
        lset x $i [expr {[lindex $x $i] / [lindex $a $i]}]
        if {$n > 1} {
            incr i -1
            lset x $i [expr {([lindex $x $i] - [lindex $du $i] * [lindex $x [expr {$i + 1}]]) / [lindex $a $i]}]
        }
        for {set i [expr {$n - 3}]} {$i >= 0} {incr i -1} {
            lset x $i [expr {([lindex $x $i] - [lindex $du $i] * [lindex $x [expr {$i + 1}]] - [lindex $du2 $i] * [lindex $x [expr {$i + 2}]]) / [lindex $a $i]}]
        }
        foreach g $group {
            set c [_dot $x $g]
            set x [lmap v $x w $g { expr {$v - $c * $w} }]
        }
        set len [expr {sqrt([_dot $x $x])}]
        set x [lmap v $x { expr {$v / $len} }]
        # |T x − λ x|, the stop
        set res 0.0; set xp 0.0; set ep 0.0
        foreach di $d ei $e xi $x xn [concat [lrange $x 1 end] 0.0] {
            set res [expr {max($res, abs($ep * $xp + ($di - $lam) * $xi + $ei * $xn))}]
            set xp $xi; set ep $ei
        }
        if {$res <= 4 * $n * $eps * $tn} { if {[incr ok] > 1} break }
    }
    return $x
}

# A vector of T's basis taken back to the matrix's: H(0) H(1) … y.
proc ::vmdkit::linalg::_reflect_back {H y} {
    for {set j [expr {[llength $H] - 1}]} {$j >= 0} {incr j -1} {
        set h [lindex $H $j]
        if {![llength $h]} continue
        lassign $h tau u
        set sub [lrange $y [expr {$j + 1}] end]
        set f [expr {$tau * [_dot $u $sub]}]
        set y [concat [lrange $y 0 $j] [lmap a $sub b $u { expr {$a - $f * $b} }]]
    }
    return $y
}

# a · b. Eight at a time (a quarter faster in Tcl), summed in the same
# order as one at a time: the same number to the last bit.
proc ::vmdkit::linalg::_dot {a b} {
    set s 0.0
    set q [expr {[llength $a] & ~7}]
    if {$q} {
        foreach {x1 x2 x3 x4 x5 x6 x7 x8} [lrange $a 0 [expr {$q - 1}]] {y1 y2 y3 y4 y5 y6 y7 y8} [lrange $b 0 [expr {$q - 1}]] {
            set s [expr {$s + $x1 * $y1 + $x2 * $y2 + $x3 * $y3 + $x4 * $y4 + $x5 * $y5 + $x6 * $y6 + $x7 * $y7 + $x8 * $y8}]
        }
    }
    foreach x [lrange $a $q end] y [lrange $b $q end] { set s [expr {$s + $x * $y}] }
    return $s
}

# R Rᵀ: every pair of rows' dot product, each pair once (the matrix is
# symmetric). tick: given (work done, work) as it goes.
proc ::vmdkit::linalg::_gram {R {tick ""}} {
    set n [llength $R]
    set work [expr {$n * ($n + 1) / 2.0}]
    set U {}; set i 0; set done 0
    foreach a $R {
        if {$tick ne ""} { {*}$tick $done $work }
        lappend U [lmap b [lrange $R $i end] { _dot $a $b }]
        incr done [expr {$n - $i}]
        incr i
    }
    _mirror $U
}

# R Sᵀ + S Rᵀ (R and S rows of the same lengths): r_i · s_j + s_i · r_j,
# each pair once (the matrix is symmetric). tick as gram's.
proc ::vmdkit::linalg::_gram2 {R S {tick ""}} {
    set n [llength $R]
    set work [expr {$n * ($n + 1) / 2.0}]
    set U {}; set i 0; set done 0
    foreach a $R b $S {
        if {$tick ne ""} { {*}$tick $done $work }
        lappend U [lmap c [lrange $R $i end] e [lrange $S $i end] { expr {[_dot $a $e] + [_dot $b $c]} }]
        incr done [expr {$n - $i}]
        incr i
    }
    _mirror $U
}

# R Sᵀ (rows of R and S of the same length): r_i · s_j, every pair (not
# symmetric). tick as gram's.
proc ::vmdkit::linalg::_cross {R S {tick ""}} {
    set n [llength $R]
    set U {}; set i 0
    foreach a $R {
        if {$tick ne ""} { {*}$tick $i $n }
        lappend U [lmap b $S { _dot $a $b }]
        incr i
    }
    return $U
}

# W C Wᵀ for a symmetric C (rows of W as long as C): each pair once.
proc ::vmdkit::linalg::_congruent {W C {tick ""}} {
    set n [llength $W]
    # (C symmetric: its rows are its columns)
    set P [lmap w $W { lmap c $C { _dot $w $c } }]
    set U {}; set i 0
    foreach p $P {
        if {$tick ne ""} { {*}$tick $i $n }
        lappend U [lmap w [lrange $W $i end] { _dot $p $w }]
        incr i
    }
    _mirror $U
}

# A symmetric matrix from its upper triangle, row i holding columns i …
proc ::vmdkit::linalg::_mirror {U} {
    set n [llength $U]
    set G {}
    for {set i 0} {$i < $n} {incr i} {
        set row {}
        for {set j 0} {$j < $i} {incr j} { lappend row [lindex $U $j [expr {$i - $j}]] }
        lappend G [concat $row [lindex $U $i]]
    }
    return $G
}

# The solution of A x = b (A square), by Gaussian elimination with partial
# pivoting; an error when A is singular (a pivot below 1e-14 of the largest
# entry: as good as singular) or b does not fit.
proc ::vmdkit::linalg::_solve {A b} {
    set n [llength $A]
    if {[llength $b] != $n} { throw {VMDKIT LINALG VALUE} "the matrix has [_n $n row] and the vector [_n [llength $b] value]" }
    set M {}
    set scale 0.0
    foreach r $A v $b {
        if {[llength $r] != $n} { throw {VMDKIT LINALG VALUE} "the matrix is not square" }
        # (as doubles: whole numbers would divide as whole numbers)
        set row [lmap x $r { expr {double($x)} }]
        foreach x $row { set scale [expr {max($scale, abs($x))}] }
        lappend M [concat $row [list [expr {double($v)}]]]
    }
    for {set c 0} {$c < $n} {incr c} {
        set p $c; set big [expr {abs([lindex $M $c $c])}]
        for {set r [expr {$c + 1}]} {$r < $n} {incr r} {
            if {abs([lindex $M $r $c]) > $big} { set p $r; set big [expr {abs([lindex $M $r $c])}] }
        }
        if {$big == 0.0 || $big <= 1e-14 * $scale} { throw {VMDKIT LINALG VALUE} "the matrix is singular" }
        if {$p != $c} { set t [lindex $M $p]; lset M $p [lindex $M $c]; lset M $c $t }
        set piv [lindex $M $c $c]
        for {set r [expr {$c + 1}]} {$r < $n} {incr r} {
            set f [expr {[lindex $M $r $c] / $piv}]
            if {$f == 0.0} continue
            for {set k $c} {$k <= $n} {incr k} { lset M $r $k [expr {[lindex $M $r $k] - $f * [lindex $M $c $k]}] }
        }
    }
    set x [lrepeat $n 0.0]
    for {set r [expr {$n - 1}]} {$r >= 0} {incr r -1} {
        set s [lindex $M $r $n]
        for {set k [expr {$r + 1}]} {$k < $n} {incr k} { set s [expr {$s - [lindex $M $r $k] * [lindex $x $k]}] }
        lset x $r [expr {$s / [lindex $M $r $r]}]
    }
    return $x
}
# The inverse of a square matrix (solved column by column).
proc ::vmdkit::linalg::_inverse {A} {
    set n [llength $A]
    set cols {}
    for {set j 0} {$j < $n} {incr j} {
        set e [lrepeat $n 0.0]; lset e $j 1.0
        lappend cols [_solve $A $e]
    }
    _transpose $cols
}

# Least squares of a model with parameters p (Levenberg–Marquardt): f is a
# command prefix called with (p x) giving the model at x; returns a dict
# {p rss jtj converged} at the minimum (JtJ for the parameters' covariance:
# rss/(n−m) (JtJ)⁻¹; converged 0 when 2000 steps did not get there).
proc ::vmdkit::linalg::_levmar {f p xs ys {tick ""}} {
    set m [llength $p]; set n [llength $xs]
    set rss [_rss $f $p $xs $ys]
    set lam 1e-3
    set converged 0
    for {set it 0} {$it < 2000} {incr it} {
        if {$tick ne ""} { {*}$tick $it 2000 }
        lassign [_normal $f $p $xs $ys] A g
        set done 0
        while 1 {
            set B $A
            for {set j 0} {$j < $m} {incr j} { lset B $j $j [expr {[lindex $A $j $j] * (1.0 + $lam) + 1e-300}] }
            # (no better point however short the step: at the minimum, to the numbers' precision)
            if {[catch {_solve $B $g} d]} { set lam [expr {$lam * 10}]; if {$lam > 1e16} { set done 1; break }; continue }
            set q [lmap a $p b $d { expr {$a + $b} }]
            if {[catch {_rss $f $q $xs $ys} r] || $r != $r} { set r Inf }
            if {$r <= $rss} {
                set small [expr {$rss - $r <= 1e-15 * max($rss, 1e-300)}]
                set p $q; set rss $r
                set lam [expr {max($lam / 10.0, 1e-15)}]
                set step 0.0
                foreach v $d { set step [expr {max($step, abs($v))}] }
                if {$small || $step < 1e-13} { set done 1 }
                break
            }
            set lam [expr {$lam * 10}]
            if {$lam > 1e16} { set done 1; break }
            if {$tick ne ""} { {*}$tick $it 2000 }
        }
        if {$done} { set converged 1; break }
    }
    dict create p $p rss $rss jtj [lindex [_normal $f $p $xs $ys] 0] converged $converged
}
proc ::vmdkit::linalg::_rss {f p xs ys} {
    set s 0.0
    foreach x $xs y $ys { set s [expr {$s + ($y - [{*}$f $p $x]) ** 2}] }
    return $s
}
# JᵀJ and Jᵀ(y − f), J by central differences.
proc ::vmdkit::linalg::_normal {f p xs ys} {
    set m [llength $p]
    set J {}
    foreach x $xs {
        set row {}
        for {set j 0} {$j < $m} {incr j} {
            set h [expr {1e-6 * max(1.0, abs([lindex $p $j]))}]
            set a $p; lset a $j [expr {[lindex $p $j] + $h}]
            set b $p; lset b $j [expr {[lindex $p $j] - $h}]
            lappend row [expr {([{*}$f $a $x] - [{*}$f $b $x]) / (2 * $h)}]
        }
        lappend J $row
    }
    set A {}; set g {}
    for {set i 0} {$i < $m} {incr i} {
        set r {}
        for {set j 0} {$j < $m} {incr j} {
            set s 0.0
            foreach row $J { set s [expr {$s + [lindex $row $i] * [lindex $row $j]}] }
            lappend r $s
        }
        lappend A $r
        set s 0.0
        foreach row $J x $xs y $ys { set s [expr {$s + [lindex $row $i] * ($y - [{*}$f $p $x])}] }
        lappend g $s
    }
    list $A $g
}

#---------------------------------------------------------------------------
# The public commands
#---------------------------------------------------------------------------

proc ::vmdkit::linalg::zeros {n m} {
    set call "vmdkit linalg zeros"
    _zeros [_whole $call $n "the number of rows"] [_whole $call $m "the number of columns"]
}

proc ::vmdkit::linalg::identity {n} {
    _identity [_whole "vmdkit linalg identity" $n "the size"]
}

proc ::vmdkit::linalg::transpose {A} {
    set A [_matrix "vmdkit linalg transpose" $A]
    if {![llength $A]} { return {} }
    _transpose $A
}

proc ::vmdkit::linalg::matmul {A B} {
    set call "vmdkit linalg matmul"
    set A [_matrix $call $A any "the first matrix"]
    set B [_matrix $call $B any "the second matrix"]
    if {![llength $A] || ![llength $B]} { ::vmdkit::fail {LINALG VALUE} $call "a matrix is empty" }
    if {[llength [lindex $A 0]] != [llength $B]} {
        ::vmdkit::fail {LINALG VALUE} $call "the first matrix has [llength [lindex $A 0]] columns, the second [llength $B] rows"
    }
    _matmul $A $B
}

proc ::vmdkit::linalg::dot {a b} {
    set call "vmdkit linalg dot"
    set a [_vector $call $a "the first vector"]
    set b [_vector $call $b "the second vector"]
    if {[llength $a] != [llength $b]} { ::vmdkit::fail {LINALG VALUE} $call "the vectors have [_n [llength $a] value] and [_n [llength $b] value]" }
    _dot $a $b
}

proc ::vmdkit::linalg::means {X} {
    set call "vmdkit linalg means"
    set X [_matrix $call $X any "the rows"]
    if {![llength $X]} { ::vmdkit::fail {LINALG VALUE} $call "there are no rows" }
    _means $X
}

proc ::vmdkit::linalg::eigsym {A args} {
    set call "vmdkit linalg eigsym"
    set o [::vmdkit::opts LINALG $call {-progress ""} $args]
    set A [_matrix $call $A symmetric]
    try {
        return [_eigsym $A [dict get $o -progress]]
    } on error {msg opts} { _named $call $msg $opts }
}

proc ::vmdkit::linalg::eigtop {A k args} {
    set call "vmdkit linalg eigtop"
    set o [::vmdkit::opts LINALG $call {-progress ""} $args]
    set A [_matrix $call $A symmetric]
    set k [_whole $call $k "the number of vectors"]
    try {
        return [_eigtop $A $k [dict get $o -progress]]
    } on error {msg opts} { _named $call $msg $opts }
}

proc ::vmdkit::linalg::gram {R args} {
    set call "vmdkit linalg gram"
    set o [::vmdkit::opts LINALG $call {-progress ""} $args]
    set R [_matrix $call $R any "the rows"]
    if {![llength $R]} { return {} }
    _gram $R [dict get $o -progress]
}

proc ::vmdkit::linalg::gram2 {R S args} {
    set call "vmdkit linalg gram2"
    set o [::vmdkit::opts LINALG $call {-progress ""} $args]
    set R [_matrix $call $R any "the first rows"]
    set S [_matrix $call $S any "the second rows"]
    if {[llength $R] != [llength $S] || ([llength $R] && [llength [lindex $R 0]] != [llength [lindex $S 0]])} {
        ::vmdkit::fail {LINALG VALUE} $call "the two sets of rows differ in shape"
    }
    if {![llength $R]} { return {} }
    _gram2 $R $S [dict get $o -progress]
}

proc ::vmdkit::linalg::cross {R S args} {
    set call "vmdkit linalg cross"
    set o [::vmdkit::opts LINALG $call {-progress ""} $args]
    set R [_matrix $call $R any "the first rows"]
    set S [_matrix $call $S any "the second rows"]
    if {[llength $R] && [llength $S] && [llength [lindex $R 0]] != [llength [lindex $S 0]]} {
        ::vmdkit::fail {LINALG VALUE} $call "the rows have [_n [llength [lindex $R 0]] value] and [_n [llength [lindex $S 0]] value]"
    }
    if {![llength $R] || ![llength $S]} { return {} }
    _cross $R $S [dict get $o -progress]
}

proc ::vmdkit::linalg::congruent {W C args} {
    set call "vmdkit linalg congruent"
    set o [::vmdkit::opts LINALG $call {-progress ""} $args]
    set C [_matrix $call $C symmetric "the symmetric matrix"]
    set W [_matrix $call $W any "the rows"]
    if {![llength $W] || ![llength $C]} { ::vmdkit::fail {LINALG VALUE} $call "a matrix is empty" }
    if {[llength [lindex $W 0]] != [llength $C]} {
        ::vmdkit::fail {LINALG VALUE} $call "the rows have [_n [llength [lindex $W 0]] value], the symmetric matrix [_n [llength $C] row]"
    }
    _congruent $W $C [dict get $o -progress]
}

proc ::vmdkit::linalg::solve {A b} {
    set call "vmdkit linalg solve"
    set A [_matrix $call $A square]
    set b [_vector $call $b]
    if {![llength $A]} { ::vmdkit::fail {LINALG VALUE} $call "the matrix is empty" }
    try {
        return [_solve $A $b]
    } on error {msg opts} { _named $call $msg $opts }
}

proc ::vmdkit::linalg::inverse {A} {
    set call "vmdkit linalg inverse"
    set A [_matrix $call $A square]
    if {![llength $A]} { ::vmdkit::fail {LINALG VALUE} $call "the matrix is empty" }
    try {
        return [_inverse $A]
    } on error {msg opts} { _named $call $msg $opts }
}

proc ::vmdkit::linalg::levmar {model p xs ys args} {
    set call "vmdkit linalg levmar"
    set o [::vmdkit::opts LINALG $call {-progress ""} $args]
    if {$model eq ""} { ::vmdkit::fail {LINALG USAGE} $call "give the model, a command prefix called with (p x)" }
    set p [_vector $call $p "the parameters"]
    if {![llength $p]} { ::vmdkit::fail {LINALG USAGE} $call "give at least one parameter" }
    set ys [_vector $call $ys "the values"]
    if {[catch {llength $xs} nx] || $nx != [llength $ys]} {
        ::vmdkit::fail {LINALG VALUE} $call "give one x for each value ([_n [llength $ys] value])"
    }
    if {[llength $ys] < [llength $p]} {
        ::vmdkit::fail {LINALG VALUE} $call "[_n [llength $ys] value] cannot fit [_n [llength $p] parameter]"
    }
    try {
        return [_levmar $model $p $xs $ys [dict get $o -progress]]
    } on error {msg opts} { _named $call $msg $opts }
}

proc ::vmdkit::linalg::power_of_two {x} {
    if {![::vmdkit::num::isnum $x]} { ::vmdkit::fail {LINALG VALUE} "vmdkit linalg power_of_two" "\"$x\" is not a number" }
    _power_of_two [expr {abs(double([::vmdkit::num::dec $x]))}]
}

package provide vmdkit::linalg 1.9.0
