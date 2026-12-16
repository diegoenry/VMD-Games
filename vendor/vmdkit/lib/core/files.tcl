# vmdkit::files — files written safely, and known again. A file is written
# whole or not at all (a temporary file beside it, renamed over it), through
# symbolic links, and never over a file the kit did not write unless the
# caller says the user allowed it. What the kit writes is noted in a
# register in its own folder, so that a later session may replace it.
# Stamps tell whether a file changed; SHA-256 digests name its content.
# From the first VMDFlow (Files: home, target, ident, atomic_write, the
# register, stamp, sha256), where these rules were found and tested.
# docs/modules/files.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9

namespace eval ::vmdkit::files {
    variable written ""     ;# the register as read: path -> {mtime size crc by}
    variable written_in ""  ;# the register file it was read from
    variable max_written 5000
    variable digests {}     ;# {dev ino mtime size crc} -> SHA-256, for this session
    variable sha_tool ""    ;# how SHA-256 is made here: {command words}, or tcl
    # below this many bytes, Tcllib's sha256 in Tcl is faster than starting
    # a tool (about 1.4 ms a kB, against 20 to 200 ms a process)
    variable sha_small 65536
    # the tools tried, in order (%F stands for the file; else it goes last)
    variable sha_tools {
        {sha256sum} {gsha256sum} {shasum -a 256} {openssl dgst -sha256 -r} {certutil -hashfile %F SHA256}
    }
    variable listeners {}   ;# token -> command prefix
    variable next 0
    namespace export {[a-z]*}
    namespace ensemble create
}

#---------------------------------------------------------------------------
# Names
#---------------------------------------------------------------------------

# The user's home folder (Tcl 9 has file home; Tcl 8.6 reads ~).
proc ::vmdkit::files::_userhome {} {
    if {![catch {file home} h]} { return $h }
    if {[info exists ::env(HOME)] && $::env(HOME) ne ""} { return [file normalize $::env(HOME)] }
    return [file normalize ~]
}

# The kit's own folder: VMDKIT_HOME, else ~/.vmdkit. Not made here.
proc ::vmdkit::files::home {} {
    if {[info exists ::env(VMDKIT_HOME)] && $::env(VMDKIT_HOME) ne ""} { return [path $::env(VMDKIT_HOME)] }
    file join [_userhome] .vmdkit
}

# The full path a name gives: ~ and ~/... are the home folder; any other
# name starting with ~ is a file's name (Tcl 8.6 would read ~data.csv as
# the folder of a user data.csv); a relative name is taken in -in (the
# current folder by default).
proc ::vmdkit::files::path {name args} {
    set o [::vmdkit::opts FILES "vmdkit files path" {-in ""} $args]
    if {$name eq ""} { ::vmdkit::fail {FILES VALUE} "vmdkit files path" "the name is empty" }
    if {$name eq "~"} {
        set name [_userhome]
    } elseif {[string match {~[/\\]*} $name]} {
        set name [file join [_userhome] [string range $name 2 end]]
    } elseif {[string index $name 0] eq "~"} {
        set name ./$name
    }
    if {[file pathtype $name] ne "absolute"} {
        set in [dict get $o -in]
        if {$in eq ""} { set in [pwd] } else { set in [path $in] }
        set name [file join $in $name]
    }
    return [file normalize $name]
}

# Is a word a file pattern: has it * or ? (the only characters that match
# in glob_path)?
proc ::vmdkit::files::is_pattern {word} { regexp {[*?]} $word }

# The files a pattern matches, sorted (dictionary order), as full paths:
# * and ? match in any part of the path (rep*/smd.log: every rep… folder's
# smd.log), nothing else does ([ ] { } and \ are the names' own), and a
# part starting with ~ is a name's, not a home folder (the pattern's own
# ~/ first is the home folder, as path has it). The last part matches files
# only, the others folders. A relative pattern is taken in -in (the current
# folder by default). None: an empty list. From the first VMDFlow's
# Nodes::_glob_path.
proc ::vmdkit::files::glob_path {pattern args} {
    set o [::vmdkit::opts FILES "vmdkit files glob_path" {-in ""} $args]
    if {$pattern eq ""} { ::vmdkit::fail {FILES VALUE} "vmdkit files glob_path" "the pattern is empty" }
    set full [path $pattern -in [dict get $o -in]]
    set parts [file split $full]
    set bases [list [lindex $parts 0]]
    set n [llength $parts]
    for {set i 1} {$i < $n} {incr i} {
        set part [lindex $parts $i]
        # (Tcl 8.6 splits a part ~name as ./~name)
        if {[string match ./~* $part]} { set part [string range $part 2 end] }
        set last [expr {$i == $n - 1}]
        set type d
        if {$last} { set type f }
        set next {}
        foreach b $bases {
            if {[is_pattern $part]} {
                set pat [string map {\\ \\\\ \[ \\\[ \] \\\] \{ \\\{ \} \\\}} $part]
                if {[string index $pat 0] eq "~"} { set pat \\$pat }
                lappend next {*}[glob -nocomplain -types $type -directory $b -- $pat]
            } else {
                # (./ before it: Tcl 8.6 reads file join $b ~name as a home folder)
                set q [file join $b ./$part]
                if {($last && [file isfile $q]) || (!$last && [file isdirectory $q])} { lappend next $q }
            }
        }
        set bases $next
        if {![llength $bases]} break
    }
    if {$n < 2} { return {} }
    lsort -dictionary [lmap f $bases { file normalize $f }]
}

# The file a name stands for: through symbolic links (a link is written
# through, never replaced by a plain file).
proc ::vmdkit::files::target {f} {
    set f [path $f]
    for {set i 0} {$i < 20} {incr i} {
        if {[catch {file lstat $f st}] || $st(type) ne "link"} break
        if {[catch {file readlink $f} to]} break
        if {[string index $to 0] eq "~"} { set to ./$to }
        if {[catch {file normalize [file join [file dirname $f] $to]} f2]} break
        set f $f2
    }
    return $f
}

# What a file is, for telling whether two names are one file: an existing
# file by its device and inode (hard links, a folder named in other case);
# else its path, case-folded where names usually ignore case (macOS,
# Windows).
proc ::vmdkit::files::ident {f} {
    set t [target $f]
    if {![catch {file stat $t st}] && $st(ino) != 0} { return [list file $st(dev) $st(ino)] }
    if {$::tcl_platform(os) eq "Darwin" || $::tcl_platform(platform) eq "windows"} { return [string tolower $t] }
    return $t
}

#---------------------------------------------------------------------------
# Reading and writing
#---------------------------------------------------------------------------

# Write text to a file: whole or not at all, through links, as UTF-8 with
# \n line ends by default. A file that exists and that the kit did not
# write (or that changed since) is replaced only with -replace 1: say so
# only when the user allowed it. The file is noted in the register
# (-note 0: not), with who wrote it (-by). Returns the file written.
proc ::vmdkit::files::write_text {f text args} {
    set call "vmdkit files write_text"
    set o [::vmdkit::opts FILES $call {-encoding utf-8 -translation lf -replace 0 -note 1 -by ""} $args]
    _check_flags $call $o
    if {[dict get $o -encoding] ni [encoding names]} {
        ::vmdkit::fail {FILES USAGE} $call "there is no encoding \"[dict get $o -encoding]\""
    }
    if {[dict get $o -translation] ni {lf crlf cr auto}} {
        ::vmdkit::fail {FILES USAGE} $call "-translation is lf, crlf, cr or auto, not \"[dict get $o -translation]\""
    }
    set t [_may $call $f [dict get $o -replace]]
    _atomic $call $t $text 0 [dict get $o -encoding] [dict get $o -translation]
    if {[dict get $o -note]} { wrote $t -by [dict get $o -by] }
    return $t
}

# Write bytes to a file, as write_text does text.
proc ::vmdkit::files::write_bytes {f bytes args} {
    set call "vmdkit files write_bytes"
    set o [::vmdkit::opts FILES $call {-replace 0 -note 1 -by ""} $args]
    _check_flags $call $o
    set t [_may $call $f [dict get $o -replace]]
    _atomic $call $t $bytes 1 "" ""
    if {[dict get $o -note]} { wrote $t -by [dict get $o -by] }
    return $t
}

proc ::vmdkit::files::_check_flags {call o} {
    foreach k {-replace -note} {
        if {[dict exists $o $k] && ![string is boolean -strict [dict get $o $k]]} {
            ::vmdkit::fail {FILES USAGE} $call "$k is 0 or 1, not \"[dict get $o $k]\""
        }
    }
}

# The file to write, when it may be written: an EXISTS error naming it
# when it may not.
proc ::vmdkit::files::_may {call f replace} {
    set t [target $f]
    if {[file isdirectory $t]} { ::vmdkit::fail {FILES VALUE} $call "$t is a folder" }
    if {!$replace} {
        set why [may_replace $t]
        if {$why ne ""} { throw [list VMDKIT FILES EXISTS $t] "$call: $why" }
    }
    return $t
}

# Write a file whole or not at all: a temporary file beside it, checked,
# then renamed over it (the old file stays whole when anything fails). Its
# permissions are kept.
proc ::vmdkit::files::_atomic {call f data binary encoding translation} {
    if {[file exists $f] && ![file writable $f]} { ::vmdkit::fail {FILES IO} $call "cannot write $f: it is read-only" }
    set dir [file dirname $f]
    if {![file isdirectory $dir]} { ::vmdkit::fail {FILES IO} $call "cannot write $f: there is no folder $dir" }
    # (the folder must take a new file: the file is replaced by a new one)
    if {![file writable $dir]} { ::vmdkit::fail {FILES IO} $call "cannot write $f: its folder cannot be written" }
    set tmp [file join $dir ".[file tail $f].tmp[pid][clock clicks]"]
    if {[catch {
        set fh [open $tmp w]
        if {$binary} {
            fconfigure $fh -translation binary
        } else {
            fconfigure $fh -encoding $encoding -translation $translation
            # (Tcl 9: text read leniently, a lone surrogate say, written back as it came)
            catch {fconfigure $fh -profile tcl8}
        }
        puts -nonewline $fh $data
        close $fh
        if {$binary && [file size $tmp] != [string length $data]} { error "the file was not written whole (the disk may be full)" }
        if {[file exists $f] && $::tcl_platform(platform) eq "unix"} {
            catch {file attributes $tmp -permissions [file attributes $f -permissions]}
        }
        file rename -force -- $tmp $f
    } err]} {
        catch {close $fh}
        catch {file delete -- $tmp}
        ::vmdkit::fail {FILES IO} $call "cannot write $f: $err"
    }
    return $f
}

# A text file's content, read as UTF-8 by default (in Tcl 9 leniently, as
# Tcl 8 read it), any line ends made \n.
proc ::vmdkit::files::read_text {f args} {
    set call "vmdkit files read_text"
    set o [::vmdkit::opts FILES $call {-encoding utf-8 -translation auto} $args]
    if {[dict get $o -encoding] ni [encoding names]} {
        ::vmdkit::fail {FILES USAGE} $call "there is no encoding \"[dict get $o -encoding]\""
    }
    set t [target $f]
    if {[file isdirectory $t]} { ::vmdkit::fail {FILES VALUE} $call "$t is a folder" }
    if {[catch {
        set fh [open $t r]
        fconfigure $fh -encoding [dict get $o -encoding] -translation [dict get $o -translation]
        catch {fconfigure $fh -profile tcl8}
        set text [::read $fh]
        close $fh
    } err]} {
        catch {close $fh}
        if {![file exists $t]} { ::vmdkit::fail {FILES IO} $call "there is no file $t" }
        ::vmdkit::fail {FILES IO} $call "cannot read $t: $err"
    }
    return $text
}

# A file's bytes.
proc ::vmdkit::files::read_bytes {f} {
    set call "vmdkit files read_bytes"
    set t [target $f]
    if {[file isdirectory $t]} { ::vmdkit::fail {FILES VALUE} $call "$t is a folder" }
    if {[catch {
        set fh [open $t rb]
        set data [::read $fh]
        close $fh
    } err]} {
        catch {close $fh}
        if {![file exists $t]} { ::vmdkit::fail {FILES IO} $call "there is no file $t" }
        ::vmdkit::fail {FILES IO} $call "cannot read $t: $err"
    }
    return $data
}

# What a file is now: {mtime size crc}, crc a CRC-32 of its first and last
# 64 kB (file times are whole seconds: a file written again in the same
# second, to the same size, is told apart by its content); "" when it
# cannot be read.
proc ::vmdkit::files::stamp {f} {
    if {[catch {
        set t [target $f]
        set n [file size $t]
        set fh [open $t rb]
        try {
            set d [::read $fh 65536]
            if {$n > 131072} { seek $fh -65536 end; append d [::read $fh 65536] } else { append d [::read $fh] }
        } finally { close $fh }
        list [file mtime $t] $n [zlib crc32 $d]
    } st]} { return "" }
    return $st
}

#---------------------------------------------------------------------------
# The register of files written
#---------------------------------------------------------------------------

# The register on disk: one Tcl list per line, {path mtime size crc by},
# read as data (never evaluated); lines that are not such lists are
# skipped.
proc ::vmdkit::files::_read_register {} {
    set d [dict create]
    set reg [file join [home] written.list]
    if {[file readable $reg] && ![catch {open $reg r} fh]} {
        # (a register that cannot be read whole: what was read)
        catch {
            fconfigure $fh -encoding utf-8
            catch {fconfigure $fh -profile tcl8}
            while {[gets $fh line] >= 0} {
                if {![string is list $line] || [llength $line] ni {4 5}} continue
                lassign $line f t n c by
                if {[string is wide -strict $t] && [string is wide -strict $n] && [string is wide -strict $c]} {
                    dict set d $f [list $t $n $c $by]
                }
            }
        }
        catch {close $fh}
    }
    return $d
}

# The register as known in this session (read again when VMDKIT_HOME
# names another folder).
proc ::vmdkit::files::_register {} {
    variable written; variable written_in
    set reg [file join [home] written.list]
    if {$written eq "" || $written_in ne $reg} {
        set written [_read_register]
        set written_in $reg
    }
    return $written
}

# Note a file as written by the kit (by -by), as it is now, so that it may
# be replaced later. The register on disk is read again first: another
# session may have added files since. Listeners hear of it.
proc ::vmdkit::files::wrote {f args} {
    variable written; variable max_written
    set o [::vmdkit::opts FILES "vmdkit files wrote" {-by ""} $args]
    set t [target $f]
    set st [stamp $t]
    if {$st eq ""} { ::vmdkit::fail {FILES IO} "vmdkit files wrote" "there is no file $t to note" }
    set written [dict merge [_register] [_read_register]]
    variable written_in [file join [home] written.list]
    dict unset written $t
    dict set written $t [list {*}$st [dict get $o -by]]
    if {[dict size $written] > $max_written} {
        set written [dict remove $written {*}[lrange [dict keys $written] 0 end-$max_written]]
    }
    set text ""
    dict for {k v} $written { append text [list $k {*}$v] \n }
    if {[catch {
        file mkdir [home]
        _atomic "vmdkit files wrote" [file join [home] written.list] $text 0 utf-8 lf
    } err]} {
        ::vmdkit::log warning "VMDKit could not note the file written in its register ($err)"
    }
    _tell wrote $t
    return $t
}

# Did the kit write this file, and is it as the kit left it?
proc ::vmdkit::files::ours {f} {
    set t [target $f]
    set w [_register]
    if {![dict exists $w $t]} { return 0 }
    set st [stamp $t]
    if {$st eq ""} { return 0 }
    expr {$st eq [lrange [dict get $w $t] 0 2]}
}

# May the kit write over this file? "" when yes (it is not there, or the
# kit wrote it and nobody changed it since), else why not, in words for
# the user.
proc ::vmdkit::files::may_replace {f} {
    set t [target $f]
    if {[file isdirectory $t]} { return "$t is a folder" }
    if {![file exists $t] || [ours $t]} { return "" }
    return "[file tail $t] exists and was not written by VMDKit (or was changed since): choose another name, or allow replacing it"
}

#---------------------------------------------------------------------------
# Listeners (the record of a run collects the files written)
#---------------------------------------------------------------------------

# Call cmd with {wrote path} whenever a file is noted. Returns a token for
# unlisten.
proc ::vmdkit::files::listen {cmd} {
    variable listeners; variable next
    if {$cmd eq ""} { ::vmdkit::fail {FILES USAGE} "vmdkit files listen" "give a command prefix" }
    set token files#[incr next]
    dict set listeners $token $cmd
    return $token
}

proc ::vmdkit::files::unlisten {token} {
    variable listeners
    dict unset listeners $token
    return
}

proc ::vmdkit::files::_tell {args} {
    variable listeners
    dict for {token cmd} $listeners {
        if {[catch {{*}$cmd {*}$args} err]} {
            ::vmdkit::log warning "a listener of vmdkit files failed: $err"
        }
    }
}

#---------------------------------------------------------------------------
# SHA-256
#---------------------------------------------------------------------------

# A file's SHA-256 (64 lower-case hex digits), through links. Kept for the
# session by the file's device, inode and stamp: a large trajectory is
# read once.
proc ::vmdkit::files::sha256 {f} {
    variable digests
    set call "vmdkit files sha256"
    set t [target $f]
    if {![file isfile $t]} { ::vmdkit::fail {FILES IO} $call "there is no file $t" }
    if {[catch {file stat $t st} err]} { ::vmdkit::fail {FILES IO} $call "cannot read $t: $err" }
    set id [list $st(dev) $st(ino) {*}[stamp $t]]
    if {[dict exists $digests $id]} { return [dict get $digests $id] }
    set how [sha256_tool -command 1]
    variable sha_small
    if {$how ne "tcl" && $st(size) < $sha_small && ![catch {package require sha256}]} { set how tcl }
    if {[catch {
        if {$how eq "tcl"} {
            set d [::sha2::sha256 -hex -file $t]
        } else {
            set d [_sha_run $how $t]
        }
    } err]} { ::vmdkit::fail {FILES IO} $call "cannot read $t: $err" }
    set d [string tolower $d]
    dict set digests $id $d
    return $d
}

# The SHA-256 of many files, in their order, as sha256 gives each: those
# not known yet are hashed by one run of the tool (sha256sum or shasum, a
# few hundred files a run) rather than one at a time (in Tcl, 1.4 ms a kB).
proc ::vmdkit::files::sha256_all {fs} {
    variable digests
    set call "vmdkit files sha256_all"
    set ids {}
    set todo [dict create]
    foreach f $fs {
        set t [target $f]
        if {![file isfile $t]} { ::vmdkit::fail {FILES IO} $call "there is no file $t" }
        if {[catch {file stat $t st} err]} { ::vmdkit::fail {FILES IO} $call "cannot read $t: $err" }
        set id [list $st(dev) $st(ino) {*}[stamp $t]]
        lappend ids $id
        # (a name with a line end or a backslash is written escaped: one at a time)
        if {![dict exists $digests $id] && ![regexp {[\n\r\\]} $t]} { dict set todo $id $t }
    }
    set how [sha256_tool -command 1]
    if {[dict size $todo] > 1 && $how ne "tcl" && [file tail [lindex $how 0]] in {sha256sum gsha256sum shasum}} {
        set keys [dict keys $todo]
        for {set i 0} {$i < [llength $keys]} {incr i 200} {
            set part [lrange $keys $i [expr {$i + 199}]]
            set paths [lmap id $part { dict get $todo $id }]
            # a line a file, in their order: the digest, two spaces, the name
            if {[catch {exec {*}$how {*}$paths 2>@1} out]} continue
            set lines [split [string trim $out] \n]
            if {[llength $lines] != [llength $part]} continue
            foreach id $part line $lines {
                if {[regexp {^([0-9a-fA-F]{64}) } $line -> d]} { dict set digests $id [string tolower $d] }
            }
        }
    }
    # the rest, one at a time
    lmap f $fs id $ids {
        if {[dict exists $digests $id]} { dict get $digests $id } else { sha256 $f }
    }
}

# The SHA-256 of text, as UTF-8 (as the kit writes files).
proc ::vmdkit::files::sha256_text {text} {
    set how [sha256_tool -command 1]
    set bytes [encoding convertto utf-8 $text]
    variable sha_small
    if {$how ne "tcl" && [string length $bytes] < $sha_small && ![catch {package require sha256}]} { set how tcl }
    if {$how eq "tcl"} { return [::sha2::sha256 -hex $bytes] }
    set fh [file tempfile tmp]
    try {
        fconfigure $fh -translation binary
        puts -nonewline $fh $bytes
        close $fh
        set d [_sha_run $how $tmp]
    } finally {
        catch {close $fh}
        catch {file delete -- $tmp}
    }
    return [string tolower $d]
}

# How SHA-256 is made here: the first tool of sha_tools that gives FIPS
# 180's digest of "abc" (sha256sum, shasum -a 256, …), else tcl (Tcllib's
# sha256: an installed copy, else the kit's, vendor/tcllib, 1.4 s a MB).
# Texts and files under 64 kB are hashed in Tcl whatever the tool: faster
# than starting it.
# Checked once a session. Returns the tool's name, or its command with
# -command 1.
proc ::vmdkit::files::sha256_tool {args} {
    variable sha_tool; variable sha_tools
    set o [::vmdkit::opts FILES "vmdkit files sha256_tool" {-command 0} $args]
    if {$sha_tool eq ""} {
        set want ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
        set probe ""
        catch {
            set fh [file tempfile probe]
            fconfigure $fh -translation binary
            puts -nonewline $fh abc
            close $fh
        }
        if {$probe ne ""} {
            foreach t $sha_tools {
                set exe [auto_execok [lindex $t 0]]
                if {$exe eq ""} continue
                set cmd [list {*}$exe {*}[lrange $t 1 end]]
                if {![catch {_sha_run $cmd $probe} d] && [string tolower $d] eq $want} { set sha_tool $cmd; break }
            }
            catch {file delete -- $probe}
        }
        if {$sha_tool eq ""} {
            if {[catch {package require sha256} err]} {
                ::vmdkit::fail {FILES STATE} "vmdkit files sha256_tool" "no SHA-256 here: no tool gave it, and Tcllib's sha256 cannot be loaded ($err)"
            }
            if {[::sha2::sha256 -hex abc] ne $want} {
                ::vmdkit::fail {FILES STATE} "vmdkit files sha256_tool" "Tcllib's sha256 gives a wrong digest for \"abc\""
            }
            set sha_tool tcl
        }
    }
    if {[dict get $o -command] || $sha_tool eq "tcl"} { return $sha_tool }
    join [lmap w $sha_tool { if {$w eq "%F"} continue; file tail $w }] " "
}

# Run a SHA-256 tool on a file: its 64 hex digits (certutil may space them).
proc ::vmdkit::files::_sha_run {cmd f} {
    if {"%F" in $cmd} { set cmd [lmap w $cmd { if {$w eq "%F"} { set f } else { set w } }] } else { lappend cmd $f }
    set out [exec {*}$cmd 2>@1]
    if {[regexp {(?:^|[^0-9A-Fa-f])([0-9A-Fa-f]{64})(?:[^0-9A-Fa-f]|$)} $out -> d]} { return $d }
    foreach line [split $out \n] {
        set l [string map {" " ""} [string trim $line]]
        if {[regexp {^[0-9A-Fa-f]{64}$} $l]} { return $l }
    }
    error "[lindex $cmd 0] gave no SHA-256"
}

# Show a file or a folder in the system's viewer (the Finder, a file
# manager, Explorer): a folder opened, a file shown in its folder. Run with
# arguments, never through a shell, not waited for. -dry 1: the command
# only, nothing run (tests, which must not open windows). Returns the
# command (since 0.9.0).
proc ::vmdkit::files::reveal {f args} {
    set call "vmdkit files reveal"
    set o [::vmdkit::opts FILES $call {-dry 0} $args]
    if {![string is boolean -strict [dict get $o -dry]]} { ::vmdkit::fail {FILES USAGE} $call "-dry is 0 or 1, not \"[dict get $o -dry]\"" }
    set t [target $f]
    if {![file exists $t]} { ::vmdkit::fail {FILES IO} $call "there is no file or folder $t" }
    set t [file normalize $t]
    set dir [file isdirectory $t]
    if {$::tcl_platform(platform) eq "windows"} {
        if {$dir} { set cmd [list explorer [file nativename $t]] } else { set cmd [list explorer /select,[file nativename $t]] }
    } elseif {$::tcl_platform(os) eq "Darwin"} {
        if {$dir} { set cmd [list open $t] } else { set cmd [list open -R $t] }
    } else {
        if {$dir} { set cmd [list xdg-open $t] } else { set cmd [list xdg-open [file dirname $t]] }
    }
    if {[string is true -strict [dict get $o -dry]]} { return $cmd }
    set prog [auto_execok [lindex $cmd 0]]
    if {$prog eq ""} { ::vmdkit::fail {FILES STATE} $call "there is no [lindex $cmd 0] here to show $t" }
    if {[catch {exec {*}$prog {*}[lrange $cmd 1 end] << "" &} err]} { ::vmdkit::fail {FILES IO} $call "[lindex $cmd 0] did not start: $err" }
    return $cmd
}

# A web link opened in the system's browser (since 0.9.1): http or https
# only, one word, run with arguments and never through a shell (macOS
# open, Linux xdg-open, Windows' URL handler through rundll32), not waited
# for. -dry 1: only the command (tests). Returns the command.
proc ::vmdkit::files::open_url {url args} {
    set call "vmdkit files open_url"
    set o [::vmdkit::opts FILES $call {-dry 0} $args]
    if {![string is boolean -strict [dict get $o -dry]]} { ::vmdkit::fail {FILES USAGE} $call "-dry is 0 or 1, not \"[dict get $o -dry]\"" }
    if {![regexp {^https?://[^\s"'<>]+$} $url]} { ::vmdkit::fail {FILES VALUE} $call "a link is http:// or https:// and has no spaces or quotes, not \"$url\"" }
    if {$::tcl_platform(platform) eq "windows"} {
        set cmd [list rundll32 url.dll,FileProtocolHandler $url]
    } elseif {$::tcl_platform(os) eq "Darwin"} {
        set cmd [list open $url]
    } else {
        set cmd [list xdg-open $url]
    }
    if {[string is true -strict [dict get $o -dry]]} { return $cmd }
    set prog [auto_execok [lindex $cmd 0]]
    if {$prog eq ""} { ::vmdkit::fail {FILES STATE} $call "there is no [lindex $cmd 0] here to open $url" }
    if {[catch {exec {*}$prog {*}[lrange $cmd 1 end] << "" &} err]} { ::vmdkit::fail {FILES IO} $call "[lindex $cmd 0] did not start: $err" }
    return $cmd
}

package provide vmdkit::files 1.9.0
