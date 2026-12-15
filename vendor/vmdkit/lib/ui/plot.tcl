# vmdkit::plot — a table drawn on a Tk canvas, as vmdkit plan decides:
# lines, points, bars, a map or a density (of two columns' points: since
# 1.2.0), with axes whose ticks never collide, a
# legend, chains marked along a residue axis, a colour bar, and a readout
# of what lies under the pointer. A canvas keeps its data-to-pixel
# transform (to_pixels, to_data). Plots use a plugin's plot fonts
# (-fonts Mp: MpSmall, MpText, MpTitle), by default the kit's own (Vk, 12
# pt: figures lay out alike whatever size a window's text has), and light
# colours unless asked (-scheme dark: a dark window's). A plugin's own
# plots (since 0.9.0) are drawn on the same parts: setup (the transform),
# draw_axes, raster (a matrix as one image), colorbar, legend, fit_text,
# in vmdkit palettes' colours; overlaps says what collides. From the
# first VMDFlow's plotlib.tcl (itself DihedralView's) and its window's
# draw_plot, _draw_map and hover, and DihedralView's plotlib.tcl and
# overlap_lib.tcl. docs/modules/plot.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::table 1.9
package require vmdkit::plan 1.9
package require vmdkit::stats 1.9
package require vmdkit::ui 1.9
package require vmdkit::fonts 1.9
package require vmdkit::palettes 1.9

namespace eval ::vmdkit::plot {
    # per canvas: the transform (c,x0 … c,ymax), its fonts (c,fonts)
    variable G
    array set G {}
    # per canvas: what was drawn, for the readout
    variable info
    array set info {}
    # rows sorted by position, per line of a drawn plot (the readout's search)
    variable sorted
    array set sorted {}
    # the colours of each scheme: light (on white: figures, exports) and
    # dark (a dark window's, vmdkit theme's dark look; since 0.8.0). The
    # series: a qualitative palette, each colour at least 4.5:1 on the dark
    # plot's background in the dark one (tests/t0/ui.tcl computes them)
    variable schemes {
        light {bg #ffffff plotbg #fcfcfd grid #eceef3 axis #9aa1ad text #3b4250
               muted #8a909c cursor #d62728 accent #1f5fae chain #9aa1ad chainink #6b7280 warn #9a6400}
        dark  {bg #1f2329 plotbg #23272e grid #323840 axis #7a828e text #d5dae1
               muted #a0a8b4 cursor #ff6b6b accent #6ea8ff chain #7a828e chainink #a0a8b4 warn #e3b341}
    }
    # (the series of each scheme: vmdkit palettes' vmdkit and vmdkitdark)
    variable palettes {light vmdkit dark vmdkitdark}
    # the colours and series of the drawing being made (its -scheme's)
    variable series {#1f77b4 #e0703a #2a9d8f #8e5bd0 #d62728 #7f7f7f #bcbd22 #17becf}
    variable colors
    array set colors [dict get $schemes light]
    namespace export {[a-z]*}
    namespace ensemble create
}

#---------------------------------------------------------------------------
# Numbers (no Tk needed)
#---------------------------------------------------------------------------

# "Nice" tick positions covering lo to hi, about n of them.
proc ::vmdkit::plot::ticks {lo hi {n 6}} {
    set call "vmdkit plot ticks"
    foreach v [list $lo $hi] {
        if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {PLOT VALUE} $call "the ends are numbers, not \"$v\"" }
    }
    if {![string is integer -strict $n] || $n < 1} { ::vmdkit::fail {PLOT USAGE} $call "n is a whole number, 1 or more, not \"$n\"" }
    _nice [::vmdkit::num::dec $lo] [::vmdkit::num::dec $hi] $n
}
proc ::vmdkit::plot::_nice {lo hi n} {
    set span [expr {double($hi - $lo)}]
    # a range too narrow for its numbers (a few ulps) has one tick
    if {$span <= 0 || $span < 1e-12 * max(abs($lo), abs($hi)) || $span != $span || $span == Inf} { return [list $lo] }
    set raw [expr {$span / max(1, $n)}]
    set k [expr {int(floor(log10($raw)))}]
    set mag [expr {pow(10, $k)}]
    set f [expr {$raw / $mag}]
    if {$f < 1.5} { set s 1 } elseif {$f < 3} { set s 2 } elseif {$f < 7} { set s 5 } else { set s 10 }
    set step [expr {$s * $mag}]
    # Ticks counted, not summed (t + step can equal t): at most 1000. Each
    # an exact decimal, a whole multiple over a power of ten (3/10 is 0.3;
    # 3 × 0.1 is 0.30000000000000004), the first one kept when lo/step is
    # a hair above a whole number (-0.3/0.1 is -2.9999999999999996): the
    # first VMDFlow left -0.3 out.
    set i0 [expr {ceil($lo / $step - 1e-9)}]
    set out {}
    for {set i 0} {$i < 1000} {incr i} {
        set m [expr {($i0 + $i) * $s}]
        if {$k < 0} { set t [expr {$m / pow(10, -$k)}] } else { set t [expr {$m * $mag}] }
        if {$t > $hi + 1e-9 * $span} break
        if {$t < $lo - 1e-9 * $span} continue
        if {$t == 0} { set t 0.0 }
        lappend out [expr {double($t)}]
    }
    return $out
}
# A tick's label.
proc ::vmdkit::plot::_fmt {v} {
    if {abs($v) < 1e9 && $v == int($v)} { return [expr {int($v)}] }
    if {abs($v) >= 1e4 && abs($v) < 1e9} { return [format %.0f $v] }
    return [format %.4g $v]
}
# Ticks of a log axis (since 1.6.0) from lo to hi, both above 0, at most n
# of them: 1, 2 and 5 of each decade when no more than n, else the
# decades, else every k-th decade (the most of them, 10^0 among them when
# that is as many); a range that holds fewer
# than two of these (3 to 7) has the nice ticks of ticks. Each an exact
# decimal (0.002, not 0.0020000000000000005).
proc ::vmdkit::plot::logticks {lo hi {n 6}} {
    set call "vmdkit plot logticks"
    foreach v [list $lo $hi] {
        if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {PLOT VALUE} $call "the ends are numbers, not \"$v\"" }
        if {[::vmdkit::num::dec $v] <= 0} { ::vmdkit::fail {PLOT VALUE} $call "the ends of a log axis are above 0, not \"$v\"" }
    }
    if {![string is integer -strict $n] || $n < 1} { ::vmdkit::fail {PLOT USAGE} $call "n is a whole number, 1 or more, not \"$n\"" }
    _logticks [::vmdkit::num::dec $lo] [::vmdkit::num::dec $hi] $n
}
proc ::vmdkit::plot::_logticks {lo hi n} {
    if {$lo > $hi} { lassign [list $hi $lo] lo hi }
    set u0 [expr {log10($lo)}]; set u1 [expr {log10($hi)}]
    if {$u1 - $u0 < 1e-12 * max(1.0, abs($u0), abs($u1))} { return [list [expr {double($lo)}]] }
    set ones [_decades $u0 $u1 {1} 1]
    set fives [_decades $u0 $u1 {1 2 5} 1]
    if {[llength $fives] >= 2 && [llength $fives] <= $n} { return $fives }
    if {[llength $ones] >= 2} {
        if {[llength $ones] <= $n} { return $ones }
        for {set k 2} {$k <= [llength $ones]} {incr k} {
            set best {}
            for {set r 0} {$r < $k} {incr r} {
                set t [_decades $u0 $u1 {1} $k $r]
                if {[llength $t] <= $n && [llength $t] > [llength $best]} { set best $t }
            }
            if {[llength $best]} { return $best }
        }
    }
    # fewer than two decades' ticks: the nice ticks of the range, above 0
    set t {}
    foreach v [_nice $lo $hi $n] { if {$v > 0} { lappend t $v } }
    if {[llength $t]} { return $t }
    if {[llength $fives]} { return [lrange $fives 0 0] }
    list [expr {double($lo)}]
}
# m × 10^d for each d from u0 to u1 that is r more than a multiple of k,
# each m of ms, within the range (1e-9 of a decade spared at its ends).
proc ::vmdkit::plot::_decades {u0 u1 ms k {r 0}} {
    set out {}
    set d0 [expr {int(floor($u0)) - 1}]; set d1 [expr {int(ceil($u1)) + 1}]
    for {set d $d0} {$d <= $d1} {incr d} {
        if {$k > 1 && ($d - $r) % $k} continue
        foreach m $ms {
            if {$d >= 0} { set v [expr {double($m) * pow(10, $d)}] } else { set v [expr {double($m) / pow(10, -$d)}] }
            set u [expr {log10($v)}]
            if {$u >= $u0 - 1e-9 && $u <= $u1 + 1e-9} { lappend out $v }
        }
    }
    return $out
}
# A sequential colour scale (viridis, matplotlib's, vmdkit palettes) as n
# Tk colours.
proc ::vmdkit::plot::viridis {{n 64}} {
    if {![string is integer -strict $n] || $n < 1 || $n > 4096} { ::vmdkit::fail {PLOT USAGE} "vmdkit plot viridis" "n is a whole number, 1 to 4096, not \"$n\"" }
    ::vmdkit::palettes::ramp viridis $n
}
# Evenly thinned indices of a list of len, at most n of them (the first
# and the last kept).
proc ::vmdkit::plot::thin {len n} {
    foreach v [list $len $n] {
        if {![string is integer -strict $v] || $v < 0} { ::vmdkit::fail {PLOT USAGE} "vmdkit plot thin" "len and n are whole numbers, 0 or more" }
    }
    _thin $len $n
}
proc ::vmdkit::plot::_thin {len n} {
    if {$len <= $n} {
        set out {}
        for {set i 0} {$i < $len} {incr i} { lappend out $i }
        return $out
    }
    if {$n < 2} { return [list 0] }
    set out {}
    for {set k 0} {$k < $n} {incr k} { lappend out [expr {int(round(double($k) * ($len - 1) / ($n - 1)))}] }
    return $out
}
# The series colours, and the plot's own colours by name, of a scheme
# (light, by default, or dark).
proc ::vmdkit::plot::palette {{scheme light}} {
    variable palettes
    _scheme "vmdkit plot palette" $scheme
    ::vmdkit::palettes::colors [dict get $palettes $scheme]
}
proc ::vmdkit::plot::colors {{scheme light}} {
    variable schemes
    _scheme "vmdkit plot colors" $scheme
    set out [dict create]
    foreach k [lsort [dict keys [dict get $schemes $scheme]]] { dict set out $k [dict get $schemes $scheme $k] }
    return $out
}
proc ::vmdkit::plot::_scheme {call scheme} {
    variable schemes
    if {![dict exists $schemes $scheme]} { ::vmdkit::fail {PLOT USAGE} $call "a scheme is light or dark, not \"$scheme\"" }
}
# The colours a drawing takes: its scheme's; a dark one paints the whole
# canvas first (a canvas's PostScript leaves its own background out).
proc ::vmdkit::plot::_paint {c scheme} {
    variable schemes; variable palettes; variable series; variable colors; variable G
    array set colors [dict get $schemes $scheme]
    set series [::vmdkit::palettes::colors [dict get $palettes $scheme]]
    set G($c,scheme) $scheme
    if {$scheme eq "dark"} {
        lassign [_size $c] W H
        $c create rectangle 0 0 $W $H -fill $colors(bg) -outline "" -tags {bg canvasbg}
    }
}

#---------------------------------------------------------------------------
# A canvas's transform
#---------------------------------------------------------------------------

proc ::vmdkit::plot::_canvas {call c} {
    ::vmdkit::ui::_need_tk $call
    if {![winfo exists $c] || [winfo class $c] ne "Canvas"} { ::vmdkit::fail {PLOT USAGE} $call "\"$c\" is not a canvas" }
}
proc ::vmdkit::plot::_drawn {call c} {
    variable G
    _canvas $call $c
    if {![info exists G($c,x0)]} { ::vmdkit::fail {PLOT STATE} $call "nothing is drawn on $c (vmdkit plot table, or setup)" }
}
# The canvas's size: on the screen, or as configured when it is not mapped
# (a figure drawn off the screen).
proc ::vmdkit::plot::_size {c} {
    if {[winfo ismapped $c] && [winfo width $c] >= 50} { return [list [winfo width $c] [winfo height $c]] }
    list [$c cget -width] [$c cget -height]
}
proc ::vmdkit::plot::_f {c role} { variable G; return $G($c,fonts)$role }
proc ::vmdkit::plot::_lh {c {role Small}} { font metrics [_f $c $role] -linespace }
# margins that follow the text size: tick labels ("−180") and a rotated
# title on the left, tick labels and a title below; a legend's row
proc ::vmdkit::plot::_ml {c} { expr {max(58, 6 + [font measure [_f $c Small] "−180"] + 6 + [_lh $c Text] + 2)} }
proc ::vmdkit::plot::_mb {c} { expr {max(42, 6 + [_lh $c] + 3 + [_lh $c Text] + 2)} }
proc ::vmdkit::plot::_rowh {c} { expr {max(15, [_lh $c] + 2)} }
proc ::vmdkit::plot::_bar_height {c} { expr {8 + 2 + [_lh $c]} }

# The data window and margins {left top right bottom} of canvas c.
proc ::vmdkit::plot::_setup {c xmin xmax ymin ymax margins} {
    variable G
    lassign $margins ml mt mr mb
    lassign [_size $c] W H
    # a range too narrow to draw (equal ends, or a few ulps apart) is widened
    foreach {lo hi} {xmin xmax ymin ymax} {
        set a [set $lo]; set b [set $hi]
        if {$b - $a <= 1e-12 * max(1.0, abs($a), abs($b))} {
            set d [expr {max(0.5, abs($a) * 0.05)}]
            set $lo [expr {$a - $d}]; set $hi [expr {$b + $d}]
        }
    }
    # the plot area never turned inside out by wide margins
    if {$mt > $H - $mb - 20} { set mt [expr {max(0, $H - $mb - 20)}] }
    array set G [list $c,x0 $ml $c,y0 $mt $c,x1 [expr {$W - $mr}] $c,y1 [expr {$H - $mb}] \
        $c,xmin $xmin $c,xmax $xmax $c,ymin $ymin $c,ymax $ymax $c,W $W $c,H $H $c,xlog 0 $c,ylog 0]
}
proc ::vmdkit::plot::_X {c x} {
    variable G
    if {$G($c,xlog)} { set x [expr {log10($x)}] }
    expr {$G($c,x0) + ($x - $G($c,xmin)) / double($G($c,xmax) - $G($c,xmin)) * ($G($c,x1) - $G($c,x0))}
}
proc ::vmdkit::plot::_Y {c y} {
    variable G
    if {$G($c,ylog)} { set y [expr {log10($y)}] }
    expr {$G($c,y1) - ($y - $G($c,ymin)) / double($G($c,ymax) - $G($c,ymin)) * ($G($c,y1) - $G($c,y0))}
}
# The plot area of a canvas drawn on: {x0 y0 x1 y1} in pixels.
proc ::vmdkit::plot::area {c} {
    variable G
    _drawn "vmdkit plot area" $c
    list $G($c,x0) $G($c,y0) $G($c,x1) $G($c,y1)
}
# A point of the data in pixels, and a pixel in the data.
proc ::vmdkit::plot::to_pixels {c x y} {
    set call "vmdkit plot to_pixels"
    variable G
    _drawn $call $c
    # (on a log axis, since 1.6.0: a value above 0)
    foreach a {x y} {
        if {$G($c,${a}log)} {
            set v [set $a]
            if {![::vmdkit::num::isnum $v] || [::vmdkit::num::dec $v] <= 0} {
                ::vmdkit::fail {PLOT VALUE} $call "$a is above 0 on a log axis, not \"$v\""
            }
            set $a [::vmdkit::num::dec $v]
        }
    }
    list [_X $c $x] [_Y $c $y]
}
proc ::vmdkit::plot::to_data {c px py} {
    variable G
    _drawn "vmdkit plot to_data" $c
    set x [expr {$G($c,xmin) + ($px - $G($c,x0)) / double($G($c,x1) - $G($c,x0)) * ($G($c,xmax) - $G($c,xmin))}]
    set y [expr {$G($c,ymin) + ($G($c,y1) - $py) / double($G($c,y1) - $G($c,y0)) * ($G($c,ymax) - $G($c,ymin))}]
    if {$G($c,xlog)} { set x [expr {pow(10.0, $x)}] }
    if {$G($c,ylog)} { set y [expr {pow(10.0, $y)}] }
    list $x $y
}
proc ::vmdkit::plot::_inside {c px py} {
    variable G
    expr {$px >= $G($c,x0) && $px <= $G($c,x1) && $py >= $G($c,y0) && $py <= $G($c,y1)}
}

#---------------------------------------------------------------------------
# Axes, legend, colour bar
#---------------------------------------------------------------------------

# Background, grid, ticks and their labels, axis titles. xfmt and yfmt
# label a tick.
proc ::vmdkit::plot::_axes {c xlabel ylabel xticks yticks xfmt yfmt grid} {
    variable colors
    lassign [list $::vmdkit::plot::G($c,x0) $::vmdkit::plot::G($c,y0) $::vmdkit::plot::G($c,x1) $::vmdkit::plot::G($c,y1)] x0 y0 x1 y1
    set fs [_f $c Small]
    set bgid [$c create rectangle $x0 $y0 $x1 $y1 -fill $colors(plotbg) -outline "" -tags {bg plotbg}]
    set gids {}
    # ticks whose labels do not touch: fewer nice ticks, or every k-th of
    # the given ones
    lassign [_fit_ticks $c x $xticks $xfmt [expr {max(3, int(($x1 - $x0) / 90))}]] xticks xlab
    lassign [_fit_ticks $c y $yticks $yfmt [expr {max(3, int(($y1 - $y0) / 45))}]] yticks ylab
    lassign [_size $c] W H
    # (a label that would leave the canvas is not drawn: the plot's last
    # tick at a large text size; since 0.9.0, vmdkit plot overlaps)
    set xboxes {}
    foreach t $xticks {
        set px [_X $c $t]
        if {$px < $x0 - 0.5 || $px > $x1 + 0.5} continue
        if {$grid} { lappend gids [$c create line $px $y0 $px $y1 -fill $colors(grid) -tags grid] }
        $c create line $px $y1 $px [expr {$y1 + 4}] -fill $colors(axis) -tags axis
        if {$t in $xlab} {
            set id [$c create text $px [expr {$y1 + 6}] -text [{*}$xfmt $t] -anchor n -font $fs -fill $colors(text) -tags {axis xlabel}]
            set b [$c bbox $id]
            if {[lindex $b 0] < 0 || [lindex $b 2] > $W} { $c delete $id; continue }
            lappend xboxes $b
        }
    }
    # (a y label in the corner that would touch an x label is not drawn:
    # their boxes as Tk draws them, not as measured)
    foreach t $yticks {
        set py [_Y $c $t]
        if {$py < $y0 - 0.5 || $py > $y1 + 0.5} continue
        if {$grid} { lappend gids [$c create line $x0 $py $x1 $py -fill $colors(grid) -tags grid] }
        $c create line [expr {$x0 - 4}] $py $x0 $py -fill $colors(axis) -tags axis
        if {$t ni $ylab} continue
        set id [$c create text [expr {$x0 - 6}] $py -text [{*}$yfmt $t] -anchor e -font $fs -fill $colors(text) -tags {axis ylabel}]
        lassign [$c bbox $id] a0 a1 a2 a3
        set clear [expr {$a1 >= 0 && $a3 <= $H && $a0 >= 0}]
        foreach b $xboxes {
            lassign $b b0 b1 b2 b3
            if {$a0 < $b2 && $b0 < $a2 && $a1 < $b3 && $b1 < $a3} { set clear 0 }
        }
        if {!$clear} { $c delete $id }
    }
    # (since 1.6.1) the plot's background and its grid under whatever the
    # plugin drew before the axes (a raster, a series: drawn first, 1.6.0
    # hid them under the background), over the canvas's own background;
    # drawn after the axes, the order is as it was
    $c lower $bgid
    set cbg [$c find withtag canvasbg]
    if {[llength $cbg]} { $c raise $bgid [lindex $cbg end] }
    set under $bgid
    foreach g $gids { $c raise $g $under; set under $g }
    set lh [_lh $c]
    $c create line $x0 $y1 $x1 $y1 -fill $colors(axis) -tags axis
    $c create line $x0 $y0 $x0 $y1 -fill $colors(axis) -tags axis
    if {$xlabel ne ""} {
        # centred under the plot, but on the canvas
        set f [_fit_font $c $xlabel [expr {$W - 4}]]
        set tw [font measure $f $xlabel]
        set cx [expr {max($tw / 2.0 + 2, min($W - $tw / 2.0 - 2, ($x0 + $x1) / 2.0))}]
        $c create text $cx [expr {$y1 + 6 + $lh + 3}] -text $xlabel -anchor n -font $f -fill $colors(text) -tags {axis xtitle}
    }
    if {$ylabel ne ""} {
        set f [_fit_font $c $ylabel [expr {$H - 4}]]
        set tw [font measure $f $ylabel]
        set cy [expr {max($tw / 2.0 + 2, min($H - $tw / 2.0 - 2, ($y0 + $y1) / 2.0))}]
        $c create text [expr {max(14, 2 + [font metrics $f -linespace] / 2.0)}] $cy -text $ylabel -angle 90 -anchor center \
            -font $f -fill $colors(text) -tags {axis ytitle}
    }
    list $xlab $ylab
}
# The axis title's font: the text font, or the small one when it does not
# fit in room pixels.
proc ::vmdkit::plot::_fit_font {c txt room} {
    if {[font measure [_f $c Text] $txt] <= $room} { return [_f $c Text] }
    _f $c Small
}
# Ticks of one axis, and those that get a label: {ticks labelled}. "auto":
# the nice ticks, fewer until their labels have room. A given list: every
# k-th tick labelled (the set with 0 first).
proc ::vmdkit::plot::_fit_ticks {c axis ticks fmt n} {
    variable G
    set fs [_f $c Small]
    if {$ticks eq "auto"} {
        set lo $G($c,${axis}min); set hi $G($c,${axis}max)
        set log $G($c,${axis}log)
        if {$log} { set lo [expr {pow(10.0, $lo)}]; set hi [expr {pow(10.0, $hi)}] }
        # (a log axis's labels are short, decades: twice as many tried first)
        if {$log} { set n [expr {2 * $n}] }
        for {set k $n} {$k >= 1} {incr k -1} {
            if {$log} { set ticks [_logticks $lo $hi $k] } else { set ticks [_nice $lo $hi $k] }
            if {[_labels_fit $c $axis $ticks $fmt]} break
        }
        return [list $ticks $ticks]
    }
    set nt [llength $ticks]
    set k0 1
    if {$nt > 1} {
        if {$axis eq "x"} {
            # (labels sampled along the whole axis: later ones may be longer)
            set wmax 0
            set every [expr {max(1, $nt / 200)}]
            for {set i 0} {$i < $nt} {incr i $every} {
                set wmax [expr {max($wmax, [font measure $fs [{*}$fmt [lindex $ticks $i]]])}]
            }
            set wmax [expr {max($wmax, [font measure $fs [{*}$fmt [lindex $ticks end]]])}]
            set span [expr {abs([_X $c [lindex $ticks end]] - [_X $c [lindex $ticks 0]])}]
        } else {
            set wmax [font metrics $fs -linespace]
            set span [expr {abs([_Y $c [lindex $ticks end]] - [_Y $c [lindex $ticks 0]])}]
        }
        set k0 [expr {max(1, int(($wmax + 7) * ($nt - 1) / max(1.0, $span)))}]
    }
    # the tick 0, when there is one, is kept: its offset is tried first
    set zero -1
    foreach z {0 0.0} { if {[set zero [lsearch -exact $ticks $z]] >= 0} break }
    for {set k $k0} {$k <= max(1, $nt)} {incr k} {
        set offsets {}
        if {$zero >= 0} { lappend offsets [expr {$zero % $k}] }
        for {set r 0} {$r < $k} {incr r} { if {$r ni $offsets} { lappend offsets $r } }
        foreach r $offsets {
            set sub {}
            for {set i $r} {$i < $nt} {incr i $k} { lappend sub [lindex $ticks $i] }
            if {[_labels_fit $c $axis $sub $fmt]} { return [list $ticks $sub] }
        }
    }
    list $ticks [lrange $ticks 0 0]
}
proc ::vmdkit::plot::_labels_fit {c axis ticks fmt} {
    variable G
    set fs [_f $c Small]
    set gap 6
    set lh [font metrics $fs -linespace]
    set prev ""
    foreach t $ticks {
        if {$axis eq "x"} {
            set p [_X $c $t]
            if {$p < $G($c,x0) - 0.5 || $p > $G($c,x1) + 0.5} continue
            set hw [expr {[font measure $fs [{*}$fmt $t]] / 2.0}]
            if {$prev ne "" && $p - $hw < $prev + $gap} { return 0 }
            set prev [expr {$p + $hw}]
        } else {
            set p [_Y $c $t]
            if {$p < $G($c,y0) - 0.5 || $p > $G($c,y1) + 0.5} continue
            if {$prev ne "" && abs($prev - $p) < $lh + 1} { return 0 }
            set prev $p
        }
    }
    return 1
}

# A message in the middle of the canvas, in place of a plot.
proc ::vmdkit::plot::empty {c message args} {
    set call "vmdkit plot empty"
    variable colors; variable G; variable info
    _canvas $call $c
    set o [::vmdkit::opts PLOT $call {-detail "" -fonts Vk -scheme light} $args]
    _scheme $call [dict get $o -scheme]
    _fonts_of $call $c [dict get $o -fonts]
    _free $c
    $c delete all
    array unset G $c,*
    set G($c,fonts) [dict get $o -fonts]
    unset -nocomplain info($c)
    _paint $c [dict get $o -scheme]
    lassign [_size $c] W H
    if {[dict get $o -detail] eq ""} {
        $c create text [expr {$W / 2}] [expr {$H / 2}] -text $message -font [_f $c Title] -fill $colors(muted) -tags message
    } else {
        # (the message above the middle, the detail below it, each placed by
        # its own edge: at any text size they never touch; until 0.9.1 at
        # fixed offsets, which met at 24 pt)
        set gap [expr {max(4, [font metrics [_f $c Text] -linespace] / 3)}]
        $c create text [expr {$W / 2}] [expr {$H / 2 - $gap / 2}] -anchor s -text $message -font [_f $c Title] -fill $colors(muted) -tags message
        $c create text [expr {$W / 2}] [expr {$H / 2 + $gap / 2}] -anchor n -text [dict get $o -detail] -font [_f $c Text] \
            -fill $colors(muted) -width [expr {max(200, $W - 80)}] -justify center -tags message
    }
    return
}
proc ::vmdkit::plot::_fonts_of {call c prefix} {
    variable G
    ::vmdkit::ui::_prefix $call $prefix
    if {$prefix ni [::vmdkit::fonts::prefixes]} {
        if {$prefix ne "Vk"} { ::vmdkit::fail {PLOT STATE} $call "the fonts of $prefix are not made: vmdkit fonts init $prefix" }
        ::vmdkit::fonts::init Vk -size 12
    }
    set G($c,fonts) $prefix
}

# The legend's rows, before the plot is set up (the top margin makes room).
proc ::vmdkit::plot::_legend_rows {c items ml mr} {
    set avail [expr {max(100, [lindex [_size $c] 0] - $ml - $mr)}]
    set rows 1; set x 0
    foreach {lab col} $items {
        set tw [expr {[font measure [_f $c Small] $lab] + 26}]
        if {$x + $tw > $avail && $x > 0} { incr rows; set x 0 }
        set x [expr {$x + $tw}]
    }
    return $rows
}
proc ::vmdkit::plot::_legend {c items y} {
    variable colors; variable G
    set x0 $G($c,x0); set x1 $G($c,x1)
    set rh [_rowh $c]
    set x $x0
    foreach {lab col} $items {
        set tw [expr {[font measure [_f $c Small] $lab] + 26}]
        if {$x + $tw > $x1 && $x > $x0} { set x $x0; set y [expr {$y + $rh}] }
        $c create rectangle $x [expr {$y - 4}] [expr {$x + 12}] [expr {$y + 4}] -fill $col -outline "" -tags legend
        $c create text [expr {$x + 16}] $y -text $lab -anchor w -font [_f $c Small] -fill $colors(text) -tags legend
        set x [expr {$x + $tw}]
    }
}
# A horizontal colour bar at (x, y, w, h), its ends labelled.
proc ::vmdkit::plot::_colorbar {c x y w h pal lo hi} {
    variable colors
    set n [llength $pal]
    for {set i 0} {$i < $n} {incr i} {
        set xa [expr {$x + $w * double($i) / $n}]
        set xb [expr {$x + $w * double($i + 1) / $n + 0.5}]
        $c create rectangle $xa $y $xb [expr {$y + $h}] -fill [lindex $pal $i] -outline "" -tags colorbar
    }
    $c create rectangle $x $y [expr {$x + $w}] [expr {$y + $h}] -outline $colors(axis) -tags colorbar
    $c create text $x [expr {$y + $h + 2}] -text $lo -anchor nw -font [_f $c Small] -fill $colors(text) -tags colorbar
    $c create text [expr {$x + $w}] [expr {$y + $h + 2}] -text $hi -anchor ne -font [_f $c Small] -fill $colors(text) -tags colorbar
}

#---------------------------------------------------------------------------
# A table drawn
#---------------------------------------------------------------------------

# Draw a table on a canvas, as a plan says (vmdkit plan guess or resolve:
# {x ys kind value series limits}; guessed when -plan is not given). Its
# title and axis titles (-title, -xlabel, -ylabel: by default the columns'
# names); -scheme light (the default) or dark (a dark window's: vmdkit
# theme scheme). Returns the plan drawn.
proc ::vmdkit::plot::table {c t args} {
    set call "vmdkit plot table"
    variable G; variable info
    _canvas $call $c
    set o [::vmdkit::opts PLOT $call {-plan {} -title "" -xlabel "" -ylabel "" -fonts Vk -scheme light} $args]
    _scheme $call [dict get $o -scheme]
    if {![::vmdkit::table::is $t]} { ::vmdkit::fail {PLOT VALUE} $call "it draws a table (vmdkit table), not \"[string range $t 0 40]\"" }
    set plan [dict get $o -plan]
    # (a table with no rows has no plan to guess: it is said so below)
    if {![llength $plan] && ![::vmdkit::table::nrows $t]} {
        set c0 [lindex [::vmdkit::table::columns $t] 0]
        set plan [dict create x $c0 ys [lrange [::vmdkit::table::columns $t] 1 1] kind lines value "" series "" limits ""]
    }
    if {![llength $plan]} { set plan [::vmdkit::plan::guess $t] }
    foreach k {x ys kind} {
        if {[catch {dict get $plan $k}]} { ::vmdkit::fail {PLOT USAGE} $call "-plan is a plan (vmdkit plan guess or resolve): it has no $k" }
    }
    foreach k {value series limits} { if {![dict exists $plan $k]} { dict set plan $k "" } }
    set kinds [::vmdkit::plan::kinds]
    if {[dict get $plan kind] ni $kinds} { ::vmdkit::fail {PLOT USAGE} $call "a plan's kind is [::join [lrange $kinds 0 end-1] {, }] or [lindex $kinds end], not \"[dict get $plan kind]\"" }
    _fonts_of $call $c [dict get $o -fonts]
    set fonts $G($c,fonts)
    _free $c
    $c delete all
    array unset G $c,*
    set G($c,fonts) $fonts
    unset -nocomplain info($c)
    array unset ::vmdkit::plot::sorted [list $c *]
    _paint $c [dict get $o -scheme]
    set x [dict get $plan x]; set ys [dict get $plan ys]; set kind [dict get $plan kind]
    set xlabel [dict get $o -xlabel]; set ylabel [dict get $o -ylabel]
    if {$xlabel eq ""} { set xlabel $x }
    if {$ylabel eq "" && [llength $ys] == 1} { set ylabel [lindex $ys 0] }
    if {![::vmdkit::table::nrows $t]} {
        empty $c "No rows" -detail "The table is empty." -fonts $fonts -scheme [dict get $o -scheme]
        return $plan
    }
    if {$kind eq "map"} {
        _map $c $t $plan [dict get $o -title] $xlabel $ylabel
    } elseif {$kind eq "density"} {
        _density $c $t $plan [dict get $o -title] $xlabel $ylabel [dict get $o -scheme]
    } else {
        _series $c $t $plan [dict get $o -title] $xlabel $ylabel
    }
    return $plan
}

# The smallest step between sorted values (1 when there is none).
proc ::vmdkit::plot::_step {u} {
    set d Inf
    set prev ""
    foreach v $u {
        if {$prev ne "" && $v - $prev < $d && $v > $prev} { set d [expr {$v - $prev}] }
        set prev $v
    }
    if {$d == Inf} { return 1.0 }
    expr {double($d)}
}
proc ::vmdkit::plot::_range {lo hi limlo limhi} {
    if {$limlo ne ""} { set lo $limlo }
    if {$limhi ne ""} { set hi $limhi }
    list $lo $hi
}
proc ::vmdkit::plot::_axis_label {ax v} { ::vmdkit::plan::label_of $ax $v }
proc ::vmdkit::plot::_title {c title} {
    variable colors
    if {$title eq ""} return
    lassign [_size $c] W H
    $c create text [expr {$W / 2.0}] 6 -text $title -anchor n -font [_f $c Title] -fill $colors(text) -tags title
}
# Cover what lies outside the plot area (data beyond the axes' limits) with
# the canvas's background, under the axes.
proc ::vmdkit::plot::_clip {c} {
    variable G
    lassign [_size $c] W H
    set bg [$c cget -background]
    foreach r [list [list 0 0 $W $G($c,y0)] [list 0 $G($c,y1) $W $H] [list 0 $G($c,y0) $G($c,x0) $G($c,y1)] [list $G($c,x1) $G($c,y0) $W $G($c,y1)]] {
        $c create rectangle {*}$r -fill $bg -outline "" -tags clip
    }
    $c raise clip data
    $c raise axis clip
}
# Chains along a residue axis: a dashed line between stretches, the
# chain's name over its first.
proc ::vmdkit::plot::_chains {c ax dir} {
    variable G; variable colors
    if {[dict get $ax type] ne "residue" || [llength [dict get $ax stretches]] < 2} return
    set x0 $G($c,x0); set y0 $G($c,y0); set x1 $G($c,x1); set y1 $G($c,y1)
    set fs [_f $c Small]
    set prev ""; set pname ""
    foreach st [dict get $ax stretches] {
        lassign $st name lo hi
        if {$name eq $pname} { set name "" }
        if {$dir eq "x"} {
            if {$prev ne ""} {
                set px [_X $c [expr {($prev + $lo) / 2.0}]]
                if {$px > $x0 && $px < $x1} { $c create line $px $y0 $px $y1 -fill $colors(chain) -dash {3 3} -tags chains }
            }
            set a [expr {max($x0, [_X $c $lo])}]; set b [expr {min($x1, [_X $c $hi])}]
            if {$name ne "" && $b - $a > [font measure $fs $name] + 4} {
                $c create text [expr {($a + $b) / 2.0}] [expr {$y0 + 3}] -text $name -anchor n -font $fs -fill $colors(chainink) -tags chains
            }
        } else {
            if {$prev ne ""} {
                set py [_Y $c [expr {($prev + $lo) / 2.0}]]
                if {$py > $y0 && $py < $y1} { $c create line $x0 $py $x1 $py -fill $colors(chain) -dash {3 3} -tags chains }
            }
            set a [expr {min($y1, [_Y $c $lo])}]; set b [expr {max($y0, [_Y $c $hi])}]
            if {$name ne "" && $a - $b > [_lh $c] + 2} {
                $c create text [expr {$x1 - 3}] [expr {($a + $b) / 2.0}] -text $name -anchor e -font $fs -fill $colors(chainink) -tags chains
            }
        }
        set prev $hi
        if {[lindex $st 0] ne ""} { set pname [lindex $st 0] }
    }
}

# Lines, points or bars: each y column of each series.
proc ::vmdkit::plot::_series {c t plan title xlabel ylabel} {
    variable series; variable info; variable G
    set x [dict get $plan x]; set ys [dict get $plan ys]; set kind [dict get $plan kind]
    lassign [dict get $plan limits] lxmin lxmax lymin lymax
    set ax [::vmdkit::plan::axis $t $x]
    set xs [dict get $ax pos]
    set groups [::vmdkit::plan::groups $t [dict get $plan series]]
    set lines {}
    set k 0
    foreach y $ys {
        set vals [::vmdkit::table::column $t $y]
        foreach {g rows} $groups {
            if {$g eq ""} { set lab $y } elseif {[llength $ys] > 1} { set lab "$y · $g" } else { set lab $g }
            # (an empty cell, a glycine's C-beta, is not drawn)
            set rows [lmap r $rows { if {[::vmdkit::num::blank [lindex $vals $r]]} continue; set r }]
            lappend lines [list $lab [lindex $series [expr {$k % [llength $series]}]] $y $rows $vals]
            incr k
        }
    }
    set ymin Inf; set ymax -Inf
    foreach y $ys {
        foreach v [::vmdkit::table::column $t $y] {
            if {[::vmdkit::num::blank $v] || ![::vmdkit::num::isnum $v]} continue
            set v [::vmdkit::num::dec $v]
            if {$v < $ymin} { set ymin $v }
            if {$v > $ymax} { set ymax $v }
        }
    }
    if {$ymin == Inf} {
        if {[llength $ys] > 1} {
            set w "The columns [join $ys {, }] are empty."
        } elseif {[llength $ys]} {
            set w "The column [join $ys] is empty."
        } else {
            set w "The table has no column of numbers to draw."
        }
        empty $c "No values" -detail $w -fonts $G($c,fonts)
        return
    }
    set u [lsort -real -unique $xs]
    set xmin [lindex $u 0]; set xmax [lindex $u end]
    if {$kind eq "bars" || ($ymin > 0 && $ymin < 0.25 * $ymax)} { set ymin [expr {min(0.0, $ymin)}] }
    set pad [expr {($ymax - $ymin) * 0.05}]
    if {$pad == 0} { set pad [expr {abs($ymax) * 0.05 + 1e-9}] }
    set ymax [expr {$ymax + $pad}]
    if {$ymin != 0.0} { set ymin [expr {$ymin - $pad}] }
    set bw [_step $u]
    if {$kind eq "bars" || [dict get $ax type] eq "category"} {
        set xmin [expr {$xmin - $bw / 2}]; set xmax [expr {$xmax + $bw / 2}]
    }
    if {$xmax <= $xmin} { set xmin [expr {$xmin - 0.5}]; set xmax [expr {$xmax + 0.5}] }
    lassign [_range $xmin $xmax $lxmin $lxmax] xmin xmax
    lassign [_range $ymin $ymax $lymin $lymax] ymin ymax
    set items {}
    foreach l [lrange $lines 0 11] { lappend items [lindex $l 0] [lindex $l 1] }
    if {[llength $lines] > 12} { lappend items "+[expr {[llength $lines] - 12}] more" #c8cdd6 }
    set lrows 0
    if {[llength $lines] > 1} { set lrows [expr {min(3, [_legend_rows $c $items [_ml $c] 18])}] }
    set head 12
    if {$title ne ""} { set head [expr {[_lh $c Title] + 8}] }
    set mt [expr {$head + $lrows * [_rowh $c]}]
    _setup $c $xmin $xmax $ymin $ymax [list [_ml $c] $mt 18 [_mb $c]]
    _axes $c $xlabel $ylabel [::vmdkit::plan::ticks $ax $xmin $xmax] auto [list ::vmdkit::plot::_axis_label $ax] ::vmdkit::plot::_fmt 1
    _chains $c $ax x
    set x0 $G($c,x0); set x1 $G($c,x1)
    set W [expr {max(50, $x1 - $x0)}]
    set m [llength $lines]
    # a bar (or group of bars) no wider than 60 pixels per series
    set bwp [expr {min(60.0 * $m, abs([_X $c [expr {$xmin + $bw}]] - [_X $c $xmin]))}]
    set sub [expr {$bwp * 0.8 / $m}]
    set base [_Y $c [expr {max($ymin, 0.0)}]]
    set i 0
    foreach l $lines {
        lassign $l lab col y rows vals
        switch -- $kind {
            lines {
                foreach run [::vmdkit::plan::runs $ax $rows] {
                    set pts {}
                    foreach j [_thin [llength $run] [expr {int($W * 2)}]] {
                        set r [lindex $run $j]
                        lappend pts [_X $c [lindex $xs $r]] [_Y $c [::vmdkit::num::dec [lindex $vals $r]]]
                    }
                    if {[llength $pts] >= 4} {
                        $c create line {*}$pts -fill $col -width 1.5 -tags data
                    } elseif {[llength $pts] == 2} {
                        lassign $pts px py
                        $c create oval [expr {$px - 2}] [expr {$py - 2}] [expr {$px + 2}] [expr {$py + 2}] -fill $col -outline "" -tags data
                    }
                }
            }
            points {
                foreach j [_thin [llength $rows] 6000] {
                    set r [lindex $rows $j]
                    set px [_X $c [lindex $xs $r]]; set py [_Y $c [::vmdkit::num::dec [lindex $vals $r]]]
                    $c create oval [expr {$px - 2}] [expr {$py - 2}] [expr {$px + 2}] [expr {$py + 2}] -fill $col -outline "" -tags data
                }
            }
            bars {
                # (no more bars than pixels)
                set rs $rows
                if {[llength $rows] > 2 * $W} { set rs [lmap j [_thin [llength $rows] [expr {int(2 * $W)}]] { lindex $rows $j }] }
                foreach r $rs {
                    set px [expr {[_X $c [lindex $xs $r]] - $bwp * 0.4 + $i * $sub}]
                    $c create rectangle $px [_Y $c [::vmdkit::num::dec [lindex $vals $r]]] [expr {$px + max(1, $sub - 1)}] $base \
                        -fill $col -outline "" -tags data
                }
            }
        }
        incr i
    }
    _clip $c
    $c raise chains
    if {$lrows} {
        set ly [expr {6 + [_rowh $c] / 2.0}]
        if {$title ne ""} { set ly [expr {[_lh $c Title] + 8 + [_rowh $c] / 2.0}] }
        _legend $c $items $ly
    }
    _title $c $title
    set info($c) [dict create kind series style $kind t $t x $x ax $ax xs $xs lines $lines]
}

# The edges of cells centred on sorted values, none wider than the
# smallest step between them (a gap between chains stays empty).
proc ::vmdkit::plot::_cells {vals} {
    set u [lsort -real -unique [lmap v $vals { expr {double($v)} }]]
    set h [expr {[_step $u] / 2.0}]
    set out {}
    foreach v $u { dict set out $v [list [expr {$v - $h}] [expr {$v + $h}]] }
    return $out
}
# A map: a cell at each (x, y), coloured by value (viridis), a colour bar.
# With several series, the first (a map shows one system), and a note says
# so; a table of several systems given no series is shown by system too
# (its systems' cells would lie on one another). image 1 (a density's full
# grid, since 1.2.0): the cells drawn as one image (raster), not one
# rectangle each.
proc ::vmdkit::plot::_map {c t plan title xlabel ylabel {image 0}} {
    variable info; variable G; variable colors
    set y [lindex [dict get $plan ys] 0]
    set value [dict get $plan value]
    if {$value eq ""} { ::vmdkit::fail {PLOT USAGE} "vmdkit plot table" "a map's plan names its value column (value)" }
    # residues along a map: only those present
    set ax [::vmdkit::plan::axis $t [dict get $plan x] -compact 1]
    set ay [::vmdkit::plan::axis $t $y -compact 1]
    set series [dict get $plan series]
    if {$series eq "" && "system" in [::vmdkit::table::columns $t] &&
            [llength [lsort -unique [::vmdkit::table::column $t system]]] > 1} { set series system }
    set groups [::vmdkit::plan::groups $t $series]
    lassign $groups g rows
    set more ""
    set shown ""
    if {[llength $groups] > 2} {
        set more "$series $g: the first of [expr {[llength $groups] / 2}] ${series}s"
        set shown [list $series $g]
    }
    set xp [dict get $ax pos]; set yp [dict get $ay pos]
    set vcol [::vmdkit::table::column $t $value]
    # (cells without a value are not drawn)
    set rows [lmap r $rows { if {[::vmdkit::num::blank [lindex $vcol $r]] || ![::vmdkit::num::isnum [lindex $vcol $r]]} continue; set r }]
    if {![llength $rows]} { empty $c "No values" -detail "The column $value is empty." -fonts $G($c,fonts); return }
    set xs [lmap r $rows { lindex $xp $r }]; set ysv [lmap r $rows { lindex $yp $r }]
    set vs [lmap r $rows { ::vmdkit::num::dec [lindex $vcol $r] }]
    lassign [dict get $plan limits] lxmin lxmax lymin lymax
    set cx [_cells $xs]; set cy [_cells $ysv]
    set xmin [lindex [dict get $cx [lindex [dict keys $cx] 0]] 0]; set xmax [lindex [dict get $cx [lindex [dict keys $cx] end]] 1]
    set ymin [lindex [dict get $cy [lindex [dict keys $cy] 0]] 0]; set ymax [lindex [dict get $cy [lindex [dict keys $cy] end]] 1]
    lassign [_range $xmin $xmax $lxmin $lxmax] xmin xmax
    lassign [_range $ymin $ymax $lymin $lymax] ymin ymax
    set lo [::tcl::mathfunc::min {*}$vs]; set hi [::tcl::mathfunc::max {*}$vs]
    set span 1.0
    if {$hi > $lo} { set span [expr {double($hi - $lo)}] }
    set head 6
    if {$title ne ""} { set head [expr {[_lh $c Title] + 8}] }
    # (the value's name beside the bar is centred on it: at a large text
    # size the row moves down, clear of the title; since 0.9.0)
    set shift [expr {max(0, int(ceil([_lh $c] / 2.0)) - 8)}]
    set mt [expr {$head + [_bar_height $c] + 8 + $shift}]
    _setup $c $xmin $xmax $ymin $ymax [list [_ml $c] $mt 18 [_mb $c]]
    _axes $c $xlabel $ylabel [::vmdkit::plan::ticks $ax $xmin $xmax] [::vmdkit::plan::ticks $ay $ymin $ymax] \
        [list ::vmdkit::plot::_axis_label $ax] [list ::vmdkit::plot::_axis_label $ay] 0
    set pal [viridis 64]
    set n [llength $xs]
    set cap 60000
    if {$image} {
        # (one image: the value of each cell, a row a y from the bottom)
        set cap $n
        set ix [dict create]; set iy [dict create]
        set i 0; foreach u [dict keys $cx] { dict set ix $u $i; incr i }
        set i 0; foreach u [dict keys $cy] { dict set iy $u $i; incr i }
        set matrix [lrepeat [dict size $iy] [lrepeat [dict size $ix] ""]]
        foreach xv $xs yv $ysv v $vs {
            lset matrix [dict get $iy [expr {double($yv)}]] [dict get $ix [expr {double($xv)}]] $v
        }
        set u0 [lindex [dict keys $cx] 0]; set u1 [lindex [dict keys $cx] end]
        set w0 [lindex [dict keys $cy] 0]; set w1 [lindex [dict keys $cy] end]
        raster $c $matrix -palette $pal -range [list $lo $hi] -origin bottom \
            -box [list [lindex [dict get $cx $u0] 0] [lindex [dict get $cx $u1] 1] [lindex [dict get $cy $w0] 0] [lindex [dict get $cy $w1] 1]]
    }
    set i 0
    set cells [dict create]
    foreach xv $xs yv $ysv v $vs r $rows {
        if {[incr i] > $cap} break
        set xv [expr {double($xv)}]; set yv [expr {double($yv)}]
        lassign [dict get $cx $xv] xa xb
        lassign [dict get $cy $yv] ya yb
        if {!$image} {
            set k [expr {int(($v - $lo) / $span * 63.999)}]
            $c create rectangle [_X $c $xa] [_Y $c $yb] [_X $c $xb] [_Y $c $ya] -fill [lindex $pal $k] -outline "" -tags data
        }
        dict set cells $xv,$yv [list $v $r]
    }
    _clip $c
    _chains $c $ax x
    _chains $c $ay y
    $c raise chains
    set x0 $G($c,x0); set y0 $G($c,y0); set x1 $G($c,x1)
    set bw [expr {min(180, max(80, ($x1 - $x0) / 3.0))}]
    set by [expr {$y0 - [_bar_height $c] - 4}]
    _colorbar $c [expr {$x1 - $bw}] $by $bw 8 $pal [_fmt $lo] [_fmt $hi]
    $c create text [expr {$x1 - $bw - 6}] [expr {$by + 4}] -text $value -anchor e -font [_f $c Small] -fill $colors(chainink) -tags colorbar
    if {$n > $cap} {
        $c create text $x0 [expr {$by + 4}] -text "the first $cap of $n cells" -anchor w -font [_f $c Small] -fill $colors(warn) -tags note
    } elseif {$more ne ""} {
        $c create text $x0 [expr {$by + 4}] -text $more -anchor w -font [_f $c Small] -fill $colors(warn) -tags note
    }
    _title $c $title
    set info($c) [dict create kind map t $t ux [dict keys $cx] uy [dict keys $cy] cells $cells \
        x [dict get $plan x] y $y value $value ax $ax ay $ay shown $shown]
}

# A density (since 1.2.0): the points of x and y as their kernel density
# (vmdkit stats kde2d, on a grid of 100 nodes a side, its method auto; the
# plan's value, if any, the points' weights), drawn as a map of it. Its
# limits, when given, are the grid's ends; with several series, the first
# (and a note says so), as a map. Points a density cannot be made of (one
# point, points on a line) are said so in the plot.
proc ::vmdkit::plot::_density {c t plan title xlabel ylabel scheme} {
    variable G
    set x [dict get $plan x]; set y [lindex [dict get $plan ys] 0]
    set opts {}
    set series [dict get $plan series]
    if {$series eq "" && "system" in [::vmdkit::table::columns $t] &&
            [llength [lsort -unique [::vmdkit::table::column $t system]]] > 1} { set series system }
    if {$series ne ""} { lappend opts -by $series }
    if {[dict get $plan value] ne ""} { lappend opts -weights [dict get $plan value] }
    set lim [dict get $plan limits]
    if {[llength $lim] == 4} {
        lassign $lim lxmin lxmax lymin lymax
        lappend opts -xrange [list $lxmin $lxmax] -yrange [list $lymin $lymax]
    }
    if {[catch {::vmdkit::stats::kde2d $t $x $y {*}$opts} grid]} {
        set why [regsub {^vmdkit stats kde2d: } $grid ""]
        empty $c "No density" -detail "[string toupper [string index $why 0]][string range $why 1 end]." -fonts $G($c,fonts) -scheme $scheme
        return
    }
    set cols [::vmdkit::table::columns $grid]
    if {$series ne ""} { set cols [lrange $cols 1 end] }
    lassign $cols gx gy
    set mp [dict create x $gx ys [list $gy] kind map value density series "" limits {"" "" "" ""}]
    if {$series ne ""} { dict set mp series [lindex [::vmdkit::table::columns $grid] 0] }
    _map $c $grid $mp $title $xlabel $ylabel 1
}

#---------------------------------------------------------------------------
# A plugin's own plots: setup, axes, a raster, a colour bar, a legend
# (since 0.9.0; DihedralView's plotlib.tcl, made the kit's)
#---------------------------------------------------------------------------

# The sizes a plot's parts take in a plugin's plot fonts, in pixels: line
# (a small text's line), row (a legend's row), left, top, right, bottom
# (the margins setup gives for auto), bar (a colour bar with its labels),
# title (the band a title takes over the plot).
proc ::vmdkit::plot::sizes {args} {
    set call "vmdkit plot sizes"
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts PLOT $call {-fonts Vk} $args]
    set p [dict get $o -fonts]
    _font_prefix $call $p
    set lh [font metrics ${p}Small -linespace]
    set lt [font metrics ${p}Text -linespace]
    dict create line $lh row [expr {max(15, $lh + 2)}] \
        left [expr {max(58, 6 + [font measure ${p}Small "−180"] + 6 + $lt + 2)}] \
        top 12 right 18 bottom [expr {max(42, 6 + $lh + 3 + $lt + 2)}] \
        bar [expr {8 + 2 + $lh}] title [expr {[font metrics ${p}Title -linespace] + 8}]
}
# A plugin's plot fonts, made when they are the kit's own (Vk).
proc ::vmdkit::plot::_font_prefix {call prefix} {
    ::vmdkit::ui::_prefix $call $prefix
    if {$prefix ni [::vmdkit::fonts::prefixes]} {
        if {$prefix ne "Vk"} { ::vmdkit::fail {PLOT STATE} $call "the fonts of $prefix are not made: vmdkit fonts init $prefix" }
        ::vmdkit::fonts::init Vk -size 12
    }
}

# Set a canvas up for a plugin's own drawing: its data window (-x, -y:
# {lo hi}; equal ends widened), its margins {left top right bottom} (each a
# number of pixels, or auto: what sizes gives), its fonts (-fonts) and
# colours (-scheme: light, or dark, which paints the whole canvas). The
# canvas is cleared first (-clear 0: what is there stays), and keeps the
# transform: to_pixels, to_data, area, inside and readout answer for it
# (-readout: a command prefix called with the data's x and y and the
# pixel's, whose result readout gives). -xlog 1 and -ylog 1 make an axis
# logarithmic (since 1.6.0): its ends above 0; to_pixels, to_data, the
# axes' ticks (logticks), runs, line and errors follow it. Returns the plot
# area {x0 y0 x1 y1}.
proc ::vmdkit::plot::setup {c args} {
    set call "vmdkit plot setup"
    variable G; variable info
    _canvas $call $c
    set o [::vmdkit::opts PLOT $call {-x {0 1} -y {0 1} -margins {auto auto auto auto} -fonts Vk -scheme light -clear 1 -readout "" -xlog 0 -ylog 0} $args]
    _scheme $call [dict get $o -scheme]
    foreach k {-x -y} {
        set r [dict get $o $k]
        if {[catch {llength $r} n] || $n != 2 || ![::vmdkit::num::isnum [lindex $r 0]] || ![::vmdkit::num::isnum [lindex $r 1]]} {
            ::vmdkit::fail {PLOT USAGE} $call "$k is {lo hi}, two numbers, not \"$r\""
        }
        if {![string is boolean -strict [dict get $o ${k}log]]} { ::vmdkit::fail {PLOT USAGE} $call "${k}log is 1 or 0" }
        if {[string is true [dict get $o ${k}log]] && ([::vmdkit::num::dec [lindex $r 0]] <= 0 || [::vmdkit::num::dec [lindex $r 1]] <= 0)} {
            ::vmdkit::fail {PLOT VALUE} $call "$k is {lo hi} above 0 on a log axis (${k}log 1), not \"$r\""
        }
    }
    set m [dict get $o -margins]
    if {[catch {llength $m} n] || $n != 4} { ::vmdkit::fail {PLOT USAGE} $call "-margins is {left top right bottom}, each a number of pixels or auto, not \"$m\"" }
    foreach v $m {
        if {$v ne "auto" && (![::vmdkit::num::isnum $v] || [::vmdkit::num::dec $v] < 0)} {
            ::vmdkit::fail {PLOT USAGE} $call "-margins is {left top right bottom}, each a number of pixels or auto, not \"$m\""
        }
    }
    if {![string is boolean -strict [dict get $o -clear]]} { ::vmdkit::fail {PLOT USAGE} $call "-clear is 1 or 0" }
    if {![string is list [dict get $o -readout]]} { ::vmdkit::fail {PLOT USAGE} $call "-readout is a command prefix" }
    _font_prefix $call [dict get $o -fonts]
    if {[string is true [dict get $o -clear]]} {
        _free $c
        $c delete all
    }
    array unset G $c,*
    array unset ::vmdkit::plot::sorted [list $c *]
    set G($c,fonts) [dict get $o -fonts]
    set s [sizes -fonts [dict get $o -fonts]]
    set margins {}
    foreach v $m k {left top right bottom} {
        if {$v eq "auto"} { lappend margins [dict get $s $k] } else { lappend margins [::vmdkit::num::dec $v] }
    }
    _paint $c [dict get $o -scheme]
    lassign [dict get $o -x] xlo xhi
    lassign [dict get $o -y] ylo yhi
    set xl [string is true [dict get $o -xlog]]; set yl [string is true [dict get $o -ylog]]
    foreach v {xlo xhi ylo yhi} { set $v [::vmdkit::num::dec [set $v]] }
    # (a log axis's window is held as the log10 of its ends)
    if {$xl} { set xlo [expr {log10($xlo)}]; set xhi [expr {log10($xhi)}] }
    if {$yl} { set ylo [expr {log10($ylo)}]; set yhi [expr {log10($yhi)}] }
    _setup $c $xlo $xhi $ylo $yhi $margins
    set G($c,xlog) $xl; set G($c,ylog) $yl
    set info($c) [dict create kind own readout [dict get $o -readout] xlabel "" ylabel ""]
    list $G($c,x0) $G($c,y0) $G($c,x1) $G($c,y1)
}
# The colours of a canvas's scheme, for a part drawn after setup.
proc ::vmdkit::plot::_colours_of {c} {
    variable G; variable schemes; variable colors
    set s light
    if {[info exists G($c,scheme)]} { set s $G($c,scheme) }
    array set colors [dict get $schemes $s]
}
proc ::vmdkit::plot::_ticks_opt {call k v} {
    if {$v eq "none"} { return {} }
    if {$v eq "auto"} { return auto }
    if {[catch {llength $v}]} { ::vmdkit::fail {PLOT USAGE} $call "$k is auto, none, or a list of numbers, not \"$v\"" }
    foreach t $v {
        if {![::vmdkit::num::isnum $t]} { ::vmdkit::fail {PLOT USAGE} $call "$k is auto, none, or a list of numbers, not \"$v\"" }
    }
    lmap t $v { ::vmdkit::num::dec $t }
}

# Draw the axes of a canvas set up: the plot area's background, a grid
# (-grid), the ticks of each axis and their labels (-xticks, -yticks: auto,
# the kit's nice ticks, fewer until their labels have room; none; or a list
# of places, every k-th labelled so that labels never touch, the one at 0
# kept), the labels made by -xformat and -yformat (a command prefix called
# with a place; by default an exact decimal), the axis titles (-xlabel,
# -ylabel, a shorter font when one does not fit) and a title (-title, in
# the top margin: leave it room, the title of sizes). Returns the places
# labelled, {x y}.
proc ::vmdkit::plot::draw_axes {c args} {
    set call "vmdkit plot draw_axes"
    variable info
    _drawn $call $c
    set o [::vmdkit::opts PLOT $call {-xticks auto -yticks auto -xformat "" -yformat "" -xlabel "" -ylabel "" -title "" -grid 1} $args]
    set xt [_ticks_opt $call -xticks [dict get $o -xticks]]
    set yt [_ticks_opt $call -yticks [dict get $o -yticks]]
    variable G
    foreach a {x y} {
        if {!$G($c,${a}log) || [set ${a}t] eq "auto"} continue
        foreach t [set ${a}t] {
            if {$t <= 0} { ::vmdkit::fail {PLOT USAGE} $call "-${a}ticks on a log axis are numbers above 0, not \"[dict get $o -${a}ticks]\"" }
        }
    }
    foreach k {-xformat -yformat} {
        if {![string is list [dict get $o $k]]} { ::vmdkit::fail {PLOT USAGE} $call "$k is a command prefix" }
    }
    if {![string is boolean -strict [dict get $o -grid]]} { ::vmdkit::fail {PLOT USAGE} $call "-grid is 1 or 0" }
    set xf [dict get $o -xformat]; if {![llength $xf]} { set xf ::vmdkit::plot::_fmt }
    set yf [dict get $o -yformat]; if {![llength $yf]} { set yf ::vmdkit::plot::_fmt }
    _colours_of $c
    set lab [_axes $c [dict get $o -xlabel] [dict get $o -ylabel] $xt $yt $xf $yf [string is true [dict get $o -grid]]]
    _title $c [dict get $o -title]
    if {[info exists info($c)] && [dict get $info($c) kind] eq "own"} {
        dict set info($c) xlabel [dict get $o -xlabel]
        dict set info($c) ylabel [dict get $o -ylabel]
    }
    return $lab
}

# 1 when pixel (px, py) is in the plot area of a canvas set up or drawn on.
proc ::vmdkit::plot::inside {c px py} {
    _drawn "vmdkit plot inside" $c
    foreach v [list $px $py] {
        if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {PLOT USAGE} "vmdkit plot inside" "a pixel is two numbers, not \"$px $py\"" }
    }
    _inside $c [::vmdkit::num::dec $px] [::vmdkit::num::dec $py]
}

# An angle's series in pixels, in runs: a run ends where the angle wraps
# (two values more than half a period apart: 179 then −179), so that a
# line never crosses the plot. Returns a list of runs {px py …} of two
# points or more.
proc ::vmdkit::plot::wrapped_runs {c xs ys args} {
    set call "vmdkit plot wrapped_runs"
    _drawn $call $c
    set o [::vmdkit::opts PLOT $call {-period 360.0} $args]
    set per [dict get $o -period]
    if {![::vmdkit::num::isnum $per] || [::vmdkit::num::dec $per] <= 0} { ::vmdkit::fail {PLOT USAGE} $call "-period is a number above 0, not \"$per\"" }
    if {[llength $xs] != [llength $ys]} { ::vmdkit::fail {PLOT USAGE} $call "xs and ys are lists of one length ([llength $xs] and [llength $ys])" }
    set half [expr {[::vmdkit::num::dec $per] / 2.0}]
    # (a flag for the first value, not $prev ne "": that asks a computed
    # number for its text and gives it one, T-SHIM1; fixed in 0.9.1)
    set runs {}; set cur {}; set have 0
    foreach x $xs y $ys {
        if {![::vmdkit::num::isnum $x] || ![::vmdkit::num::isnum $y] || ![_on_axes $c $x $y]} {
            # (a gap: the run ends; also a value at or below 0 on a log axis)
            if {[llength $cur] >= 4} { lappend runs $cur }
            set cur {}; set have 0
            continue
        }
        set x [::vmdkit::num::dec $x]; set y [::vmdkit::num::dec $y]
        if {$have && abs($y - $prev) > $half} {
            if {[llength $cur] >= 4} { lappend runs $cur }
            set cur {}
        }
        lappend cur [_X $c $x] [_Y $c $y]
        set prev $y; set have 1
    }
    if {[llength $cur] >= 4} { lappend runs $cur }
    return $runs
}

# The images a canvas's rasters use: freed when it is drawn again or
# destroyed.
proc ::vmdkit::plot::_free {c} {
    variable G
    if {[info exists G($c,images)]} {
        foreach img $G($c,images) { catch {image delete $img} }
        unset G($c,images)
    }
}
proc ::vmdkit::plot::_gone {c} {
    variable G; variable info
    _free $c
    array unset G $c,*
    unset -nocomplain info($c)
    array unset ::vmdkit::plot::sorted [list $c *]
}
# A palette's colours for values: {colours N} looked up as int(t * N), the
# last for t = 1 (a table's own colours; 256 of a palette interpolated).
proc ::vmdkit::plot::_lut {call palette} {
    if {[llength $palette] == 1 && [::vmdkit::palettes::exists $palette]} {
        if {[dict get [::vmdkit::palettes::about $palette] kind] eq "lut"} {
            set cols [::vmdkit::palettes::colors $palette]
        } else {
            set cols [::vmdkit::palettes::ramp $palette 256]
        }
        return $cols
    }
    if {[llength $palette] < 2} { ::vmdkit::fail {PLOT USAGE} $call "a palette is one of vmdkit palettes, or a list of two colours or more, not \"$palette\"" }
    foreach col $palette {
        if {[catch {winfo rgb . $col}]} { ::vmdkit::fail {PLOT USAGE} $call "\"$col\" is not a colour" }
    }
    return $palette
}

# A matrix of values drawn as one image, a cell a block of pixels: over
# the data box -box {xlo xhi ylo yhi} (by default the plot's data window),
# clipped to the plot area. Its first row at the top (-origin top: a list
# read down) or at the bottom (-origin bottom: y growing up). Each value
# takes its colour in a palette (-palette: one of vmdkit palettes, or a
# list of colours; "": the cells are colours) over -range {lo hi} (by
# default the matrix's least and greatest values), as int(t * N); a cell
# that is not a number (blank, text, NaN) is left the plot's background.
# Many cells to a pixel: the one at its place. A cell computed is taken as
# it is, a text as vmdkit num reads it (010 is ten, 0x1F text: convention
# 13); computed cells keep no text form. Returns the image.
proc ::vmdkit::plot::raster {c matrix args} {
    set call "vmdkit plot raster"
    variable G; variable colors
    _drawn $call $c
    if {$G($c,xlog) || $G($c,ylog)} { ::vmdkit::fail {PLOT STATE} $call "a raster is drawn on linear axes: $c has a log axis (setup -xlog, -ylog)" }
    set o [::vmdkit::opts PLOT $call {-palette viridis -range {} -box {} -origin top} $args]
    if {[dict get $o -origin] ni {top bottom}} { ::vmdkit::fail {PLOT USAGE} $call "-origin is top or bottom, not \"[dict get $o -origin]\"" }
    if {[catch {llength $matrix} nr]} { ::vmdkit::fail {PLOT USAGE} $call "a matrix is a list of rows, each a list of values" }
    set nc 0
    foreach row $matrix {
        if {[catch {llength $row} n]} { ::vmdkit::fail {PLOT USAGE} $call "a matrix is a list of rows, each a list of values" }
        if {$n > $nc} { set nc $n }
    }
    set direct [expr {[dict get $o -palette] eq ""}]
    if {!$direct} {
        set lut [_lut $call [dict get $o -palette]]
        set N [llength $lut]
    }
    # the range: given, or the values' own
    set rg [dict get $o -range]
    if {[llength $rg]} {
        if {[llength $rg] != 2 || ![::vmdkit::num::isnum [lindex $rg 0]] || ![::vmdkit::num::isnum [lindex $rg 1]]} {
            ::vmdkit::fail {PLOT USAGE} $call "-range is {lo hi}, two numbers, not \"$rg\""
        }
        lassign [lmap v $rg { ::vmdkit::num::dec $v }] lo hi
    } elseif {!$direct} {
        set lo Inf; set hi -Inf
        foreach row $matrix {
            foreach v $row {
                if {![::vmdkit::num::isnum $v]} continue
                set v [::vmdkit::num::dec $v]
                if {$v < $lo} { set lo $v }
                if {$v > $hi} { set hi $v }
            }
        }
        if {$lo == Inf} { set lo 0.0; set hi 1.0 }
    }
    set bx [dict get $o -box]
    if {![llength $bx]} {
        set bx [list $G($c,xmin) $G($c,xmax) $G($c,ymin) $G($c,ymax)]
    } elseif {[llength $bx] != 4 || [llength [lmap v $bx { if {[::vmdkit::num::isnum $v]} continue; set v }]]} {
        ::vmdkit::fail {PLOT USAGE} $call "-box is {xlo xhi ylo yhi}, four numbers, not \"$bx\""
    } else {
        set bx [lmap v $bx { ::vmdkit::num::dec $v }]
    }
    lassign $bx xlo xhi ylo yhi
    # the box in pixels, and the part of it in the plot area
    set ax0 [expr {min([_X $c $xlo], [_X $c $xhi])}]; set ax1 [expr {max([_X $c $xlo], [_X $c $xhi])}]
    set ay0 [expr {min([_Y $c $ylo], [_Y $c $yhi])}]; set ay1 [expr {max([_Y $c $ylo], [_Y $c $yhi])}]
    set px0 [expr {int(round(max($ax0, $G($c,x0))))}]; set px1 [expr {int(round(min($ax1, $G($c,x1))))}]
    set py0 [expr {int(round(max($ay0, $G($c,y0))))}]; set py1 [expr {int(round(min($ay1, $G($c,y1))))}]
    set pw [expr {$px1 - $px0}]; set ph [expr {$py1 - $py0}]
    if {$pw < 1 || $ph < 1 || $nr == 0 || $nc == 0} { return "" }
    _colours_of $c
    set bg $colors(plotbg)
    # each pixel column's cell, and each pixel row's (the box's own scale)
    set bw [expr {double($ax1 - $ax0)}]; set bh [expr {double($ay1 - $ay0)}]
    set colk {}
    for {set x 0} {$x < $pw} {incr x} {
        lappend colk [expr {min($nc - 1, max(0, int(($px0 + $x + 0.5 - $ax0) / $bw * $nc)))}]
    }
    set top [expr {[dict get $o -origin] eq "top"}]
    if {!$direct} {
        if {$hi > $lo} { set sn [expr {double($N) / ($hi - $lo)}] } else { set sn 0.0 }
        set mid [lindex $lut [expr {$N / 2}]]
    }
    set rows {}
    set lastr -1; set prow {}
    for {set y 0} {$y < $ph} {incr y} {
        set r [expr {min($nr - 1, max(0, int(($py0 + $y + 0.5 - $ay0) / $bh * $nr)))}]
        if {!$top} { set r [expr {$nr - 1 - $r}] }
        if {$r != $lastr} {
            set mrow [lindex $matrix $r]
            set prow {}
            if {$direct} {
                foreach k $colk {
                    set v [lindex $mrow $k]
                    if {$v eq ""} { lappend prow $bg } else { lappend prow $v }
                }
            } else {
                # (a cell's colour once, for the pixels it spans; a computed
                # number by expr, which gives it no text form; a text read as
                # vmdkit num reads it, so that 010 is ten and 0x1F is text, as
                # the range found them: what is not a number fails, and is
                # left the background)
                set pk -1; set pc $bg
                foreach k $colk {
                    if {$k != $pk} {
                        set pk $k
                        set v [lindex $mrow $k]
                        if {![string match "*no string rep*" [::tcl::unsupported::representation $v]]} {
                            if {[::vmdkit::num::isnum $v]} { set v [::vmdkit::num::dec $v] } else { set v "" }
                        }
                        if {[catch {expr {int(($v - $lo) * $sn)}} i]} {
                            set pc $bg
                        } elseif {$sn == 0.0} {
                            set pc $mid
                        } else {
                            if {$i >= $N} { set i [expr {$N - 1}] } elseif {$i < 0} { set i 0 }
                            set pc [lindex $lut $i]
                        }
                    }
                    lappend prow $pc
                }
            }
            set lastr $r
        }
        lappend rows $prow
    }
    set img [image create photo -width $pw -height $ph]
    if {[catch {$img put $rows -to 0 0} err]} {
        image delete $img
        ::vmdkit::fail {PLOT VALUE} $call "a cell is not a colour: $err"
    }
    lappend G($c,images) $img
    _watch $c
    $c create image $px0 $py0 -image $img -anchor nw -tags {data raster}
    return $img
}
# A canvas a raster was drawn on: its images freed when it is destroyed
# (a bind tag of the kit's own: the plugin's bindings stay as they are).
proc ::vmdkit::plot::_watch {c} {
    if {"VmdkitPlot" ni [bindtags $c]} { bindtags $c [concat [bindtags $c] VmdkitPlot] }
    if {[bind VmdkitPlot <Destroy>] eq ""} { bind VmdkitPlot <Destroy> {::vmdkit::plot::_gone %W} }
}

# A horizontal colour bar at (x, y), at most width pixels wide, -height
# high: a palette's colours (one of vmdkit palettes, or a list of colours)
# from lo to hi, labelled at its ends (numbers by -format, a command prefix,
# by default an exact decimal; text as it is). -titles: wordings of a title
# to its right, the first that fits on the canvas beside a bar 70 pixels
# wide or more; the bar narrows for it; none fits: no title. Drawn in the
# canvas's fonts and colours (tagged colorbar). Returns the box it takes
# {x0 y0 x1 y1}.
proc ::vmdkit::plot::colorbar {c x y width palette lo hi args} {
    set call "vmdkit plot colorbar"
    variable G; variable colors
    _canvas $call $c
    set o [::vmdkit::opts PLOT $call {-height 8 -titles {} -format "" -fonts ""} $args]
    foreach {k v} [list x $x y $y width $width -height [dict get $o -height]] {
        if {![::vmdkit::num::isnum $v] || ([string match *width* $k] || $k eq "-height") && [::vmdkit::num::dec $v] <= 0} {
            ::vmdkit::fail {PLOT USAGE} $call "$k is a number of pixels, not \"$v\""
        }
    }
    set x [::vmdkit::num::dec $x]; set y [::vmdkit::num::dec $y]; set width [::vmdkit::num::dec $width]; set h [::vmdkit::num::dec [dict get $o -height]]
    set pal $palette
    if {[llength $palette] == 1 && [::vmdkit::palettes::exists $palette]} {
        if {[dict get [::vmdkit::palettes::about $palette] category] eq "qualitative"} {
            set pal [::vmdkit::palettes::colors $palette]
        } else {
            set pal [::vmdkit::palettes::ramp $palette 64]
        }
    } else {
        _lut $call $palette
    }
    set fmt [dict get $o -format]
    if {![llength $fmt]} { set fmt ::vmdkit::plot::_fmt }
    set labs [lmap v [list $lo $hi] { if {[::vmdkit::num::isnum $v]} { {*}$fmt [::vmdkit::num::dec $v] } else { set v } }]
    set fp [_canvas_fonts $call $c [dict get $o -fonts]]
    _colours_of $c
    set fs ${fp}Small
    lassign [_size $c] W H
    # the title: the first wording that fits beside a bar of 70 pixels or more
    set room [expr {$W - 4 - $x}]
    # (the bar holds its two end labels: a title only beside such a bar)
    set need [expr {[font measure $fs [lindex $labs 0]] + [font measure $fs [lindex $labs 1]] + 6}]
    set bw ""; set title ""
    foreach t [dict get $o -titles] {
        set w [expr {min($width, $room - [font measure $fs $t] - 6)}]
        if {$w >= max(70, $need)} { set bw $w; set title $t; break }
    }
    if {$bw eq ""} { set bw [expr {max(40, min($width, $room))}] }
    set n [llength $pal]
    for {set i 0} {$i < $n} {incr i} {
        set xa [expr {$x + $bw * double($i) / $n}]
        set xb [expr {$x + $bw * double($i + 1) / $n + 0.5}]
        if {$i == $n - 1} { set xb [expr {$x + $bw}] }
        $c create rectangle $xa $y $xb [expr {$y + $h}] -fill [lindex $pal $i] -outline "" -tags colorbar
    }
    $c create rectangle $x $y [expr {$x + $bw}] [expr {$y + $h}] -outline $colors(axis) -tags colorbar
    set lh [font metrics $fs -linespace]
    $c create text $x [expr {$y + $h + 2}] -text [lindex $labs 0] -anchor nw -font $fs -fill $colors(text) -tags colorbar
    # (a bar too narrow for both ends: its low end said only)
    if {$bw >= $need} {
        $c create text [expr {$x + $bw}] [expr {$y + $h + 2}] -text [lindex $labs 1] -anchor ne -font $fs -fill $colors(text) -tags colorbar
    }
    set x1 [expr {$x + $bw}]
    # (labels wider than the bar reach past its ends)
    set x0 [expr {min($x, $x + $bw - [font measure $fs [lindex $labs 1]])}]
    set x1 [expr {max($x1, $x + [font measure $fs [lindex $labs 0]])}]
    if {$title ne ""} {
        $c create text [expr {$x + $bw + 6}] [expr {$y + $h / 2.0}] -text $title -anchor w -font $fs -fill $colors(muted) -tags colorbar
        set x1 [expr {$x + $bw + 6 + [font measure $fs $title]}]
    }
    list $x0 $y $x1 [expr {$y + $h + 2 + $lh}]
}
# The plot fonts a part drawn on a canvas takes: given, else the canvas's
# (its setup's, table's or empty's), else the kit's own.
proc ::vmdkit::plot::_canvas_fonts {call c given} {
    variable G
    if {$given ne ""} { _font_prefix $call $given; return $given }
    if {[info exists G($c,fonts)]} { return $G($c,fonts) }
    _font_prefix $call Vk
    return Vk
}

# A legend: items {label colour …}, each a mark (-mark box, line or dot)
# and its label (a colour given as {colour dash}, since 1.6.0: a line of
# that dash, a name of plot dash or a Tk dash list, whatever -mark), in rows that wrap at -width pixels: from (-x, -y: the
# first row's middle; by default the plot area's left edge and the top
# margin's first row) to the plot area's right edge, else the canvas's.
# -measure 1 draws nothing and says how many rows it would take (to make
# room before setup). Returns the rows.
proc ::vmdkit::plot::legend {c items args} {
    set call "vmdkit plot legend"
    variable G; variable colors
    _canvas $call $c
    set o [::vmdkit::opts PLOT $call {-x "" -y "" -width "" -mark box -measure 0 -fonts ""} $args]
    if {[catch {llength $items} n] || $n % 2} { ::vmdkit::fail {PLOT USAGE} $call "items are {label colour …}, pairs" }
    if {[dict get $o -mark] ni {box line dot}} { ::vmdkit::fail {PLOT USAGE} $call "-mark is box, line or dot, not \"[dict get $o -mark]\"" }
    if {![string is boolean -strict [dict get $o -measure]]} { ::vmdkit::fail {PLOT USAGE} $call "-measure is 1 or 0" }
    foreach k {-x -y -width} {
        set v [dict get $o $k]
        if {$v ne "" && ![::vmdkit::num::isnum $v]} { ::vmdkit::fail {PLOT USAGE} $call "$k is a number of pixels, not \"$v\"" }
    }
    set fp [_canvas_fonts $call $c [dict get $o -fonts]]
    set fs ${fp}Small
    set rh [expr {max(15, [font metrics $fs -linespace] + 2)}]
    lassign [_size $c] W H
    set x [dict get $o -x]
    if {$x eq ""} { if {[info exists G($c,x0)]} { set x $G($c,x0) } else { set x 6 } }
    set x [::vmdkit::num::dec $x]
    set w [dict get $o -width]
    if {$w eq ""} {
        if {[info exists G($c,x1)]} { set w [expr {$G($c,x1) - $x}] } else { set w [expr {$W - 6 - $x}] }
    }
    set right [expr {$x + max(100, [::vmdkit::num::dec $w])}]
    set y [dict get $o -y]
    if {$y eq ""} { set y [expr {5 + $rh / 2.0}] }
    set y [::vmdkit::num::dec $y]
    set measure [string is true [dict get $o -measure]]
    if {!$measure} { _colours_of $c }
    set rows [expr {$n > 0}]
    set cx $x
    foreach {lab col} $items {
        # ({colour dash}: a dashed line; a colour of two words, "light
        # blue", stays a colour)
        set styled 0; set dash {}
        if {[llength $col] == 2 && ![catch {_dash $call [lindex $col 1]} d]} { set styled 1; set dash $d; set col [lindex $col 0] }
        set tw [expr {[font measure $fs $lab] + 26}]
        if {$cx + $tw > $right && $cx > $x} { set cx $x; set y [expr {$y + $rh}]; incr rows }
        if {!$measure} {
            if {$styled} {
                # (a dashed line, long enough to show its dash)
                $c create line [expr {$cx - 2}] $y [expr {$cx + 14}] $y -fill $col -width 2 -dash $dash -tags legend
            } else {
                switch -- [dict get $o -mark] {
                    box { $c create rectangle $cx [expr {$y - 4}] [expr {$cx + 12}] [expr {$y + 4}] -fill $col -outline "" -tags legend }
                    line { $c create line $cx $y [expr {$cx + 12}] $y -fill $col -width 2 -tags legend }
                    dot { $c create oval [expr {$cx + 3}] [expr {$y - 3}] [expr {$cx + 9}] [expr {$y + 3}] -fill $col -outline "" -tags legend }
                }
            }
            # (every entry's label, a dashed one's too: 1.6.0 drew none for
            # a dashed mark, fixed in 1.6.1)
            $c create text [expr {$cx + 16}] $y -text $lab -anchor w -font $fs -fill $colors(text) -tags legend
        }
        set cx [expr {$cx + $tw}]
    }
    return $rows
}

# --- series, dashes and errors on a plugin's own plot (since 1.6.0) -------

# The dash patterns by name: solid, dashed (a lower leaflet's), dotted,
# dashdot; plot dash gives a name's Tk dash list.
namespace eval ::vmdkit::plot {
    variable dashes {solid {} dashed {6 3} dotted {2 3} dashdot {6 3 2 3}}
}
proc ::vmdkit::plot::dash {name} { _dash "vmdkit plot dash" $name 1 }
proc ::vmdkit::plot::_dash {call d {named 0}} {
    variable dashes
    if {[dict exists $dashes $d]} { return [dict get $dashes $d] }
    set ok [expr {!$named && ![catch {llength $d} n] && $n >= 2 && $n % 2 == 0}]
    if {$ok} { foreach v $d { if {![string is integer -strict $v] || $v < 1 || $v > 255} { set ok 0 } } }
    if {$ok} { return $d }
    if {$named} { ::vmdkit::fail {PLOT USAGE} $call "a dash is [join [dict keys $dashes] {, }], not \"$d\"" }
    ::vmdkit::fail {PLOT USAGE} $call "a dash is [join [dict keys $dashes] {, }], or a Tk dash list (pairs of pixels, 1 to 255), not \"$d\""
}
# A value that has a place on the axes: above 0 on a log axis.
proc ::vmdkit::plot::_on_axes {c x y} {
    variable G
    expr {!(($G($c,xlog) && [::vmdkit::num::dec $x] <= 0) || ($G($c,ylog) && [::vmdkit::num::dec $y] <= 0))}
}
proc ::vmdkit::plot::_pair_lists {call xs ys} {
    foreach v [list $xs $ys] {
        if {[catch {llength $v}]} { ::vmdkit::fail {PLOT USAGE} $call "xs and ys are lists of values" }
    }
    if {[llength $xs] != [llength $ys]} { ::vmdkit::fail {PLOT USAGE} $call "xs and ys are lists of one length ([llength $xs] and [llength $ys])" }
}
# A series in pixels, in runs broken at its gaps: a value that is not a
# number (blank, text, NaN), or at or below 0 on a log axis. Returns a list
# of runs {px py …} of two points or more (a point alone draws nothing).
proc ::vmdkit::plot::runs {c xs ys} {
    set call "vmdkit plot runs"
    _drawn $call $c
    _pair_lists $call $xs $ys
    _runs $c $xs $ys
}
proc ::vmdkit::plot::_runs {c xs ys} {
    set runs {}; set cur {}
    foreach x $xs y $ys {
        if {![::vmdkit::num::isnum $x] || ![::vmdkit::num::isnum $y] || ![_on_axes $c $x $y]} {
            if {[llength $cur] >= 4} { lappend runs $cur }
            set cur {}
            continue
        }
        lappend cur [_X $c [::vmdkit::num::dec $x]] [_Y $c [::vmdkit::num::dec $y]]
    }
    if {[llength $cur] >= 4} { lappend runs $cur }
    return $runs
}
# A series drawn as a line, broken at its gaps (as runs), in -color (by
# default the scheme's first series colour), -width pixels, -dash (a name
# of plot dash, or a Tk dash list), tagged series and -tags. Returns its
# items.
proc ::vmdkit::plot::line {c xs ys args} {
    set call "vmdkit plot line"
    variable series
    _drawn $call $c
    _pair_lists $call $xs $ys
    set o [::vmdkit::opts PLOT $call {-color "" -width 1.5 -dash solid -tags {}} $args]
    _colours_of $c
    set col [_colour_opt $call $c [dict get $o -color]]
    set w [_width_opt $call -width [dict get $o -width]]
    set d [_dash $call [dict get $o -dash]]
    if {[catch {llength [dict get $o -tags]}]} { ::vmdkit::fail {PLOT USAGE} $call "-tags is a list of tags" }
    set tags [concat series [dict get $o -tags]]
    set ids {}
    foreach r [_runs $c $xs $ys] {
        lappend ids [$c create line {*}$r -fill $col -width $w -dash $d -tags $tags]
    }
    return $ids
}
# A colour option: "" is the canvas's scheme's first series colour.
proc ::vmdkit::plot::_colour_opt {call c col} {
    variable G; variable palettes
    if {$col eq ""} {
        set sc light
        if {[info exists G($c,scheme)]} { set sc $G($c,scheme) }
        return [lindex [::vmdkit::palettes::colors [dict get $palettes $sc]] 0]
    }
    if {[catch {winfo rgb . $col}]} { ::vmdkit::fail {PLOT USAGE} $call "\"$col\" is not a colour" }
    return $col
}
proc ::vmdkit::plot::_width_opt {call k v} {
    if {![::vmdkit::num::isnum $v] || [::vmdkit::num::dec $v] < 0} { ::vmdkit::fail {PLOT USAGE} $call "$k is a number of pixels, 0 or more, not \"$v\"" }
    ::vmdkit::num::dec $v
}
# A colour f of the way to another (Tk colours; a band's fill: its line's
# colour most of the way to the plot's background, in either scheme).
proc ::vmdkit::plot::_mix {a b f} {
    lassign [winfo rgb . $a] r1 g1 b1
    lassign [winfo rgb . $b] r2 g2 b2
    format #%02x%02x%02x {*}[lmap u [list $r1 $g1 $b1] v [list $r2 $g2 $b2] {
        expr {int(round(($u + ($v - $u) * $f) / 257.0))}
    }]
}
# Error bars or a band about a series: errs, one for each point, a number
# (y − e to y + e), a pair {below above} (y − below to y + above), or no
# number (none there: a band breaks). -style bars: a vertical line at each
# point (-cap pixels of cap at its ends, 0 by default: none), in -color,
# -width; -style band: a filled area between the ends, in -fill (by
# default -color most of the way to the plot's background), put under
# the series. On a log axis an end at or below 0 is the plot area's edge.
# Tagged errors and -tags. Returns the items.
proc ::vmdkit::plot::errors {c xs ys errs args} {
    set call "vmdkit plot errors"
    variable G; variable colors
    _drawn $call $c
    _pair_lists $call $xs $ys
    if {[catch {llength $errs}] || [llength $errs] != [llength $ys]} {
        ::vmdkit::fail {PLOT USAGE} $call "errs is a list as long as ys ([llength $ys]), each a number, a pair {below above} or blank"
    }
    set o [::vmdkit::opts PLOT $call {-style bars -color "" -width 1 -cap 0 -fill "" -tags {}} $args]
    if {[dict get $o -style] ni {bars band}} { ::vmdkit::fail {PLOT USAGE} $call "-style is bars or band, not \"[dict get $o -style]\"" }
    _colours_of $c
    set col [_colour_opt $call $c [dict get $o -color]]
    set w [_width_opt $call -width [dict get $o -width]]
    set cap [_width_opt $call -cap [dict get $o -cap]]
    if {[catch {llength [dict get $o -tags]}]} { ::vmdkit::fail {PLOT USAGE} $call "-tags is a list of tags" }
    set tags [concat errors [dict get $o -tags]]
    set fill [dict get $o -fill]
    if {$fill eq ""} { set fill [_mix $col $colors(plotbg) 0.75] } else { _colour_opt $call $c $fill }
    # each point's two ends in pixels, or none
    set ends {}
    foreach x $xs y $ys e $errs {
        if {![::vmdkit::num::isnum $x] || ![::vmdkit::num::isnum $y] || ![_on_axes $c $x 1]} { lappend ends {}; continue }
        set x [::vmdkit::num::dec $x]; set y [::vmdkit::num::dec $y]
        # (a number first: llength would give a computed one a text form, T-SHIM1)
        if {[::vmdkit::num::isnum $e]} {
            set e [::vmdkit::num::dec $e]
            set lo [expr {$y - abs($e)}]; set hi [expr {$y + abs($e)}]
        } elseif {![catch {llength $e} ne] && $ne == 2 && [::vmdkit::num::isnum [lindex $e 0]] && [::vmdkit::num::isnum [lindex $e 1]]} {
            set lo [expr {$y - [::vmdkit::num::dec [lindex $e 0]]}]; set hi [expr {$y + [::vmdkit::num::dec [lindex $e 1]]}]
        } else {
            lappend ends {}; continue
        }
        if {$lo > $hi} { lassign [list $hi $lo] lo hi }
        set px [_X $c $x]
        if {$G($c,ylog)} {
            if {$hi <= 0} { lappend ends {}; continue }
            if {$lo <= 0} { set plo $G($c,y1) } else { set plo [_Y $c $lo] }
        } else {
            set plo [_Y $c $lo]
        }
        lappend ends [list $px $plo [_Y $c $hi]]
    }
    set ids {}
    if {[dict get $o -style] eq "bars"} {
        foreach p $ends {
            if {![llength $p]} continue
            lassign $p px plo phi
            lappend ids [$c create line $px $plo $px $phi -fill $col -width $w -tags $tags]
            if {$cap > 0} {
                set h [expr {$cap / 2.0}]
                foreach py [list $plo $phi] {
                    lappend ids [$c create line [expr {$px - $h}] $py [expr {$px + $h}] $py -fill $col -width $w -tags $tags]
                }
            }
        }
        return $ids
    }
    # a band: one polygon for each run of points with both ends
    set runs {}; set cur {}
    foreach p $ends {
        if {![llength $p]} { if {[llength $cur] >= 2} { lappend runs $cur }; set cur {}; continue }
        lappend cur $p
    }
    if {[llength $cur] >= 2} { lappend runs $cur }
    foreach r $runs {
        set top {}; set bottom {}
        foreach p $r {
            lassign $p px plo phi
            lappend top $px $phi
            set bottom [linsert $bottom 0 $px $plo]
        }
        lappend ids [$c create polygon {*}$top {*}$bottom -fill $fill -outline "" -tags $tags]
    }
    # (under the series, over the plot's background and grid)
    foreach id $ids {
        $c lower $id
        foreach under {grid plotbg} {
            if {[llength [$c find withtag $under]]} { $c raise $id $under; break }
        }
    }
    return $ids
}

# The first of several wordings that fits in room pixels, in the plot font
# of -role (Small, Text or Title), else in the small one; none fits: the
# last, small. Returns {font text}.
proc ::vmdkit::plot::fit_text {c room wordings args} {
    set call "vmdkit plot fit_text"
    _canvas $call $c
    set o [::vmdkit::opts PLOT $call {-role Text -fonts ""} $args]
    if {[dict get $o -role] ni {Small Text Title}} { ::vmdkit::fail {PLOT USAGE} $call "-role is Small, Text or Title, not \"[dict get $o -role]\"" }
    if {![::vmdkit::num::isnum $room]} { ::vmdkit::fail {PLOT USAGE} $call "room is a number of pixels, not \"$room\"" }
    if {![llength $wordings]} { ::vmdkit::fail {PLOT USAGE} $call "wordings is a list of one text or more" }
    set room [::vmdkit::num::dec $room]
    set fp [_canvas_fonts $call $c [dict get $o -fonts]]
    foreach f [list $fp[dict get $o -role] ${fp}Small] {
        foreach t $wordings {
            if {[font measure $f $t] <= $room} { return [list $f $t] }
        }
    }
    list ${fp}Small [lindex $wordings end]
}

# A small picture of a palette (a menu's, a legend's): a Tk image, made
# once for each palette and size.
proc ::vmdkit::plot::swatch {palette args} {
    set call "vmdkit plot swatch"
    variable swatches
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts PLOT $call {-width 64 -height 12} $args]
    foreach k {-width -height} {
        set v [dict get $o $k]
        if {![string is integer -strict $v] || $v < 4 || $v > 1024} { ::vmdkit::fail {PLOT USAGE} $call "$k is a whole number of pixels, 4 to 1024, not \"$v\"" }
    }
    set w [dict get $o -width]; set h [dict get $o -height]
    if {![::vmdkit::palettes::exists $palette]} { ::vmdkit::fail {PLOT USAGE} $call "there is no palette \"$palette\" (vmdkit palettes names)" }
    set key $palette,$w,$h
    if {[info exists swatches($key)] && $swatches($key) in [image names]} { return $swatches($key) }
    set img [image create photo -width $w -height $h]
    if {[dict get [::vmdkit::palettes::about $palette] category] eq "qualitative"} {
        set cols [::vmdkit::palettes::colors $palette]
        set row [lmap x [_count $w] { lindex $cols [expr {min([llength $cols] - 1, $x * [llength $cols] / $w)}] }]
    } else {
        set row [::vmdkit::palettes::ramp $palette $w]
    }
    $img put [lrepeat $h $row] -to 0 0
    set edge [dict get [colors light] axis]
    foreach box [list [list 0 0 $w 1] [list 0 [expr {$h - 1}] $w $h] [list 0 0 1 $h] [list [expr {$w - 1}] 0 $w $h]] {
        $img put $edge -to {*}$box
    }
    set swatches($key) $img
}
proc ::vmdkit::plot::_count {n} {
    set out {}
    for {set i 0} {$i < $n} {incr i} { lappend out $i }
    return $out
}

#---------------------------------------------------------------------------
# What overlaps (for tests: since 0.9.0; DihedralView's overlap_lib.tcl)
#---------------------------------------------------------------------------

# What collides on a canvas drawn on, in words: texts with texts or with
# the marks of a legend or a colour bar (a text as the rectangle it takes,
# turned when the text is: not its upright box), texts inside a dial (an
# oval tagged dial), dials with each other, a legend or a colour bar in the
# plot area, anything outside the canvas. Two objects may share
# -tolerance pixels (anti-aliasing, rounding). Hidden items are left out.
# Returns a list of sentences, sorted; none when nothing collides.
proc ::vmdkit::plot::overlaps {c args} {
    set call "vmdkit plot overlaps"
    variable G
    _canvas $call $c
    set o [::vmdkit::opts PLOT $call {-tolerance 1.5} $args]
    set tol [dict get $o -tolerance]
    if {![::vmdkit::num::isnum $tol] || [::vmdkit::num::dec $tol] < 0} { ::vmdkit::fail {PLOT USAGE} $call "-tolerance is a number of pixels, 0 or more, not \"$tol\"" }
    set tol [::vmdkit::num::dec $tol]
    lassign [_size $c] W H
    set objs [_objects $c]
    set out {}
    set n [llength $objs]
    for {set i 0} {$i < $n} {incr i} {
        set a [lindex $objs $i]
        lassign $a ka ga ta gta ca
        if {$ka eq "circle"} {
            lassign $ga cx cy r
            set bb [list [expr {$cx - $r}] [expr {$cy - $r}] [expr {$cx + $r}] [expr {$cy + $r}]]
        } else {
            set xs {}; set ys {}
            foreach {x y} $ga { lappend xs $x; lappend ys $y }
            set bb [list [::tcl::mathfunc::min {*}$xs] [::tcl::mathfunc::min {*}$ys] [::tcl::mathfunc::max {*}$xs] [::tcl::mathfunc::max {*}$ys]]
        }
        lassign $bb x0 y0 x1 y1
        if {$x0 < -1 || $y0 < -1 || $x1 > $W + 1 || $y1 > $H + 1} {
            lappend out "outside the ${W}×$H canvas: [_ovl_name $a] at [lmap v $bb { expr {round($v)} }]"
        }
        if {$ka ne "circle" && ("legend" in $gta || "colorbar" in $gta) && [info exists G($c,x0)]} {
            set A [list $G($c,x0) $G($c,y0) $G($c,x1) $G($c,y0) $G($c,x1) $G($c,y1) $G($c,x0) $G($c,y1)]
            if {[_polys $ga $A $tol]} { lappend out "in the plot area: [_ovl_name $a]" }
        }
        for {set j [expr {$i + 1}]} {$j < $n} {incr j} {
            set b [lindex $objs $j]
            lassign $b kb gb tb gtb cb
            if {$ka eq "swatch" && $kb eq "swatch"} continue
            if {$ka eq "circle" && $kb eq "circle"} {
                lassign $ga ax ay ar; lassign $gb bx by br
                if {hypot($ax - $bx, $ay - $by) < $ar + $br - $tol} { lappend out "dials overlap: [_ovl_name $a] × [_ovl_name $b]" }
                continue
            }
            if {$ka eq "circle" || $kb eq "circle"} {
                # (only text keeps out of a dial)
                if {$ka eq "swatch" || $kb eq "swatch"} continue
                if {$ka eq "circle"} { set circ $ga; set poly $gb; set t $b } else { set circ $gb; set poly $ga; set t $a }
                if {[_poly_circle $poly {*}$circ $tol]} { lappend out "inside a dial: [_ovl_name $t]" }
                continue
            }
            # (a halo: the same text drawn a pixel or two around itself)
            if {$ka eq "text" && $kb eq "text" && $ta eq $tb &&
                abs([lindex $ca 0] - [lindex $cb 0]) <= 2.5 && abs([lindex $ca 1] - [lindex $cb 1]) <= 2.5} continue
            if {[_polys $ga $gb $tol]} { lappend out "overlap: [_ovl_name $a] × [_ovl_name $b]" }
        }
    }
    lsort -unique $out
}
# The objects to check: {kind polygon text tags anchor} for texts and the
# marks of legends and colour bars, {circle {cx cy r} …} for dials.
proc ::vmdkit::plot::_objects {c} {
    set out {}
    foreach id [$c find all] {
        if {[$c itemcget $id -state] eq "hidden"} continue
        set type [$c type $id]
        set tags [$c gettags $id]
        if {$type eq "text"} {
            set txt [$c itemcget $id -text]
            if {[string trim $txt] eq ""} continue
            lappend out [list text [_text_poly $c $id] $txt $tags [$c coords $id]]
        } elseif {$type eq "rectangle" && ("legend" in $tags || "colorbar" in $tags)} {
            lassign [$c coords $id] x0 y0 x1 y1
            lappend out [list swatch [list $x0 $y0 $x1 $y0 $x1 $y1 $x0 $y1] "" $tags {}]
        } elseif {$type eq "oval" && "dial" in $tags && "grid" ni $tags} {
            lassign [$c coords $id] x0 y0 x1 y1
            lappend out [list circle [list [expr {($x0 + $x1) / 2.0}] [expr {($y0 + $y1) / 2.0}] [expr {($x1 - $x0) / 2.0}]] "" $tags {}]
        }
    }
    return $out
}
# The corners {x y …} of the rectangle a text item takes, turned with it.
proc ::vmdkit::plot::_text_poly {c id} {
    set ang 0.0
    catch {set ang [$c itemcget $id -angle]}
    if {abs($ang) < 0.01} {
        lassign [$c bbox $id] x0 y0 x1 y1
        return [list $x0 $y0 $x1 $y0 $x1 $y1 $x0 $y1]
    }
    # (its size upright, then the rectangle turned about its anchor)
    set t [$c create text 0 0 -anchor nw -text [$c itemcget $id -text] -font [$c itemcget $id -font] \
        -width [$c itemcget $id -width] -justify [$c itemcget $id -justify]]
    lassign [$c bbox $t] x0 y0 x1 y1
    $c delete $t
    set w [expr {$x1 - $x0}]; set h [expr {$y1 - $y0}]
    set an [$c itemcget $id -anchor]
    if {[string match *w $an]} { set lx 0.0 } elseif {[string match *e $an]} { set lx [expr {-$w}] } else { set lx [expr {-$w / 2.0}] }
    if {[string match n* $an]} { set ly 0.0 } elseif {[string match s* $an]} { set ly [expr {-$h}] } else { set ly [expr {-$h / 2.0}] }
    lassign [$c coords $id] ax ay
    set th [expr {$ang * 0.017453292519943295}]
    set cs [expr {cos($th)}]; set sn [expr {sin($th)}]
    set out {}
    foreach {px py} [list $lx $ly [expr {$lx + $w}] $ly [expr {$lx + $w}] [expr {$ly + $h}] $lx [expr {$ly + $h}]] {
        # (Tk turns text anticlockwise on the screen, y down)
        lappend out [expr {$ax + $px * $cs + $py * $sn}] [expr {$ay - $px * $sn + $py * $cs}]
    }
    return $out
}
proc ::vmdkit::plot::_proj {poly ux uy} {
    set lo Inf; set hi -Inf
    foreach {x y} $poly {
        set d [expr {$x * $ux + $y * $uy}]
        if {$d < $lo} { set lo $d }
        if {$d > $hi} { set hi $d }
    }
    list $lo $hi
}
# Two convex polygons overlap by more than tol on every separating axis.
proc ::vmdkit::plot::_polys {P Q tol} {
    foreach poly [list $P $Q] {
        set n [expr {[llength $poly] / 2}]
        for {set i 0} {$i < $n} {incr i} {
            set j [expr {($i + 1) % $n}]
            set ex [expr {[lindex $poly [expr {2 * $j}]] - [lindex $poly [expr {2 * $i}]]}]
            set ey [expr {[lindex $poly [expr {2 * $j + 1}]] - [lindex $poly [expr {2 * $i + 1}]]}]
            set l [expr {hypot($ex, $ey)}]
            if {$l < 1e-9} continue
            set ux [expr {-$ey / $l}]; set uy [expr {$ex / $l}]
            lassign [_proj $P $ux $uy] a0 a1
            lassign [_proj $Q $ux $uy] b0 b1
            if {min($a1, $b1) - max($a0, $b0) <= $tol} { return 0 }
        }
    }
    return 1
}
# A point inside a convex polygon (either winding).
proc ::vmdkit::plot::_in_poly {P x y} {
    set n [expr {[llength $P] / 2}]
    set pos 0; set neg 0
    for {set i 0} {$i < $n} {incr i} {
        set j [expr {($i + 1) % $n}]
        lassign [lrange $P [expr {2 * $i}] [expr {2 * $i + 1}]] x1 y1
        lassign [lrange $P [expr {2 * $j}] [expr {2 * $j + 1}]] x2 y2
        set cr [expr {($x2 - $x1) * ($y - $y1) - ($y2 - $y1) * ($x - $x1)}]
        if {$cr > 0} { incr pos } elseif {$cr < 0} { incr neg }
    }
    expr {!($pos && $neg)}
}
# A convex polygon reaches more than tol into a circle.
proc ::vmdkit::plot::_poly_circle {P cx cy r tol} {
    if {[_in_poly $P $cx $cy]} { return 1 }
    set n [expr {[llength $P] / 2}]
    set dmin Inf
    for {set i 0} {$i < $n} {incr i} {
        set j [expr {($i + 1) % $n}]
        lassign [lrange $P [expr {2 * $i}] [expr {2 * $i + 1}]] x1 y1
        lassign [lrange $P [expr {2 * $j}] [expr {2 * $j + 1}]] x2 y2
        set ex [expr {$x2 - $x1}]; set ey [expr {$y2 - $y1}]
        set L [expr {$ex * $ex + $ey * $ey}]
        set t 0.0
        if {$L > 0} { set t [expr {max(0.0, min(1.0, (($cx - $x1) * $ex + ($cy - $y1) * $ey) / $L))}] }
        set d [expr {hypot($x1 + $t * $ex - $cx, $y1 + $t * $ey - $cy)}]
        if {$d < $dmin} { set dmin $d }
    }
    expr {$dmin < $r - $tol}
}
proc ::vmdkit::plot::_ovl_name {o} {
    lassign $o kind geo txt tags
    if {$kind eq "text"} { set t "'[string range [string map {\n " "} $txt] 0 22]'" } else { set t $kind }
    set g [lsearch -all -inline -not -exact $tags current]
    if {[llength $g]} { return "$t ([join $g ,])" }
    return $t
}

#---------------------------------------------------------------------------
# What lies under the pointer
#---------------------------------------------------------------------------

proc ::vmdkit::plot::_nearest {list v} {
    set best ""; set bd Inf
    foreach u $list { if {abs($u - $v) < $bd} { set bd [expr {abs($u - $v)}]; set best $u } }
    return $best
}
# What the plot drawn on c shows at pixel (px, py), in words: the row's
# label, then each line's value there (a map: the cell's value; points:
# the nearest point, within 20 pixels). "" outside the plot.
proc ::vmdkit::plot::readout {c px py} {
    set call "vmdkit plot readout"
    variable info; variable G; variable sorted
    _canvas $call $c
    if {![info exists info($c)] || ![info exists G($c,x0)] || ![_inside $c $px $py]} { return "" }
    set in $info($c)
    if {[dict get $in kind] eq "own"} {
        # (a plugin's own drawing: its readout, else where the pointer is)
        lassign [to_data $c $px $py] xv yv
        if {[llength [dict get $in readout]]} { return [{*}[dict get $in readout] $xv $yv $px $py] }
        set xl [dict get $in xlabel]; if {$xl eq ""} { set xl x }
        set yl [dict get $in ylabel]; if {$yl eq ""} { set yl y }
        return "$xl [::vmdkit::num::fmt $xv]   $yl [::vmdkit::num::fmt $yv]"
    }
    set t [dict get $in t]
    lassign [to_data $c $px $py] xv yv
    if {[dict get $in kind] eq "map"} {
        set bx [_nearest [dict get $in ux] $xv]
        set byy [_nearest [dict get $in uy] $yv]
        set vn [dict get $in value]
        # (a map of one of several systems: which, first)
        set sys ""
        if {[dict exists $in shown] && [dict get $in shown] ne ""} { set sys "[join [dict get $in shown] { }]   " }
        if {[dict exists $in cells $bx,$byy]} {
            lassign [dict get $in cells $bx,$byy] v r
            return "$sys[::vmdkit::plan::row_label $t [dict get $in ax] [dict get $in x] $r]   [::vmdkit::plan::row_label $t [dict get $in ay] [dict get $in y] $r]   $vn [::vmdkit::num::fmt $v]"
        }
        return "$sys[dict get $in x] [::vmdkit::plan::label_of [dict get $in ax] $bx]   [dict get $in y] [::vmdkit::plan::label_of [dict get $in ay] $byy]   $vn —"
    }
    set xs [dict get $in xs]
    set npts 0
    foreach l [dict get $in lines] { incr npts [llength [lindex $l 3]] }
    if {[dict get $in style] eq "points" && $npts <= 20000} {
        # points: the one nearest the pointer on the screen, and its row
        # named (many points may share an x) by the table's first column
        # that names rows (an id column: pull, residue …), else its first
        # column of words, when there is one
        set best ""; set bd Inf
        foreach l [dict get $in lines] {
            lassign $l lab col y rows vals
            foreach r $rows {
                set v [lindex $vals $r]
                if {![::vmdkit::num::isnum $v]} continue
                set v [::vmdkit::num::dec $v]
                set d [expr {([_X $c [lindex $xs $r]] - $px) ** 2 + ([_Y $c $v] - $py) ** 2}]
                if {$d < $bd} { set bd $d; set best [list $lab $r $v] }
            }
        }
        if {$best eq "" || $bd > 400} { return "" }
        lassign $best lab r v
        set head [::vmdkit::plan::row_label $t [dict get $in ax] [dict get $in x] $r]
        set namer [_row_namer $t [concat [list [dict get $in x]] [lmap l [dict get $in lines] { lindex $l 2 }]]]
        if {$namer ne ""} { set head "$namer [lindex [::vmdkit::table::column $t $namer] $r]   $head" }
        return "$head   $lab [::vmdkit::num::fmt $v]"
    }
    set parts {}
    set head ""
    foreach l [lrange [dict get $in lines] 0 7] {
        lassign $l lab col y rows vals
        if {![llength $rows]} continue
        # the line's rows by position, once per plot: then a binary search
        set key [list $c $lab [llength $rows]]
        if {![info exists sorted($key)]} {
            set sorted($key) [lsort -real -index 0 [lmap r $rows { list [lindex $xs $r] $r }]]
        }
        set srt $sorted($key)
        set a 0; set b [expr {[llength $srt] - 1}]
        while {$b - $a > 1} {
            set mid [expr {($a + $b) / 2}]
            if {[lindex $srt $mid 0] < $xv} { set a $mid } else { set b $mid }
        }
        if {abs([lindex $srt $a 0] - $xv) <= abs([lindex $srt $b 0] - $xv)} { set best [lindex $srt $a 1] } else { set best [lindex $srt $b 1] }
        if {$head eq ""} { set head [::vmdkit::plan::row_label $t [dict get $in ax] [dict get $in x] $best] }
        lappend parts "$lab [::vmdkit::num::fmt [lindex $vals $best]]"
    }
    join [concat [list $head] $parts] "   "
}

# The column that names a table's rows for the readout of points: its first
# id column (pull, residue, frame …), else its first column of words (one
# with a cell that is not a number), not system and none of those plotted;
# "" when there is none.
proc ::vmdkit::plot::_row_namer {t plotted} {
    set cols [lmap cc [::vmdkit::table::columns $t] { if {$cc eq "system" || $cc in $plotted} continue; set cc }]
    foreach cc $cols { if {[::vmdkit::table::is_id $cc]} { return $cc } }
    foreach cc $cols {
        foreach v [::vmdkit::table::column $t $cc] {
            if {![::vmdkit::num::blank $v] && ![::vmdkit::num::isnum $v]} { return $cc }
        }
    }
    return ""
}

package provide vmdkit::plot 1.9.0
