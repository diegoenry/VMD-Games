# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::track — the coaster track of a protein or nucleic-acid chain, or a
# chromosome model's beads,
# ported from the website's coasterMath.js (Foldpark/src) operation for
# operation: control points (smoothing, α-helix corkscrews, widened bends,
# rounded corners), the return lift, the sampled track with its frames and
# banking, and the bend speed limits. Points are {x y z} in the website's
# world space (1 Å = 1.65 m, lifted above the park's ground; a structure's
# scale, 1.0 when it gives none, first brings a chromosome's beads to 3.8 Å).
#
# A control point's meta is a dict {resFloat f isLift 0|1 loopWeight w
# inwardDir {x y z}|""}.

package require Tcl 8.6-
package require foldpark::vec 0.1
package require foldpark::curve 0.1
package require vmdkit

namespace eval ::foldpark::track {
    variable WORLD_SCALE 1.65
    variable MIN_GROUND_CLEARANCE 4.5
    variable PI [expr {acos(-1)}]
    namespace import ::foldpark::vec::*
}

# The chain to ride and its guide atoms in world space, as buildCoasterTrack
# places them: {chain C rawPoints {…} yShift y scale s}. The ground offset is taken
# over every chain of the structure; scale is the structure's.
proc ::foldpark::track::world {structure chainId helixLoopScale} {
    variable WORLD_SCALE
    variable MIN_GROUND_CLEARANCE
    set chains [dict get $structure chains]
    set chain [lindex $chains 0]
    foreach c $chains {
        if {[dict get $c id] eq $chainId} { set chain $c; break }
    }
    foreach {cx cy cz} [dict get $structure center] break
    set scale 1.0
    if {[dict exists $structure scale]} { set scale [dict get $structure scale] }
    set metres [expr {$WORLD_SCALE * $scale}]
    set minRawY Inf
    foreach c $chains {
        foreach r [dict get $c residues] {
            set wy [expr {([dict get $r y] - $cy) * $metres}]
            if {$wy < $minRawY} { set minRawY $wy }
        }
    }
    set extra [expr {max(0, ($helixLoopScale - 0.8) * 3.5)}]
    set yShift [expr {$MIN_GROUND_CLEARANCE + $extra - $minRawY}]
    set raw [lmap r [dict get $chain residues] {
        list [expr {([dict get $r x] - $cx) * $metres}] \
             [expr {([dict get $r y] - $cy) * $metres + $yShift}] \
             [expr {([dict get $r z] - $cz) * $metres}]
    }]
    dict create chain $chain rawPoints $raw yShift $yShift scale $scale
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
            foreach {x y z} [lindex $points $idx] break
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
proc ::foldpark::track::control_points {residues rawPoints smoothing helixLoopScale {progress ""}} {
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
        vmdkit tick $progress 0 10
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
    round_corners $cps $metas $smoothing 10 5 $progress
}

# The control points of a chromosome (buildChromosomeControlPoints): its beads
# lightly smoothed, those kept where the path leaves a straight line by more
# than a share of the beads' spacing, at least one in 28, the corners rounded.
proc ::foldpark::track::chromosome_points {rawPoints smoothing {progress ""}} {
    set n [llength $rawPoints]
    set backbone [smooth $rawPoints [expr {0.30 * $smoothing}]]
    if {$smoothing <= 0.001} {
        set metas {}
        for {set i 0} {$i < $n} {incr i} { lappend metas [Knot $i] }
        return [dict create controlPoints $backbone ctrlMeta $metas]
    }
    set spacing {}
    set stride [expr {max(1, entier(ceil(($n - 1) / 2048.0)))}]
    for {set i 1} {$i < $n} {incr i $stride} {
        set d [dist [lindex $rawPoints $i] [lindex $rawPoints [expr {$i - 1}]]]
        if {$d > 0} { lappend spacing $d }
    }
    set step 1
    if {[llength $spacing]} { set step [lindex [lsort -real $spacing] [expr {[llength $spacing] / 2}]] }
    set indices {0}
    if {$n < 8} {
        for {set i 1} {$i < $n} {incr i} { lappend indices $i }
    } else {
        for {set i 0} {$i < $n - 1} {incr i 28} {
            lappend indices {*}[KeepSpan $backbone $i [expr {min($n - 1, $i + 28)}] [expr {1.15 * $smoothing * $step}]]
            vmdkit tick $progress 0 10
        }
    }
    # ends at one place, and nothing kept between them: the bead farthest from them
    if {[llength $indices] == 2 && [dist2 [lindex $backbone 0] [lindex $backbone end]] < 1e-12} {
        set farthest 1
        for {set i 2} {$i < $n - 1} {incr i} {
            if {[dist2 [lindex $backbone $i] [lindex $backbone 0]] >
                    [dist2 [lindex $backbone $farthest] [lindex $backbone 0]]} { set farthest $i }
        }
        set indices [linsert $indices 1 $farthest]
    }
    round_corners [lmap i $indices { lindex $backbone $i }] [lmap i $indices { Knot $i }] $smoothing \
        [expr {4.8 * $step}] [expr {1.28 * $step}] $progress
}

# The beads kept after start up to end: end, and before it, wherever a bead
# is farther than tolerance from the straight line between those kept
# (keepSpan; 28 beads at most, so as deep at most).
proc ::foldpark::track::KeepSpan {points start end tolerance} {
    set worst [expr {$tolerance * $tolerance}]
    set split -1
    set a [lindex $points $start]
    set b [lindex $points $end]
    for {set i [expr {$start + 1}]} {$i < $end} {incr i} {
        set error [dist2 [lerp $a $b [expr {double($i - $start) / ($end - $start)}]] [lindex $points $i]]
        if {$error > $worst} { set worst $error; set split $i }
    }
    if {$split < 0} { return [list $end] }
    concat [KeepSpan $points $start $split $tolerance] [KeepSpan $points $split $end $tolerance]
}

# Tight turns spread over their three points, the ends, helix loops and the
# fold itself held (widenTightBends).
proc ::foldpark::track::widen {anchors meta radius budget {progress ""}} {
    set points $anchors
    set count [llength $points]
    set inward [lmap m $meta { expr {[dict get $m inwardDir] ne ""} }]
    for {set pass 0} {$pass < 10} {incr pass} {
        for {set j 1} {$j < $count - 1} {incr j} {
            if {$j % 64 == 0} { vmdkit tick $progress 0 10 }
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
proc ::foldpark::track::round_corners {anchors meta smoothing {radius 10} {maxShift 5} {progress ""}} {
    set strength [smoothstep $smoothing 0.15 0.55]
    if {$strength == 0} { return [dict create controlPoints $anchors ctrlMeta $meta] }
    set points [widen $anchors $meta [expr {$radius * $smoothing}] [expr {$maxShift * $smoothing * $strength}] $progress]
    set count [llength $points]
    set original ""
    if {$strength < 1} { set original [::foldpark::curve::catmull $anchors 0] }
    set cps [list [lindex $points 0]]
    set metas [list [lindex $meta 0]]
    for {set i 1} {$i < $count - 1} {incr i} {
        if {$i % 64 == 0} { vmdkit tick $progress 0 10 }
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

# The speed a bend allows, braking before it rather than at its apex
# (bendSpeedLimits).
proc ::foldpark::track::bend_speeds {curvatures ds closed smoothing} {
    set count [llength $curvatures]
    set lateral [expr {60 / max(0.001, $smoothing)}]
    set limits [lmap k $curvatures { expr {sqrt($lateral / max(0.001, [len $k]))} }]
    if {$closed} { set j [expr {2 * $count - 1}] } else { set j [expr {$count - 2}] }
    for {} {$j >= 0} {incr j -1} {
        set i [expr {$j % $count}]
        set next [expr {($i + 1) % $count}]
        set ln [lindex $limits $next]
        lset limits $i [expr {min([lindex $limits $i], sqrt($ln * $ln + 2 * 5 * $ds))}]
    }
    return $limits
}

# A step's progress (a curve's table, say) told as its stage of the build's ten.
proc ::foldpark::track::Within {progress stage done total} {
    vmdkit tick $progress $stage 10
}

# The whole track of a chain (buildCoasterTrack): options -smoothing 0.62,
# -loops 1.45 (the helix loops' scale), -closed 1 (the return lift),
# -banking 1.15, -progress "" (a kit progress command).
proc ::foldpark::track::build {structure chainId args} {
    variable PI
    variable WORLD_SCALE
    set o [vmdkit opts FOLDPARK "foldpark track build" \
        {-smoothing 0.62 -loops 1.45 -closed 1 -banking 1.15 -progress ""} $args]
    set smoothing [expr {double([dict get $o -smoothing])}]
    set helixLoopScale [expr {double([dict get $o -loops])}]
    set closeLoop [expr {[dict get $o -closed] ? 1 : 0}]
    set banking [expr {double([dict get $o -banking])}]
    set progress [dict get $o -progress]

    set w [world $structure $chainId $helixLoopScale]
    set chain [dict get $w chain]
    set chromosome [dict get $chain isChromosome]
    set residues [dict get $chain residues]
    set nRes [llength $residues]
    set rawPoints [dict get $w rawPoints]
    # residues all within 1 Å of the first (placeholder coordinates): no track
    set p0 [lindex $rawPoints 0]
    set far 0.0
    foreach p $rawPoints { set far [expr {max($far, [::foldpark::vec::dist $p0 $p])}] }
    if {!$chromosome && $far < $WORLD_SCALE} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "[dict get $chain label]: its residues all stand within 1 Å of each other: there is no track to ride"
    }
    set yShift [dict get $w yShift]
    vmdkit tick $progress 0 10

    if {$chromosome} {
        set cm [chromosome_points $rawPoints $smoothing $progress]
    } else {
        set cm [control_points $residues $rawPoints $smoothing $helixLoopScale $progress]
    }
    set cps [dict get $cm controlPoints]
    set metas [dict get $cm ctrlMeta]
    # every corkscrew clears the ground by 2.8 m without flattening it
    set minCtrlY Inf
    foreach p $cps { set minCtrlY [expr {min($minCtrlY, [lindex $p 1])}] }
    set liftUp 0
    if {$minCtrlY < 2.8} {
        set liftUp [expr {2.8 - $minCtrlY}]
        set cps [lmap p $cps { lset p 1 [expr {[lindex $p 1] + $liftUp}]; set p }]
        set rawPoints [lmap p $rawPoints { lset p 1 [expr {[lindex $p 1] + $liftUp}]; set p }]
    }
    set totalYShift [expr {$yShift + $liftUp}]
    set nProteinCtrl [llength $cps]
    if {$closeLoop} {
        foreach wp [return_waypoints $cps] {
            lappend cps $wp
            lappend metas [dict create resFloat [expr {$nRes - 1}] isLift 1 loopWeight 0 inwardDir ""]
        }
    }
    vmdkit tick $progress 1 10

    set ctrlCount [llength $cps]
    set within ""
    if {$progress ne ""} { set within [list ::foldpark::track::Within $progress 1] }
    set spans $ctrlCount
    if {!$closeLoop} { incr spans -1 }
    if {$chromosome} {
        # the table's entries at the control points
        set per [expr {max(1, min(14, 65536 / $spans))}]
        set divisions [expr {$spans * max($per, entier(ceil(1200.0 / $spans)))}]
    } else {
        set divisions [expr {max(3200, $ctrlCount * 14)}]
    }
    set curve [::foldpark::curve::catmull $cps $closeLoop $divisions $within]
    set totalLength [::foldpark::curve::length $curve]
    set nativeEndU 1
    if {$chromosome} {
        if {$closeLoop} {
            set nativeEndU [expr {[lindex [dict get $curve lengths] [expr {($nProteinCtrl - 1) * ($divisions / $spans)}]] / $totalLength}]
        }
        set numSamples [expr {min(16384, max(320, entier(ceil(2.2 * $totalLength)), $nRes * 3))}]
    } else {
        set numSamples [expr {entier([clamp [jsround [expr {$totalLength * 3.2}]] 600 5600])}]
    }
    set points {}
    for {set d 0} {$d <= $numSamples} {incr d} {
        lappend points [::foldpark::curve::point_at $curve [expr {double($d) / $numSamples}]]
        if {$d % 200 == 0} { vmdkit tick $progress [expr {1 + 3.0 * $d / $numSamples}] 10 }
    }
    if {$closeLoop && [llength $points] > 1} { set points [lrange $points 0 end-1] }
    set M [llength $points]
    if {$closeLoop} { set uDiv $M } else { set uDiv [expr {max(1, $M - 1)}] }
    set ds [expr {$totalLength / $uDiv}]
    set totalSegs $spans

    # what each sample is: residue, helix loop, lift
    set sampleMeta {}
    set maxTrackY -Inf
    set minTrackY Inf
    for {set i 0} {$i < $M} {incr i} {
        set u [expr {double($i) / $uDiv}]
        set t [::foldpark::curve::u_to_t $curve $u]
        set segFloat [expr {$t * $totalSegs}]
        set k0 [expr {min($ctrlCount - 1, entier(floor($segFloat)))}]
        if {$closeLoop} {
            set k1 [expr {($k0 + 1) % $ctrlCount}]
        } else {
            set k1 [expr {min($ctrlCount - 1, $k0 + 1)}]
        }
        set frac [expr {$segFloat - floor($segFloat)}]
        set cm0 [lindex $metas $k0]
        set cm1 [lindex $metas $k1]
        if {$chromosome} {
            set isLift [expr {$closeLoop && $segFloat > $nProteinCtrl - 1 + 1e-9}]
        } else {
            set isLift [expr {$closeLoop && $segFloat >= $nProteinCtrl - 0.5}]
        }
        if {$isLift} {
            set resFloat [expr {$nRes - 1}]
        } elseif {$k1 >= $nProteinCtrl} {
            set resFloat [dict get $cm0 resFloat]
        } else {
            set resFloat [flerp [dict get $cm0 resFloat] [dict get $cm1 resFloat] $frac]
        }
        set resFloat [clamp $resFloat 0 [expr {$nRes - 1}]]
        set resIdx [expr {entier([jsround $resFloat])}]
        if {$isLift} {
            set loopWeight 0
        } else {
            set loopWeight [flerp [dict get $cm0 loopWeight] [dict get $cm1 loopWeight] $frac]
        }
        set inwardDir ""
        if {$loopWeight > 0.01} {
            set d0 [dict get $cm0 inwardDir]
            set d1 [dict get $cm1 inwardDir]
            if {$d0 ne "" && $d1 ne ""} {
                set inwardDir [norm [lerp $d0 $d1 $frac]]
            } elseif {$d0 ne ""} {
                set inwardDir $d0
            } else {
                set inwardDir $d1
            }
        }
        set y [lindex $points $i 1]
        if {$y > $maxTrackY} { set maxTrackY $y }
        if {$y < $minTrackY} { set minTrackY $y }
        if {$isLift} { set ss LIFT } else { set ss [dict get [lindex $residues $resIdx] ss] }
        lappend sampleMeta [dict create u $u t $t segFloat $segFloat resFloat $resFloat resIdx $resIdx \
            isLift $isLift loopWeight $loopWeight inwardDir $inwardDir ss $ss]
        if {$i % 200 == 0} { vmdkit tick $progress [expr {4 + 3.0 * $i / $M}] 10 }
    }

    # tangents and curvatures
    set tangents {}
    for {set i 0} {$i < $M} {incr i} {
        if {$i % 512 == 0} { vmdkit tick $progress 7 10 }
        foreach {prev next} [Neighbours $i $M $closeLoop] break
        set tg [norm [sub [lindex $points $next] [lindex $points $prev]]]
        if {[dot $tg $tg] < 0.5} { set tg {0 0 1} }
        lappend tangents $tg
    }
    set curvatures {}
    for {set i 0} {$i < $M} {incr i} {
        if {$i % 512 == 0} { vmdkit tick $progress 7 10 }
        foreach {prev next} [Neighbours $i $M $closeLoop] break
        if {$next != $prev} {
            if {$closeLoop || ($i > 0 && $i < $M - 1)} { set span [expr {2 * $ds}] } else { set span $ds }
        } else {
            set span $ds
        }
        lappend curvatures [mul [sub [lindex $tangents $next] [lindex $tangents $prev]] [expr {1.0 / max(0.05, $span)}]]
    }
    vmdkit tick $progress 7 10

    # a parallel-transport (Bishop) frame, its twist spread over a circuit
    set t0 [lindex $tangents 0]
    if {abs([lindex $t0 1]) < 0.9} { set initUp {0 1 0} } else { set initUp {1 0 0} }
    set e1 [list [norm [addscaled $initUp $t0 [expr {-[dot $initUp $t0]}]]]]
    set e2 [list [norm [cross $t0 [lindex $e1 0]]]]
    for {set i 1} {$i < $M} {incr i} {
        if {$i % 512 == 0} { vmdkit tick $progress 7 10 }
        set ti [lindex $tangents $i]
        set a [norm [transport [lindex $e1 end] [lindex $tangents [expr {$i - 1}]] $ti]]
        lappend e1 $a
        lappend e2 [norm [cross $ti $a]]
    }
    if {$closeLoop && $M > 2} {
        set end0 [norm [transport [lindex $e1 end] [lindex $tangents end] $t0]]
        set holonomy [expr {atan2([dot $end0 [lindex $e2 0]], [dot $end0 [lindex $e1 0]])}]
        for {set i 0} {$i < $M} {incr i} {
            if {$i % 512 == 0} { vmdkit tick $progress 7 10 }
            set twist [expr {-(double($i) / $M) * $holonomy}]
            set c [expr {cos($twist)}]
            set s [expr {sin($twist)}]
            set ne1 [norm [addscaled [mul [lindex $e1 $i] $c] [lindex $e2 $i] $s]]
            lset e1 $i $ne1
            lset e2 $i [norm [cross [lindex $tangents $i] $ne1]]
        }
    }

    # the roll: upright and banked into bends, head toward the axis in a loop
    set targetPsi {}; set targetWeight {}; set maxRate {}; set loopW {}
    for {set i 0} {$i < $M} {incr i} {
        if {$i % 512 == 0} { vmdkit tick $progress 7 10 }
        set m [lindex $sampleMeta $i]
        set ti [lindex $tangents $i]
        set upright [addscaled {0 1 0} [lindex $curvatures $i] [expr {$banking * 12.0}]]
        set upright [addscaled $upright $ti [expr {-[dot $upright $ti]}]]
        set desired $upright
        set lw [dict get $m loopWeight]
        set inward [dict get $m inwardDir]
        if {$lw > 0.02 && $inward ne ""} {
            set perp [addscaled $inward $ti [expr {-[dot $inward $ti]}]]
            if {[dot $perp $perp] > 1e-4} {
                set loopUp [mul [norm $perp] 2.4]
                set desired [addscaled [mul $upright [expr {1 - $lw}]] $loopUp $lw]
            }
        }
        set mag [len $desired]
        if {$mag > 1e-4} {
            lappend targetPsi [expr {atan2([dot $desired [lindex $e2 $i]], [dot $desired [lindex $e1 $i]])}]
        } else {
            lappend targetPsi 0.0
        }
        set x [clamp [expr {($mag - 0.22) / 0.48}] 0 1]
        lappend targetWeight [expr {max($lw, $x * $x * (3 - 2 * $x))}]
        lappend maxRate [expr {[flerp 0.08 0.65 $lw] * $ds}]
        lappend loopW $lw
    }
    set baseGain [expr {min(0.35, 0.14 * $ds + 0.04)}]
    set thetaCur [lindex $targetPsi 0]
    if {$closeLoop} {
        for {set i 0} {$i < $M} {incr i} {
            if {$i % 512 == 0} { vmdkit tick $progress 7 10 }
            set thetaCur [RollStep $thetaCur $i $targetPsi $targetWeight $maxRate $loopW $baseGain]
        }
    }
    set theta [list $thetaCur]
    for {set i 1} {$i < $M} {incr i} {
        if {$i % 512 == 0} { vmdkit tick $progress 8 10 }
        set thetaCur [RollStep $thetaCur $i $targetPsi $targetWeight $maxRate $loopW $baseGain]
        lappend theta $thetaCur
    }
    set totalShift 0.0
    if {$closeLoop && $M > 2} {
        set endPred [RollStep [lindex $theta end] 0 $targetPsi $targetWeight $maxRate $loopW $baseGain]
        set seamErr [wrappi [expr {[lindex $theta 0] - $endPred}]]
        set totalShift [expr {[jsround [expr {($endPred + $seamErr - [lindex $theta 0]) / (2 * $PI)}]] * 2 * $PI}]
        for {set i 0} {$i < $M} {incr i} {
            lset theta $i [expr {[lindex $theta $i] + (double($i) / $M) * $seamErr}]
        }
    }
    for {set pass 0} {$pass < 14} {incr pass} {
        vmdkit tick $progress 8 10
        set next {}
        for {set i 0} {$i < $M} {incr i} {
            if {$closeLoop} {
                if {$i == 0} {
                    set pv [expr {[lindex $theta end] - $totalShift}]
                } else {
                    set pv [lindex $theta [expr {$i - 1}]]
                }
                if {$i == $M - 1} {
                    set nv [expr {[lindex $theta 0] + $totalShift}]
                } else {
                    set nv [lindex $theta [expr {$i + 1}]]
                }
            } else {
                set pv [lindex $theta [expr {max(0, $i - 1)}]]
                set nv [lindex $theta [expr {min($M - 1, $i + 1)}]]
            }
            lappend next [expr {0.5 * [lindex $theta $i] + 0.25 * $pv + 0.25 * $nv}]
        }
        set theta $next
    }
    set normals {}
    set binormals {}
    for {set i 0} {$i < $M} {incr i} {
        set th [lindex $theta $i]
        set n [norm [addscaled [mul [lindex $e1 $i] [expr {cos($th)}]] [lindex $e2 $i] [expr {sin($th)}]]]
        lappend normals $n
        lappend binormals [norm [cross [lindex $tangents $i] $n]]
    }
    vmdkit tick $progress 9 10
    set bendSpeeds [bend_speeds $curvatures $ds $closeLoop $smoothing]
    vmdkit tick $progress 10 10

    set mol ""
    if {[dict exists $structure mol]} { set mol [dict get $structure mol] }
    # (a chromosome's: the bead at each of its control points, for sample)
    set knots {}
    if {$chromosome} { set knots [lmap m [lrange $metas 0 [expr {$nProteinCtrl - 1}]] { dict get $m resFloat }] }
    dict create mol $mol scale [dict get $w scale] nativeEndU $nativeEndU genomicKnots $knots chain $chain residues $residues nRes $nRes closeLoop $closeLoop smoothing $smoothing \
        helixLoopScale $helixLoopScale yShift $totalYShift center [dict get $structure center] \
        rawPoints $rawPoints controlPoints $cps ctrlMeta $metas nProteinCtrl $nProteinCtrl curve $curve \
        totalLength $totalLength ds $ds M $M points $points tangents $tangents normals $normals \
        binormals $binormals curvatures $curvatures bendSpeeds $bendSpeeds sampleMeta $sampleMeta \
        minTrackY $minTrackY maxTrackY $maxTrackY
}

proc ::foldpark::track::Neighbours {i M closed} {
    if {$closed} {
        return [list [expr {($i - 1 + $M) % $M}] [expr {($i + 1) % $M}]]
    }
    list [expr {max(0, $i - 1)}] [expr {min($M - 1, $i + 1)}]
}

# One step of the roll toward its target, its rate bounded.
proc ::foldpark::track::RollStep {theta i targetPsi targetWeight maxRate loopW baseGain} {
    set gain [flerp $baseGain 0.72 [lindex $loopW $i]]
    set diff [wrappi [expr {[lindex $targetPsi $i] - $theta}]]
    set r [lindex $maxRate $i]
    expr {$theta + [clamp [expr {$diff * $gain * [lindex $targetWeight $i]}] -$r $r]}
}

# The track at the share u of its length (sampleTrackAtU): on a chromosome
# the place and the bead are the curve's own, not the samples':
# {u position tangent normal binormal curvature meta resFloat}.
proc ::foldpark::track::sample {track u} {
    set M [dict get $track M]
    set closed [dict get $track closeLoop]
    if {$closed} {
        set u [expr {fmod(fmod($u, 1) + 1, 1)}]
        set f [expr {$u * $M}]
    } else {
        set u [clamp $u 0 1]
        set f [expr {$u * ($M - 1)}]
    }
    set i0 [expr {entier(floor($f)) % $M}]
    if {$closed} { set i1 [expr {($i0 + 1) % $M}] } else { set i1 [expr {min($M - 1, $i0 + 1)}] }
    set alpha [expr {$f - floor($f)}]
    set sm [dict get $track sampleMeta]
    set m0 [lindex $sm $i0]
    set m1 [lindex $sm $i1]
    if {$alpha < 0.5} { set meta $m0 } else { set meta $m1 }
    if {[dict get $m0 isLift] || [dict get $m1 isLift]} {
        set resFloat [dict get $meta resFloat]
    } else {
        set resFloat [flerp [dict get $m0 resFloat] [dict get $m1 resFloat] $alpha]
    }
    set knots [dict get $track genomicKnots]
    if {[llength $knots]} {
        set curve [dict get $track curve]
        set spans [llength [dict get $track controlPoints]]
        if {!$closed} { incr spans -1 }
        set t [::foldpark::curve::u_to_t $curve $u]
        set position [::foldpark::curve::point $curve $t]
        set delta [expr {0.001 / $spans}]
        set ta [expr {$t - $delta}]
        set tb [expr {$t + $delta}]
        if {$closed} {
            if {$ta < 0} { set ta [expr {$ta + 1}] }
            if {$tb > 1} { set tb [expr {$tb - 1}] }
        } else {
            set ta [expr {max(0.0, $ta)}]
            set tb [expr {min(1.0, $tb)}]
        }
        set tangent [sub [::foldpark::curve::point $curve $tb] [::foldpark::curve::point $curve $ta]]
        if {[len $tangent] == 0} { set tangent [lindex [dict get $track tangents] $i0] } else { set tangent [norm $tangent] }
        set knot [expr {$t * $spans}]
        set last [expr {[llength $knots] - 1}]
        set lo [expr {min($last, entier(floor($knot)))}]
        set hi [expr {min($last, $lo + 1)}]
        set resFloat [flerp [lindex $knots $lo] [lindex $knots $hi] [expr {$knot - $lo}]]
        set resIdx [expr {entier([jsround $resFloat])}]
        set isLift [expr {$closed && $knot > $last + 1e-9}]
        set ss LIFT
        if {!$isLift} { set ss [dict get [lindex [dict get $track residues] $resIdx] ss] }
        set meta [dict merge $meta [dict create u $u t $t segFloat $knot resFloat $resFloat resIdx $resIdx isLift $isLift ss $ss]]
    } else {
        set position [lerp [lindex [dict get $track points] $i0] [lindex [dict get $track points] $i1] $alpha]
        set tangent [norm [lerp [lindex [dict get $track tangents] $i0] [lindex [dict get $track tangents] $i1] $alpha]]
    }
    set normal [lerp [lindex [dict get $track normals] $i0] [lindex [dict get $track normals] $i1] $alpha]
    set normal [norm [addscaled $normal $tangent [expr {-[dot $normal $tangent]}]]]
    set binormal [norm [cross $tangent $normal]]
    set curvature [lerp [lindex [dict get $track curvatures] $i0] [lindex [dict get $track curvatures] $i1] $alpha]
    dict create u $u position $position tangent $tangent normal $normal binormal $binormal \
        curvature $curvature meta $meta resFloat $resFloat
}

# A point of the track's world space in the structure's Ångström space.
proc ::foldpark::track::to_angstrom {track p} {
    variable WORLD_SCALE
    set metres [expr {$WORLD_SCALE * [dict get $track scale]}]
    foreach {cx cy cz} [dict get $track center] break
    foreach {x y z} $p break
    list [expr {$x / $metres + $cx}] [expr {($y - [dict get $track yShift]) / $metres + $cy}] \
        [expr {$z / $metres + $cz}]
}

# The structure's Å in one Å of the ride (1.0 but for a chromosome): what the
# size of everything drawn along the track is multiplied by.
proc ::foldpark::track::unit {track} { expr {1.0 / [dict get $track scale]} }

package provide foldpark::track 0.1.0
