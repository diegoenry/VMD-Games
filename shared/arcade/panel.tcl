# arcade part panel — a game's panel of buttons, for a game played in VMD's window: a window
# with a line at its foot that says what is so, tips, Stop, the best run, sound and calm, and
# the game's keys in every part of it. Placed in the game's gui with the part keyboard. The
# game adds w (the window's name), Make (which makes it: Panel, its own parts, Usual, Wire),
# Follow (the panel as the game is) and Best (the best run of the kind chosen); it has a
# drive (on off stop status sound calm), a sound (state) and its command. The widgets are
# Tk's own, in the look VMD's Tk has: no style is made or changed. Never update.

package require Tk
package require vmdgames::hotkeys 0.1

::vmdgames::arcade::first {Tips {} TipAfter "" Token ""}
# (Tips: widget → its words. TipAfter: the tip that waits to be shown. Token: the drive's,
# while the panel listens. S: the widgets by name, and what they show under v,<name>)
variable S
array set S {}

proc show {} {
    variable w
    if {![winfo exists $w]} { Make }
    wm deiconify $w
    raise $w
    return $w
}

# A window, with its title; closed, the game is too. It returns the frame the game's parts
# go in.
proc Panel {top title} {
    variable Tips {}
    variable S
    array unset S
    toplevel $top
    wm title $top $title
    ttk::frame $top.all
    ttk::frame $top.all.main -padding 8
    ttk::separator $top.all.rule -orient horizontal
    # (a width of its own: a long line never widens the window)
    ttk::label $top.all.status -anchor w -padding {8 2} -width 1
    pack $top.all.status -side bottom -fill x
    pack $top.all.rule -side bottom -fill x
    pack $top.all.main -side top -fill both -expand 1
    pack $top.all -fill both -expand 1
    # (the window's own end: that of a part of it comes here too)
    bind $top <Destroy> [list apply {{top w cmd} { if {$w eq $top} { uplevel #0 $cmd } }} $top %W [namespace current]::Destroyed]
    return $top.all.main
}

# What every panel has: Stop, the best run, sound and calm (S(stop), S(best), S(sound),
# S(calm)), made in f for the game to place.
proc Usual {f} {
    variable S
    set me [namespace current]
    set S(stop) [ttk::button $f.stop -text Stop -command [list ${me}::Do stop]]
    Tip $S(stop) "Close the game: VMD as it was before it"
    set S(best) [ttk::label $f.best -textvariable ${me}::S(v,best)]
    foreach {k text} {sound "Sound and music" calm Calm} {
        set S($k) [ttk::checkbutton $f.$k -text $text -variable ${me}::S(v,$k) -command [list ${me}::Switched $k]]
    }
    Tip $S(calm) "The view neither shakes nor zooms, and nothing flashes"
}
proc Switched {k} { variable S; Do $k $S(v,$k) }

# The parts are in: every one hears the game's keys (a bind tag ahead of its own: a key of
# the game is no key of a button), the panel listens to the game, and is shown as it is.
proc Wire {top tag} {
    variable Token
    set me [namespace current]
    bind $tag <KeyPress> [list ${me}::KeyDown %K]
    # (Command-W is the window's, not the game's)
    foreach with {Command Control} { bind $tag <$with-KeyPress> {# not the game's} }
    bind $tag <KeyRelease> [list ${me}::KeyUp %K]
    ::vmdgames::hotkeys::tagged $top $tag
    bind $top <FocusOut> [list ${me}::Left %W %d]
    set Token [@GAME@::drive::on ${me}::Heard]
    PanelFit $top 396 150
    Follow
}

# The panel closed: the game too, VMD as it was.
proc Destroyed {} {
    variable S
    variable Token
    variable Down
    if {$Token ne ""} { @GAME@::drive::off $Token; set Token "" }
    set Down [dict create]
    array unset S
    @GAME@::drive::stop
}

# What happened in the game.
proc Heard {event args} { if {$event in {state sound pad}} Follow }

# A command of the game's; its error goes to the line at the foot.
proc Do {args} {
    variable w
    if {[catch { @GAME@ {*}$args } err]} { PanelStatus $w $err; return 0 }
    return 1
}
proc Open {} { expr {[dict get [@GAME@::drive::status] state] ne "closed"} }

# Another kind of run chosen in a list: played, when a game is open.
proc Chosen {box} {
    variable w
    if {[Open]} { Do play [expr {[$box current] + 1}] } else Best
    focus $w
}

# Sound, calm and the best run, as they are. (For the game's Follow.)
proc Choices {} {
    variable S
    set S(v,sound) [@GAME@::drive::sound]
    # (closed, it is not known: the player is started with the game)
    if {[@GAME@::sound::state] eq "failed"} {
        $S(sound) configure -text "No sound on this computer" -state disabled
    } else { $S(sound) configure -text "Sound and music" -state normal }
    set S(v,calm) [@GAME@::drive::calm]
    Best
}

# The parts are in: the window is never made smaller than they need, nor than wide x high.
proc PanelFit {top wide high} {
    after idle [list apply {{top wide high} {
        if {![winfo exists $top]} return
        wm minsize $top [expr {max($wide, [winfo reqwidth $top])}] [expr {max($high, [winfo reqheight $top])}]
    }} $top $wide $high]
}

# The line at the foot.
proc PanelStatus {top text} { if {[winfo exists $top.all.status]} { $top.all.status configure -text $text } }

# Words shown under a widget when the pointer rests on it.
proc Tip {w text} {
    variable Tips
    set me [namespace current]
    if {![dict exists $Tips $w]} {
        bind $w <Enter> +[list ${me}::TipSoon $w]
        bind $w <Leave> +[list ${me}::TipHide $w]
        bind $w <ButtonPress> +[list ${me}::TipHide $w]
    }
    dict set Tips $w $text
    return $w
}

proc TipSoon {w} {
    variable TipAfter
    TipHide $w
    set TipAfter [after 600 [list [namespace current]::TipShow $w]]
}

proc TipHide {w} {
    variable TipAfter
    after cancel $TipAfter
    set TipAfter ""
    if {![winfo exists $w]} return
    set t [winfo toplevel $w].tip
    if {[winfo exists $t]} { destroy $t }
}

proc TipShow {w} {
    variable Tips
    variable TipAfter ""
    if {![winfo exists $w] || ![dict exists $Tips $w]} return
    set t [winfo toplevel $w].tip
    if {[winfo exists $t]} { destroy $t }
    toplevel $t -background black -padx 1 -pady 1
    wm overrideredirect $t 1
    # (macOS: a window that takes neither the keyboard nor the front)
    catch { ::tk::unsupported::MacWindowStyle style $t help none }
    catch { wm attributes $t -topmost 1 }
    label $t.words -text [dict get $Tips $w] -background #ffffe1 -foreground black -justify left -padx 5 -pady 2
    pack $t.words
    wm geometry $t +[winfo rootx $w]+[expr {[winfo rooty $w] + [winfo height $w] + 4}]
}
