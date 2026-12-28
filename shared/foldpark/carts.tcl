# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark). The shape generators (the
# rounded box, box, sphere and torus) are ported from three.js 0.187
# (https://threejs.org): MIT License, Copyright (c) 2010-2026 three.js
# authors (LICENSE-three.js).
#
# foldpark::carts — the website's five cars (rideVehicles.js,
# createCartMesh), as parts in the car's own frame and the website's units:
# +X right, +Y up, the nose down -Z, the rails at y 0 and x ±0.48.
#
#   {finish tri {v1 v2 v3} {n1 n2 n3}}   a triangle and its vertex normals
#   {finish cyl a b radius}              a filled cylinder (the discs)
#   {finish sph c radius}                a sphere (a rail's joints)
#
# finish is paint, graphite, rubber, metal, accent, headlamp or taillamp;
# colors gives each its VMD colour, items the whole car as what VMD's graphics take. Pure:
# no VMD.

package require foldpark::vec
package require foldpark::curve

namespace eval ::foldpark::carts {
    namespace import ::foldpark::vec::*
    variable NAMES {comet pulse nova skylark orbit}
    variable LABELS {comet Comet pulse Pulse nova Nova skylark Skylark orbit Orbit}
    variable WEB {comet comet pulse pulse nova nova skylark jet orbit capsule}
    variable GAUGE 0.48
    variable SECOND 0.865
    variable PI [expr {acos(-1)}]
    # VMD's materials for the website's finishes
    variable MATERIALS {paint Glossy accent Glossy metal Steel graphite HardPlastic rubber Diffuse
        headlamp Opaque taillamp Opaque}
    # the website's finishes, by its car ids
    variable PAINT {comet #ff382b pulse #00dff5 nova #ffb31a jet #1756eb capsule #9539ee}
    # VMD's default colours the cars may use: ids 0–16 and 27 (17–26 and
    # 28–32 are the scenery's to lend)
    variable VMD_RGB {
        blue {0 0 1} red {1 0 0} gray {0.35 0.35 0.35} orange {1 0.5 0} yellow {1 1 0}
        tan {0.5 0.5 0.2} silver {0.6 0.6 0.6} green {0 1 0} white {1 1 1} pink {1 0.6 0.6}
        cyan {0.25 0.75 0.75} purple {0.65 0 0.65} lime {0.5 0.9 0.4} mauve {0.9 0.4 0.7}
        ochre {0.5 0.3 0} iceblue {0.5 0.5 0.75} black {0 0 0} magenta {0.9 0 0.9}
    }
    variable Cache [dict create]
    variable Out {}
}

proc ::foldpark::carts::names {} { variable NAMES; return $NAMES }
proc ::foldpark::carts::title {name} { variable LABELS; Known $name; dict get $LABELS $name }
proc ::foldpark::carts::web {name} { variable WEB; Known $name; dict get $WEB $name }

proc ::foldpark::carts::Known {name} {
    variable NAMES
    if {$name ni $NAMES} {
        return -code error -errorcode {FOLDPARK VALUE} "unknown cart \"$name\": must be [join $NAMES {, }]"
    }
}

# The VMD colour nearest a #rrggbb (by distance in RGB), among the allowed.
proc ::foldpark::carts::nearest {hex} {
    variable VMD_RGB
    scan $hex "#%2x%2x%2x" r g b
    set best ""
    set bestD Inf
    dict for {name rgb} $VMD_RGB {
        foreach {R G B} $rgb break
        set d [expr {($r / 255.0 - $R) ** 2 + ($g / 255.0 - $G) ** 2 + ($b / 255.0 - $B) ** 2}]
        if {$d < $bestD} { set bestD $d; set best $name }
    }
    return $best
}

# finish → VMD colour name, for a car.
proc ::foldpark::carts::colors {name} {
    variable PAINT
    set id [web $name]
    set hex [dict create paint [dict get $PAINT $id] graphite #17213a rubber #0a1020 metal #b5c6dc]
    if {$id eq "pulse"} {
        dict set hex accent #3851ff
    } elseif {$id eq "capsule"} {
        dict set hex accent #eddaff
    } else {
        dict set hex accent #f6f5ed
    }
    if {$id eq "nova"} { dict set hex headlamp #fff3bc } else { dict set hex headlamp #b8ffff }
    if {$id eq "capsule"} { dict set hex taillamp #ff49e2 } else { dict set hex taillamp #ff304a }
    set out [dict map {f h} $hex { nearest $h }]
    # Orbit's vivid purple and pink lamps: the nearest by RGB are the pale
    # iceblue and mauve, so its hues are kept by hand
    if {$id eq "capsule"} { dict set out paint purple; dict set out taillamp magenta }
    return $out
}

# --- three.js's generators: triangles {{v1 v2 v3} {n1 n2 n3}} ------------------------------

# BoxGeometry(width, height, depth, segs, segs, segs): buildPlane for px nx py
# ny pz nz, faces a b d and b c d.
proc ::foldpark::carts::box {width height depth {segs 1}} {
    set out {}
    foreach {u v w udir vdir pw ph pd} [list \
        2 1 0 -1 -1 $depth $height $width   2 1 0 1 -1 $depth $height [expr {-$width}] \
        0 2 1 1 1 $width $depth $height     0 2 1 1 -1 $width $depth [expr {-$height}] \
        0 1 2 1 -1 $width $height $depth    0 1 2 -1 -1 $width $height [expr {-$depth}]] {
        set grid {}
        set n {0 0 0}
        lset n $w [expr {$pd > 0 ? 1.0 : -1.0}]
        for {set iy 0} {$iy <= $segs} {incr iy} {
            set y [expr {$iy * double($ph) / $segs - $ph / 2.0}]
            for {set ix 0} {$ix <= $segs} {incr ix} {
                set x [expr {$ix * double($pw) / $segs - $pw / 2.0}]
                set p {0 0 0}
                lset p $u [expr {$x * $udir}]
                lset p $v [expr {$y * $vdir}]
                lset p $w [expr {$pd / 2.0}]
                lappend grid $p
            }
        }
        set g1 [expr {$segs + 1}]
        for {set iy 0} {$iy < $segs} {incr iy} {
            for {set ix 0} {$ix < $segs} {incr ix} {
                set a [lindex $grid [expr {$ix + $g1 * $iy}]]
                set b [lindex $grid [expr {$ix + $g1 * ($iy + 1)}]]
                set c [lindex $grid [expr {$ix + 1 + $g1 * ($iy + 1)}]]
                set d [lindex $grid [expr {$ix + 1 + $g1 * $iy}]]
                lappend out [list [list $a $b $d] [list $n $n $n]] [list [list $b $c $d] [list $n $n $n]]
            }
        }
    }
    return $out
}

proc ::foldpark::carts::Sign {x} { expr {$x > 0 ? 1.0 : ($x < 0 ? -1.0 : 0.0)} }

# RoundedBoxGeometry(width, height, depth, 1, radius): a unit box of 3×3×3
# segments, each vertex pushed onto the rounded corner it belongs to.
proc ::foldpark::carts::rounded_box {width height depth radius} {
    set radius [expr {min($width / 2.0, $height / 2.0, $depth / 2.0, $radius)}]
    set half [expr {0.5 / 3}]
    set inner [list [expr {$width / 2.0 - $radius}] [expr {$height / 2.0 - $radius}] [expr {$depth / 2.0 - $radius}]]
    lmap t [box 1 1 1 3] {
        set vs {}
        set ns {}
        foreach p [lindex $t 0] {
            set n [norm [lmap x $p { expr {$x - [Sign $x] * $half} }]]
            lappend ns $n
            lappend vs [lmap x $p b $inner m $n { expr {$b * [Sign $x] + $m * $radius} }]
        }
        list $vs $ns
    }
}

# The website's shell: rounded cross-sections {z halfwidth bottom top}, rings
# of 20, closed at both ends; normals as three's computeVertexNormals.
proc ::foldpark::carts::shell {sections} {
    variable PI
    set ring 20
    set pos {}
    set faces {}
    foreach s $sections {
        foreach {z width bottom top} $s break
        set start [llength $pos]
        for {set i 0} {$i < $ring} {incr i} {
            set angle [expr {2 * $PI * $i / $ring}]
            set c [expr {cos($angle)}]
            set s [expr {sin($angle)}]
            set rc [expr {[Sign $c] * pow(abs($c), 0.53)}]
            set rs [expr {[Sign $s] * pow(abs($s), 0.53)}]
            lappend pos [list [expr {$width * $rc}] [expr {($top + $bottom + ($top - $bottom) * $rs) / 2.0}] [expr {double($z)}]]
            if {!$start} continue
            set a [expr {$start + $i}]
            set b [expr {$start + ($i + 1) % $ring}]
            lappend faces [list [expr {$a - $ring}] [expr {$b - $ring}] $a] [list $a [expr {$b - $ring}] $b]
        }
    }
    set last [expr {[llength $pos] - $ring}]
    for {set i 1} {$i < $ring - 1} {incr i} {
        lappend faces [list 0 [expr {$i + 1}] $i] [list $last [expr {$last + $i}] [expr {$last + $i + 1}]]
    }
    Indexed $pos $faces
}

# Triangles from indexed faces, with three's area-weighted vertex normals.
proc ::foldpark::carts::Indexed {pos faces} {
    set acc [lrepeat [llength $pos] {0 0 0}]
    foreach f $faces {
        foreach {a b c} $f break
        set n [cross [sub [lindex $pos $c] [lindex $pos $b]] [sub [lindex $pos $a] [lindex $pos $b]]]
        foreach i $f { lset acc $i [add [lindex $acc $i] $n] }
    }
    lmap f $faces {
        list [lmap i $f { lindex $pos $i }] [lmap i $f { Unit [lindex $acc $i] }]
    }
}

proc ::foldpark::carts::Unit {v} {
    if {[len $v] == 0} { return {0 1 0} }
    norm $v
}

# SphereGeometry(1, widthSegments, heightSegments, phiStart, phiLength),
# then scaled by {sx sy sz}.
proc ::foldpark::carts::sphere {ws hs {phiStart 0} {phiLength ""} {scale {1 1 1}}} {
    variable PI
    if {$phiLength eq ""} { set phiLength [expr {2 * $PI}] }
    set pos {}
    set nor {}
    for {set iy 0} {$iy <= $hs} {incr iy} {
        set th [expr {$PI * $iy / $hs}]
        for {set ix 0} {$ix <= $ws} {incr ix} {
            set ph [expr {$phiStart + $phiLength * $ix / $ws}]
            set n [list [expr {-cos($ph) * sin($th)}] [expr {cos($th)}] [expr {sin($ph) * sin($th)}]]
            lappend pos [lmap x $n s $scale { expr {$x * $s} }]
            lappend nor [Unit [lmap x $n s $scale { expr {$x / $s} }]]
        }
    }
    set out {}
    set w1 [expr {$ws + 1}]
    for {set iy 0} {$iy < $hs} {incr iy} {
        for {set ix 0} {$ix < $ws} {incr ix} {
            set a [expr {$iy * $w1 + $ix + 1}]
            set b [expr {$iy * $w1 + $ix}]
            set c [expr {($iy + 1) * $w1 + $ix}]
            set d [expr {($iy + 1) * $w1 + $ix + 1}]
            set faces {}
            if {$iy != 0} { lappend faces [list $a $b $d] }
            if {$iy != $hs - 1} { lappend faces [list $b $c $d] }
            foreach f $faces {
                lappend out [list [lmap i $f { lindex $pos $i }] [lmap i $f { lindex $nor $i }]]
            }
        }
    }
    return $out
}

# TorusGeometry(radius, tube, radialSegments, tubularSegments).
proc ::foldpark::carts::torus {radius tube radial tubular} {
    variable PI
    set pos {}
    set nor {}
    for {set j 0} {$j <= $radial} {incr j} {
        for {set i 0} {$i <= $tubular} {incr i} {
            set u [expr {2 * $PI * $i / $tubular}]
            set v [expr {2 * $PI * $j / $radial}]
            set p [list [expr {($radius + $tube * cos($v)) * cos($u)}] [expr {($radius + $tube * cos($v)) * sin($u)}] \
                [expr {$tube * sin($v)}]]
            lappend pos $p
            lappend nor [Unit [sub $p [list [expr {$radius * cos($u)}] [expr {$radius * sin($u)}] 0]]]
        }
    }
    set out {}
    set t1 [expr {$tubular + 1}]
    for {set j 1} {$j <= $radial} {incr j} {
        for {set i 1} {$i <= $tubular} {incr i} {
            set a [expr {$t1 * $j + $i - 1}]
            set b [expr {$t1 * ($j - 1) + $i - 1}]
            set c [expr {$t1 * ($j - 1) + $i}]
            set d [expr {$t1 * $j + $i}]
            foreach f [list [list $a $b $d] [list $b $c $d]] {
                lappend out [list [lmap k $f { lindex $pos $k }] [lmap k $f { lindex $nor $k }]]
            }
        }
    }
    return $out
}

# Skylark's foils (the website's ExtrudeGeometry of a four-point outline in
# x y, depth along z, centred on z 0), as a prism: the 0.01 bevel is left out.
proc ::foldpark::carts::foil {outline depth} {
    set h [expr {$depth / 2.0}]
    set back [lmap p $outline { list {*}$p [expr {-$h}] }]
    set front [lmap p $outline { list {*}$p $h }]
    # the outline's turn: the caps' triangles keep it
    set area 0.0
    foreach p $outline q [concat [lrange $outline 1 end] [lrange $outline 0 0]] {
        set area [expr {$area + [lindex $p 0] * [lindex $q 1] - [lindex $q 0] * [lindex $p 1]}]
    }
    set turn [expr {$area >= 0 ? 1 : -1}]
    # split along the diagonal both of whose triangles turn as the outline does
    foreach {p0 p1 p2 p3} $outline break
    set split {{0 1 2} {0 2 3}}
    foreach t {{0 1 2} {0 2 3}} {
        foreach {a b c} [lmap i $t { lindex $outline $i }] break
        set z [expr {([lindex $b 0] - [lindex $a 0]) * ([lindex $c 1] - [lindex $a 1]) - ([lindex $b 1] - [lindex $a 1]) * ([lindex $c 0] - [lindex $a 0])}]
        if {$z * $turn < 0} { set split {{0 1 3} {1 2 3}} }
    }
    set out {}
    foreach t $split {
        set nf [list 0 0 $turn]
        set nb [list 0 0 [expr {-$turn}]]
        lappend out [list [lmap i $t { lindex $front $i }] [list $nf $nf $nf]]
        lappend out [list [lmap i [lreverse $t] { lindex $back $i }] [list $nb $nb $nb]]
    }
    for {set i 0} {$i < 4} {incr i} {
        set j [expr {($i + 1) % 4}]
        set a [lindex $back $i]
        set b [lindex $back $j]
        set c [lindex $front $j]
        set d [lindex $front $i]
        set n [Unit [cross [sub $b $a] [sub $d $a]]]
        if {$turn < 0} { set n [mul $n -1] }
        lappend out [list [list $a $b $c] [list $n $n $n]] [list [list $a $c $d] [list $n $n $n]]
    }
    return $out
}

# --- the website's add, box, rail and disc ------------------------------------------------

# rotateX(rx).rotateY(ry).rotateZ(rz).translate(x, y, z), on a point or a normal.
proc ::foldpark::carts::Turn {v rx ry rz} {
    foreach {x y z} $v break
    set y1 [expr {$y * cos($rx) - $z * sin($rx)}]
    set z1 [expr {$y * sin($rx) + $z * cos($rx)}]
    set x2 [expr {$x * cos($ry) + $z1 * sin($ry)}]
    set z2 [expr {-$x * sin($ry) + $z1 * cos($ry)}]
    list [expr {$x2 * cos($rz) - $y1 * sin($rz)}] [expr {$x2 * sin($rz) + $y1 * cos($rz)}] $z2
}

proc ::foldpark::carts::Add {finish tris {x 0} {y 0} {z 0} {rx 0} {ry 0} {rz 0}} {
    variable Out
    set at [list $x $y $z]
    foreach t $tris {
        foreach {vs ns} $t break
        lappend Out [list $finish tri [lmap v $vs { add [Turn $v $rx $ry $rz] $at }] \
            [lmap n $ns { Turn $n $rx $ry $rz }]]
    }
}

proc ::foldpark::carts::B {finish size at {radius 0.025} {rx 0} {ry 0} {rz 0}} {
    Add $finish [rounded_box {*}$size $radius] {*}$at $rx $ry $rz
}

# A disc: CylinderGeometry(radius, radius, length) along Y, turned onto X
# (rotateZ π/2), or onto Z for a front disc (rotateX π/2).
proc ::foldpark::carts::Disc {finish radius length x y z {front 0}} {
    variable Out
    if {$front} { set axis {0 0 1} } else { set axis {1 0 0} }
    set c [list $x $y $z]
    lappend Out [list $finish cyl [addscaled $c $axis [expr {-$length / 2.0}]] \
        [addscaled $c $axis [expr {$length / 2.0}]] $radius]
}

# A rail: TubeGeometry on a centripetal Catmull–Rom curve through the
# points, 3 segments a point, as cylinders between the curve's spaced points
# and spheres at the joints.
proc ::foldpark::carts::Rail {finish radius points} {
    variable Out
    set c [::foldpark::curve::catmull $points 0]
    set pts [::foldpark::curve::spaced $c [expr {3 * [llength $points]}]]
    foreach a [lrange $pts 0 end-1] b [lrange $pts 1 end] {
        lappend Out [list $finish cyl $a $b $radius]
    }
    foreach p [lrange $pts 1 end-1] { lappend Out [list $finish sph $p $radius] }
}

# --- the cars -----------------------------------------------------------------------------

# A car's parts; lead 0 is the second car (0.865 along its length).
proc ::foldpark::carts::parts {name lead} {
    variable Cache
    variable Out
    variable SECOND
    Known $name
    set lead [expr {$lead ? 1 : 0}]
    if {[dict exists $Cache $name,$lead]} { return [dict get $Cache $name,$lead] }
    set Out {}
    Build [web $name]
    set out $Out
    set Out {}
    if {!$lead} {
        set k $SECOND
        set out [lmap p $out {
            switch -- [lindex $p 1] {
                tri {
                    list [lindex $p 0] tri [lmap v [lindex $p 2] { lset v 2 [expr {[lindex $v 2] * $k}] }] \
                        [lmap n [lindex $p 3] { Unit [lset n 2 [expr {[lindex $n 2] / $k}]] }]
                }
                cyl {
                    foreach {f - a b r} $p break
                    list $f cyl [lset a 2 [expr {[lindex $a 2] * $k}]] [lset b 2 [expr {[lindex $b 2] * $k}]] $r
                }
                sph {
                    foreach {f - c r} $p break
                    list $f sph [lset c 2 [expr {[lindex $c 2] * $k}]] $r
                }
            }
        }]
    }
    dict set Cache $name,$lead $out
    return $out
}

proc ::foldpark::carts::Build {id} {
    variable GAUGE
    variable PI
    set G $GAUGE
    set sides {-1 1}
    B graphite {1.14 0.15 2.12} {0 0.26 0} 0.07
    foreach side $sides {
        foreach z {-0.73 0.73} {
            B graphite {0.072 0.445 0.154} [list [expr {$side * ($G - 0.117)}] 0.04 $z] 0.035
            Disc rubber 0.14 0.272 [expr {$side * ($G + 0.054)}] 0.206 $z
            Disc metal 0.103 0.02 [expr {$side * ($G + 0.19)}] 0.206 $z
            Disc graphite 0.074 0.024 [expr {$side * ($G + 0.194)}] 0.206 $z
            Disc paint 0.044 0.027 [expr {$side * ($G + 0.204)}] 0.206 $z
            Disc rubber 0.09 0.225 [expr {$side * ($G + 0.01)}] -0.156 $z
            Disc metal 0.054 0.025 [expr {$side * ($G + 0.123)}] -0.156 $z
            Disc graphite 0.025 0.025 [expr {$side * ($G + 0.137)}] -0.156 $z
        }
    }
    # the bucket seat, bolster and lap restraint
    B rubber {0.87 0.13 1.04} {0 0.39 0.09} 0.06
    B graphite {0.84 0.78 0.22} {0 0.75 0.6} 0.09 -0.16
    B paint {0.58 0.34 0.22} {0 1.11 0.68} 0.095
    B rubber {0.46 0.22 0.12} {0 1.115 0.585} 0.057
    foreach s $sides {
        B paint {0.14 0.62 0.33} [list [expr {0.36 * $s}] 0.755 0.49] 0.065 -0.18
        B metal {0.12 0.06 0.028} [list [expr {0.19 * $s}] 0.965 0.511]
        B graphite {0.13 0.13 1.04} [list [expr {$s * 0.43}] 0.525 0.005] 0.06
        if {$id eq "jet"} {
            B taillamp {0.22 0.058 0.04} [list [expr {$s * 0.238}] 0.538 1.132]
        } else {
            B taillamp {0.31 0.058 0.05} [list [expr {$s * 0.36}] 0.46 1.054]
        }
    }
    Rail metal 0.03 {{-0.44 0.44 -0.44} {-0.4 0.65 -0.48} {-0.27 0.68 -0.49} {0.27 0.68 -0.49} {0.4 0.65 -0.48} {0.44 0.44 -0.44}}
    B rubber {0.64 0.085 0.09} {0 0.68 -0.49} 0.04
    B paint {1.1 0.3 0.38} {0 0.44 0.875} 0.08
    switch -- $id {
        jet { Jet }
        capsule { Capsule }
        nova { Nova }
        pulse { Pulse }
        default { Comet }
    }
}

# Skylark: swept wings, twin stabilisers, two engines.
proc ::foldpark::carts::Jet {} {
    variable PI
    set fuselage {{-1.64 0.025 0.314 0.35} {-1.43 0.173 0.275 0.444} {-1.1 0.334 0.246 0.538}
        {-0.75 0.5 0.244 0.626} {-0.465 0.568 0.256 0.624} {-0.37 0.566 0.301 0.495}}
    Add accent [shell $fuselage]
    Add paint [shell [lmap s $fuselage {
        foreach {z w - top} $s break
        list $z [expr {$w * 0.29}] [expr {$top - 0.03}] [expr {$top + 0.012}]
    }]]
    Add paint [shell {{0.59 0.54 0.31 0.76} {0.78 0.56 0.33 0.89} {1.13 0.44 0.42 0.76}}]
    set h [expr {$PI / 2}]
    foreach s {-1 1} {
        B accent {0.174 0.32 1.42} [list [expr {$s * 0.51}] 0.472 0.17] 0.074
        B paint {0.113 0.055 1.39} [list [expr {$s * 0.518}] 0.617 0.15] 0.022
        Add accent [foil [Xs $s {{0.37 -0.415} {1.42 0.258} {1.4 0.695} {0.37 0.59}}] 0.058] 0 0.55 0 $h
        Add paint [foil [Xs $s {{1.31 0.179} {1.61 0.38} {1.59 0.72} {1.31 0.693}}] 0.072] 0 0.55 0 $h
        B taillamp {0.06 0.075 0.225} [list [expr {$s * 1.59}] 0.578 0.47]
        set tilt [expr {-$s * 0.21}]
        Add paint [foil {{-0.47 0.61} {-0.98 1.32} {-1.16 1.32} {-1.08 0.6}} 0.065] [expr {$s * 0.35}] 0 0 0 $h $tilt
        Add accent [foil {{-0.887 1.197} {-0.94 1.265} {-1.15 1.265} {-1.14 1.197}} 0.077] [expr {$s * 0.35}] 0 0 0 $h $tilt
        set x [expr {$s * 0.857}]
        Disc paint 0.207 0.986 $x 0.504 0.167 1
        Disc metal 0.215 0.071 $x 0.504 -0.33 1
        Disc rubber 0.176 0.012 $x 0.504 -0.365 1
        for {set blade 0} {$blade < 10} {incr blade} {
            set a [expr {$blade / 5.0 * $PI}]
            Add metal [box 0.028 0.113 0.012] [expr {$x - 0.106 * sin($a)}] [expr {0.504 + 0.106 * cos($a)}] -0.376 0 0 [expr {$a + 0.28}]
        }
        Disc headlamp 0.055 0.026 $x 0.504 -0.38 1
        Disc graphite 0.175 0.156 $x 0.504 0.716 1
        Disc headlamp 0.131 0.014 $x 0.504 0.797 1
        Disc paint 0.092 0.012 $x 0.504 0.808 1
        Rail headlamp 0.024 [Xs3 $s {{0.216 0.528 -1.06} {0.31 0.576 -0.859} {0.42 0.617 -0.67}}]
    }
}

# Orbit: a rounded nose, a luminous equator, the rear halo.
proc ::foldpark::carts::Capsule {} {
    variable PI
    foreach {f w h d} {paint 0.675 0.25 0.913 graphite 0.692 0.121 0.94 headlamp 0.696 0.043 0.95} {
        Add $f [sphere 32 16 $PI $PI [list $w $h $d]] 0 0.448 -0.46
    }
    Add accent [torus 0.616 0.081 10 48] 0 0.789 0.819
    Add taillamp [torus 0.614 0.026 8 48] 0 0.789 0.749
    Disc graphite 0.32 0.2 0 0.728 0.957 1
    Disc accent 0.246 0.11 0 0.728 1.042 1
    Disc paint 0.191 0.09 0 0.728 1.061 1
    foreach s {-1 1} {
        set x [expr {$s * 0.611}]
        Add paint [sphere 24 16 0 "" {0.217 0.242 1.06}] $x 0.497 -0.004
        Add accent [sphere 24 16 0 "" {0.21 0.177 0.903}] [expr {$s * 0.661}] 0.507 -0.114
        Disc metal 0.195 0.115 [expr {$s * 0.836}] 0.522 0.055
        Disc graphite 0.147 0.042 [expr {$s * 0.879}] 0.522 0.055
        Disc taillamp 0.101 0.025 [expr {$s * 0.895}] 0.522 0.055
        Disc paint 0.064 0.025 [expr {$s * 0.9}] 0.522 0.055
        Disc paint 0.235 0.472 $x 0.621 0.789 1
        Disc accent 0.236 0.086 $x 0.621 1.026 1
        Disc graphite 0.193 0.114 $x 0.621 1.073 1
        Disc taillamp 0.153 0.035 $x 0.621 1.121 1
        Disc headlamp 0.092 0.027 $x 0.621 1.13 1
        Rail taillamp 0.019 [Xs3 $s {{0.602 0.628 -0.878} {0.635 0.709 -0.56} {0.624 0.734 -0.194}}]
        Rail accent 0.042 [Xs3 $s {{0.25 0.656 -0.537} {0.174 0.663 -0.907} {0.079 0.536 -1.244}}]
    }
}

# Nova: a rounded touring car, chrome beltline, wraparound bumper, round lamps.
proc ::foldpark::carts::Nova {} {
    B paint {1.32 0.43 0.95} {0 0.46 -0.771} 0.2
    B metal {1.36 0.11 0.39} {0 0.29 -1.129} 0.055
    B graphite {0.5 0.18 0.07} {0 0.476 -1.23} 0.035
    foreach y {0.43 0.48 0.53} { B metal {0.41 0.014 0.025} [list 0 $y -1.266] }
    foreach s {-1 1} {
        B paint {0.22 0.44 1.78} [list [expr {$s * 0.557}] 0.483 0.18] 0.107
        B accent {0.05 0.14 1.88} [list [expr {$s * 0.648}] 0.49 0.053]
        B metal {0.048 0.041 1.95} [list [expr {$s * 0.647}] 0.57 0.047]
        Disc metal 0.139 0.11 [expr {$s * 0.42}] 0.507 -1.18 1
        Disc headlamp 0.103 0.04 [expr {$s * 0.42}] 0.507 -1.238 1
        B graphite {0.071 0.023 0.65} [list [expr {$s * 0.075}] 0.671 -0.765]
        Rail metal 0.029 [Xs3 $s {{0.56 0.67 -0.17} {0.55 0.756 0} {0.55 0.78 0.63} {0.52 0.65 0.858}}]
    }
}

# Pulse: split outriggers, horizontal running lights, a central keel.
proc ::foldpark::carts::Pulse {} {
    Add accent [shell {{-1.44 0.12 0.26 0.3} {-1.1 0.36 0.23 0.52} {-0.58 0.46 0.25 0.63} {-0.43 0.46 0.3 0.53}}]
    foreach s {-1 1} {
        Add paint [shell {{-1.4 0.04 0.35 0.419} {-1.19 0.122 0.279 0.53} {-0.69 0.17 0.265 0.7}
            {0.253 0.153 0.29 0.58} {0.785 0.166 0.32 0.837} {1.13 0.109 0.48 0.965}}] [expr {$s * 0.523}]
        Add accent [shell {{-1.03 0.035 0.35 0.429} {-0.28 0.115 0.32 0.558} {0.88 0.121 0.38 0.599}
            {1.09 0.061 0.458 0.578}}] [expr {$s * 0.608}]
        Rail headlamp 0.024 [Xs3 $s {{0.43 0.483 -1.22} {0.556 0.489 -1.278} {0.636 0.52 -1.149} {0.671 0.547 -0.854}}]
        B headlamp {0.045 0.034 1.36} [list [expr {$s * 0.729}] 0.471 0.173] 0.016 0.058
        B taillamp {0.106 0.327 0.04} [list [expr {$s * 0.522}] 0.745 1.134]
    }
    B metal {0.76 0.078 0.11} {0 0.654 -0.68} 0.035
}

# Comet: a narrow racing nose, a centre stripe, a high rear wing.
proc ::foldpark::carts::Comet {} {
    set hood {{-1.49 0.175 0.257 0.34} {-1.35 0.26 0.22 0.431} {-0.79 0.35 0.25 0.606} {-0.49 0.53 0.26 0.64}
        {-0.35 0.55 0.27 0.51}}
    Add paint [shell $hood]
    Add accent [shell [lmap s $hood {
        foreach {z w - top} $s break
        list $z [expr {$w * 0.225}] [expr {$top - 0.029}] [expr {$top + 0.009}]
    }]]
    B graphite {1.36 0.078 0.27} {0 0.231 -1.29} 0.034
    B paint {1.37 0.1 0.235} {0 0.922 0.968} 0.041 -0.1
    foreach s {-1 1} {
        B graphite {0.078 0.497 0.104} [list [expr {$s * 0.359}] 0.698 0.902] 0.018 0.25
        B graphite {0.052 0.2 0.31} [list [expr {$s * 0.675}] 0.929 0.954]
        B paint {0.075 0.19 0.34} [list [expr {$s * 0.654}] 0.303 -1.29]
        Add paint [shell {{-1.21 0.06 0.27 0.347} {-1.0 0.117 0.219 0.483} {-0.45 0.168 0.237 0.59}
            {0.2 0.15 0.25 0.56} {0.73 0.163 0.255 0.701} {1.022 0.135 0.26 0.592}}] [expr {$s * 0.492}]
        B headlamp {0.157 0.056 0.111} [list [expr {$s * 0.476}] 0.46 -1.007] 0.027 -0.32
        B accent {0.035 0.07 0.81} [list [expr {$s * 0.636}] 0.46 0.2] 0.016 -0.1
        foreach z {-0.34 -0.46 -0.58} {
            B graphite {0.038 0.146 0.051} [list [expr {$s * 0.645}] 0.39 $z] 0.018 0.44
        }
    }
}

# Mirrored outlines and points: x times side.
proc ::foldpark::carts::Xs {s pts} { lmap p $pts { lset p 0 [expr {$s * [lindex $p 0]}] } }
proc ::foldpark::carts::Xs3 {s pts} { Xs $s $pts }

# A car as graphics items, by finish: its colour, its material, its parts. have is the
# materials this VMD has: a finish whose material it lacks is Opaque. (Numbers have four
# decimals: VMD reads short ones faster.)
proc ::foldpark::carts::items {name lead have} {
    variable MATERIALS
    set colors [colors $name]
    set items {}
    set by [dict create]
    foreach p [parts $name $lead] { dict lappend by [lindex $p 0] $p }
    dict for {finish some} $by {
        set mat [dict get $MATERIALS $finish]
        if {$mat ni $have} { set mat Opaque }
        lappend items [list color [dict get $colors $finish]] [list material $mat]
        foreach p $some {
            switch -- [lindex $p 1] {
                tri { lappend items [list trinorm {*}[lmap v [lindex $p 2] { F4 $v }] {*}[lmap n [lindex $p 3] { F4 $n }]] }
                cyl { lappend items [list cylinder [F4 [lindex $p 2]] [F4 [lindex $p 3]] radius [lindex $p 4] resolution 20 filled yes] }
                sph { lappend items [list sphere [F4 [lindex $p 2]] radius [lindex $p 3] resolution 10] }
            }
        }
    }
    return $items
}
proc ::foldpark::carts::F4 {v} { lmap x $v { format %.4f $x } }

package provide foldpark::carts 0.1.0
