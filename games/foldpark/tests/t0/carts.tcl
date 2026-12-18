# T0 · the cars: the website's five cars (rideVehicles.js createCartMesh),
# from the website's own numbers (tests/fixtures/carts.json, written by
# tools/reference_carts.mjs): the rounded box and the hood shell vertex by
# vertex, every car's finishes by their bounding boxes, the names, the
# colours.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark::carts
testkit begin carts
set C ::foldpark::carts
set ref [::fptest::json carts.json]

# Vertices as a sorted list of rounded triples (a multiset).
proc vset {flat {digits 5}} {
    set out {}
    foreach {x y z} $flat { lappend out [string map {-0.00000 0.00000} [list [format %.${digits}f $x] [format %.${digits}f $y] [format %.${digits}f $z]]] }
    lsort $out
}
proc tri_flat {tris} {
    set out {}
    foreach t $tris { foreach v [lindex $t 0] { lappend out {*}$v } }
    return $out
}
# Per finish: {min max} of every vertex of a car's parts.
proc boxes {parts} {
    set b [dict create]
    foreach part $parts {
        set f [lindex $part 0]
        switch -- [lindex $part 1] {
            tri { set pts [lindex $part 2] }
            cyl {
                lassign $part - - a c r
                set axis [::foldpark::vec::norm [::foldpark::vec::sub $c $a]]
                set pts {}
                foreach e [list $a $c] {
                    foreach k {0 1 2} {
                        set s [expr {$r * sqrt(max(0.0, 1 - [lindex $axis $k] ** 2))}]
                        set lo $e; lset lo $k [expr {[lindex $e $k] - $s}]
                        set hi $e; lset hi $k [expr {[lindex $e $k] + $s}]
                        lappend pts $lo $hi
                    }
                }
            }
            sph {
                lassign $part - - c r
                set pts {}
                foreach k {0 1 2} {
                    set lo $c; lset lo $k [expr {[lindex $c $k] - $r}]
                    set hi $c; lset hi $k [expr {[lindex $c $k] + $r}]
                    lappend pts $lo $hi
                }
            }
        }
        foreach p $pts {
            if {![dict exists $b $f]} { dict set b $f [list $p $p] }
            lassign [dict get $b $f] lo hi
            foreach k {0 1 2} {
                lset lo $k [expr {min([lindex $lo $k], [lindex $p $k])}]
                lset hi $k [expr {max([lindex $hi $k], [lindex $p $k])}]
            }
            dict set b $f [list $lo $hi]
        }
    }
    return $b
}

# --- names --------------------------------------------------------------------------------
testkit same carts_names [${C}::names] {comet pulse nova skylark orbit}
testkit same carts_titles [lmap n [${C}::names] { ${C}::title $n }] {Comet Pulse Nova Skylark Orbit}
testkit same carts_web_ids [lmap n [${C}::names] { ${C}::web $n }] {comet pulse nova jet capsule}
testkit err carts_unknown_name {${C}::parts bike 1} *bike* {FOLDPARK VALUE*}

# --- the generators, vertex by vertex -------------------------------------------------------
set rb [dict get $ref roundedBox]
lassign [dict get $rb args] w h d - r
set mine [${C}::rounded_box $w $h $d $r]
testkit same carts_rounded_box_count [llength $mine] [expr {[llength [dict get $rb positions]] / 9}]
testkit same carts_rounded_box_vertices [vset [tri_flat $mine]] [vset [dict get $rb positions]]
set hood [dict get $ref hood]
set mine [${C}::shell [dict get $hood sections]]
set web {}
foreach i [dict get $hood index] { lappend web {*}[lrange [dict get $hood positions] [expr {3 * $i}] [expr {3 * $i + 2}]] }
testkit same carts_hood_count [llength $mine] [expr {[llength [dict get $hood index]] / 3}]
testkit same carts_hood_vertices [vset [tri_flat $mine]] [vset $web]
# every triangle carries three unit normals
set bad 0
foreach t [concat [${C}::rounded_box $w $h $d $r] $mine] {
    foreach n [lindex $t 1] { if {abs([::foldpark::vec::len $n] - 1) > 1e-6} { incr bad } }
}
testkit same carts_unit_normals $bad 0

# --- every car, lead and second, by finish --------------------------------------------------
foreach name [${C}::names] {
    set id [${C}::web $name]
    foreach lead {1 0} {
        set which [expr {$lead ? "lead" : "second"}]
        # the second car's discs and rails stay round: a side disc's
        # 0.865 shortening is up to 0.03 (Orbit's wheel covers)
        set tol [expr {$lead ? 0.02 : 0.03}]
        set parts [lmap p [${C}::parts $name $lead] {
            if {[lindex $p 1] eq "tri"} { list [lindex $p 0] tri [lindex $p 2] } else { set p }
        }]
        set got [boxes $parts]
        set want [dict get $ref cars $id $which]
        testkit same carts_${name}_${which}_finishes [lsort [dict keys $got]] [lsort [dict keys $want]]
        set worst 0.0
        dict for {f b} $want {
            if {![dict exists $got $f]} continue
            lassign [dict get $got $f] lo hi
            foreach k {0 1 2} {
                set worst [expr {max($worst, abs([lindex $lo $k] - [lindex [dict get $b min] $k]), \
                    abs([lindex $hi $k] - [lindex [dict get $b max] $k]))}]
            }
        }
        testkit near carts_${name}_${which}_boxes $worst 0 $tol
    }
}

# --- colours ------------------------------------------------------------------------------
set allowed {blue red gray orange yellow tan silver green white pink cyan purple lime mauve ochre iceblue black magenta}
foreach name [${C}::names] {
    set colors [${C}::colors $name]
    testkit same carts_${name}_colors_finishes [lsort [dict keys $colors]] {accent graphite headlamp metal paint rubber taillamp}
    testkit same carts_${name}_colors_allowed [lmap c [dict values $colors] { expr {$c in $allowed} }] {1 1 1 1 1 1 1}
}
testkit same carts_paint [lmap n [${C}::names] { dict get [${C}::colors $n] paint }] {red cyan orange blue purple}
testkit same carts_nearest [lmap h {#ff382b #1756eb #ff49e2 #17213a} { ${C}::nearest $h }] {red blue mauve black}
testkit same carts_orbit_lamps [dict get [${C}::colors orbit] taillamp] magenta
testkit done -min 42
