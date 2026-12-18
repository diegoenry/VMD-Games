# vmdkit::native — the kit's optional compiled accelerator (decision 0023).
# Some of the kit's Tcl procedures have a compiled twin (lib/native/*.c):
# the same formulas in the same order, so the same answers, as text. The
# library is built on the computer that uses it, for the Tcl that loads it
# (`vmdkit native build`, tools/native.tcl), into VMDKIT_HOME/native, never
# into the kit's folder: a plugin's copy of the kit stays exact. It is
# looked for once, at the first call of a procedure with a twin, never when
# this package loads. Whatever goes wrong, the Tcl procedure answers, as it
# always did: a library not built says nothing; a library that cannot be
# used, and a twin that fails, say so once (one line a kind of failure);
# a twin refusing its arguments (a value it does not take as the Tcl
# procedure would) says so once at debug level. docs/modules/native.md.
#
#   VMDKIT_NATIVE=off     never load it (0, no, false, tcl too)
#   VMDKIT_NATIVE=<file>  this library instead of VMDKIT_HOME's
package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::files 1.9

namespace eval ::vmdkit::native {
    # tried: looked for already; state: on, off (switched off) or none
    # (not there, or refused: kind says which, why in words)
    variable tried 0
    variable state none
    variable kind untried
    variable why "not looked for yet"
    variable library ""
    variable info {}
    # what was said already: told(<kind>) for the library, told(<kind>,<twin>)
    variable told
    variable abi 1
    # the kinds of a state that is not on, and whether a line is logged
    variable kinds {
        absent  {none "not built"}
        off     {off  "switched off"}
        load    {warning "the library did not load"}
        stale   {warning "the library was built from other source, for another kit or another interface"}
        alien   {warning "the library loaded but does not answer as the kit's"}
        source  {warning "the kit's native source is not complete"}
    }
    namespace export status on off build clean
    namespace ensemble create
}

# --- the source and the library's name --------------------------------------

# The files a library is built from, sorted, relative to the kit's folder:
# lib/native's C sources and headers, and Tcl 8.6's (vendor/tcl8.6).
proc ::vmdkit::native::_files {} {
    set root [::vmdkit::root]
    set out {}
    foreach {dir pats} {lib/native {*.c *.h} lib/native/stubs {*.h} vendor/tcl8.6 {*.c *.h}} {
        foreach pat $pats {
            foreach f [glob -nocomplain -types f -directory [file join $root {*}[split $dir /]] $pat] {
                lappend out "$dir/[file tail $f]"
            }
        }
    }
    lsort -unique $out
}
# The source's id: the CRC-32 of every file's name and bytes, in order, as
# 8 hex digits. A library built from other source has another name.
proc ::vmdkit::native::_source_id {} {
    set crc 0
    set files [_files]
    if {"lib/native/core.c" ni $files} { error "lib/native/core.c is not there" }
    foreach rel $files {
        set f [open [file join [::vmdkit::root] {*}[split $rel /]] rb]
        try { set b [read $f] } finally { close $f }
        set crc [zlib crc32 "$rel\0[string length $b]\0" $crc]
        set crc [zlib crc32 $b $crc]
    }
    format %08x $crc
}
# The library's file name for this kit, source, computer and Tcl.
proc ::vmdkit::native::_name {{id ""}} {
    if {$id eq ""} { set id [_source_id] }
    set os [string tolower $::tcl_platform(os)]
    set machine [string tolower $::tcl_platform(machine)]
    regsub -all {[^a-z0-9_.]} $os _ os
    regsub -all {[^a-z0-9_.]} $machine _ machine
    format "vmdkit_native-%s-%s-%s-%s-tcl%s%s" [::vmdkit::version] $id $os $machine [_tcl] [info sharedlibextension]
}
# This Tcl's major.minor (8.6, 9.0): a library is built for one.
proc ::vmdkit::native::_tcl {} { join [lrange [split [info patchlevel] .] 0 1] . }
proc ::vmdkit::native::_dir {} { file join [::vmdkit::files::home] native }
# A library's name as _name makes them (any kit, source, system, Tcl).
proc ::vmdkit::native::_is_library_name {name} {
    regexp {^vmdkit_native-[0-9]+(\.[0-9]+)*-[0-9a-f]{8}-[a-z0-9_.]+-[a-z0-9_.]+-tcl[0-9]+\.[0-9]+\.(dylib|so|dll)$} $name
}

# --- loading ----------------------------------------------------------------

# A state that is not on: its kind, its words, a log line once when the kind
# is a failure.
proc ::vmdkit::native::_not {k words} {
    variable state; variable kind; variable why; variable kinds; variable told
    set kind $k
    set why $words
    if {$k eq "off"} { set state off } else { set state none }
    set level [lindex [dict get $kinds $k] 0]
    if {$level eq "warning" && ![info exists told($k)]} {
        set told($k) 1
        ::vmdkit::log warning "VMDKit's compiled accelerator: $words; the Tcl procedures are used"
    }
    return 0
}

# Look for the library and load it; 1 when it is on. force 1: even when
# VMDKIT_NATIVE says off (vmdkit native on).
proc ::vmdkit::native::_try {{force 0}} {
    variable tried; variable state; variable kind; variable why; variable library; variable info; variable abi
    if {$tried && !$force} { return [expr {$state eq "on"}] }
    set tried 1
    set env ""
    if {[info exists ::env(VMDKIT_NATIVE)]} { set env $::env(VMDKIT_NATIVE) }
    if {!$force && [string tolower $env] in {off 0 no false tcl}} {
        return [_not off "switched off by VMDKIT_NATIVE=$env"]
    }
    if {[string tolower $env] in {off 0 no false tcl}} { set env "" }
    if {[catch {_source_id} id]} { return [_not source "the kit's native source is not complete ($id)"] }
    set name [_name $id]
    if {$env ne ""} { set f [file normalize $env] } else { set f [file join [_dir] $name] }
    if {![file isfile $f]} {
        if {$env ne ""} { return [_not load "VMDKIT_NATIVE names $env, which is not a file"] }
        return [_not absent "not built for this kit and this Tcl ([info patchlevel]): vmdkit native build makes $name"]
    }
    if {$library eq $f} {
        # (loaded before in this interpreter, then switched off)
        set state on; set kind ""; set why ""
        return 1
    }
    if {[catch {load $f Vmdkit_native} e]} { return [_not load "$f did not load: $e"] }
    if {[catch {::vmdkit::native::_c_info} i] || [catch {dict size $i}]} {
        return [_not alien "$f loaded but does not answer as the kit's library"]
    }
    set want [dict create kit [::vmdkit::version] source $id abi $abi tcl [_tcl]]
    dict for {k v} $want {
        set have "?"
        if {[dict exists $i $k]} { set have [dict get $i $k] }
        if {$have ne $v} {
            return [_not stale "$f was built for $k $have, not $v: build it again (vmdkit native build)"]
        }
    }
    set state on; set kind ""; set why ""; set library $f; set info $i
    ::vmdkit::log debug "VMDKit's compiled accelerator: $f"
    return 1
}

# Run the twin of the Tcl procedure NAME: 1, and its answer in the caller's
# variable var; 0 when the Tcl procedure is to answer (no library, switched
# off, the twin refused its arguments or failed).
proc ::vmdkit::native::_twin {name var args} {
    variable state
    if {$state ne "on"} {
        variable tried
        if {$tried || ![_try]} { return 0 }
    }
    if {[catch {::vmdkit::native::_c_$name {*}$args} r opts]} {
        _failed $name $r [dict get $opts -errorcode]
        return 0
    }
    upvar 1 $var out
    set out $r
    return 1
}
# A twin that did not answer: refused (its arguments, at debug level) or
# failed (anything else, a warning), once a session each.
proc ::vmdkit::native::_failed {name message code} {
    variable told
    if {[lrange $code 0 2] eq {VMDKIT NATIVE ARGS} || [lindex $code 0] eq "TCL"} {
        if {[info exists told(refused,$name)]} return
        set told(refused,$name) 1
        ::vmdkit::log debug "VMDKit's compiled $name refused its arguments ($message); its Tcl procedure answered"
        return
    }
    if {[info exists told(failed,$name)]} return
    set told(failed,$name) 1
    ::vmdkit::log warning "VMDKit's compiled $name failed ($message); its Tcl procedure answered"
}

# --- the commands -----------------------------------------------------------

# Where the accelerator stands: a dict (docs/modules/native.md).
proc ::vmdkit::native::status {} {
    variable state; variable kind; variable why; variable library; variable info
    _try
    set twins [lsort [lmap c [info commands ::vmdkit::native::_c_*] {
        set n [string range [namespace tail $c] 3 end]
        if {$n eq "info"} continue
        set n
    }]]
    if {$state ne "on"} { set twins {} }
    set name ""
    catch {set name [_name]}
    dict create state $state kind $kind why $why library $library name $name folder [_dir] \
        info $info twins $twins tcl [info patchlevel]
}
# Switch the twins on for this session (loading the library if it is not
# yet, even when VMDKIT_NATIVE says off): 1 when they are on.
proc ::vmdkit::native::on {} {
    variable state
    if {$state eq "on"} { return 1 }
    _try 1
}
# Switch them off for this session: the Tcl procedures answer.
proc ::vmdkit::native::off {} {
    variable state; variable kind; variable why; variable tried
    set tried 1
    set state off; set kind off; set why "switched off (vmdkit native off)"
    return 0
}

# --- building ---------------------------------------------------------------

# Build the library for this computer and this Tcl: its path. Tcl 8.6's
# headers are the kit's own copy (vendor/tcl8.6); Tcl 9's are the
# computer's (a tclConfig.sh). When no library was there, the new one is
# loaded (one switched off stays off). Options: -cc (cc, or CC), -config (a tclConfig.sh of
# this Tcl, instead of the kit's copy or the one looked for), -out (a
# folder; VMDKIT_HOME/native), -flags (more compiler flags, a list).
proc ::vmdkit::native::build {args} {
    set call "vmdkit native build"
    set cc cc
    if {[info exists ::env(CC)] && $::env(CC) ne ""} { set cc $::env(CC) }
    set o [::vmdkit::opts NATIVE $call [dict create -cc $cc -config "" -out "" -flags {}] $args]
    if {[catch {llength [dict get $o -flags]}]} { ::vmdkit::fail {NATIVE USAGE} $call "-flags is a list of compiler flags" }
    set cc [dict get $o -cc]
    if {[auto_execok $cc] eq ""} {
        ::vmdkit::fail {NATIVE VALUE} $call "there is no C compiler \"$cc\" here (macOS: xcode-select --install; Debian: apt install gcc libc6-dev; or give -cc)"
    }
    if {[catch {_source_id} id]} { ::vmdkit::fail {NATIVE VALUE} $call "the kit's native source is not complete: $id" }
    lassign [_headers $call [dict get $o -config]] inc stub
    set out [dict get $o -out]
    if {$out eq ""} { set out [_dir] }
    file mkdir $out
    set lib [file join $out [_name $id]]
    set tmp "$lib.[pid].part"
    set root [::vmdkit::root]
    set srcs [lmap rel [_files] { if {![string match lib/native/*.c $rel]} continue; file join $root {*}[split $rel /] }]
    set cmd [list $cc -std=c99 -O2 -fPIC -shared -fvisibility=hidden -ffp-contract=off -fno-fast-math -fno-builtin \
        -Wall -Wextra -DUSE_TCL_STUBS -DVMDKIT_NATIVE_KIT="[::vmdkit::version]" -DVMDKIT_NATIVE_SOURCE="$id" \
        -I[file join $root lib native] {*}$inc {*}[dict get $o -flags] -o $tmp {*}$srcs {*}$stub]
    # (macOS writes the output's name into the library: its own, not the
    # temporary one; elsewhere libm is a library of its own)
    if {$::tcl_platform(os) eq "Darwin"} { lappend cmd -Wl,-install_name,@rpath/[file tail $lib] } else { lappend cmd -lm }
    if {[catch {exec {*}$cmd 2>@1} msg]} {
        catch {file delete -- $tmp}
        ::vmdkit::fail {NATIVE BUILD} $call "the compiler failed: [string trim $msg]"
    }
    file rename -force -- $tmp $lib
    # (loaded now when it was not there; one switched off stays off)
    variable state
    if {$state eq "none"} { variable tried 0; _try }
    return $lib
}
# The compiler's -I flags and the stub library (a file to link, or the
# kit's copy of Tcl's stub source) for this Tcl.
proc ::vmdkit::native::_headers {call conf} {
    set root [::vmdkit::root]
    if {$conf eq "" && [_tcl] eq "8.6"} {
        set v [file join $root vendor tcl8.6]
        return [list [list -I[file join $root lib native stubs] -I$v] [list [file join $v tclStubLib.c]]]
    }
    if {$conf eq ""} { set conf [_find_config] }
    if {$conf eq ""} {
        ::vmdkit::fail {NATIVE VALUE} $call "no headers of Tcl [_tcl] were found (a tclConfig.sh): install them (macOS: brew install tcl-tk; Debian: apt install tcl[_tcl]-dev), or give -config"
    }
    set c [_read_config $conf]
    foreach k {TCL_VERSION TCL_INCLUDE_SPEC TCL_STUB_LIB_PATH} {
        if {![dict exists $c $k]} { ::vmdkit::fail {NATIVE VALUE} $call "$conf has no $k" }
    }
    if {[dict get $c TCL_VERSION] ne [_tcl]} {
        ::vmdkit::fail {NATIVE VALUE} $call "$conf is Tcl [dict get $c TCL_VERSION]'s, not [_tcl]'s (this Tcl's)"
    }
    set inc [dict get $c TCL_INCLUDE_SPEC]
    if {![regexp {^-I\S+$} $inc]} { ::vmdkit::fail {NATIVE VALUE} $call "$conf's TCL_INCLUDE_SPEC is not one -I folder: $inc" }
    set stub [dict get $c TCL_STUB_LIB_PATH]
    if {![file isfile $stub]} { ::vmdkit::fail {NATIVE VALUE} $call "$conf's stub library $stub is not there" }
    list [list $inc] [list $stub]
}
# A tclConfig.sh of this Tcl's version, where the usual installs put one.
proc ::vmdkit::native::_find_config {} {
    set v [_tcl]
    set m [lindex [split $v .] 0]
    set cands {}
    if {[info exists ::env(TCL_CONFIG)] && $::env(TCL_CONFIG) ne ""} { lappend cands $::env(TCL_CONFIG) }
    # (this Tcl's own, when it has its headers: a tclsh, not VMD)
    lappend cands [file join [file dirname [info library]] tclConfig.sh] \
        [file join [file dirname [file dirname [info library]]] tclConfig.sh]
    lappend cands /Library/Frameworks/Tcl.framework/Versions/$v/tclConfig.sh
    if {$m == 8} {
        lappend cands /opt/homebrew/opt/tcl-tk@8/lib/tclConfig.sh /usr/local/opt/tcl-tk@8/lib/tclConfig.sh
    } else {
        lappend cands /opt/homebrew/opt/tcl-tk@$m/lib/tclConfig.sh /opt/homebrew/opt/tcl-tk/lib/tclConfig.sh
        foreach d [lsort -decreasing [glob -nocomplain -types d /opt/homebrew/Cellar/tcl-tk/$v.*]] { lappend cands [file join $d lib tclConfig.sh] }
    }
    lappend cands /usr/lib/tcl$v/tclConfig.sh /usr/lib64/tcl$v/tclConfig.sh /usr/local/lib/tcl$v/tclConfig.sh \
        /usr/lib/x86_64-linux-gnu/tcl$v/tclConfig.sh /usr/lib/aarch64-linux-gnu/tcl$v/tclConfig.sh /usr/local/lib/tclConfig.sh
    foreach f $cands {
        if {![file isfile $f]} continue
        if {[catch {_read_config $f} c] || ![dict exists $c TCL_VERSION] || [dict get $c TCL_VERSION] ne $v} continue
        if {![dict exists $c TCL_STUB_LIB_PATH] || ![file isfile [dict get $c TCL_STUB_LIB_PATH]]} continue
        return $f
    }
    return ""
}
# tclConfig.sh read as data (KEY='value' lines): never run.
proc ::vmdkit::native::_read_config {f} {
    set c [dict create]
    set h [open $f r]
    try {
        while {[gets $h line] >= 0} {
            if {[regexp {^([A-Z0-9_]+)='([^']*)'$} $line - k v]} { dict set c $k $v }
        }
    } finally { close $h }
    return $c
}

# Remove the libraries of the native folder (VMDKIT_HOME/native) that this
# kit, its source and this computer no longer load: built from other
# source or for another kit (-all 1: this one too, for every Tcl). Each is
# known by its name; nothing else is touched. A build's unfinished file
# goes when it is an hour old. Returns the files removed.
proc ::vmdkit::native::clean {args} {
    set call "vmdkit native clean"
    set o [::vmdkit::opts NATIVE $call {-all 0} $args]
    set all [dict get $o -all]
    if {![string is boolean -strict $all]} { ::vmdkit::fail {NATIVE USAGE} $call "-all is 0 or 1, not \"$all\"" }
    set dir [_dir]
    if {![file isdirectory $dir]} { return {} }
    set keep {}
    if {!$all && ![catch {_source_id} id]} {
        set os [string tolower $::tcl_platform(os)]
        set machine [string tolower $::tcl_platform(machine)]
        regsub -all {[^a-z0-9_.]} $os _ os
        regsub -all {[^a-z0-9_.]} $machine _ machine
        set keep "vmdkit_native-[::vmdkit::version]-$id-$os-$machine-tcl"
    }
    set removed {}
    foreach f [lsort [glob -nocomplain -types f -directory $dir *]] {
        set n [file tail $f]
        if {[regexp {^(vmdkit_native-.+)\.[0-9]+\.part$} $n -> base] && [_is_library_name $base]} {
            if {[clock seconds] - [file mtime $f] < 3600} continue
        } elseif {![_is_library_name $n]} {
            continue
        } elseif {$keep ne "" && [string first $keep $n] == 0} {
            continue
        }
        file delete -- $f
        lappend removed $f
    }
    return $removed
}

package provide vmdkit::native 1.9.0
