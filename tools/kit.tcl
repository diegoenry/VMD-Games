# The part of VMDKit this repository carries: what tools/kit_needs.txt names, the kit's
# packages those require, the kit's base and index and its licences. The rest of the
# release is not here (docs/decisions/0003).
#
#   tclsh8.6 tools/kit.tcl trim     after VMDKit's tools/vendor.tcl copy: the files of
#                                   vendor/vmdkit that are not needed are deleted, and
#                                   VENDOR.json lists the ones kept
#   tclsh8.6 tools/kit.tcl check    what is wrong, a line each: a file kept and not
#                                   needed, one needed and not there, a package of the
#                                   kit the code names and the copy has not
#
# No file of the kit is changed: one is kept as the release has it, or not at all, so
# VMDKit's own check of the copy (vmdkit vendor check) still holds. Files are deleted one
# at a time, by name, and only those VENDOR.json lists; a folder only once it is empty.
# Both end with a RESULT line, and exit 1 when something is wrong. tests/t0/rules.tcl
# runs the check, tests/t0/kit.tcl tries both on a small kit.

namespace eval ::vmdgames::kit {
    variable repo [file dirname [file dirname [file normalize [info script]]]]
    # what a copy keeps whatever is needed: the base, the index, the licences
    variable always {LICENSE THIRD_PARTY.md pkgIndex.tcl vmdkit.tcl}
    # folders whose code is not read for the kit's names
    variable skip {.git .superpowers vendor out node_modules}
    # what a computer adds to a folder by itself
    variable litter {.DS_Store Thumbs.db desktop.ini}
    variable again "copy the release again (VMDKit's tools/vendor.tcl copy), then tclsh8.6 tools/kit.tcl trim"
}
if {$::vmdgames::kit::repo ni $::auto_path} { set ::auto_path [linsert $::auto_path 0 $::vmdgames::kit::repo] }
package require vmdkit::vendor

# tools/kit_needs.txt of a project: {name who} for each line.
proc ::vmdgames::kit::needs {project} {
    set f [file join $project tools kit_needs.txt]
    if {![file isfile $f]} { error "there is no tools/kit_needs.txt: it says what is kept of VMDKit" }
    set out {}
    set n 0
    foreach line [split [vmdkit files read_text $f] \n] {
        incr n
        set line [string trim $line]
        if {$line eq "" || [string index $line 0] eq "#"} continue
        if {![regexp {^(\S+)\s+(\S.*)$} $line -> name who]} {
            error "tools/kit_needs.txt:$n: a line is a package or a path of the kit, and who uses it"
        }
        lappend out $name $who
    }
    return $out
}

# The packages a copy's index declares: a dict, name to file (relative to the copy).
proc ::vmdgames::kit::index {copy} {
    set out [dict create]
    set re {^package ifneeded (\S+)\s+\S+\s+\[list source -encoding utf-8 \[file join \$dir ([^\]]+)\]\]}
    foreach {- name parts} [regexp -all -inline -line $re [vmdkit files read_text [file join $copy pkgIndex.tcl]]] {
        dict set out $name [join $parts /]
    }
    return $out
}

# The packages of `names` a file of code requires (a line that is a comment is not read).
proc ::vmdgames::kit::requires {file names} {
    set out {}
    foreach line [split [vmdkit files read_text $file] \n] {
        if {[string index [string trimleft $line] 0] eq "#"} continue
        foreach {- name} [regexp -all -inline {package require\s+(?:-exact\s+)?([A-Za-z0-9_:]+)} $line] {
            if {$name in $names && $name ni $out} { lappend out $name }
        }
    }
    return $out
}

# What a project keeps of its copy: {listed keep problems doc}. listed: the files
# VENDOR.json names; keep: those of them that are needed; problems: a sentence each.
proc ::vmdgames::kit::plan {project} {
    variable always
    variable again
    set copy [file join $project vendor vmdkit]
    set f [file join $copy VENDOR.json]
    if {![file isfile $f]} { error "there is no copy of VMDKit in vendor/vmdkit (VMDKit's tools/vendor.tcl makes one)" }
    set doc [vmdkit json parse [vmdkit files read_text $f]]
    set listed [lmap e [dict get $doc files] { dict get $e path }]
    set index [index $copy]
    set names [dict keys $index]
    set keep {}
    set problems {}
    foreach rel $always { if {$rel in $listed} { lappend keep $rel } }
    set todo {}
    foreach {name who} [needs $project] {
        if {$name in $names} { lappend todo $name; continue }
        if {[string index $name end] eq "/"} {
            set under [lmap rel $listed { if {[string first $name $rel] != 0} continue; set rel }]
        } else {
            set under [lmap rel $listed { if {$rel ne $name} continue; set rel }]
        }
        if {![llength $under]} {
            lappend problems "tools/kit_needs.txt names $name, which the copy has not (a name mistaken, or a file left out before): $again"
        }
        lappend keep {*}$under
    }
    set seen {}
    while {[llength $todo]} {
        set todo [lassign $todo name]
        if {$name in $seen} continue
        lappend seen $name
        set rel [dict get $index $name]
        if {$rel ni $listed || ![file isfile [file join $copy {*}[split $rel /]]]} {
            lappend problems "vendor/vmdkit/$rel ($name) is needed and the copy has not got it: $again"
            continue
        }
        lappend keep $rel
        lappend todo {*}[requires [file join $copy {*}[split $rel /]] $names]
    }
    dict create listed $listed keep [lsort -unique $keep] problems $problems doc $doc
}

# The files of code under a folder (not the copy of the kit, nor what tests leave).
proc ::vmdgames::kit::_code {dir} {
    variable skip
    set out {}
    foreach f [lsort [glob -nocomplain -directory $dir *]] {
        if {[file isdirectory $f]} {
            if {[file tail $f] ni $skip} { lappend out {*}[_code $f] }
        } elseif {[file extension $f] eq ".tcl"} {
            lappend out $f
        }
    }
    return $out
}

# The packages of the kit a project's code names and its copy has not: a sentence for
# each file and package.
proc ::vmdgames::kit::named {project} {
    variable again
    set copy [file join $project vendor vmdkit]
    set gone {}
    dict for {name rel} [index $copy] {
        if {![file isfile [file join $copy {*}[split $rel /]]]} { lappend gone $name }
    }
    set problems {}
    if {![llength $gone]} { return $problems }
    set from [expr {[string length [file normalize $project]] + 1}]
    foreach f [_code [file normalize $project]] {
        set n 0
        set told {}
        foreach line [split [vmdkit files read_text $f] \n] {
            incr n
            if {[string index [string trimleft $line] 0] eq "#"} continue
            foreach {- short} [regexp -all -inline {(?:^|[^A-Za-z0-9_:])(?:::)?vmdkit(?:::|[ \t]+)([a-z][a-z0-9_]*)} $line] {
                set name vmdkit::$short
                if {$name ni $gone || $name in $told} continue
                lappend told $name
                lappend problems "[string range $f $from end]:$n uses $name, which the copy has not: name it in tools/kit_needs.txt, $again"
            }
        }
    }
    return $problems
}

# What is wrong with what a project carries of the kit, a sentence each; nothing when
# its copy holds what is needed and no more, and its code names nothing left out.
proc ::vmdgames::kit::check {project} {
    if {[catch {plan $project} p]} { return [list $p] }
    set problems [dict get $p problems]
    set extra [lmap rel [dict get $p listed] { if {$rel in [dict get $p keep]} continue; set rel }]
    if {[llength $extra] > 3} {
        lappend problems "[llength $extra] files of vendor/vmdkit are not needed ([join [lrange $extra 0 2] {, }], …): tclsh8.6 tools/kit.tcl trim takes them out"
    } else {
        foreach rel $extra { lappend problems "vendor/vmdkit/$rel is not needed: tclsh8.6 tools/kit.tcl trim takes it out" }
    }
    lappend problems {*}[named $project]
    return $problems
}

# What a folder holds, by name (not . and ..).
proc ::vmdgames::kit::_entries {dir} {
    lmap f [glob -nocomplain -tails -directory $dir * .*] { if {$f in {. ..}} continue; set f }
}

# Take out of a project's copy what is not needed, and write VENDOR.json for what is
# left: {kept removed release}. Nothing is done to a copy that is not the release its
# VENDOR.json names, or when something needed is not there.
proc ::vmdgames::kit::trim {project} {
    variable litter
    set copy [file join $project vendor vmdkit]
    set p [plan $project]
    set wrong [vmdkit vendor check $project]
    if {[llength $wrong]} {
        error "the copy in vendor/vmdkit is not the release its VENDOR.json names ([join $wrong {; }]): put it back as it was (git checkout), or copy the release again"
    }
    if {[llength [dict get $p problems]]} { error [join [dict get $p problems] "; "] }
    set doc [dict get $p doc]
    set keep [dict get $p keep]
    set drop [lmap rel [dict get $p listed] { if {$rel in $keep} continue; set rel }]
    set release [llength [dict get $p listed]]
    if {[dict exists $doc release_files]} { set release [dict get $doc release_files] }

    set lines {}
    foreach e [dict get $doc files] {
        set rel [dict get $e path]
        if {$rel ni $keep} continue
        set bytes [file size [file join $copy {*}[split $rel /]]]
        lappend lines "    \{\"path\": [vmdkit json str $rel], \"bytes\": $bytes, \"sha256\": [vmdkit json str [dict get $e sha256]]\}"
    }
    set json "\{\n  \"format\": [vmdkit json str [dict get $doc format]],\n  \"version\": [dict get $doc version],\n"
    foreach k {vmdkit tag commit} { append json "  \"$k\": [vmdkit json str [dict get $doc $k]],\n" }
    append json "  \"release_files\": $release,\n"
    append json "  \"note\": [vmdkit json str "a part of the release: the files tools/kit_needs.txt names and what they require (tools/kit.tcl)"],\n"
    append json "  \"files\": \[\n[join $lines ,\n]\n  \]\n\}\n"

    set dirs {}
    foreach rel $drop {
        set f [file join $copy {*}[split $rel /]]
        if {[file isfile $f]} { file delete -- $f }
        set d [file dirname $rel]
        while {$d ne "."} { lappend dirs $d; set d [file dirname $d] }
    }
    foreach d [lsort -unique -decreasing $dirs] {
        set dir [file join $copy {*}[file split $d]]
        if {![file isdirectory $dir]} continue
        set in [_entries $dir]
        if {[llength [lmap f $in { if {$f in $litter} continue; set f }]]} continue
        foreach f $in { file delete -- [file join $dir $f] }
        file delete -- $dir
    }
    vmdkit files write_text [file join $copy VENDOR.json] $json -replace 1 -note 0
    set wrong [concat [vmdkit vendor check $project] [check $project]]
    if {[llength $wrong]} { error "after the trim: [join $wrong {; }]" }
    dict create kept [llength $lines] removed [llength $drop] release $release
}

proc ::vmdgames::kit::main {argv} {
    variable repo
    set usage "tclsh8.6 tools/kit.tcl trim | check"
    if {[llength $argv] != 1 || [lindex $argv 0] ni {trim check}} { puts stderr "kit: $usage"; return 2 }
    if {[lindex $argv 0] eq "check"} {
        set problems [check $repo]
        foreach p $problems { puts "PROBLEM $p" }
        puts "RESULT kit=[file join $repo vendor vmdkit] problems=[llength $problems]"
        return [expr {[llength $problems] > 0}]
    }
    if {[catch {trim $repo} r]} {
        puts stderr "kit: $r"
        puts "RESULT kit=[file join $repo vendor vmdkit] problems=1"
        return 1
    }
    puts "VMDKit in vendor/vmdkit: [dict get $r kept] files kept of the release's [dict get $r release], [dict get $r removed] taken out"
    puts "RESULT kit=[file join $repo vendor vmdkit] kept=[dict get $r kept] removed=[dict get $r removed] problems=0"
    return 0
}

if {[info exists ::argv0] && [file normalize $::argv0] eq [file normalize [info script]]} {
    exit [::vmdgames::kit::main $::argv]
}
