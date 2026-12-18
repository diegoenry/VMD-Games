# vmdkit::figure — figures from canvases: a canvas a plugin drew (a plot,
# a diagram) written as EPS at a size in points, its background painted
# (Tk's canvas postscript does not paint it), a panel letter in a band of
# its own above it (so that it never covers a legend), its texts drawn with
# PostScript fonts made as wide as the screen's (Ghostscript has not the
# screen's fonts: vmdkit snapshot's way); then PDF, PNG or TIFF made from
# it by Ghostscript at a dpi. And for pictures that are pixels already (a
# VMD picture, figures made PNG): a letter drawn on one, several put on a
# sheet, a picture made PNG. Every file is written through vmdkit files
# (whole or not at all; never over a file the kit did not write, unless
# -replace 1). From DihedralView's figures.tcl. docs/modules/figure.md
# describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::files 1.9
package require vmdkit::ui 1.9
package require vmdkit::snapshot 1.9

namespace eval ::vmdkit::figure {
    variable formats {eps pdf png tiff}
    # the largest picture made, a side in pixels (a figure at 2400 dpi is
    # a big file; past this Ghostscript and Tk grow slow and large)
    variable most_pixels 20000
    variable tmpn 0
    namespace export {[a-z]*}
    namespace ensemble create
}

# The formats a figure is written in.
proc ::vmdkit::figure::formats {} {
    variable formats
    return $formats
}

# Write canvas c as a figure: -format eps, pdf, png or tiff (by default
# the file's extension: .eps .pdf .png .tif .tiff); -size {w h}: whole
# points (by default the canvas's size, a pixel a point), the drawing
# scaled to fit and centred, the rest painted; -dpi for PNG and TIFF;
# -letter: a panel letter (one to three characters) in a band above the
# drawing, -lettersize its height in the canvas's pixels; -background:
# the colour painted under it (by default the canvas's own; none: nothing,
# a PNG with transparency, since 0.9.2). PDF, PNG and
# TIFF need Ghostscript. Returns the file.
proc ::vmdkit::figure::write {c file args} {
    set call "vmdkit figure write"
    variable most_pixels
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts FIGURE $call {-format "" -size {} -dpi 300 -letter "" -lettersize 16 -background "" -replace 0 -by ""} $args]
    if {![winfo exists $c] || [winfo class $c] ne "Canvas"} { ::vmdkit::fail {FIGURE USAGE} $call "$c is not a canvas" }
    set file [::vmdkit::files::path $file]
    set format [_format $call $file [dict get $o -format]]
    set dpi [_dpi $call [dict get $o -dpi]]
    set letter [dict get $o -letter]
    if {[string length $letter] > 3 || [regexp {[\n\r\t]} $letter]} { ::vmdkit::fail {FIGURE USAGE} $call "-letter is a panel's letter, one to three characters (A, B, iv), not \"$letter\"" }
    if {[catch {::vmdkit::num::whole [dict get $o -lettersize] -min 4 -max 400} lsize]} {
        ::vmdkit::fail {FIGURE USAGE} $call "-lettersize is a whole number of pixels, 4 to 400, not \"[dict get $o -lettersize]\""
    }
    if {![string is boolean -strict [dict get $o -replace]]} { ::vmdkit::fail {FIGURE USAGE} $call "-replace is 1 or 0" }
    set bg [dict get $o -background]
    if {$bg eq ""} { set bg [$c cget -background] }
    # (none: nothing painted under the drawing, a PNG with transparency, for
    # a layer over another picture; since 0.9.2)
    if {$bg eq "none"} {
        if {$format ne "png"} { ::vmdkit::fail {FIGURE USAGE} $call "-background none is for PNG (a transparent page), not [string toupper $format]" }
        set rgb ""
    } elseif {[catch {winfo rgb $c $bg} rgb]} { ::vmdkit::fail {FIGURE USAGE} $call "-background is a colour, or none (PNG), not \"$bg\"" }
    set why [::vmdkit::files::may_replace $file]
    if {$why ne "" && ![dict get $o -replace]} { ::vmdkit::fail [list FIGURE EXISTS $file] $call $why }
    if {![file isdirectory [file dirname $file]]} { ::vmdkit::fail {FIGURE IO} $call "there is no folder [file dirname $file]" }
    set gs [::vmdkit::snapshot::ghostscript]
    if {$format ne "eps" && $gs eq ""} {
        ::vmdkit::fail {FIGURE STATE} $call "a figure as [string toupper $format] needs Ghostscript (gs), which is not here: install it, or write EPS"
    }
    # the canvas's own size: its window's when it is on the screen, else
    # what it asks for (a canvas drawn only to be written is never mapped)
    update idletasks
    if {[winfo ismapped $c] && [winfo width $c] > 1} {
        set cw [winfo width $c]; set ch [winfo height $c]
    } else {
        set cw [::vmdkit::num::whole [$c cget -width]]; set ch [::vmdkit::num::whole [$c cget -height]]
    }
    if {$cw < 2 || $ch < 2} { ::vmdkit::fail {FIGURE USAGE} $call "$c has no size to write ($cw × $ch pixels)" }
    set band 0
    if {$letter ne ""} { set band [expr {int(round($lsize * 1.5))}] }
    set size [dict get $o -size]
    if {$size eq ""} {
        set W $cw; set H [expr {$ch + $band}]
    } else {
        if {[llength $size] != 2} { ::vmdkit::fail {FIGURE USAGE} $call "-size is {width height} in points" }
        set wh {}
        foreach v $size {
            if {[catch {::vmdkit::num::whole $v -min 1 -max 100000} n]} { ::vmdkit::fail {FIGURE USAGE} $call "a size is a whole number of points, 1 or more, not \"$v\"" }
            lappend wh $n
        }
        lassign $wh W H
    }
    if {$format in {png tiff}} {
        set pw [expr {int(ceil($W * $dpi / 72.0))}]; set ph [expr {int(ceil($H * $dpi / 72.0))}]
        if {max($pw, $ph) > $most_pixels} {
            ::vmdkit::fail {FIGURE VALUE} $call "a $W × $H pt figure at $dpi dpi is $pw × $ph pixels, more than $most_pixels a side: make it smaller, or the dpi lower"
        }
    }
    # (the drawing, the band above it, scaled to fit the page and centred)
    set s [expr {min(double($W) / $cw, double($H) / ($ch + $band))}]
    set ox [expr {($W - $cw * $s) / 2.0}]
    set oy [expr {($H - ($ch + $band) * $s) / 2.0}]
    set made {}
    try {
        set inner [_tmp .eps]
        lappend made $inner
        set x0 [$c canvasx 0]; set y0 [$c canvasy 0]
        ::vmdkit::snapshot::_print $c $gs $inner [list -x $x0 -y $y0 -width $cw -height $ch -pagewidth ${cw}p \
            -pageanchor sw -pagex 0 -pagey 0 -colormode color]
        set eps [_wrap $inner $W $H $rgb $ox $oy $s $cw $ch $band $letter $lsize [file tail $file]]
        if {$format eq "eps"} {
            return [::vmdkit::files::write_bytes $file $eps -replace 1 -by [dict get $o -by]]
        }
        set epsf [_tmp .eps]
        lappend made $epsf
        set fh [open $epsf wb]
        try { puts -nonewline $fh $eps } finally { close $fh }
        set out [_tmp .$format]
        lappend made $out
        switch -- $format {
            pdf { set dev [list -sDEVICE=pdfwrite] }
            png {
                if {$rgb eq ""} { set d pngalpha } else { set d png16m }
                set dev [list -sDEVICE=$d -r$dpi -dTextAlphaBits=4 -dGraphicsAlphaBits=4]
            }
            tiff { set dev [list -sDEVICE=tiff24nc -sCompression=lzw -r$dpi] }
        }
        _gs $call $gs $dev $out $epsf
        return [::vmdkit::files::write_bytes $file [::vmdkit::files::read_bytes $out] -replace 1 -by [dict get $o -by]]
    } finally {
        foreach f $made { catch {file delete -- $f} }
    }
}

# The figure's EPS: a page of exactly W × H points, painted, with the
# canvas's PostScript (inner) placed in it at (ox, oy), scaled by s,
# clipped to its box; the panel letter in the band above.
proc ::vmdkit::figure::_wrap {inner W H rgb ox oy s cw ch band letter lsize title} {
    set fh [open $inner rb]
    try { set body [read $fh] } finally { close $fh }
    set colour ""
    if {[llength $rgb]} {
        lassign $rgb r g b
        set colour [format "%.4f %.4f %.4f" [expr {$r / 65535.0}] [expr {$g / 65535.0}] [expr {$b / 65535.0}]]
    }
    set t "%!PS-Adobe-3.0 EPSF-3.0\n"
    append t "%%Creator: VMDKit [::vmdkit::version] (vmdkit figure)\n"
    append t "%%Title: [string map {\n { } \r { }} $title]\n"
    append t "%%BoundingBox: 0 0 $W $H\n"
    append t "%%HiResBoundingBox: 0 0 $W $H\n"
    append t "%%LanguageLevel: 2\n%%EndComments\n"
    append t "save\n"
    if {[llength $rgb]} { append t "$colour setrgbcolor 0 0 $W $H rectfill\n" }
    append t "gsave [format %.4f $ox] [format %.4f $oy] translate [format %.6f $s] dup scale 0 0 $cw $ch rectclip\n"
    # (the canvas's own EPS, included as EPS is: its showpage a no-op, the
    # stack and dictionaries left as they were)
    append t "/VkFigState save def /VkDicts countdictstack def /VkOps count 1 sub def\n"
    append t "userdict begin /showpage {} def 0 setgray 0 setlinecap 1 setlinewidth 0 setlinejoin 10 setmiterlimit \[\] 0 setdash newpath\n"
    append t "%%BeginDocument: canvas.eps\n"
    set t [encoding convertto ascii $t]
    append t $body
    set tail "\n%%EndDocument\n"
    append tail "count VkOps sub {pop} repeat countdictstack VkDicts sub {end} repeat VkFigState restore\n"
    append tail "grestore\n"
    if {$letter ne ""} {
        # (the letter's cap height about its size, in the canvas's pixels
        # scaled as the drawing is; at its left, in the band)
        set fs [expr {$lsize * $s / 0.72}]
        set lx [expr {$ox + 6 * $s}]
        set ly [expr {$oy + $ch * $s + ($band - $lsize) / 2.0 * $s}]
        append tail "0 0 0 setrgbcolor /Helvetica-Bold findfont [format %.3f $fs] scalefont setfont "
        append tail "[format %.3f $lx] [format %.3f $ly] moveto [::vmdkit::snapshot::_ps_string $letter] show\n"
    }
    append tail "restore\nshowpage\n%%EOF\n"
    append t [encoding convertto ascii $tail]
    return $t
}

# A file's format: the one given, else its extension's.
proc ::vmdkit::figure::_format {call file given} {
    variable formats
    if {$given ne ""} {
        if {$given ni $formats} { ::vmdkit::fail {FIGURE USAGE} $call "-format is [join [lrange $formats 0 end-1] {, }] or [lindex $formats end], not \"$given\"" }
        return $given
    }
    set ext [string tolower [file extension $file]]
    switch -- $ext {
        .eps { return eps }
        .pdf { return pdf }
        .png { return png }
        .tif - .tiff { return tiff }
    }
    ::vmdkit::fail {FIGURE USAGE} $call "a figure is .eps, .pdf, .png, .tif or .tiff (or give -format), not \"[file tail $file]\""
}
proc ::vmdkit::figure::_dpi {call v} {
    if {[catch {::vmdkit::num::whole $v -min 30 -max 2400} d]} { ::vmdkit::fail {FIGURE USAGE} $call "-dpi is a whole number from 30 to 2400, not \"$v\"" }
    return $d
}

# Ghostscript run on an EPS (its box the page), into out.
proc ::vmdkit::figure::_gs {call gs dev out in} {
    if {[catch {exec $gs -q -dSAFER -dBATCH -dNOPAUSE -dEPSCrop {*}$dev -sOutputFile=$out $in << "" 2>@1} msg]} {
        ::vmdkit::fail {FIGURE IO} $call "Ghostscript did not make the figure: [string range [string trim $msg] 0 300]"
    }
    if {![file isfile $out] || [file size $out] == 0} { ::vmdkit::fail {FIGURE IO} $call "Ghostscript did not make the figure (no file)" }
}

# A temporary file of the kit's own (VMDKIT_HOME/tmp), removed after use.
proc ::vmdkit::figure::_tmp {ext} {
    variable tmpn
    set d [file join [::vmdkit::files::home] tmp]
    file mkdir $d
    file join $d "figure-[pid]-[clock clicks]-[incr tmpn]$ext"
}

# A picture read by Tk (PNG, GIF, PPM: a VMD picture of .ppm) as a photo
# image; the caller deletes it.
proc ::vmdkit::figure::_photo {call f} {
    if {![file isfile $f]} { ::vmdkit::fail {FIGURE IO} $call "there is no file $f" }
    if {[catch {image create photo -file $f} img]} {
        ::vmdkit::fail {FIGURE VALUE} $call "[file tail $f] is not a picture Tk reads (PNG, GIF or PPM): [string trim $img]"
    }
    return $img
}
# A photo written as PNG to file, through vmdkit files.
proc ::vmdkit::figure::_put_png {img file replace by} {
    set t [_tmp .png]
    try {
        $img write $t -format png
        return [::vmdkit::files::write_bytes $file [::vmdkit::files::read_bytes $t] -replace $replace -by $by]
    } finally {
        catch {file delete -- $t}
    }
}
proc ::vmdkit::figure::_target {call file replace} {
    set file [::vmdkit::files::path $file]
    if {![string is boolean -strict $replace]} { ::vmdkit::fail {FIGURE USAGE} $call "-replace is 1 or 0" }
    set why [::vmdkit::files::may_replace $file]
    if {$why ne "" && !$replace} { ::vmdkit::fail [list FIGURE EXISTS $file] $call $why }
    if {![file isdirectory [file dirname $file]]} { ::vmdkit::fail {FIGURE IO} $call "there is no folder [file dirname $file]" }
    return $file
}

# A picture made PNG (a VMD picture of .ppm, a GIF): its pixels as they
# are. Returns the file.
proc ::vmdkit::figure::png {in out args} {
    set call "vmdkit figure png"
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts FIGURE $call {-replace 0 -by ""} $args]
    set out [_target $call $out [dict get $o -replace]]
    set img [_photo $call [::vmdkit::files::path $in]]
    try {
        return [_put_png $img $out 1 [dict get $o -by]]
    } finally {
        image delete $img
    }
}

# A panel letter drawn on a PNG (a VMD picture, made PNG), at its top left:
# -size its height in the picture's pixels (by default a thirtieth of the
# picture's height, at least 16). Needs Ghostscript (the letter is drawn as
# a figure's is). The PNG is written again (the kit's, or -replace 1).
# Returns the file.
proc ::vmdkit::figure::letter {file letter args} {
    set call "vmdkit figure letter"
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts FIGURE $call {-size "" -replace 0 -by ""} $args]
    if {$letter eq "" || [string length $letter] > 3 || [regexp {[\n\r\t]} $letter]} {
        ::vmdkit::fail {FIGURE USAGE} $call "a panel's letter is one to three characters (A, B, iv), not \"$letter\""
    }
    set file [_target $call $file [dict get $o -replace]]
    set gs [::vmdkit::snapshot::ghostscript]
    if {$gs eq ""} { ::vmdkit::fail {FIGURE STATE} $call "a letter on a picture needs Ghostscript (gs), which is not here" }
    set img [_photo $call $file]
    set made {}
    try {
        set px [dict get $o -size]
        if {$px eq ""} {
            set px [expr {max(16, [image height $img] / 30)}]
        } elseif {[catch {::vmdkit::num::whole $px -min 4 -max 2000} px]} {
            ::vmdkit::fail {FIGURE USAGE} $call "-size is a whole number of pixels, 4 to 2000, not \"[dict get $o -size]\""
        }
        # (the letter as a figure's: Helvetica Bold, on a transparent page
        # of its size, then laid over the picture)
        set fs [expr {$px / 0.72}]
        set Wl [expr {int(ceil($px * (0.9 * [string length $letter] + 0.8)))}]
        set Hl [expr {int(ceil($px * 1.6))}]
        set eps [_tmp .eps]; set lp [_tmp .png]
        lappend made $eps $lp
        set t "%!PS-Adobe-3.0 EPSF-3.0\n%%BoundingBox: 0 0 $Wl $Hl\n%%EndComments\n"
        append t "0 0 0 setrgbcolor /Helvetica-Bold findfont [format %.3f $fs] scalefont setfont "
        append t "[format %.3f [expr {0.35 * $px}]] [format %.3f [expr {0.3 * $px}]] moveto [::vmdkit::snapshot::_ps_string $letter] show\nshowpage\n%%EOF\n"
        set fh [open $eps wb]
        try { puts -nonewline $fh $t } finally { close $fh }
        _gs $call $gs [list -sDEVICE=pngalpha -r72 -dTextAlphaBits=4 -dGraphicsAlphaBits=4] $lp $eps
        set L [image create photo -file $lp]
        try {
            $img copy $L -to 0 0 -compositingrule overlay
        } finally {
            image delete $L
        }
        return [_put_png $img $file 1 [dict get $o -by]]
    } finally {
        image delete $img
        foreach f $made { catch {file delete -- $f} }
    }
}

# Pictures (PNG, GIF, PPM) put on one sheet, row by row: -columns; -pad
# pixels between and around them; -cell {w h}: each picture's room (by
# default the largest picture's), a larger one made smaller and a much
# smaller one larger by whole factors (Tk's photos), centred in it;
# -background. The sheet is kept within the largest picture's limit (a
# sheet wider is made smaller). Returns the PNG written.
proc ::vmdkit::figure::sheet {files out args} {
    set call "vmdkit figure sheet"
    variable most_pixels
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts FIGURE $call {-columns 2 -pad 24 -cell {} -background white -replace 0 -by ""} $args]
    if {![llength $files]} { ::vmdkit::fail {FIGURE USAGE} $call "a sheet needs one picture or more" }
    if {[catch {::vmdkit::num::whole [dict get $o -columns] -min 1 -max 100} cols]} { ::vmdkit::fail {FIGURE USAGE} $call "-columns is a whole number from 1 to 100, not \"[dict get $o -columns]\"" }
    if {[catch {::vmdkit::num::whole [dict get $o -pad] -min 0 -max 1000} pad]} { ::vmdkit::fail {FIGURE USAGE} $call "-pad is a whole number of pixels, 0 to 1000, not \"[dict get $o -pad]\"" }
    set cell [dict get $o -cell]
    if {$cell ne ""} {
        if {[llength $cell] != 2} { ::vmdkit::fail {FIGURE USAGE} $call "-cell is {width height} in pixels" }
        set cc {}
        foreach v $cell {
            if {[catch {::vmdkit::num::whole $v -min 1 -max $most_pixels} n]} { ::vmdkit::fail {FIGURE USAGE} $call "a cell's size is a whole number of pixels, 1 or more, not \"$v\"" }
            lappend cc $n
        }
        set cell $cc
    }
    set out [_target $call $out [dict get $o -replace]]
    set imgs {}
    try {
        if {[catch {image create photo -width 1 -height 1} probe]} { ::vmdkit::fail {FIGURE STATE} $call $probe }
        lappend imgs $probe
        if {[catch {$probe put [dict get $o -background] -to 0 0 1 1}]} { ::vmdkit::fail {FIGURE USAGE} $call "-background is a colour, not \"[dict get $o -background]\"" }
        set pics {}
        set cw 0; set ch 0
        foreach f $files {
            set im [_photo $call [::vmdkit::files::path $f]]
            lappend imgs $im; lappend pics $im
            set cw [expr {max($cw, [image width $im])}]
            set ch [expr {max($ch, [image height $im])}]
        }
        if {[llength $cell] == 2} { lassign $cell cw ch }
        set cols [expr {min($cols, [llength $pics])}]
        # (a sheet wider than the limit: its cells made smaller, by a whole factor)
        set sub [expr {max(1, int(ceil(double($cols * $cw + ($cols + 1) * $pad) / $most_pixels)))}]
        set cw [expr {max(1, $cw / $sub)}]; set ch [expr {max(1, $ch / $sub)}]
        set rows [expr {int(ceil(double([llength $pics]) / $cols))}]
        set W [expr {$cols * $cw + ($cols + 1) * $pad}]
        set H [expr {$rows * $ch + ($rows + 1) * $pad}]
        if {$H > $most_pixels} { ::vmdkit::fail {FIGURE VALUE} $call "the sheet would be $H pixels high, more than $most_pixels: put the pictures on more columns, or on several sheets" }
        set big [image create photo -width $W -height $H]
        lappend imgs $big
        $big put [dict get $o -background] -to 0 0 $W $H
        set k 0
        foreach im $pics {
            set r [expr {$k / $cols}]; set q [expr {$k % $cols}]
            set iw [image width $im]; set ih [image height $im]
            # (whole factors only: a picture larger than its cell is made
            # smaller to fit, one much smaller made larger)
            set sdown [expr {max(1, int(ceil(max(double($iw) / $cw, double($ih) / $ch))))}]
            set zoom 1
            if {$sdown == 1} { set zoom [expr {max(1, min($cw / $iw, $ch / $ih))}] }
            if {$zoom > 1} {
                set w [expr {$iw * $zoom}]; set h [expr {$ih * $zoom}]; set how [list -zoom $zoom $zoom]
            } else {
                set w [expr {$iw / $sdown}]; set h [expr {$ih / $sdown}]; set how [list -subsample $sdown $sdown]
            }
            set x [expr {$pad + $q * ($cw + $pad) + ($cw - $w) / 2}]
            set y [expr {$pad + $r * ($ch + $pad) + ($ch - $h) / 2}]
            $big copy $im -to $x $y {*}$how
            incr k
        }
        return [_put_png $big $out 1 [dict get $o -by]]
    } finally {
        foreach im $imgs { catch {image delete $im} }
    }
}

package provide vmdkit::figure 1.9.0
