# vmdkit::snapshot — a picture of a Tk window without screen capture (for
# tests and docs, where screen recording is not allowed): the window's
# widgets are drawn again on a canvas from their geometry and contents
# (frames, labels, buttons and their icons, entries, tree rows, texts,
# lists), written as PostScript and made a PNG by Ghostscript; each canvas
# of the window is drawn by itself (its own PostScript) and pasted at its
# place, and widgets placed over others last. It is a close sketch, not a
# screenshot: native borders are simplified. Ghostscript's fonts are not
# the screen's: each font of the picture is drawn with a PostScript font
# (Helvetica, Times, Courier) made as wide as the screen's for its texts,
# measured by Ghostscript, so that a text takes the room it has on the
# screen (Tk itself would guess a font, and round its size to whole
# points). Colours are the widgets' own, from their styles (a dark look's
# too, since 0.8.0), the kit's light ones where a style names none. The PNG
# is written through
# vmdkit files (never over a file the kit did not write, unless -replace
# 1). From the first VMDFlow's tests/tools/snapshot.tcl (itself Molywood
# Studio's). docs/modules/snapshot.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::files 1.9
package require vmdkit::ui 1.9

namespace eval ::vmdkit::snapshot {
    variable canvases {}
    variable placed {}
    variable tmpn 0
    # the font map of the PostScript being written (canvas postscript
    # -fontmap): font -> {PostScript font, size}
    variable FM
    array set FM {}
    namespace export {[a-z]*}
    namespace ensemble create
}

# Ghostscript, found on the PATH or where it is usually installed ("" when
# it is not there).
proc ::vmdkit::snapshot::ghostscript {} {
    set gs [lindex [auto_execok gs] 0]
    if {$gs ne ""} { return $gs }
    foreach g {/opt/homebrew/bin/gs /usr/local/bin/gs /usr/bin/gs} { if {[file executable $g]} { return $g } }
    return ""
}

proc ::vmdkit::snapshot::_col {w opt def} {
    if {[catch {$w cget $opt} c] || $c eq "" || [catch {winfo rgb $w $c}]} { return $def }
    return $c
}
# A colour of a widget's style (in a state, its map's; by default its
# normal one); def when the style names none. suffix: a part's style
# (.Tab, .Heading).
proc ::vmdkit::snapshot::_style {w opt def {state ""} {suffix ""}} {
    set st ""
    catch {set st [$w cget -style]}
    if {$st eq ""} { set st [winfo class $w] }
    set v ""
    if {$state ne ""} { set v [ttk::style lookup $st$suffix $opt $state] }
    if {$v eq ""} { set v [ttk::style lookup $st$suffix $opt] }
    if {$v eq "" && $state ne ""} { set v [ttk::style lookup [winfo class $w]$suffix $opt $state] }
    if {$v eq ""} { set v [ttk::style lookup [winfo class $w]$suffix $opt] }
    if {$v eq "" || [catch {winfo rgb $w $v}]} { return $def }
    return $v
}
# Is a colour dark (its relative luminance below 0.35)? The sketch of a
# check box takes the dark look's colours on a dark window.
proc ::vmdkit::snapshot::_is_dark {w colour} {
    if {$colour eq "" || [catch {winfo rgb $w $colour} rgb]} { return 0 }
    set l 0.0
    foreach v $rgb k {0.2126 0.7152 0.0722} {
        set x [expr {$v / 65535.0}]
        if {$x <= 0.03928} { set x [expr {$x / 12.92}] } else { set x [expr {pow(($x + 0.055) / 1.055, 2.4)}] }
        set l [expr {$l + $k * $x}]
    }
    expr {$l < 0.35}
}
proc ::vmdkit::snapshot::_font {w} {
    set f ""
    catch {set f [$w cget -font]}
    if {$f eq ""} {
        set st ""
        catch {set st [$w cget -style]}
        if {$st ne ""} { set f [ttk::style lookup $st -font] }
        if {$f eq ""} { set f [ttk::style lookup [winfo class $w] -font] }
    }
    if {$f eq ""} { set f TkDefaultFont }
    return $f
}

# Draw widget w (and what it holds) on canvas c, at its place relative to
# (x0, y0) on the screen.
proc ::vmdkit::snapshot::_draw {c w x0 y0 {over 0}} {
    variable canvases; variable placed
    if {![_shown $w]} return
    # widgets placed over others (over a canvas) are drawn last, on top
    if {!$over && [winfo manager $w] eq "place"} { lappend placed $w; return }
    set x [expr {[winfo rootx $w] - $x0}]
    set y [expr {[winfo rooty $w] - $y0}]
    set W [winfo width $w]; set H [winfo height $w]
    set cls [winfo class $w]
    # (a classic widget, a toplevel, has its own background, and no style:
    # ttk would answer with its theme's)
    if {[catch {$w cget -style}]} { set bg [_col $w -background ""] } else { set bg [_style $w -background [_col $w -background ""]] }
    switch -- $cls {
        Toplevel - TFrame - Frame - TLabelframe - TPanedwindow - TNotebook {
            if {$bg ne ""} { $c create rectangle $x $y [expr {$x + $W}] [expr {$y + $H}] -fill $bg -outline "" }
            if {$cls eq "TLabelframe"} { $c create rectangle $x $y [expr {$x + $W - 1}] [expr {$y + $H - 1}] -outline [_style $w -bordercolor #d3d8df] }
            if {$cls eq "TNotebook"} { _tabs $c $w $x $y $W $H }
        }
        TLabel - Label - TButton - Button - TCheckbutton - TRadiobutton - TMenubutton - Menubutton {
            set st ""
            catch {set st [$w cget -style]}
            if {$cls in {TButton Button TMenubutton Menubutton} && ![string match *Toolbutton* $st]} {
                if {$cls in {Button Menubutton}} { set face [_col $w -background white] } else { set face [_style $w -background white] }
                $c create rectangle $x $y [expr {$x + $W - 1}] [expr {$y + $H - 1}] -fill $face -outline [_style $w -bordercolor #bcc3cd]
            } elseif {$bg ne "" && $cls in {TLabel Label}} {
                $c create rectangle $x $y [expr {$x + $W}] [expr {$y + $H}] -fill $bg -outline ""
            }
            set tx [expr {$x + 3}]
            if {$cls in {TCheckbutton TRadiobutton} && [catch {$w cget -image} im] == 0 && $im eq ""} {
                set on 0
                catch {
                    set var [$w cget -variable]
                    if {$cls eq "TRadiobutton"} { set on [expr {[set $var] eq [$w cget -value]}] } else { set on [expr {[set $var] eq [$w cget -onvalue]}] }
                }
                # (the kit's light check box, or its dark look's on a dark window)
                lassign {white #2f6fdb #7f8a99} face accent edge
                if {[_is_dark $w $bg]} { lassign {#2a2f37 #5b9bff #6b7380} face accent edge }
                set fill $face
                if {$on} { set fill $accent }
                # (a radio button's indicator is round, a check button's square)
                set box [list [expr {$x + 2}] [expr {$y + $H / 2 - 6}] [expr {$x + 14}] [expr {$y + $H / 2 + 6}]]
                if {$cls eq "TRadiobutton"} {
                    $c create oval {*}$box -outline $edge -fill $face
                    if {$on} { $c create oval [expr {$x + 5}] [expr {$y + $H / 2 - 3}] [expr {$x + 11}] [expr {$y + $H / 2 + 3}] -outline "" -fill $accent }
                } else {
                    $c create rectangle {*}$box -outline $edge -fill $fill
                }
                set tx [expr {$x + 19}]
            }
            set img ""
            catch {set img [lindex [$w cget -image] 0]}
            set text ""
            catch {set text [$w cget -text]}
            catch { set tv [$w cget -textvariable]; if {$tv ne ""} { set text [set $tv] } }
            set comp none
            catch {set comp [$w cget -compound]}
            if {$img ne ""} {
                if {$text eq "" || $comp eq "none"} { set ix [expr {$x + $W / 2}] } else { set ix [expr {$tx + [image width $img] / 2}] }
                $c create image $ix [expr {$y + $H / 2}] -image $img
                if {$text ne "" && $comp ne "none"} { set tx [expr {$tx + [image width $img] + 4}] } else { set text "" }
            }
            if {$text ne ""} {
                set fg [_style $w -foreground [_col $w -foreground #262b33]]
                set anchor w
                set tx2 $tx
                if {$cls in {TButton Button}} { set anchor center; set tx2 [expr {$x + $W / 2}] }
                set wl 0
                catch {set wl [$w cget -wraplength]}
                set wopt {}
                if {$wl ne "" && [string is double -strict $wl] && $wl > 0} { set wopt [list -width $wl] }
                $c create text $tx2 [expr {$y + $H / 2}] -text $text -anchor $anchor -font [_font $w] -fill $fg {*}$wopt
            }
        }
        TEntry - Entry - TCombobox - TSpinbox - Spinbox {
            if {$cls in {Entry Spinbox}} {
                set field [_col $w -background white]; set ink [_col $w -foreground #262b33]; set edge #bcc3cd; set arrow #5b6472
            } else {
                set field [_style $w -fieldbackground white]; set ink [_style $w -foreground #262b33]
                set edge [_style $w -bordercolor #bcc3cd]; set arrow [_style $w -arrowcolor #5b6472]
            }
            $c create rectangle $x $y [expr {$x + $W - 1}] [expr {$y + $H - 1}] -fill $field -outline $edge
            set v ""
            catch {set v [$w get]}
            $c create text [expr {$x + 4}] [expr {$y + $H / 2}] -text $v -anchor w -font [_font $w] -fill $ink
            if {$cls in {TCombobox TSpinbox}} {
                $c create text [expr {$x + $W - 8}] [expr {$y + $H / 2}] -text "▾" -font [_font $w] -fill $arrow
            }
        }
        Treeview { _tree $c $w $x $y $W $H }
        Text {
            $c create rectangle $x $y [expr {$x + $W - 1}] [expr {$y + $H - 1}] -fill [_col $w -background white] -outline #d3d8df
            set first [$w index @0,0]
            set lh [font metrics [$w cget -font] -linespace]
            set n [expr {$H / $lh}]
            set l [lindex [split $first .] 0]
            for {set i 0} {$i < $n} {incr i} {
                set line [$w get $l.0 "$l.0 lineend"]
                set fg [_col $w -foreground #262b33]
                foreach tg [$w tag names $l.0] { set tf [$w tag cget $tg -foreground]; if {$tf ne ""} { set fg $tf } }
                $c create text [expr {$x + 6}] [expr {$y + 4 + $i * $lh + $lh / 2}] -text $line -anchor w -font [$w cget -font] -fill $fg
                incr l
            }
        }
        Canvas {
            # drawn by the canvas itself afterwards (its own PostScript,
            # cropped to what it shows), pasted over this place
            $c create rectangle $x $y [expr {$x + $W}] [expr {$y + $H}] -fill [_col $w -background white] -outline ""
            # a canvas holding windows (a scrolled frame) is drawn through them
            set wins 0
            foreach it [$w find all] { if {[$w type $it] eq "window"} { set wins 1 } }
            if {!$wins} { lappend canvases [list $w $x $y $W $H] }
        }
        Listbox {
            $c create rectangle $x $y [expr {$x + $W - 1}] [expr {$y + $H - 1}] -fill [_col $w -background white] -outline #bcc3cd
            set lh [font metrics [$w cget -font] -linespace]
            for {set i 0} {$i < [$w size] && $i * $lh < $H} {incr i} {
                $c create text [expr {$x + 4}] [expr {$y + 2 + $i * $lh + $lh / 2}] -text [$w get $i] -anchor w -font [$w cget -font] \
                    -fill [_col $w -foreground black]
            }
        }
        TSeparator { $c create rectangle $x $y [expr {$x + $W}] [expr {$y + $H}] -fill [_style $w -background #d3d8df] -outline "" }
        TScrollbar { $c create rectangle $x $y [expr {$x + $W}] [expr {$y + $H}] -fill [_style $w -troughcolor #f3f4f6] -outline "" }
    }
    foreach ch [winfo children $w] {
        if {[winfo class $ch] in {Toplevel Menu}} continue
        _draw $c $ch $x0 $y0 $over
    }
}
# Is a widget shown? Mapped; or, in a window not mapped yet (a script in
# VMD 2.1a1 runs before its windows are mapped, T-TK4, though their
# geometry is known), managed and not a notebook's hidden page.
proc ::vmdkit::snapshot::_shown {w} {
    if {[winfo ismapped $w]} { return 1 }
    if {[winfo ismapped [winfo toplevel $w]]} { return 0 }
    if {[winfo class $w] eq "Toplevel"} { return 1 }
    set m [winfo manager $w]
    if {$m eq ""} { return 0 }
    if {$m eq "notebook" && [[winfo parent $w] select] ne $w} { return 0 }
    return 1
}
# A notebook's tabs: their extents found with identify (a notebook has no bbox).
proc ::vmdkit::snapshot::_tabs {c w x y W H} {
    array set ext {}
    for {set yy 0} {$yy < 40 && $yy < $H} {incr yy 2} {
        for {set xx 0} {$xx < $W} {incr xx 2} {
            set i [$w identify tab $xx $yy]
            if {$i eq ""} continue
            if {![info exists ext($i)]} { set ext($i) [list $xx $yy $xx $yy] }
            lassign $ext($i) a b cc d
            set ext($i) [list [expr {min($a, $xx)}] [expr {min($b, $yy)}] [expr {max($cc, $xx)}] [expr {max($d, $yy)}]]
        }
    }
    foreach t [$w tabs] {
        set i [$w index $t]
        if {![info exists ext($i)]} continue
        lassign $ext($i) ax ay bx by
        set tw [expr {$bx - $ax + 2}]; set th [expr {$by - $ay + 2}]
        set sel [expr {[$w select] eq $t}]
        if {$sel} {
            set fill [_style $w -background #f4f5f7 selected .Tab]; set ink [_style $w -foreground #262b33 selected .Tab]
        } else {
            set fill [_style $w -background #e4e8ee "" .Tab]; set ink [_style $w -foreground #5f6673 "" .Tab]
        }
        $c create rectangle [expr {$x + $ax}] [expr {$y + $ay}] [expr {$x + $ax + $tw}] [expr {$y + $ay + $th}] -fill $fill -outline [_style $w -bordercolor #d3d8df "" .Tab]
        set img [$w tab $t -image]
        set tx2 [expr {$x + $ax + 6}]
        if {$img ne ""} {
            $c create image $tx2 [expr {$y + $ay + $th / 2}] -image [lindex $img 0] -anchor w
            incr tx2 [expr {[image width [lindex $img 0]] + 3}]
        }
        set tf [ttk::style lookup "[$w cget -style].Tab" -font]
        if {$tf eq ""} { set tf [ttk::style lookup TNotebook.Tab -font] }
        if {$tf eq ""} { set tf TkDefaultFont }
        $c create text $tx2 [expr {$y + $ay + $th / 2}] -text [$w tab $t -text] -anchor w -font $tf -fill $ink
    }
}
# A tree's headings and the rows it shows.
proc ::vmdkit::snapshot::_tree {c w x y W H} {
    set field [_style $w -fieldbackground [_style $w -background white]]
    set ink [_style $w -foreground #262b33]
    set edge [_style $w -bordercolor #d3d8df]
    set chosen [_style $w -background #dbe7fb selected]
    if {$chosen eq $field} { set chosen #dbe7fb }
    set hfill [_style $w -background #eef0f3 "" .Heading]
    set hink [_style $w -foreground $ink "" .Heading]
    $c create rectangle $x $y [expr {$x + $W - 1}] [expr {$y + $H - 1}] -fill $field -outline $edge
    set show [$w cget -show]
    set cols [$w cget -displaycolumns]
    if {$cols eq "#all"} { set cols [$w cget -columns] }
    set allc $cols
    if {"tree" in $show} { set allc [concat #0 $cols] }
    set f [_font $w]
    # (columns wider than the tree end at its right edge, as on the screen)
    set right [expr {$x + $W - 2}]
    if {"headings" in $show} {
        set hx $x
        set hh [expr {[font metrics $f -linespace] + 8}]
        foreach cc $allc {
            if {$hx >= $right} break
            set cw [$w column $cc -width]
            set he [expr {min($hx + $cw, $right)}]
            $c create rectangle $hx $y $he [expr {$y + $hh}] -fill $hfill -outline $edge
            set t [$w heading $cc -text]
            set room [expr {max(8, $he - $hx - 8)}]
            while {[font measure $f $t] > $room && [string length $t] > 1} { set t [string range $t 0 end-1] }
            $c create text [expr {$hx + 4}] [expr {$y + $hh / 2}] -text $t -anchor w -font $f -fill $hink
            incr hx $cw
        }
    }
    foreach it [_items $w {}] {
        set bb [$w bbox $it]
        if {[llength $bb] != 4} continue
        lassign $bb bx by bw bh
        set sel [expr {$it in [$w selection]}]
        set bgc $field
        if {$sel} { set bgc $chosen }
        foreach tg [$w item $it -tags] {
            set tb [$w tag configure $tg -background]
            if {$tb ne "" && !$sel} { set bgc $tb }
        }
        $c create rectangle [expr {$x + 1}] [expr {$y + $by}] [expr {$x + $W - 2}] [expr {$y + $by + $bh}] -fill $bgc -outline ""
        set cx $x
        foreach cc $allc {
            if {$cx >= $right} break
            set cw [$w column $cc -width]
            # (the part of the column the tree shows)
            set cw [expr {min($cw, $right - $cx)}]
            set ind 0
            if {$cc eq "#0"} {
                set t [$w item $it -text]
                set tx [expr {$cx + 4 + 14 * [_depth $w $it]}]
                set img [$w item $it -image]
                if {$img ne ""} {
                    $c create image $tx [expr {$y + $by + $bh / 2}] -image [lindex $img 0] -anchor w
                    incr tx [expr {[image width [lindex $img 0]] + 4}]
                }
                set ind [expr {$tx - $cx}]
            } else {
                set t [$w set $it $cc]
                set tx [expr {$cx + 4}]
            }
            set fg $ink
            foreach tg [$w item $it -tags] { set tf [$w tag configure $tg -foreground]; if {$tf ne ""} { set fg $tf } }
            set anc w
            if {$cc ne "#0" && [$w column $cc -anchor] eq "e"} { set anc e; set tx [expr {$cx + $cw - 4}] }
            set room [expr {max(8, $cw - 8 - $ind)}]
            while {[font measure $f $t] > $room && [string length $t] > 1} { set t [string range $t 0 end-1] }
            $c create text $tx [expr {$y + $by + $bh / 2}] -text $t -anchor $anc -font $f -fill $fg
            incr cx $cw
        }
    }
}
proc ::vmdkit::snapshot::_items {w parent} {
    set out {}
    foreach it [$w children $parent] {
        lappend out $it
        if {[$w item $it -open]} { lappend out {*}[_items $w $it] }
    }
    return $out
}
proc ::vmdkit::snapshot::_depth {w it} {
    set d 0
    while {[set it [$w parent $it]] ne ""} { incr d }
    return $d
}

# A canvas written as PostScript to file ps (options: canvas postscript's),
# its fonts made as wide as the screen's when Ghostscript is here (gs).
proc ::vmdkit::snapshot::_print {c gs ps opts} {
    variable FM
    array unset FM
    array set FM {}
    set defs ""
    if {$gs ne ""} { set defs [_fit_fonts $c $gs] }
    if {$defs eq ""} {
        $c postscript -file $ps {*}$opts
        return
    }
    $c postscript -file $ps -fontmap ::vmdkit::snapshot::FM {*}$opts
    # (the fonts the map names, defined after Tk's prolog)
    set fh [open $ps rb]
    try { set text [read $fh] } finally { close $fh }
    set at [string first "%%EndProlog\n" $text]
    if {$at < 0} { set at [string first "%%EndProlog\r\n" $text] }
    if {$at < 0} return
    set end [expr {[string first \n $text $at] + 1}]
    set fh [open $ps wb]
    try { puts -nonewline $fh "[string range $text 0 $end-1]$defs[string range $text $end end]" } finally { close $fh }
}

# The PostScript font a Tk font is drawn with: Helvetica, Times or Courier,
# of its weight and slant.
proc ::vmdkit::snapshot::_ps_base {f} {
    array set a [font actual $f]
    set bold [expr {$a(-weight) eq "bold"}]
    set it [expr {$a(-slant) eq "italic"}]
    if {[font metrics $f -fixed]} {
        set base Courier; set b -Bold; set i -Oblique; set bi -BoldOblique; set plain ""
    } elseif {[regexp -nocase {times|serif|georgia|palatino|cambria|garamond} $a(-family)] && ![regexp -nocase {sans} $a(-family)]} {
        set base Times; set b -Bold; set i -Italic; set bi -BoldItalic; set plain -Roman
    } else {
        set base Helvetica; set b -Bold; set i -Oblique; set bi -BoldOblique; set plain ""
    }
    if {$bold && $it} { return $base$bi }
    if {$bold} { return $base$b }
    if {$it} { return $base$i }
    return $base$plain
}

# A text as a PostScript string in ISO Latin 1, as Tk writes it (a
# character it cannot write: ?).
proc ::vmdkit::snapshot::_ps_string {t} {
    set out "("
    foreach ch [split $t ""] {
        scan $ch %c code
        if {$code == 10 || $code == 13 || $code == 9} { set ch " "; set code 32 }
        if {$code < 32} continue
        if {$code > 255} { append out ?; continue }
        if {$ch in {( ) \\}} { append out "\\$ch"; continue }
        if {$code > 126} { append out [format "\\%03o" $code]; continue }
        append out $ch
    }
    append out ")"
}

# The font map for canvas c's texts, in FM, and the PostScript that
# defines the fonts it names: each Tk font drawn with its PostScript font
# at its size in whole points (as Tk writes it), made wider or narrower so
# that its texts are as wide as on the screen (the narrowest that the
# texts of 20 pixels or more need, Ghostscript's widths against Tk's).
# "" when there is no text.
proc ::vmdkit::snapshot::_fit_fonts {c gs} {
    variable FM
    set texts [dict create]
    foreach it [$c find all] {
        if {[$c type $it] ne "text"} continue
        set t [$c itemcget $it -text]
        if {[string trim $t] eq ""} continue
        set f [$c itemcget $it -font]
        if {$f eq ""} continue
        foreach line [split $t \n] {
            if {[string trim $line] eq ""} continue
            dict set texts $f $line 1
        }
    }
    if {![dict size $texts]} { return "" }
    set k 0
    set prog ""
    set fonts {}
    set asks {}
    set reenc "dup length dict begin {1 index /FID ne {def} {pop pop} ifelse} forall /Encoding ISOLatin1Encoding def currentdict end"
    dict for {f lines} $texts {
        if {[catch {font actual $f -size} size]} continue
        # (a size below 0 is in pixels: in points, as Tk writes it)
        if {$size < 0} { set size [expr {-$size / [tk scaling]}] }
        set pts [expr {max(1, int(round($size)))}]
        set base [_ps_base $f]
        set name VkSnapF[incr k]
        # (Ghostscript measures in the font as Tk will set it, Latin 1)
        append prog "/$base findfont $reenc /VkSnapM$k exch definefont pop\n"
        append prog "/VkSnapM$k findfont 1000 scalefont setfont\n"
        set n 0
        foreach line [dict keys $lines] {
            set sw [font measure $f $line]
            if {$sw < 20} continue
            # (a text of characters Latin 1 has not is drawn as ?: not measured)
            if {![regexp {^[\u0000-\u00ff]*$} $line]} continue
            append prog "[_ps_string $line] stringwidth pop ==\n"
            lappend asks [list $f $sw $pts]
            if {[incr n] >= 400} break
        }
        if {!$n} {
            set sample "The quick brown fox jumps over the lazy dog 0123456789"
            append prog "[_ps_string $sample] stringwidth pop ==\n"
            lappend asks [list $f [font measure $f $sample] $pts]
        }
        lappend fonts $f $base $name $pts
    }
    if {![llength $fonts]} { return "" }
    set pf [_tmp .ps]
    set fh [open $pf wb]
    try { puts -nonewline $fh $prog } finally { close $fh }
    try {
        set out [exec $gs -q -dNODISPLAY -dSAFER -dBATCH -dNOPAUSE $pf]
    } on error {msg} {
        ::vmdkit::log warning "vmdkit snapshot: Ghostscript did not measure the fonts ($msg): Tk's guesses are drawn"
        return ""
    } finally {
        file delete -- $pf
    }
    set widths [regexp -all -inline {[0-9.eE+-]+} $out]
    if {[llength $widths] != [llength $asks]} { return "" }
    set h [dict create]
    foreach a $asks w $widths {
        lassign $a f sw pts
        if {$w <= 0} continue
        # (the screen's width over Ghostscript's, at the size Tk writes)
        set r [expr {$sw / ($w / 1000.0 * $pts * [tk scaling])}]
        if {![dict exists $h $f] || $r < [dict get $h $f]} { dict set h $f $r }
    }
    set defs ""
    foreach {f base name pts} $fonts {
        set r 1.0
        if {[dict exists $h $f]} { set r [dict get $h $f] }
        set r [expr {min(1.4, max(0.6, $r))}]
        append defs "/$name /$base findfont \[[format %.5f $r] 0 0 1 0 0\] makefont definefont pop\n"
        set FM($f) [list $name $pts]
    }
    return $defs
}

# A temporary file of the kit's own (VMDKIT_HOME/tmp), removed after use.
proc ::vmdkit::snapshot::_tmp {ext} {
    variable tmpn
    set d [file join [::vmdkit::files::home] tmp]
    file mkdir $d
    file join $d "snapshot-[pid]-[clock clicks]-[incr tmpn]$ext"
}
proc ::vmdkit::snapshot::_gs {gs opts out in} {
    exec $gs {*}$opts -sOutputFile=$out $in
}

# A picture of window w as a PNG file (-format png; -scale 2: twice the
# window's pixels; any number from 0.25 to 4), or its sketch as PostScript
# (-format ps, no Ghostscript needed: its fonts are then Tk's guesses). -replace 1: over a file the kit did not write (the user said so).
# Returns the file.
proc ::vmdkit::snapshot::window {w file args} {
    set call "vmdkit snapshot window"
    variable canvases; variable placed
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts SNAPSHOT $call {-scale 2 -format png -replace 0} $args]
    if {![winfo exists $w]} { ::vmdkit::fail {SNAPSHOT USAGE} $call "there is no window $w" }
    set scale [dict get $o -scale]
    if {![string is double -strict $scale] || $scale < 0.25 || $scale > 4} { ::vmdkit::fail {SNAPSHOT USAGE} $call "-scale is a number from 0.25 to 4, not \"$scale\"" }
    set format [dict get $o -format]
    if {$format ni {png ps}} { ::vmdkit::fail {SNAPSHOT USAGE} $call "-format is png or ps, not \"$format\"" }
    set file [::vmdkit::files::path $file]
    set why [::vmdkit::files::may_replace $file]
    if {$why ne "" && ![string is true -strict [dict get $o -replace]]} {
        ::vmdkit::fail [list SNAPSHOT EXISTS $file] $call $why
    }
    set gs ""
    if {$format eq "png"} {
        set gs [ghostscript]
        if {$gs eq ""} { ::vmdkit::fail {SNAPSHOT STATE} $call "a PNG needs Ghostscript (gs), which is not here: install it, or write PostScript (-format ps)" }
    }
    update idletasks
    set W [winfo width $w]; set H [winfo height $w]
    set t .vmdkit_snapshot
    catch {destroy $t}
    toplevel $t
    wm withdraw $t
    set c [canvas $t.c -width $W -height $H -background white -highlightthickness 0]
    pack $c
    set canvases {}
    set placed {}
    _draw $c $w [winfo rootx $w] [winfo rooty $w]
    update idletasks
    set ps [_tmp .ps]
    set made {}
    try {
        _print $c $gs $ps [list -width $W -height $H -pagewidth ${W}p -colormode color]
        lappend made $ps
        destroy $t
        if {$format eq "ps"} {
            set bytes [::vmdkit::files::read_bytes $ps]
            return [::vmdkit::files::write_bytes $file $bytes -replace 1 -by snapshot]
        }
        set opts [list -q -dSAFER -dBATCH -dNOPAUSE -sDEVICE=png16m -r[format %.4g [expr {72.0 * $scale}]] -dEPSCrop -dTextAlphaBits=4 -dGraphicsAlphaBits=4]
        set png [_tmp .png]
        _gs $gs $opts $png $ps
        lappend made $png
        set main [image create photo -file $png]
        # every canvas, as it draws itself, pasted at its place
        foreach cv $canvases {
            lassign $cv cw x y cW cH
            if {$cW < 4 || $cH < 4} continue
            set cps [_tmp .ps]; set cpng [_tmp .png]
            if {[catch {
                set vx [$cw canvasx 0]; set vy [$cw canvasy 0]
                set bgi [$cw create rectangle $vx $vy [expr {$vx + $cW}] [expr {$vy + $cH}] -fill [$cw cget -background] -outline ""]
                $cw lower $bgi
                try {
                    _print $cw $gs $cps [list -x $vx -y $vy -width $cW -height $cH -pagewidth ${cW}p -colormode color]
                } finally {
                    $cw delete $bgi
                }
                lappend made $cps
                _gs $gs $opts $cpng $cps
                lappend made $cpng
                set sub [image create photo -file $cpng]
                # (Tk's bounding box is a point wider and taller than the
                # canvas, the extra strip at its top and right unpainted,
                # white: only the canvas's own pixels are pasted)
                set ew [expr {int(round($cW * $scale))}]; set eh [expr {int(round($cH * $scale))}]
                set sw [image width $sub]; set sh [image height $sub]
                set top [expr {max(0, $sh - $eh)}]
                $main copy $sub -from 0 $top [expr {min($sw, $ew)}] $sh -to [expr {int(round($x * $scale))}] [expr {int(round($y * $scale))}]
                image delete $sub
            } err]} { ::vmdkit::log warning "vmdkit snapshot: the canvas $cw was not drawn: $err" }
        }
        # the placed widgets, on a transparent page, over everything
        if {[llength $placed]} {
            set t2 .vmdkit_snapshot
            toplevel $t2
            wm withdraw $t2
            set c2 [canvas $t2.c -width $W -height $H -highlightthickness 0]
            pack $c2
            foreach pw $placed { _draw $c2 $pw [winfo rootx $w] [winfo rooty $w] 1 }
            update idletasks
            set pps [_tmp .ps]; set ppng [_tmp .png]
            _print $c2 $gs $pps [list -width $W -height $H -pagewidth ${W}p -colormode color]
            lappend made $pps
            destroy $t2
            set popts [lreplace $opts 4 4 -sDEVICE=pngalpha]
            if {![catch {_gs $gs $popts $ppng $pps}]} {
                lappend made $ppng
                set sub [image create photo -file $ppng]
                $main copy $sub -compositingrule overlay
                image delete $sub
            }
        }
        set out [_tmp .png]
        $main write $out -format png
        lappend made $out
        image delete $main
        ::vmdkit::files::write_bytes $file [::vmdkit::files::read_bytes $out] -replace 1 -by snapshot
    } finally {
        catch {destroy $t}
        foreach f $made { if {[file isfile $f]} { file delete -- $f } }
    }
}

package provide vmdkit::snapshot 1.9.0
