# vmdkit — the kit's base: its version and folder, what a plugin needs
# (need), messages (log, logto), errors (fail) and options (opts). Every
# package of the kit uses it. Loading it defines these commands and does
# nothing else. docs/modules/vmdkit.md describes them.

package require Tcl 8.6-

namespace eval ::vmdkit {
    variable version 1.9.0
    variable root [file dirname [file normalize [info script]]]
    # where log messages go: a command prefix, or "" for VMD's console
    # (vmdcon) in VMD and stderr elsewhere
    variable sink ""
    # the kit's packages are this namespace's ensembles: vmdkit num isnum 5
    namespace export {[a-z]*}
    namespace ensemble create
}

proc ::vmdkit::version {} { variable version; return $version }

proc ::vmdkit::root {} { variable root; return $root }

# Tcl loads one version of a package, once per interpreter. When another
# plugin's older copy of the kit was loaded first, Tcl says only "version
# conflict": this says whose copy is loaded, and what to do.
proc ::vmdkit::need {who version} {
    if {![regexp {^[0-9]+(\.[0-9]+)*(-([0-9]+(\.[0-9]+)*)?)?$} $version]} {
        fail {BASE USAGE} "vmdkit need" "a version is numbers joined by dots (0.1, 1.2.3), or a range (0.1-0.3), not \"$version\""
    }
    foreach pkg [lsort [package names]] {
        if {$pkg ne "vmdkit" && ![string match vmdkit::* $pkg]} continue
        set have [package provide $pkg]
        if {$have eq "" || [package vsatisfies $have $version]} continue
        set where [_copy_of $pkg $have]
        set msg "$who needs VMDKit $version, but VMD has already loaded VMDKit $have"
        if {$where eq ""} {
            append msg ", and Tcl loads one version of a package. Load $who first, or install a newer kit"
        } elseif {[file tail [file dirname $where]] eq "vendor"} {
            set owner [file tail [file dirname [file dirname $where]]]
            append msg " (the copy inside $owner: $where), and Tcl loads one version of a package." \
                " Bring that copy up to date, or put both plugins on auto_path before either is loaded:" \
                " Tcl then loads the higher copy"
        } else {
            append msg " (from $where), and Tcl loads one version of a package. Install a newer kit there," \
                " or put $who on auto_path before the kit is first loaded: Tcl then loads the higher copy"
        }
        throw [list VMDKIT BASE VERSION $have $version] $msg
    }
    return [version]
}

# The folder of the kit a loaded package came from: the folder above the
# file its index line sources that holds vmdkit.tcl; "" when not known.
proc ::vmdkit::_copy_of {pkg have} {
    if {[catch {lindex [package ifneeded $pkg $have] end} file] || $file eq ""} { return "" }
    set dir [file dirname $file]
    while {$dir ne [file dirname $dir]} {
        if {[file exists [file join $dir vmdkit.tcl]]} { return $dir }
        set dir [file dirname $dir]
    }
    return ""
}

# A message for the person using VMD. Library code never writes to
# stdout: in VMD a message goes to its console, elsewhere to stderr, or to
# the command set with logto. debug messages are shown only when
# VMDKIT_DEBUG is set (and not 0).
proc ::vmdkit::log {level message} {
    if {$level ni {error warning info debug}} {
        fail {BASE USAGE} "vmdkit log" "the level is error, warning, info or debug, not \"$level\""
    }
    if {$level eq "debug" && (![info exists ::env(VMDKIT_DEBUG)] || $::env(VMDKIT_DEBUG) in {"" 0})} return
    variable sink
    # (a sink that fails: the message still goes out, below)
    if {$sink ne "" && ![catch {{*}$sink $level $message}]} return
    if {[llength [info commands ::vmdcon]]} {
        switch -- $level {
            error   { set how -err }
            warning { set how -warn }
            default { set how -info }
        }
        if {$level eq "debug"} { set message "debug: $message" }
        if {![catch {::vmdcon $how $message}]} return
    }
    switch -- $level {
        error   { set p "ERROR) " }
        warning { set p "Warning) " }
        info    { set p "Info) " }
        debug   { set p "Debug) " }
    }
    catch {puts stderr "$p$message"}
    return
}

# Where log messages go from now on: a command prefix, called with the
# level and the message; "" for the default. Returns the one before.
proc ::vmdkit::logto {args} {
    variable sink
    if {[llength $args] > 1} { fail {BASE USAGE} "vmdkit logto" "give one command prefix, or none" }
    set was $sink
    if {[llength $args]} { set sink [lindex $args 0] }
    return $was
}

# Report progress to a command prefix (the caller's -progress option):
# called with the work done and the work there is. Nothing when cmd is "".
# An error the command raises stops the work and comes out of the call
# that reported (that is how a host stops a long computation).
proc ::vmdkit::tick {cmd done total} {
    if {$cmd ne ""} { {*}$cmd $done $total }
    return
}

# A progress command for a part of a longer piece of work: the part's own
# (done, total) reported to cmd as the share lo..hi of its work, i.e. as
# (lo + (hi - lo) done / total, 1.0). "" when cmd is "".
proc ::vmdkit::part {cmd lo hi} {
    if {$cmd eq ""} { return "" }
    foreach x [list $lo $hi] {
        if {![string is double -strict $x] || $x < 0 || $x > 1} {
            fail {BASE USAGE} "vmdkit part" "lo and hi are shares of the work, 0 to 1, not \"$x\""
        }
    }
    list ::apply {{cmd lo hi done total} {
        {*}$cmd [expr {$lo + ($hi - $lo) * double($done) / max(1.0, double($total))}] 1.0
    }} $cmd $lo $hi
}

# Raise the kit's error: the message names the call, the code is
# {VMDKIT PACKAGE KIND ...} (docs/conventions.md, rules 7 and 8).
proc ::vmdkit::fail {code call message} {
    if {[llength $code] < 2} { set code [list BASE USAGE] }
    throw [list VMDKIT {*}$code] "$call: $message"
}

# -name value options against a spec {-name default ...}: the spec with
# the values given. An unknown name, or a name without its value, is a
# USAGE error of the package (pkg: NUM, JSON, FILES...) that names the call.
proc ::vmdkit::opts {pkg call spec argv} {
    if {[llength $argv] % 2} {
        if {![dict size $spec]} { fail [list $pkg USAGE] $call "this call takes no options" }
        fail [list $pkg USAGE] $call "options come in pairs, -name value: [join [dict keys $spec] {, }]"
    }
    foreach {k v} $argv {
        if {![dict exists $spec $k]} {
            if {![dict size $spec]} { fail [list $pkg USAGE] $call "this call takes no options (given \"$k\")" }
            fail [list $pkg USAGE] $call "there is no option \"$k\"; the options are [join [dict keys $spec] {, }]"
        }
        dict set spec $k $v
    }
    return $spec
}

package provide vmdkit 1.9.0
