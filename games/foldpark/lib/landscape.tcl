# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark). The shapes (icosahedron,
# box, grid), the quaternions, the spherical coordinates and the colour
# conversion are ported from three.js 0.187 (https://threejs.org): MIT
# License, Copyright (c) 2010-2026 three.js authors (LICENSE-three.js).
#
# foldpark::landscape — the website's scenery in the track's world space
# (scenery.js, solarEclipse.js, cellularDrift.js and coasterScene.js's
# _buildEnvironment): each setting's sky and fog, its shapes from the
# website's seeded random numbers, and the park's fit (fitScenery). Pure
# maths: no VMD, no Tk. foldpark::scenery draws what this returns.
#
# Items, in world space, each one of
#   {triangle colour p1 p2 p3}
#   {cylinder colour p1 p2 radius}
#   {sphere colour p radius material}
#   {point colour p}
#   {line colour p1 p2}
#   {disc colour center radius segments material normal}
# where colour is a #rrggbb, material opaque or floor (the setting's
# translucent material) and normal the side a disc faces.

package require Tcl 8.6-
package require foldpark::vec 0.1

namespace eval ::foldpark::landscape {
    namespace import ::foldpark::vec::*
    variable LABELS {off Off cellular {Cellular Drift} eclipse {Solar Eclipse}
        aurora {Aurora Fjord} reef {Twilight Reef} nebula {Nebula Observatory}
        night {Bioluminescent Night} black {Black studio} day {Sunny Theme Park} lab {Clean Lab}}
    # the website's seeds; night's stars are unseeded on the website
    variable SEEDS {aurora 29352 reef 48253 nebula 9385 eclipse 75712 cellular 6385 night 50816}
    # The fallback skies of the three pictured settings: the mean colour of
    # the panorama's rows at 20–35° ("top") and 0–5° ("horizon"), measured by
    # tools/panoramas.py from the website's public/scenery/<name>-panorama.webp
    # (their SHA-256 in tests/fixtures/scenery_sky.json).
    variable PANORAMA {
        aurora {top #244559 horizon #2b4355}
        reef   {top #276e83 horizon #184153}
        nebula {top #121a35 horizon #222a4b}
    }
    # name: {background top bottom fog density sized}; density sized: divided
    # by the park's size, as fitScenery does
    variable SKIES {
        cellular {#080d27 #080d27 #191642 #191642 0.00065 1}
        eclipse  {#0a0921 #0a0921 #231526 #231526 0.00057 1}
        aurora   {#608295 {} {} #608295 0.00072 1}
        reef     {#437e8e {} {} #437e8e 0.00072 1}
        nebula   {#0d142d {} {} #0d142d 0.00072 1}
        night    {#050816 {} {} #050816 0.0019 0}
        black    {#000000 {} {} {} 0 0}
        day      {#7dd3fc #7dd3fc #bae6fd #bae6fd 0.0018 0}
        lab      {#0f172a {} {} #0f172a 0.0015 0}
        off      {{} {} {} {} 0 0}
    }
    variable PI [expr {acos(-1)}]
    variable Seeds
    array set Seeds {}
    variable NextRng 0
}

# The ten settings, in the website's menu order, Off first.
proc ::foldpark::landscape::names {} {
    variable LABELS
    dict keys $LABELS
}

# name label …, in menu order.
proc ::foldpark::landscape::labels {} { variable LABELS; list {*}$LABELS }

proc ::foldpark::landscape::Known {name} {
    variable LABELS
    if {![dict exists $LABELS $name]} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "scenery \"$name\": must be one of [join [dict keys $LABELS] {, }]"
    }
}

# --- the website's seeded random numbers -------------------------------------------------

# seededRandom(seed): a command prefix whose each call returns the next
# number of the website's generator. forget lets it go.
proc ::foldpark::landscape::random {seed} {
    variable Seeds
    variable NextRng
    set id [incr NextRng]
    set Seeds($id) [expr {$seed & 0xFFFFFFFF}]
    list ::foldpark::landscape::Next $id
}

proc ::foldpark::landscape::Next {id} {
    variable Seeds
    set Seeds($id) [expr {($Seeds($id) * 1664525 + 1013904223) & 0xFFFFFFFF}]
    expr {$Seeds($id) / 4294967296.0}
}

proc ::foldpark::landscape::forget {rand} {
    variable Seeds
    unset -nocomplain Seeds([lindex $rand 1])
}

# --- three's numbers ---------------------------------------------------------------------

# Vector3.lerp: a + (b − a)·t.
proc ::foldpark::landscape::Lerp {a b t} {
    lmap x $a y $b { expr {$x + ($y - $x) * $t} }
}

# Quaternion.setFromUnitVectors(from, to).
proc ::foldpark::landscape::FromUnitVectors {from to} {
    foreach {fx fy fz} $from break
    foreach {tx ty tz} $to break
    set r [expr {$fx * $tx + $fy * $ty + $fz * $tz + 1}]
    if {$r < 1e-8} {
        if {abs($fx) > abs($fz)} {
            set q [list [expr {-$fy}] $fx 0 0]
        } else {
            set q [list 0 [expr {-$fz}] $fy 0]
        }
    } else {
        set q [list [expr {$fy * $tz - $fz * $ty}] [expr {$fz * $tx - $fx * $tz}] [expr {$fx * $ty - $fy * $tx}] $r]
    }
    q_norm $q
}

# Quaternion.setFromEuler(new Euler(x, y, z)), order XYZ.
proc ::foldpark::landscape::FromEuler {x y z} {
    set c1 [expr {cos($x / 2)}]; set c2 [expr {cos($y / 2)}]; set c3 [expr {cos($z / 2)}]
    set s1 [expr {sin($x / 2)}]; set s2 [expr {sin($y / 2)}]; set s3 [expr {sin($z / 2)}]
    list [expr {$s1 * $c2 * $c3 + $c1 * $s2 * $s3}] [expr {$c1 * $s2 * $c3 - $s1 * $c2 * $s3}] \
         [expr {$c1 * $c2 * $s3 + $s1 * $s2 * $c3}] [expr {$c1 * $c2 * $c3 - $s1 * $s2 * $s3}]
}

# Vector3.setFromSphericalCoords(1, phi, theta).
proc ::foldpark::landscape::Spherical {phi theta} {
    set s [expr {sin($phi)}]
    list [expr {$s * sin($theta)}] [expr {cos($phi)}] [expr {$s * cos($theta)}]
}

# A colour's channels, 0–1, in three's working (linear) space, as
# new THREE.Color('#rrggbb') holds them.
proc ::foldpark::landscape::Linear {hex} {
    lmap k {1 3 5} {
        set c [expr {[scan [string range $hex $k [expr {$k + 1}]] %x] / 255.0}]
        if {$c < 0.04045} {
            expr {$c * 0.0773993808}
        } else {
            expr {pow($c * 0.9478672986 + 0.0521327014, 2.4)}
        }
    }
}

# The #rrggbb part of the way from colour a to colour b (in sRGB).
proc ::foldpark::landscape::Mix {a b t} {
    set out #
    foreach k {1 3 5} {
        set x [scan [string range $a $k [expr {$k + 1}]] %x]
        set y [scan [string range $b $k [expr {$k + 1}]] %x]
        append out [format %02x [expr {int(round($x + ($y - $x) * $t))}]]
    }
    return $out
}

# --- the unit shapes ---------------------------------------------------------------------

# The corners of a unit shape's triangles, three by three, in three's
# order: rock (IcosahedronGeometry(1, 0)) or crate (BoxGeometry(1, 1, 1)).
proc ::foldpark::landscape::corners {kind} {
    switch -- $kind {
        rock { Icosahedron }
        crate { Box }
        default {
            return -code error -errorcode {FOLDPARK VALUE} "shape \"$kind\": must be rock or crate"
        }
    }
}

proc ::foldpark::landscape::Icosahedron {} {
    set t [expr {(1 + sqrt(5)) / 2}]
    set v [list [list -1 $t 0] [list 1 $t 0] [list -1 -$t 0] [list 1 -$t 0] \
        [list 0 -1 $t] [list 0 1 $t] [list 0 -1 -$t] [list 0 1 -$t] \
        [list $t 0 -1] [list $t 0 1] [list -$t 0 -1] [list -$t 0 1]]
    set faces {0 11 5  0 5 1  0 1 7  0 7 10  0 10 11  1 5 9  5 11 4  11 10 2  10 7 6  7 1 8
        3 9 4  3 4 2  3 2 6  3 6 8  3 8 9  4 9 5  2 4 11  6 2 10  8 6 7  9 8 1}
    set out {}
    # PolyhedronGeometry's subdivideFace at detail 0 pushes b, c, a; then
    # every corner goes onto the sphere of radius 1
    foreach {a b c} $faces {
        foreach i [list $b $c $a] { lappend out [norm [lindex $v $i]] }
    }
    return $out
}

proc ::foldpark::landscape::Box {} {
    set out {}
    # BoxGeometry's buildPlane: u v w udir vdir width height depth, for
    # px nx py ny pz nz, one segment each
    foreach {u v w udir vdir width height depth} {
        2 1 0 -1 -1 1 1 1
        2 1 0  1 -1 1 1 -1
        0 2 1  1  1 1 1 1
        0 2 1  1 -1 1 1 -1
        0 1 2  1 -1 1 1 1
        0 1 2 -1 -1 1 1 -1
    } {
        set corners {}
        foreach iy {0 1} {
            set y [expr {$iy * $height - $height / 2.0}]
            foreach ix {0 1} {
                set x [expr {$ix * $width - $width / 2.0}]
                set p {0 0 0}
                lset p $u [expr {$x * $udir}]
                lset p $v [expr {$y * $vdir}]
                lset p $w [expr {$depth / 2.0}]
                lappend corners $p
            }
        }
        # a b d, b c d; a = (0,0), b = (0,1), c = (1,1), d = (1,0) as (ix, iy)
        foreach {c00 c10 c01 c11} $corners break
        lappend out $c00 $c01 $c10  $c01 $c11 $c10
    }
    return $out
}

# --- the shapes of Aurora, Reef and Nebula (sceneryBatch) ---------------------------------

# Every shape the website bakes for theme (aurora, reef or nebula), in the
# landscape's own space (before the fit): {kind rock|rod|hoop|crate color
# #rrggbb position {x y z} quaternion {x y z w} scale {x y z}}.
proc ::foldpark::landscape::batch {theme} {
    variable SEEDS
    if {$theme ni {aurora reef nebula}} {
        return -code error -errorcode {FOLDPARK VALUE} "batch \"$theme\": must be aurora, reef or nebula"
    }
    set rand [random [dict get $SEEDS $theme]]
    set shapes {}
    try {
        switch -- $theme {
            aurora { Aurora $rand shapes }
            reef { Reef $rand shapes }
            nebula { Nebula shapes }
        }
    } finally {
        forget $rand
    }
    return $shapes
}

proc ::foldpark::landscape::Shape {var kind colour position quaternion scale} {
    upvar 1 $var shapes
    lappend shapes [dict create kind $kind color $colour position $position quaternion $quaternion scale $scale]
}

# The website's branch(from, to, radius, colour): a rod from one point to another.
proc ::foldpark::landscape::Branch {var from to radius colour} {
    upvar 1 $var shapes
    set v [sub $to $from]
    set length [expr {sqrt([dot $v $v])}]
    set inv [expr {1 / $length}]
    set q [FromUnitVectors {0 1 0} [lmap x $v {expr {$x * $inv}}]]
    Shape shapes rod $colour [Lerp $from $to 0.5] $q [list $radius $length $radius]
}

proc ::foldpark::landscape::Aurora {rand var} {
    variable PI
    upvar 1 $var shapes
    for {set island 0} {$island < 18} {incr island} {
        set a [expr {$island * $PI / 9 + [{*}$rand] * 0.18}]
        set distance [expr {195 + [{*}$rand] * 140}]
        set center [list [expr {cos($a) * $distance}] 0 [expr {sin($a) * $distance}]]
        set width [expr {14 + [{*}$rand] * 16}]
        set h [expr {4 + [{*}$rand] * 8}]
        set root [add $center [list 0 [expr {-$h * 0.45}] 0]]
        set q [q_axis {0 1 0} [expr {[{*}$rand] * $PI}]]
        Shape shapes rock #304957 $root $q [list $width $h 16]
        Shape shapes rock #758d99 [add $center [list 1 [expr {$h * 0.29}] 0]] $q \
            [list [expr {$width * 0.53}] [expr {$h * 0.30}] 8]
    }
}

proc ::foldpark::landscape::Reef {rand var} {
    variable PI
    upvar 1 $var shapes
    set colours {#985f71 #708988 #ae796e #735775}
    for {set patch 0} {$patch < 16} {incr patch} {
        set a [expr {$patch * $PI / 8 + [{*}$rand] * 0.18}]
        set distance [expr {130 + [{*}$rand] * 105}]
        set root [list [expr {$distance * cos($a)}] -0.25 [expr {$distance * sin($a)}]]
        set sx [expr {15 + [{*}$rand] * 9}]
        set sy [expr {4 + [{*}$rand] * 4}]
        set sz [expr {10 + [{*}$rand] * 8}]
        Shape shapes rock #345768 $root {0 0 0 1} [list $sx $sy $sz]
        for {set tree 0} {$tree < 6} {incr tree} {
            set bx [expr {([{*}$rand] - 0.5) * 26}]
            set bz [expr {([{*}$rand] - 0.5) * 17}]
            set bottom [add $root [list $bx 0 $bz]]
            set width [expr {2 + [{*}$rand] * 2.1}]
            set height [expr {6 + [{*}$rand] * 11}]
            set axis [list [expr {cos($a + 0.7) * $width}] 0 [expr {sin($a + 0.7) * $width}]]
            set colour [lindex $colours [expr {$tree % 4}]]
            set tilt [expr {([{*}$rand] - 0.5) * 0.9}]
            Sprig $rand shapes $axis $height $colour $bottom [expr {$height * 0.55}] $tilt 0
        }
    }
}

# The website's sprig(base, len, tilt, level): a branch, then two smaller
# ones from its tip, three levels down.
proc ::foldpark::landscape::Sprig {rand var axis height colour base len tilt level} {
    upvar 1 $var shapes
    set tip [addscaled $base $axis [expr {$tilt * $len / $height}]]
    set tip [add $tip [list 0 $len 0]]
    Branch shapes $base $tip [expr {$len * ($level == 0 ? 0.115 : 0.09)}] $colour
    if {$level == 3} return
    foreach side {-1 1} {
        set l [expr {$len * (0.56 + [{*}$rand] * 0.14)}]
        set t [expr {$tilt * 0.75 + $side * (1.8 + [{*}$rand])}]
        Sprig $rand shapes $axis $height $colour $tip $l $t [expr {$level + 1}]
    }
}

proc ::foldpark::landscape::Nebula {var} {
    variable PI
    upvar 1 $var shapes
    foreach i {0 1 2} a {-2.9 -0.45 1.78} y {42 68 34} radius {16 22 12} {
        set hub [list [expr {240 * cos($a)}] $y [expr {240 * sin($a)}]]
        set tilt [FromEuler [expr {0.25 + $i * 0.23}] [expr {$a + 0.65}] [expr {-0.34 + $i * 0.34}]]
        Shape shapes hoop #b2b8c8 $hub $tilt [lrepeat 3 $radius]
        Shape shapes hoop #8e8193 $hub $tilt [lrepeat 3 [expr {$radius * 0.77}]]
        Shape shapes rock #bba28c $hub $tilt [lrepeat 3 [expr {$radius * 0.22}]]
        for {set j 0} {$j < 8} {incr j} {
            set v [expr {$j * $PI / 4}]
            set end [add [q_rotate $tilt [list [expr {cos($v) * $radius}] [expr {sin($v) * $radius}] 0]] $hub]
            Branch shapes $hub $end [expr {$radius * 0.026}] #7a869e
            if {$j % 2 == 0} {
                Shape shapes crate #b29c87 $end $tilt \
                    [list [expr {$radius * 0.25}] [expr {$radius * 0.10}] [expr {$radius * 0.22}]]
            }
        }
    }
}

# A shape as items, in the landscape's own space: a rock 20 triangles, a
# crate 12, a rod one cylinder (its mean radius), a hoop 48 cylinders.
proc ::foldpark::landscape::shape_items {shape} {
    variable PI
    set kind [dict get $shape kind]
    set colour [dict get $shape color]
    set p [dict get $shape position]
    set q [dict get $shape quaternion]
    foreach {sx sy sz} [dict get $shape scale] break
    set out {}
    switch -- $kind {
        rock - crate {
            set placed [lmap v [corners $kind] {
                foreach {x y z} $v break
                add [q_rotate $q [list [expr {$sx * $x}] [expr {$sy * $y}] [expr {$sz * $z}]]] $p
            }]
            foreach {a b c} $placed { lappend out [list triangle $colour $a $b $c] }
        }
        rod {
            set half [q_rotate $q [list 0 [expr {$sy / 2.0}] 0]]
            lappend out [list cylinder $colour [sub $p $half] [add $p $half] [expr {0.8 * $sx}]]
        }
        hoop {
            set ring {}
            for {set k 0} {$k < 48} {incr k} {
                set a [expr {2 * $PI * $k / 48}]
                lappend ring [add [q_rotate $q [list [expr {$sx * cos($a)}] [expr {$sx * sin($a)}] 0]] $p]
            }
            for {set k 0} {$k < 48} {incr k} {
                lappend out [list cylinder $colour [lindex $ring $k] [lindex $ring [expr {($k + 1) % 48}]] \
                    [expr {0.035 * $sx}]]
            }
        }
    }
    return $out
}

# --- the eclipse, the cells, the night's stars --------------------------------------------

# The eclipse's 3300 stars: {d {x y z} light {brightness tint}}, after the
# 65,536 numbers of its noise texture.
proc ::foldpark::landscape::eclipse_stars {} {
    variable SEEDS
    variable PI
    set rand [random [dict get $SEEDS eclipse]]
    set out {}
    try {
        for {set i 0} {$i < 65536} {incr i} { {*}$rand }
        for {set i 0} {$i < 3300} {incr i} {
            set phi [expr {acos(0.09 + 0.91 * [{*}$rand])}]
            set theta [expr {2 * $PI * [{*}$rand]}]
            set d [Spherical $phi $theta]
            set bright [expr {0.18 + 0.8 * [{*}$rand] ** 5}]
            lappend out [dict create d $d light [list $bright [{*}$rand]]]
        }
    } finally {
        forget $rand
    }
    return $out
}

# The eclipse's sun, as the website places it on a wide window.
proc ::foldpark::landscape::eclipse_sun {} {
    variable PI
    Spherical [expr {$PI / 2 - 0.296}] [expr {$PI + 0.525 + 0.415}]
}

# The cells and particles of Cellular Drift, in the website's order:
# {d {x y z} radius r tint {r g b a} shade 0–1}, shade the share of the way
# from cyan to violet.
proc ::foldpark::landscape::Suspension {count} {
    variable SEEDS
    variable PI
    set cyan [Linear #52dfed]
    set violet [Linear #b992ff]
    set rand [random [dict get $SEEDS cellular]]
    set out {}
    try {
        for {set i 0} {$i < $count} {incr i} {
            set cell [expr {$i < 97}]
            if {$cell} {
                set d [Spherical [expr {acos(1 - 2 * ($i + 0.5) / 97)}] [expr {$i * 2.39996}]]
                set radius [expr {0.04 + 0.145 * [{*}$rand] ** 2}]
            } else {
                set phi [expr {acos(1 - 2 * [{*}$rand])}]
                set d [Spherical $phi [expr {[{*}$rand] * 2 * $PI}]]
                set radius [expr {0.002 + 0.009 * [{*}$rand] ** 3}]
            }
            set shade [{*}$rand]
            set tint [lmap c $cyan v $violet { expr {$c + ($v - $c) * $shade} }]
            if {!$cell} {
                set w [expr {[{*}$rand] * 0.72}]
                set tint [lmap c $tint { expr {$c + (1 - $c) * $w} }]
            }
            if {$cell} {
                lappend tint [expr {0.20 + 0.32 * [{*}$rand]}]
                {*}$rand
                {*}$rand
            } else {
                lappend tint [expr {0.22 + 0.74 * [{*}$rand]}]
                {*}$rand
            }
            lappend out [dict create d $d radius $radius tint $tint shade $shade]
        }
    } finally {
        forget $rand
    }
    return $out
}

proc ::foldpark::landscape::cells {} { Suspension 97 }

# The first n particles after the cells.
proc ::foldpark::landscape::particles {n} { lrange [Suspension [expr {97 + $n}]] 97 end }

# --- the park and the fit -----------------------------------------------------------------

# The park of a track (its points in world space), as the website frames
# it: {center {x y z} radius r size s}, the centre and 0.65 × the largest
# side of the points' box, size max(1, radius / 60).
proc ::foldpark::landscape::park {track} {
    set lo {Inf Inf Inf}
    set hi {-Inf -Inf -Inf}
    foreach p [dict get $track points] {
        set lo [lmap a $lo b $p { expr {min($a, $b)} }]
        set hi [lmap a $hi b $p { expr {max($a, $b)} }]
    }
    set center [lmap a $lo b $hi { expr {($a + $b) / 2.0} }]
    set radius [expr {0.65 * max([lindex $hi 0] - [lindex $lo 0], [lindex $hi 1] - [lindex $lo 1], \
        [lindex $hi 2] - [lindex $lo 2])}]
    dict create center $center radius $radius size [expr {max(1, $radius / 60.0)}]
}

# A setting's sky: {background top bottom fog density picture} — the
# website's background colour, the two colours of a gradient sky (top and
# bottom; "" for a flat one; for aurora, reef and nebula the fallback of
# their picture), the fog's colour and FogExp2 density (divided by size
# where the website fits it), and the panorama's file ("" for none).
proc ::foldpark::landscape::sky {name {size 1}} {
    variable SKIES
    variable PANORAMA
    Known $name
    lassign [dict get $SKIES $name] background top bottom fog density sized
    set picture ""
    if {[dict exists $PANORAMA $name]} {
        set top [dict get $PANORAMA $name top]
        set bottom [dict get $PANORAMA $name horizon]
        set picture $name-panorama.jpg
    }
    if {$sized} { set density [expr {$density / double($size)}] }
    dict create background $background top $top bottom $bottom fog $fog density $density picture $picture
}

# A setting's items for a park ({center radius size}), in world space.
proc ::foldpark::landscape::shapes {name park} {
    Known $name
    set size [dict get $park size]
    lassign [dict get $park center] cx cy cz
    switch -- $name {
        off - black { return {} }
        aurora - reef - nebula {
            set out {}
            foreach s [batch $name] {
                foreach it [shape_items $s] { lappend out [Fit $it $size $cx $cz] }
            }
            if {$name ne "nebula"} {
                set colour [expr {$name eq "aurora" ? "#254755" : "#748779"}]
                lappend out [Fit [list disc $colour {0 -0.14 0} 600 72 floor {0 1 0}] $size $cx $cz]
            }
            return $out
        }
        eclipse { return [Eclipse [dict get $park center] $size] }
        cellular { return [Cellular [dict get $park center] $size] }
        day {
            set out [list {disc #15803d {0 0 0} 650 64 opaque {0 1 0}}]
            return [concat $out [Grid 500 50 #22c55e #166534 0.04]]
        }
        night {
            set out [list {disc #080d1f {0 0 0} 650 64 opaque {0 1 0}}]
            set out [concat $out [Grid 520 52 #0ea5e9 #1e1b4b 0.04]]
            return [concat $out [NightStars]]
        }
        lab { return [Grid 500 60 #334155 #1e293b 0.02] }
    }
}

# An item of the landscape's own space, scaled by size about the origin
# and moved to (cx, 0, cz): fitScenery.
proc ::foldpark::landscape::Fit {item size cx cz} {
    set at [list $cx 0 $cz]
    switch -- [lindex $item 0] {
        triangle {
            foreach {kind colour a b c} $item break
            list $kind $colour [add [mul $a $size] $at] [add [mul $b $size] $at] [add [mul $c $size] $at]
        }
        cylinder {
            foreach {kind colour a b r} $item break
            list $kind $colour [add [mul $a $size] $at] [add [mul $b $size] $at] [expr {$r * $size}]
        }
        disc {
            foreach {kind colour c r segments material normal} $item break
            list $kind $colour [add [mul $c $size] $at] [expr {$r * $size}] $segments $material $normal
        }
    }
}

# GridHelper(size, divisions, centre colour, colour) at height y.
proc ::foldpark::landscape::Grid {size divisions centre colour y} {
    set step [expr {double($size) / $divisions}]
    set half [expr {$size / 2.0}]
    set mid [expr {$divisions / 2}]
    set out {}
    set k -$half
    for {set i 0} {$i <= $divisions} {incr i} {
        if {$i == $mid} { set c $centre } else { set c $colour }
        lappend out [list line $c [list -$half $y $k] [list $half $y $k]]
        lappend out [list line $c [list $k $y -$half] [list $k $y $half]]
        set k [expr {$k + $step}]
    }
    return $out
}

# The night's 1400 stars on a dome 420–600 out, around the world's origin
# (Math.random on the website; seeded here, so that a picture can be made
# again).
proc ::foldpark::landscape::NightStars {} {
    variable SEEDS
    variable PI
    set rand [random [dict get $SEEDS night]]
    set out {}
    try {
        for {set i 0} {$i < 1400} {incr i} {
            set theta [expr {[{*}$rand] * $PI * 2}]
            set phi [expr {acos([{*}$rand] * 0.88 + 0.12)}]
            set r [expr {420 + [{*}$rand] * 180}]
            lappend out [list point #e0f2fe [list [expr {$r * sin($phi) * cos($theta)}] \
                [expr {$r * cos($phi)}] [expr {$r * sin($phi) * sin($theta)}]]]
        }
    } finally {
        forget $rand
    }
    return $out
}

# The eclipse at the horizon's distance (600 × size) from the park's
# centre: the stars bright enough to see (the website's brightness, its
# fade near the horizon and near the sun), the dark sun and its glow.
proc ::foldpark::landscape::Eclipse {center size} {
    set R [expr {600.0 * $size}]
    set sun [eclipse_sun]
    set out {}
    foreach s [eclipse_stars] {
        set d [dict get $s d]
        lassign [dict get $s light] bright tint
        set b [expr {$bright * [smoothstep [lindex $d 1] 0.09 0.33] * [smoothstep [dist $d $sun] 0.11 0.20]}]
        if {$b <= 0.15} continue
        lappend out [list point [expr {$tint < 0.5 ? "#8ab8ff" : "#ffd4ab"}] [add $center [mul $d $R]]]
    }
    set r [expr {$R * 0.076}]
    set at [add $center [mul $sun $R]]
    lappend out [list sphere #0a0921 $at $r opaque]
    set facing [mul $sun -1]
    foreach f {1.15 1.4 1.8} back {0.3 0.6 0.9} {
        lappend out [list disc #ff9a57 [add $at [mul $sun [expr {$back * $r}]]] [expr {$f * $r}] 48 floor $facing]
    }
    return $out
}

# Cellular Drift at the horizon's distance: the 97 cells as translucent
# spheres, the first 1500 particles as points, in four shades from cyan to
# violet.
proc ::foldpark::landscape::Cellular {center size} {
    set R [expr {600.0 * $size}]
    set shades [lmap k {0 1 2 3} { Mix #52dfed #b992ff [expr {$k / 3.0}] }]
    set out {}
    foreach c [Suspension 1597] {
        set colour [lindex $shades [expr {int(round([dict get $c shade] * 3))}]]
        set at [add $center [mul [dict get $c d] $R]]
        if {[llength $out] < 97} {
            lappend out [list sphere $colour $at [expr {$R * [dict get $c radius]}] floor]
        } else {
            lappend out [list point $colour $at]
        }
    }
    return $out
}

# The distinct colours of items, in the order first used.
proc ::foldpark::landscape::colours {items} {
    set seen [dict create]
    foreach it $items { dict set seen [lindex $it 1] 1 }
    dict keys $seen
}

package provide foldpark::landscape 0.1.0
