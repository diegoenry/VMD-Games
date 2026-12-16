# Two small shells made by hand, for the tests: an icosahedron's 12 corners (T = 1,
# every capsomer a ring of five), and with its 20 faces' centres (T = 3: 12 rings of
# five among 20 of six).

namespace eval ::vatest {}

# {centres sizes}
proc ::vatest::t1 {{r 100.0}} {
    set g [expr {(1 + sqrt(5)) / 2}]
    set k [expr {$r / sqrt(1 + $g * $g)}]
    set out {}
    foreach a {1 -1} { foreach b {1 -1} {
        lappend out [list 0.0 [expr {$a * $k}] [expr {$b * $g * $k}]]
        lappend out [list [expr {$a * $k}] [expr {$b * $g * $k}] 0.0]
        lappend out [list [expr {$b * $g * $k}] 0.0 [expr {$a * $k}]]
    } }
    list $out [lrepeat 12 5]
}

proc ::vatest::t3 {{r 100.0}} {
    lassign [t1 $r] corners
    set side [expr {$r * 1.05146}]
    set out $corners
    for {set i 0} {$i < 12} {incr i} { for {set j [expr {$i + 1}]} {$j < 12} {incr j} { for {set k [expr {$j + 1}]} {$k < 12} {incr k} {
        lassign [lindex $corners $i] a b c; lassign [lindex $corners $j] d e f; lassign [lindex $corners $k] g h l
        if {hypot(hypot($a - $d, $b - $e), $c - $f) > 1.1 * $side} continue
        if {hypot(hypot($a - $g, $b - $h), $c - $l) > 1.1 * $side} continue
        if {hypot(hypot($d - $g, $e - $h), $f - $l) > 1.1 * $side} continue
        set x [expr {$a + $d + $g}]; set y [expr {$b + $e + $h}]; set z [expr {$c + $f + $l}]
        set s [expr {$r / sqrt($x * $x + $y * $y + $z * $z)}]
        lappend out [list [expr {$s * $x}] [expr {$s * $y}] [expr {$s * $z}]]
    } } }
    list $out [concat [lrepeat 12 5] [lrepeat 20 6]]
}
