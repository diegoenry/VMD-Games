# foldpark::track — the coaster track of a protein or nucleic-acid chain,
# ported from the website's coasterMath.js (Foldpark/src) operation for
# operation: control points (smoothing, α-helix corkscrews, widened bends,
# rounded corners), the return lift, the sampled track with its frames and
# banking, and the bend speed limits. Points are {x y z} in the website's
# world space (1 Å = 1.65 m, lifted above the park's ground).
#
# A control point's meta is a dict {resFloat f isLift 0|1 loopWeight w
# inwardDir {x y z}|""}.

package require Tcl 8.6-
package require foldpark::vec 0.1
package require foldpark::curve 0.1

namespace eval ::foldpark::track {
    variable WORLD_SCALE 1.65
    variable MIN_GROUND_CLEARANCE 4.5
    variable PI [expr {acos(-1)}]
    namespace import ::foldpark::vec::*
}

# The chain to ride and its guide atoms in world space, as buildCoasterTrack
# places them: {chain C rawPoints {…} yShift y}. The ground offset is taken
# over every chain of the structure.
proc ::foldpark::track::world {structure chainId helixLoopScale} {
    variable WORLD_SCALE
    variable MIN_GROUND_CLEARANCE
    set chains [dict get $structure chains]
    set chain [lindex $chains 0]
    foreach c $chains {
        if {[dict get $c id] eq $chainId} { set chain $c; break }
    }
    lassign [dict get $structure center] cx cy cz
    set minRawY Inf
    foreach c $chains {
        foreach r [dict get $c residues] {
            set wy [expr {([dict get $r y] - $cy) * $WORLD_SCALE}]
            if {$wy < $minRawY} { set minRawY $wy }
        }
    }
    set extra [expr {max(0, ($helixLoopScale - 0.8) * 3.5)}]
    set yShift [expr {$MIN_GROUND_CLEARANCE + $extra - $minRawY}]
    set raw [lmap r [dict get $chain residues] {
        list [expr {([dict get $r x] - $cx) * $WORLD_SCALE}] \
             [expr {([dict get $r y] - $cy) * $WORLD_SCALE + $yShift}] \
             [expr {([dict get $r z] - $cz) * $WORLD_SCALE}]
    }]
    dict create chain $chain rawPoints $raw yShift $yShift
}

# Gaussian smoothing along the sequence, the termini fixed
# (smoothBackbonePoints).
proc ::foldpark::track::smooth {points smoothing} {
    set n [llength $points]
    if {$smoothing <= 0.001 || $n < 4} { return $points }
    set sigma [expr {2.8 * $smoothing}]
    set radius [expr {max(1, entier(ceil($sigma * 3)))}]
    set weights {}
    for {set k -$radius} {$k <= $radius} {incr k} {
        lappend weights [expr {exp(-($k * $k) / (2 * $sigma * $sigma))}]
    }
    set out {}
    for {set i 0} {$i < $n} {incr i} {
        set sx 0.0; set sy 0.0; set sz 0.0; set wSum 0.0
        for {set k -$radius} {$k <= $radius} {incr k} {
            set idx [expr {$i + $k}]
            if {$idx < 0} { set idx [expr {min($n - 1, -$idx)}] }
            if {$idx >= $n} { set idx [expr {max(0, 2 * ($n - 1) - $idx)}] }
            set w [lindex $weights [expr {$k + $radius}]]
            lassign [lindex $points $idx] x y z
            set sx [expr {$sx + $x * $w}]
            set sy [expr {$sy + $y * $w}]
            set sz [expr {$sz + $z * $w}]
            set wSum [expr {$wSum + $w}]
        }
        set s [list [expr {$sx / $wSum}] [expr {$sy / $wSum}] [expr {$sz / $wSum}]]
        if {$i == 0 || $i == $n - 1} {
            set s [lindex $points $i]
        } elseif {$i == 1 || $i == $n - 2} {
            set s [lerp $s [lindex $points $i] 0.35]
        }
        lappend out $s
    }
    return $out
}

# v, perpendicular to t1, carried into the plane perpendicular to t2
# (parallelTransportVec).
proc ::foldpark::track::transport {v t1 t2} {
    set axis [cross $t1 $t2]
    set sinA [len $axis]
    set cosA [clamp [dot $t1 $t2] -1 1]
    set out $v
    if {$sinA > 1e-6} {
        set axis [mul $axis [expr {1.0 / $sinA}]]
        set out [axis_angle $out $axis [expr {atan2($sinA, $cosA)}]]
    }
    addscaled $out $t2 [expr {-[dot $out $t2]}]
}

# A raised cosine from 0 to 1 and back, flat at both ends (helixEnvelope).
proc ::foldpark::track::envelope {m L taper} {
    variable PI
    if {$L <= 0} { return 0 }
    set tIn [clamp [expr {$m / max(0.25, $taper)}] 0 1]
    set tOut [clamp [expr {($L - $m) / max(0.25, $taper)}] 0 1]
    expr {0.5 * (1 - cos($PI * $tIn)) * (0.5 * (1 - cos($PI * $tOut)))}
}

proc ::foldpark::track::Knot {resFloat} {
    dict create resFloat $resFloat isLift 0 loopWeight 0 inwardDir ""
}

# The control points of a protein or nucleic-acid track, every α-helix of
# four residues or more a corkscrew around its axis
# (buildProteinControlPointsWithHelixLoops, then roundTrackCorners):
# {controlPoints {…} ctrlMeta {…}}.
proc ::foldpark::track::control_points {residues rawPoints smoothing helixLoopScale} {
    variable PI
    set n [llength $residues]
    set base [smooth $rawPoints $smoothing]
    set axisPoints [smooth $rawPoints 0.88]

    # α-helix runs of 4 residues or more
    set runs [dict create]
    set mask [lrepeat $n 0.0]
    set ss [lmap r $residues {dict get $r ss}]
    set idx 0
    while {$idx < $n} {
        if {[lindex $ss $idx] eq "HELIX"} {
            set end $idx
            while {$end + 1 < $n && [lindex $ss [expr {$end + 1}]] eq "HELIX"} { incr end }
            if {$end - $idx + 1 >= 4 && $helixLoopScale > 0.05} {
                dict set runs $idx $end
                for {set k $idx} {$k <= $end} {incr k} { lset mask $k 1.0 }
                set idx [expr {$end + 1}]
                continue
            }
        }
        incr idx
    }

    # blend the path onto the helix axis over the residues around each cap
    set smoothMask $mask
    for {set pass 0} {$pass < 4} {incr pass} {
        set next {}
        for {set k 0} {$k < $n} {incr k} {
            set prev [lindex $smoothMask [expr {max(0, $k - 1)}]]
            set nxt [lindex $smoothMask [expr {min($n - 1, $k + 1)}]]
            lappend next [expr {max([lindex $mask $k], 0.5 * [lindex $smoothMask $k] + 0.25 * $prev + 0.25 * $nxt)}]
        }
        set smoothMask $next
    }
    set guide {}
    for {set k 0} {$k < $n} {incr k} {
        lappend guide [lerp [lindex $base $k] [lindex $axisPoints $k] [lindex $smoothMask $k]]
    }

    set cps {}
    set metas {}
    set i 0
    while {$i < $n} {
        if {![dict exists $runs $i]} {
            lappend cps [lindex $guide $i]
            lappend metas [Knot $i]
            incr i
            continue
        }
        set start $i
        set end [dict get $runs $i]
        set L [expr {$end - $start}]
        set axisCurve [::foldpark::curve::catmull [lrange $guide $start $end] 0]

        # the axis's tangents and a transported frame at each residue
        set intT {}; set intU {}; set intV {}
        for {set m 0} {$m <= $L} {incr m} {
            set t [norm [::foldpark::curve::tangent $axisCurve [expr {double($m) / $L}]]]
            lappend intT $t
            if {$m == 0} {
                if {abs([lindex $t 1]) < 0.9} { set ref {0 1 0} } else { set ref {1 0 0} }
                set u0 [norm [addscaled $ref $t [expr {-[dot $ref $t]}]]]
                lappend intU $u0
                lappend intV [norm [cross $t $u0]]
            } else {
                set um [norm [transport [lindex $intU end] [lindex $intT end-1] $t]]
                lappend intU $um
                lappend intV [norm [cross $t $um]]
            }
        }

        # the helix's radius, handedness and phase from its own atoms
        set rSum 0.0; set rCount 0; set handed 0.0
        for {set m 1} {$m < $L} {incr m} {
            set axPt [::foldpark::curve::point $axisCurve [expr {double($m) / $L}]]
            set tm [lindex $intT $m]
            set d [sub [lindex $rawPoints [expr {$start + $m}]] $axPt]
            set d [addscaled $d $tm [expr {-[dot $d $tm]}]]
            set rLen [len $d]
            if {$rLen > 0.4} {
                set rSum [expr {$rSum + $rLen}]
                incr rCount
            }
            if {$m + 1 <= $L} {
                set axNext [::foldpark::curve::point $axisCurve [expr {double($m + 1) / $L}]]
                set dNext [sub [lindex $rawPoints [expr {$start + $m + 1}]] $axNext]
                set handed [expr {$handed + [dot [cross $d $dNext] $tm]}]
            }
        }
        if {$rCount > 0} {
            set atomicRadius [clamp [expr {$rSum / $rCount}] 3.2 4.8]
        } else {
            set atomicRadius 3.8
        }
        if {$handed >= 0} { set sign 1 } else { set sign -1 }
        set omega [expr {$sign * ((2 * $PI) / 3.6)}]
        set cosSum 0.0; set sinSum 0.0
        for {set m 1} {$m < $L} {incr m} {
            set axPt [::foldpark::curve::point $axisCurve [expr {double($m) / $L}]]
            set d [sub [lindex $rawPoints [expr {$start + $m}]] $axPt]
            set x [dot $d [lindex $intU $m]]
            set y [dot $d [lindex $intV $m]]
            if {$x * $x + $y * $y > 0.1} {
                set psi [expr {atan2($y, $x) - $omega * $m}]
                set cosSum [expr {$cosSum + cos($psi)}]
                set sinSum [expr {$sinSum + sin($psi)}]
            }
        }
        if {$cosSum * $cosSum + $sinSum * $sinSum > 1e-4} {
            set phi0 [expr {atan2($sinSum, $cosSum)}]
        } else {
            set phi0 0
        }
        set loopRadius [expr {$atomicRadius * $helixLoopScale}]

        # four samples a residue around the axis, the loop tapering in and out
        set subPerRes 4
        set totalSub [expr {$L * $subPerRes}]
        set taper [expr {min(2.2, $L * 0.35)}]
        set prevTan [lindex $intT 0]
        set curU [lindex $intU 0]
        for {set step 0} {$step <= $totalSub} {incr step} {
            set m [expr {double($step) / $subPerRes}]
            set s [expr {double($step) / $totalSub}]
            set axPt [::foldpark::curve::point $axisCurve $s]
            set tan [norm [::foldpark::curve::tangent $axisCurve $s]]
            if {$step > 0} {
                set curU [norm [transport $curU $prevTan $tan]]
                set prevTan $tan
            }
            set curV [norm [cross $tan $curU]]
            set phase [expr {$phi0 + $omega * $m}]
            set radialOut [norm [addscaled [mul $curU [expr {cos($phase)}]] $curV [expr {sin($phase)}]]]
            set env [envelope $m $L $taper]
            lappend cps [addscaled $axPt $radialOut [expr {$env * $loopRadius}]]
            lappend metas [dict create resFloat [expr {$start + $m}] isLift 0 loopWeight $env \
                inwardDir [mul $radialOut -1]]
        }
        set i [expr {$end + 1}]
    }
    round_corners $cps $metas $smoothing
}

# Tight turns spread over their three points, the ends, helix loops and the
# fold itself held (widenTightBends).
proc ::foldpark::track::widen {anchors meta radius budget} {
    set points $anchors
    set count [llength $points]
    set inward [lmap m $meta { expr {[dict get $m inwardDir] ne ""} }]
    for {set pass 0} {$pass < 10} {incr pass} {
        for {set j 1} {$j < $count - 1} {incr j} {
            if {$pass % 2} { set k [expr {$count - 1 - $j}] } else { set k $j }
            if {[lindex $inward $k]} continue
            set aDir [sub [lindex $points $k] [lindex $points [expr {$k - 1}]]]
            set bDir [sub [lindex $points [expr {$k + 1}]] [lindex $points $k]]
            set lA [len $aDir]
            set lB [len $bDir]
            if {min($lA, $lB) < 0.01} continue
            set aDir [mul $aDir [expr {1.0 / $lA}]]
            set bDir [mul $bDir [expr {1.0 / $lB}]]
            set cos [clamp [dot $aDir $bDir] -1 1]
            set turn [expr {acos($cos)}]
            set limit [expr {2 * atan(0.45 * min($lA, $lB) / $radius)}]
            if {$turn <= $limit} continue
            set sin [expr {max(0.01, sin($turn))}]
            set g0 [mul [addscaled $bDir $aDir [expr {-$cos}]] [expr {1.0 / ($lA * $sin)}]]
            set g2 [mul [sub [mul $bDir $cos] $aDir] [expr {1.0 / ($lB * $sin)}]]
            set g1 [mul [add $g0 $g2] -1]
            set g [list $g0 $g1 $g2]
            set normSq 0.0
            for {set side 0} {$side < 3} {incr side} {
                set index [expr {$k - 1 + $side}]
                if {$index == 0 || $index == $count - 1 || [lindex $inward $index]} {
                    lset g $side {0.0 0.0 0.0}
                }
                set gs [lindex $g $side]
                set normSq [expr {$normSq + [dot $gs $gs]}]
            }
            if {$normSq < 1e-8} continue
            set f [expr {-0.55 * ($turn - $limit) / $normSq}]
            for {set side 0} {$side < 3} {incr side} {
                set index [expr {$k - 1 + $side}]
                set p [addscaled [lindex $points $index] [lindex $g $side] $f]
                set anchor [lindex $anchors $index]
                lset points $index [add $anchor [clamplen [sub $p $anchor] 0 $budget]]
            }
        }
    }
    return $points
}

# Each bend trimmed and replaced by a circular fillet, a rational quadratic
# Bézier tangent to both straight spans (roundTrackCorners).
proc ::foldpark::track::round_corners {anchors meta smoothing {radius 10} {maxShift 5}} {
    set strength [smoothstep $smoothing 0.15 0.55]
    if {$strength == 0} { return [dict create controlPoints $anchors ctrlMeta $meta] }
    set points [widen $anchors $meta [expr {$radius * $smoothing}] [expr {$maxShift * $smoothing * $strength}]]
    set count [llength $points]
    set original ""
    if {$strength < 1} { set original [::foldpark::curve::catmull $anchors 0] }
    set cps [list [lindex $points 0]]
    set metas [list [lindex $meta 0]]
    for {set i 1} {$i < $count - 1} {incr i} {
        set prev [lindex $points [expr {$i - 1}]]
        set corner [lindex $points $i]
        set next [lindex $points [expr {$i + 1}]]
        set incoming [sub $corner $prev]
        set outgoing [sub $next $corner]
        set before [len $incoming]
        set after [len $outgoing]
        set mPrev [lindex $meta [expr {$i - 1}]]
        set mHere [lindex $meta $i]
        set mNext [lindex $meta [expr {$i + 1}]]
        if {[dict get $mPrev inwardDir] ne "" || [dict get $mHere inwardDir] ne "" ||
                [dict get $mNext inwardDir] ne "" || min($before, $after) < 0.01} {
            lappend cps $corner
            lappend metas $mHere
            continue
        }
        set incoming [mul $incoming [expr {1.0 / $before}]]
        set outgoing [mul $outgoing [expr {1.0 / $after}]]
        set turn [expr {acos([clamp [dot $incoming $outgoing] -1 1])}]
        set trim [expr {min($before, $after) * min(0.48, $smoothing * 0.68)}]
        if {$turn < 0.15 || $trim < 0.02} {
            lappend cps $corner
            lappend metas $mHere
            continue
        }
        set a [addscaled $corner $incoming [expr {-$trim}]]
        set b [addscaled $corner $outgoing $trim]
        set rHere [dict get $mHere resFloat]
        set from [flerp $rHere [dict get $mPrev resFloat] [expr {$trim / $before}]]
        set to [flerp $rHere [dict get $mNext resFloat] [expr {$trim / $after}]]
        set weight [expr {cos($turn / 2)}]
        set steps [expr {max(2, entier(ceil($turn / 0.4)))}]
        for {set j 0} {$j <= $steps} {incr j} {
            set t [expr {double($j) / $steps}]
            set v [expr {1 - $t}]
            set wA [expr {$v * $v}]
            set wC [expr {2 * $v * $t * $weight}]
            set wB [expr {$t * $t}]
            set p [addscaled [addscaled [mul $a $wA] $corner $wC] $b $wB]
            set p [mul $p [expr {1.0 / ($wA + $wC + $wB)}]]
            if {$original ne ""} {
                set knot [expr {$i + [flerp [expr {-$trim / $before}] [expr {$trim / $after}] $t]}]
                set o [::foldpark::curve::point $original [expr {$knot / ($count - 1)}]]
                set p [lerp $p $o [expr {1 - $strength}]]
            }
            lappend cps $p
            lappend metas [dict replace $mHere resFloat [flerp $from $to $t]]
        }
    }
    lappend cps [lindex $points end]
    lappend metas [lindex $meta end]
    dict create controlPoints $cps ctrlMeta $metas
}

# The scenic lift from the last residue back to the first, outside the fold
# (buildExteriorReturnWaypoints).
proc ::foldpark::track::return_waypoints {points} {
    variable MIN_GROUND_CLEARANCE
    set n [llength $points]
    set pN [lindex $points 0]
    set pC [lindex $points end]
    set center {0.0 0.0 0.0}
    foreach p $points { set center [add $center $p] }
    set center [mul $center [expr {1.0 / $n}]]
    set maxR 8
    set maxY -Inf
    foreach p $points {
        set maxR [expr {max($maxR, [dist $p $center])}]
        set maxY [expr {max($maxY, [lindex $p 1])}]
    }
    set tanC [norm [sub $pC [lindex $points end-1]]]
    set tanN [norm [sub [lindex $points 1] $pN]]
    set dirC [sub $pC $center]
    if {[dot $dirC $dirC] < 1} { set dirC $tanC }
    set dirC [norm $dirC]
    set dirN [sub $pN $center]
    if {[dot $dirN $dirN] < 1} { set dirN [mul $tanN -1] }
    set dirN [norm $dirN]
    set midDir [add $dirC $dirN]
    if {[dot $midDir $midDir] < 0.08} {
        set up {0 1 0}
        set midDir [cross $dirC $up]
        if {[dot $midDir $midDir] < 0.05} { set midDir {1 0 0} }
        set midDir [addscaled $midDir $up 0.65]
    }
    set midDir [norm $midDir]
    set archRadius [expr {$maxR * 1.22 + 8.0}]
    set summit [addscaled $center $midDir $archRadius]
    lset summit 1 [expr {max([lindex $summit 1], $maxY + 6.5)}]
    set h1 [expr {max(14.0, [dist $pC $summit] * 0.45)}]
    set h2 [expr {max(14.0, [dist $summit $pN] * 0.45)}]
    set summitTan [sub $pN $pC]
    set summitTan [addscaled $summitTan $midDir [expr {-[dot $summitTan $midDir]}]]
    if {[dot $summitTan $summitTan] < 1e-3} { set summitTan {1 0 0} }
    set summitTan [norm $summitTan]
    set bez1 [::foldpark::curve::bezier $pC \
        [addscaled [addscaled $pC $tanC [expr {$h1 * 1.6}]] $dirC [expr {$h1 * 0.15}]] \
        [addscaled $summit $summitTan [expr {-$h1 * 0.45}]] $summit]
    set bez2 [::foldpark::curve::bezier $summit \
        [addscaled $summit $summitTan [expr {$h2 * 0.45}]] \
        [addscaled [addscaled $pN $tanN [expr {-$h2 * 1.6}]] $dirN [expr {$h2 * 0.15}]] $pN]
    set n1 [expr {max(4, entier([jsround [expr {[::foldpark::curve::length $bez1] / 6.5}]]))}]
    set n2 [expr {max(4, entier([jsround [expr {[::foldpark::curve::length $bez2] / 6.5}]]))}]
    set out {}
    for {set k 1} {$k <= $n1} {incr k} {
        set pt [::foldpark::curve::point $bez1 [expr {double($k) / $n1}]]
        lset pt 1 [expr {max($MIN_GROUND_CLEARANCE, [lindex $pt 1])}]
        lappend out $pt
    }
    for {set k 1} {$k < $n2} {incr k} {
        set pt [::foldpark::curve::point $bez2 [expr {double($k) / $n2}]]
        lset pt 1 [expr {max($MIN_GROUND_CLEARANCE, [lindex $pt 1])}]
        lappend out $pt
    }
    return $out
}

package provide foldpark::track 0.1.0
