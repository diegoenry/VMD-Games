# vmdkit::ui — the base of the window layer (L2: Tk). Tk's own commands
# (as VMD's are, for the rules: a procedure named like one shadows it,
# T-NS2), whether Tk is here, and the prefix each plugin's windows are
# known by: its fonts, styles and look are its own, so that two plugins in
# one VMD never change each other's (Mp: fonts MpUI …, styles MpF.TButton
# …). Like every package of the layer it loads without Tk, and asks for Tk
# only where a command needs it. docs/modules/ui.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::files 1.9

namespace eval ::vmdkit::ui {
    # the folder of this file: Tk's commands are listed beside it
    variable here [file dirname [file normalize [info script]]]
    namespace export {[a-z]*}
    namespace ensemble create
}

# Tk's own commands: those Tk 8.6 defines that plain Tcl does not, as
# tk_commands.txt lists them (made by tests/tools/make_tk_commands.tcl).
# Its themed widgets are ttk::<name>.
proc ::vmdkit::ui::commands {} {
    variable here
    variable known
    if {![info exists known]} {
        set f [file join $here tk_commands.txt]
        if {[catch {::vmdkit::files::read_text $f} src]} {
            ::vmdkit::fail {UI IO} "vmdkit ui commands" "the list of Tk's commands cannot be read: $src"
        }
        set l {}
        foreach line [split $src \n] {
            set line [string trim $line]
            if {$line eq "" || [string index $line 0] eq "#"} continue
            lappend l $line
        }
        set known [lsort -unique $l]
    }
    return $known
}

# Is Tk here, with a display (VMD with a window, wish, tclsh with Tk)?
proc ::vmdkit::ui::has_tk {} {
    expr {[info commands ::winfo] ne "" && ![catch {winfo exists .}]}
}
proc ::vmdkit::ui::_need_tk {call} {
    if {![has_tk]} {
        ::vmdkit::fail {UI STATE} $call "this needs Tk: run it in VMD with a window (vmd -dispdev win), or in wish"
    }
}

# A prefix: a capital letter, then one to five letters (Mp, Vf, Dhv).
proc ::vmdkit::ui::check_prefix {prefix} {
    if {![regexp {^[A-Z][A-Za-z]{1,5}$} $prefix]} {
        ::vmdkit::fail {UI USAGE} "vmdkit ui check_prefix" "a prefix is a capital letter, then one to five letters (Mp, Dhv), not \"$prefix\""
    }
    return $prefix
}
proc ::vmdkit::ui::_prefix {call prefix} {
    if {![regexp {^[A-Z][A-Za-z]{1,5}$} $prefix]} {
        ::vmdkit::fail {UI USAGE} $call "a prefix is a capital letter, then one to five letters (Mp, Dhv), not \"$prefix\""
    }
    return $prefix
}

# The colours a widget of the layer draws with itself (a log's text, a
# list's levels), in a plugin's active look: the field and its text from
# the look's own Treeview style, the levels' from the theme's tokens
# (error, warning, note, done; muted for what is said aside). Read again
# at <<ThemeChanged>>, which every look's change sends (since 0.8.0).
proc ::vmdkit::ui::_colours {prefix} {
    # (the colours of the plugin's look: the dark look's when it is dark)
    set tk {}
    if {[namespace exists ::vmdkit::theme]} {
        if {$prefix eq "" || [catch {::vmdkit::theme::colors $prefix} tk]} { set tk [::vmdkit::theme::tokens] }
    }
    set out [dict create]
    foreach {k t} {field surface ink ink muted muted error problem warning warning note note done done} {
        if {[dict exists $tk $t]} { dict set out $k [dict get $tk $t] }
    }
    if {$prefix ne "" && [namespace exists ::vmdkit::theme] && [info exists ::vmdkit::theme::S($prefix,mode)]
            && $::vmdkit::theme::S($prefix,mode) ne ""} {
        set st [::vmdkit::theme::style $prefix Treeview]
        foreach {k o} {field -fieldbackground ink -foreground} {
            if {![catch {ttk::style lookup $st $o} v] && $v ne ""} { dict set out $k $v }
        }
    }
    return $out
}
# Call a plugin's command prefix from the event loop: its error is logged,
# not lost (VMD has no ::tkerror; convention 4).
proc ::vmdkit::ui::_callback {who cmd args} {
    if {![llength $cmd]} return
    if {[catch {uplevel #0 [list {*}$cmd {*}$args]} err]} {
        ::vmdkit::log error "$who: its command failed: $err"
    }
}

package provide vmdkit::ui 1.9.0
