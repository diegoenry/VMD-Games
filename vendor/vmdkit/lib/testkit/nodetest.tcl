# vmdkit::nodetest — a node checked. V0, the contract, is checked here the
# same way for every node: its folder, its spec and sample read as data,
# its code's rules, its page, its references' provenance, its sample run
# and compared with what it should give, its example, VMD left as found,
# refusals in its own words (an empty selection, frames past the end, one
# frame), a stop, a set of molecules, changes recorded and put back. V1 to
# V3 are its own tests (tests/v<k>_*.tcl), each run as a suite inside the
# check, VMD left as found after each. The helpers its tests use are here
# too (molecules made and deleted after the file, references read with
# their provenance checked, tables compared). tools/check_node.tcl runs it;
# docs/nodes.md is the contract. docs/modules/nodetest.md describes the
# commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::json 1.9
package require vmdkit::files 1.9
package require vmdkit::table 1.9
package require vmdkit::spec 1.9
package require vmdkit::vmd 1.9
package require vmdkit::node 1.9
package require vmdkit::testkit 1.9
package require vmdkit::sandbox 1.9
package require vmdkit::lint 1.9

namespace eval ::vmdkit::nodetest {
    variable last_outdir ""  ;# the output folder of the last run of a node's sample
    # the node's folder being checked, for the helpers its tests call
    variable folder ""
    # molecules a test made (new_molecule, load_molecule): deleted after its file
    variable made {}
    # the checks of the report being made: {level name ok message} each
    variable checks {}
    variable scratch_root ""
    namespace export {[a-z]*}
    namespace ensemble create
}

proc ::vmdkit::nodetest::_c {level name ok {message ""}} {
    variable checks
    if {$ok eq "skip"} {
        lappend checks [list $level $name skip $message]
    } elseif {$ok} {
        lappend checks [list $level $name 1 ""]
    } else {
        lappend checks [list $level $name 0 $message]
    }
}
proc ::vmdkit::nodetest::_vmd_version {} {
    if {[info commands ::vmdinfo] eq "" || [catch {::vmdinfo version} v]} { return "" }
    return $v
}
proc ::vmdkit::nodetest::_vmd {} { expr {[::vmdkit::vmd::available] && [info commands ::vmdinfo] ne ""} }

#---------------------------------------------------------------------------
# The check
#---------------------------------------------------------------------------

# Check a node's folder: V0 (the contract) and its tests (-levels, by
# default V0 to V3). -rules: the host's rules for its spec (vmdkit spec
# parse). Returns a report: {node folder levels checks tests kit tcl vmd
# date}; checks {level name ok message} each (ok 1, 0 or skip); tests
# {level file pass fail skip error} each; levels the ones reached.
proc ::vmdkit::nodetest::check {path args} {
    set call "vmdkit nodetest check"
    variable checks {}
    variable folder
    set o [::vmdkit::opts NODETEST $call {-rules {} -levels {V0 V1 V2 V3}} $args]
    foreach l [dict get $o -levels] {
        if {$l ni {V0 V1 V2 V3}} { ::vmdkit::fail {NODETEST USAGE} $call "-levels are V0, V1, V2 and V3, not \"$l\"" }
    }
    set d [file normalize [::vmdkit::files::path $path]]
    if {![file isdirectory $d]} { ::vmdkit::fail {NODETEST IO} $call "there is no folder $d" }
    set rules [dict get $o -rules]
    set name [file tail $d]
    set folder $d
    set tests {}
    # (a node the check adds is removed after it; one added before stays)
    set had [expr {$name in [::vmdkit::node::names] && [dict get [::vmdkit::node::about $name] folder] eq $d}]
    _v0 $d $name $rules
    # (a node that takes molecules: its tests need VMD too)
    set novmd [expr {![_vmd] && $name in [::vmdkit::node::names] && [_takes_molecules [::vmdkit::node::spec $name]]}]
    foreach lv {1 2 3} {
        if {"V$lv" ni [dict get $o -levels]} continue
        foreach f [lsort [glob -nocomplain -tails -directory [file join $d tests] v${lv}_*.tcl]] {
            if {$novmd} {
                _c V$lv "tests/$f passes" skip "it takes molecules: run tools/check_node.tcl in VMD"
                continue
            }
            lappend tests [_run_test V$lv $d tests/$f]
        }
    }
    foreach t $tests {
        lassign [dict values $t] lv f p fl sk er
        set ok [expr {$fl == 0 && $sk == 0 && $er eq "" && $p > 0}]
        set why $er
        if {$why eq "" && $fl} { set why "$fl of [expr {$p + $fl + $sk}] checks failed" }
        if {$why eq "" && $sk} { set why "$sk checks skipped" }
        if {$why eq "" && !$p} { set why "it made no check" }
        _c $lv "$f passes ($p checks)" $ok $why
    }
    # the levels reached: V0 when every check of it passed; a level above
    # when V0 is, and its tests are there and all pass
    set levels {}
    set v0 [lmap c $checks { if {[lindex $c 0] ne "V0"} continue; lindex $c 2 }]
    if {[llength $v0] && [lsearch -exact $v0 0] < 0 && [lsearch -exact $v0 skip] < 0} {
        lappend levels V0
        foreach lv {V1 V2 V3} {
            set mine [lmap c $checks { if {[lindex $c 0] ne $lv} continue; lindex $c 2 }]
            if {[llength $mine] && [lsearch -exact $mine 0] < 0 && [lsearch -exact $mine skip] < 0} { lappend levels $lv }
        }
    }
    set version ""
    if {$name in [::vmdkit::node::names]} {
        set version [dict get [::vmdkit::node::spec $name] version]
        if {!$had && [dict get [::vmdkit::node::about $name] folder] eq $d} { ::vmdkit::node::remove $name }
    }
    set folder ""
    dict create node $name version $version folder $d levels $levels checks $checks tests $tests kit [::vmdkit::version] \
        tcl [info patchlevel] vmd [_vmd_version] date [clock format [clock seconds] -format %Y-%m-%dT%H:%M:%SZ -gmt 1] \
        kit_build [::vmdkit::node::kit_build]
}

# V0: what every node keeps.
proc ::vmdkit::nodetest::_v0 {d name rules} {
    _c V0 "its folder is named like a node ($name)" [::vmdkit::node::_is_name $name] "a lowercase letter, then lowercase letters, digits or _ (at most 32)"
    foreach f {node.spec node.tcl README.md sample/sample.spec example.tcl} {
        _c V0 "its folder has $f" [file isfile [file join $d $f]] "there is no $f ([lindex [dict get $::vmdkit::node::layout $f] 1])"
    }
    if {[catch {::vmdkit::node::lint $d -rules $rules} probs]} { set probs [list $probs] }
    _c V0 "node.spec and sample/sample.spec read as data, with no problem" [expr {![llength $probs]}] [join $probs "; "]
    if {[catch {::vmdkit::lint::node_code $d} lp]} { set lp [list $lp] }
    _c V0 "its code writes nothing to stdout and puts no data through expr's ?: (T-EXPR1)" [expr {![llength $lp]}] [join $lp "; "]
    set added [expr {![catch {::vmdkit::node::add $d -rules $rules} err]}]
    _c V0 "its code loads in its namespace, and changes nothing else" $added [::vmdkit::node::_unprefix "vmdkit node add" $err]
    # the page
    set readme [file join $d README.md]
    if {[file isfile $readme] && ![catch {::vmdkit::node::page $d} want]} {
        set have [::vmdkit::node::_page_part [::vmdkit::files::read_text $readme]]
        set why "README.md has no part made from the folder: tools/check_node.tcl -page write"
        if {$have ne ""} { set why "README.md's part is not as node.spec, sample/ and tests/ make it now: tools/check_node.tcl -page write" }
        _c V0 "its page (README.md) is as its folder makes it" [expr {$have eq $want}] $why
    }
    # the references
    foreach f [lsort [glob -nocomplain -tails -directory [file join $d reference] *.json]] {
        set why [_provenance $d reference/$f]
        _c V0 "reference/$f was made by its script as it is now (provenance)" [expr {$why eq ""}] $why
    }
    if {!$added} {
        _c V0 "its sample, example and contract are run" 0 "its code does not load"
        return
    }
    set s [::vmdkit::node::spec $name]
    if {[_takes_molecules $s] && ![_vmd]} {
        _c V0 "its sample, example and contract are run" skip "it takes molecules: run tools/check_node.tcl in VMD"
        return
    }
    if {[catch {::vmdkit::node::_sample "vmdkit nodetest check" $d $s} sm]} {
        _c V0 "its sample, example and contract are run" 0 [::vmdkit::node::_unprefix "vmdkit nodetest check" $sm]
        return
    }
    if {[catch {_contract $d $name $s $sm} err]} {
        _c V0 "the contract's checks ran to their end" 0 "they stopped at an error: $err"
    }
    _example $d
}

proc ::vmdkit::nodetest::_takes_molecules {s} {
    foreach ip [dict get $s inputs] { if {[dict get $ip kind] in {mol sel}} { return 1 } }
    return 0
}

# "" when a reference file names its script, and the script is as it was
# when it made the file; else why not.
proc ::vmdkit::nodetest::_provenance {d rel} {
    if {[catch {::vmdkit::json::parse [::vmdkit::files::read_text [file join $d $rel]]} ref]} { return "it is not JSON: [::vmdkit::node::_unprefix {vmdkit json parse} $ref]" }
    foreach k {made_by script_sha256 date} {
        if {[catch {dict get $ref $k}]} { return "it does not say $k (a reference names the script that made it, its SHA-256 and the date)" }
    }
    set script [file join $d [dict get $ref made_by]]
    if {![file isfile $script]} { return "its script, [dict get $ref made_by], is not in the node's folder" }
    if {[::vmdkit::files::sha256 $script] ne [dict get $ref script_sha256]} {
        return "[dict get $ref made_by] changed since it made the file: run it again"
    }
    return ""
}

# The molecules a node made its own deleted: a node that loads molecules
# (Load files) leaves them on purpose, owned under its run's id (vmdkit vmd
# own; the node's name in the checks) and their members'. VMD is compared
# without them; a molecule loaded and not owned is left, and found.
proc ::vmdkit::nodetest::_tidy {name} {
    if {![_vmd]} return
    catch {::vmdkit::vmd::remove_owned -key $name}
}

# VMD's state as a value ("" outside VMD), and its differences in words.
proc ::vmdkit::nodetest::_state {{mols all}} {
    if {![_vmd]} { return "" }
    ::vmdkit::sandbox::state -molecules $mols
}
proc ::vmdkit::nodetest::_diff {a b} {
    if {$a eq "" || $b eq ""} { return {} }
    lmap x [::vmdkit::sandbox::diff $a $b] { lindex $x 1 }
}

# The sample's molecules loaded (their views as they were), its inputs made.
# Returns {inputs mols}.
proc ::vmdkit::nodetest::_sample_inputs {sm {suffix ""}} {
    set mols [dict create]
    try {
        dict for {mn files} [dict get $sm molecules] {
            lassign $files st co
            set m [::vmdkit::vmd::load_molecule $st -coordinates $co -views keep]
            dict set mols $mn $m
            catch {::mol rename $m $mn$suffix}
        }
        set in [dict create]
        dict for {port v} [dict get $sm inputs] {
            switch -- [dict get $v kind] {
                sel { dict set in $port [::vmdkit::node::atoms_value [dict get $mols [dict get $v molecule]] [dict get $v text] -at [dict get $v at]] }
                "mol" { dict set in $port [::vmdkit::node::molecule_value [dict get $mols [dict get $v molecule]]] }
                table { dict set in $port [::vmdkit::table::read_file [dict get $v file]] }
            }
        }
    } on error {msg opts} {
        _delete [dict values $mols]
        return -options $opts $msg
    }
    list $in $mols
}
proc ::vmdkit::nodetest::_delete {mols} {
    foreach m $mols { if {[::vmdkit::vmd::exists $m]} { catch {::mol delete $m} } }
    if {[::vmdkit::vmd::available]} { catch {::vmdkit::vmd::prune} }
}
# A run of the node on its sample's inputs; an error comes out as it is.
proc ::vmdkit::nodetest::_run {d name sm in args} {
    variable scratch_root; variable last_outdir
    set last_outdir [scratch]
    ::vmdkit::node::run $name -in $in -params [dict get $sm params] -frames [dict get $sm frames] \
        -folder [file join $d sample] -outdir $last_outdir {*}$args
}
# A value on a port as a table, for comparing it with the one expected: a
# table as it is; a molecule its frames and atoms; atoms the atoms it holds
# (index, name, resname, resid, chain), as selected at its frame; a set,
# each member's rows after a column system.
proc ::vmdkit::nodetest::as_table {v} {
    if {[::vmdkit::table::is $v]} { return $v }
    set call "vmdkit nodetest as_table"
    if {[catch {dict get $v kind} kind]} { ::vmdkit::fail {NODETEST VALUE} $call "not a value of a port (a table, a molecule, atoms)" }
    switch -- $kind {
        "mol" { return [::vmdkit::table::from_rows {frames atoms} [list [list [dict get $v frames] [dict get $v atoms]]]] }
        sel {
            set rows {}
            ::vmdkit::vmd::scope {
                set s [::vmdkit::vmd::sel [dict get $v molid] [dict get $v text] -frame [dict get $v at]]
                foreach a [$s get {index name resname resid chain}] { lappend rows $a }
            }
            return [::vmdkit::table::from_rows {index name resname resid chain} $rows]
        }
        set {
            set ts [lmap it [dict get $v items] { as_table $it }]
            return [::vmdkit::table::stack system [dict get $v labels] $ts]
        }
    }
    ::vmdkit::fail {NODETEST VALUE} $call "a value of kind $kind is not compared"
}

# What an expect statement compares: the output's table, or the table in
# the file the run wrote for an outfile parameter (in its output folder).
proc ::vmdkit::nodetest::_expected {name sm r port ex} {
    variable last_outdir
    if {![dict exists $ex what] || [dict get $ex what] eq "output"} { return [as_table [dict get $r outputs $port]] }
    set v [dict get [::vmdkit::spec::defaults [::vmdkit::node::spec $name]] $port]
    if {[dict exists $sm params $port]} { set v [dict get $sm params $port] }
    set f [::vmdkit::files::path $v -in $last_outdir]
    if {![file isfile $f]} { throw {VMDKIT NODETEST STATE} "it wrote no $v (its parameter $port)" }
    ::vmdkit::table::read_file $f
}
# A picture file read: {format width height} (ppm, tga, bmp or png), or an
# error that says why it is not a whole picture (none written, cut short,
# not of its format, empty). Its pixels are not read.
proc ::vmdkit::nodetest::picture {f} {
    set call "vmdkit nodetest picture"
    set f [::vmdkit::files::path $f]
    if {![file isfile $f] || [file size $f] == 0} { ::vmdkit::fail {NODETEST VALUE} $call "no picture was written ([file tail $f])" }
    set size [file size $f]
    set fh [open $f rb]
    try {
        set head [read $fh 64]
        set tail ""
        if {$size >= 12} { seek $fh -12 end; set tail [read $fh 12] }
    } finally { close $fh }
    set ext [string tolower [file extension $f]]
    set bad [list ::apply {{call f why} { ::vmdkit::fail {NODETEST VALUE} $call "[file tail $f]: $why" }}]
    switch -- $ext {
        .ppm {
            if {![regexp {^P6\s+(?:#[^\n]*\n\s*)*([0-9]+)\s+([0-9]+)\s+([0-9]+)\s} $head all w h mx]} { {*}$bad $call $f "not a PPM picture (P6)" }
            set bytes 3
            if {$mx > 255} { set bytes 6 }
            set need [expr {[string length $all] + $w * $h * $bytes}]
            if {$w > 0 && $h > 0 && $size < $need} { {*}$bad $call $f "the picture was not written whole ($size of $need bytes)" }
            set fmt ppm
        }
        .tga {
            if {[string length $head] < 18} { {*}$bad $call $f "not a TGA picture" }
            binary scan $head @2c@12s@14s@16c type w h bits
            set w [expr {$w & 0xffff}]; set h [expr {$h & 0xffff}]; set bits [expr {$bits & 0xff}]
            if {$type == 2 && $size < 18 + $w * $h * ($bits / 8)} { {*}$bad $call $f "the picture was not written whole" }
            set fmt tga
        }
        .bmp {
            if {[string length $head] < 26 || [string range $head 0 1] ne "BM"} { {*}$bad $call $f "not a BMP picture" }
            binary scan $head @2i@18i@22i need w h
            set h [expr {abs($h)}]
            if {$need > 0 && $size < $need} { {*}$bad $call $f "the picture was not written whole ($size of $need bytes)" }
            set fmt bmp
        }
        .png {
            if {[string range $head 0 7] ne "\x89PNG\r\n\x1a\n" || [string range $head 12 15] ne "IHDR"} { {*}$bad $call $f "not a PNG picture" }
            binary scan $head @16I@20I w h
            if {[string range $tail 4 7] ne "IEND"} { {*}$bad $call $f "the picture was not written whole (no IEND at its end)" }
            set fmt png
        }
        default { ::vmdkit::fail {NODETEST VALUE} $call "[file tail $f]: a picture is .ppm, .tga, .bmp or .png" }
    }
    if {$w <= 0 || $h <= 0} { {*}$bad $call $f "an empty picture (${w}×${h})" }
    list $fmt $w $h
}
# "" when the picture a sample's picture statement names is whole and of
# its size, else why not.
proc ::vmdkit::nodetest::_picture_problem {name sm port pc} {
    variable last_outdir
    set v [dict get [::vmdkit::spec::defaults [::vmdkit::node::spec $name]] $port]
    if {[dict exists $sm params $port]} { set v [dict get $sm params $port] }
    if {$v eq ""} { return "its parameter $port names no file" }
    set f [::vmdkit::files::path $v -in $last_outdir]
    if {![file isfile $f]} { return "it wrote no $v (its parameter $port)" }
    if {[catch {picture $f} got]} { return [regsub {^vmdkit nodetest picture: } $got {}] }
    lassign $got fmt w h
    set want [dict get $pc size]
    if {[llength $want] && [list $w $h] ne $want} { return "a picture of ${w}×$h pixels, not [join $want ×]" }
    return ""
}

# "" when an error is a refusal in the node's own words (or the kit's);
# else why not: Tcl's own errors (a variable not set, a division by zero,
# a command not there) say the node did not foresee its input.
proc ::vmdkit::nodetest::_own_words {opts msg} {
    set ec [dict get $opts -errorcode]
    if {[lindex $ec 0] in {TCL ARITH POSIX}} { return "it fails with Tcl's own error ([lrange $ec 0 1]): $msg" }
    if {[string match "*can't read*" $msg] || [string match "*invalid command name*" $msg] || [string match "*divide by zero*" $msg]} {
        return "it fails with Tcl's own error: $msg"
    }
    return ""
}

# "" when no table of a run's outputs holds a number that is not finite
# (nan, inf: a value not known is an empty cell), else where one is.
proc ::vmdkit::nodetest::_unfinite {r} {
    dict for {port v} [dict get $r outputs] {
        if {![::vmdkit::table::is $v]} continue
        foreach c [::vmdkit::table::columns $v] {
            set i 0
            foreach x [::vmdkit::table::column $v $c] {
                set bad 0
                if {[::vmdkit::num::_pure $x] eq "double"} {
                    if {$x != $x || abs($x) == Inf} { set bad 1 }
                } elseif {[string tolower [string trim $x " +-"]] in {nan inf infinity}} {
                    set bad 1
                }
                if {$bad} { return "its output $port holds $x at row $i, column $c (a value not known is an empty cell)" }
                incr i
            }
        }
    }
    return ""
}

# The contract, run on the sample: its outputs as expected, VMD left as
# found, refusals, a stop, a set, changes put back. The sample's molecules
# are deleted whatever happens.
proc ::vmdkit::nodetest::_contract {d name s sm} {
    set state0 [_state]
    lassign [_sample_inputs $sm] in mols
    set ms [dict values $mols]
    try {
        _contract_runs $d $name $s $sm $in $mols
    } finally {
        if {[dict get $s changes]} { catch {::vmdkit::vmd::putback -by $name -mols $ms} }
        _delete $ms
        _tidy $name
    }
    set why [_diff $state0 [_state]]
    _c V0 "its checks leave VMD as they found it (its molecules deleted)" [expr {![llength $why]}] [join $why "; "]
}
proc ::vmdkit::nodetest::_contract_runs {d name s sm in mols} {
    set changes [dict get $s changes]
    set ms [dict values $mols]
    set state1 [_state $ms]
    # the sample, run
    set ran [expr {![catch {_run $d $name $sm $in} r opts]}]
    _c V0 "its sample runs" $ran $r
    if {$ran} {
        set why [_unfinite $r]
        _c V0 "its sample's outputs hold finite numbers only" [expr {$why eq ""}] $why
        dict for {port ex} [dict get $sm expect] {
            set f [dict get $ex file]
            if {![file isfile $f]} {
                _c V0 "its sample gives $port as expected" 0 "there is no [::vmdkit::node::_rel $d $f]: tools/check_node.tcl -sample write"
                continue
            }
            if {[catch {_expected $name $sm $r $port $ex} got]} {
                set why $got
            } else {
                set why [_tables_differ $got [::vmdkit::table::read_file $f] [dict get $ex rtol] [dict get $ex atol]]
            }
            _c V0 "its sample gives $port as expected ([::vmdkit::node::_rel $d $f])" [expr {$why eq ""}] $why
        }
        dict for {port pc} [dict get $sm pictures] {
            set what "its sample writes $port as a whole picture"
            if {[llength [dict get $pc size]]} { append what " of [join [dict get $pc size] ×] pixels" }
            set why [_picture_problem $name $sm $port $pc]
            _c V0 $what [expr {$why eq ""}] $why
        }
        if {![dict size [dict get $sm expect]] && ![dict size [dict get $sm pictures]]} {
            _c V0 "its sample says the output expected" 0 "sample/sample.spec has no expect statement (nor a picture one)"
        }
        if {$changes} {
            set mine [::vmdkit::vmd::changes -by $name]
            _c V0 "it declares changes, and records those it makes" [llength $mine] "it recorded no change (change ctx molid what undo)"
            ::vmdkit::vmd::putback -by $name -mols $ms
        }
        _tidy $name
        set why [_diff $state1 [_state $ms]]
        if {$changes} { set what "put back leaves VMD as it found it" } else { set what "it leaves VMD as it found it" }
        _c V0 $what [expr {![llength $why]}] [join $why "; "]
    }
    set spec_frames [expr {[dict exists $s params first] && ![dict get $s readframes]}]
    set sels [lmap ip [dict get $s inputs] { if {[dict get $ip kind] ne "sel" || ![dict exists $in [dict get $ip port]]} continue; dict get $ip port }]
    # refusals in its own words
    foreach port $sels {
        set v [dict get $in $port]
        set empty [::vmdkit::node::atoms_value [dict get $v molid] none -at [dict get $v at]]
        _refusal $d $name $sm [dict replace $in $port $empty] $ms $state1 "an empty selection on $port"
    }
    if {$spec_frames && [llength $ms]} {
        _refusal $d $name $sm $in $ms $state1 "frames past the end" -frames {first 1000000 last 1000000 step 1}
    }
    # a stop at its first tick
    set code [catch {_run $d $name $sm $in -progress ::vmdkit::nodetest::_stop_now} r opts]
    if {$code && [lrange [dict get $opts -errorcode] 0 2] eq {VMDKIT NODE CANCEL}} {
        if {$changes} { ::vmdkit::vmd::putback -by $name -mols $ms }
        _tidy $name
        set why [_diff $state1 [_state $ms]]
        _c V0 "a stop at its first tick stops it, and VMD is as it found it" [expr {![llength $why]}] [join $why "; "]
    } elseif {$spec_frames} {
        if {$code} { set w "it failed: $r" } else { set w "it never called tick: a long run could not be stopped, nor show its progress" }
        if {$changes} { catch {::vmdkit::vmd::putback -by $name -mols $ms} }
        _c V0 "a stop at its first tick stops it" 0 $w
    } else {
        if {$changes && !$code} { ::vmdkit::vmd::putback -by $name -mols $ms }
        _c V0 "a stop at its first tick: it ran to its end without one" [expr {!$code}] $r
    }
    # a set of two molecules (or, for a table node, a table of two systems)
    if {![dict get $s whole] && $ran} {
        _set_check $d $name $s $sm $in $mols $state1
    }
}
proc ::vmdkit::nodetest::_stop_now {done total} { throw {VMDKIT NODE CANCEL} "stopped by the check" }

# A run on hostile inputs: a refusal in its own words, or outputs of their
# kinds; VMD as it found it either way.
proc ::vmdkit::nodetest::_refusal {d name sm in ms state1 what args} {
    set code [catch {_run $d $name $sm $in {*}$args} r opts]
    if {$code} { set why [_own_words $opts $r] } else { set why [_unfinite $r] }
    if {[dict get [::vmdkit::node::spec $name] changes]} { ::vmdkit::vmd::putback -by $name -mols $ms }
    _tidy $name
    set left [_diff $state1 [_state $ms]]
    if {$why eq "" && [llength $left]} { set why "it leaves VMD changed: [join $left {; }]" }
    if {$code} { set how "refused in its own words" } else { set how "a whole output" }
    _c V0 "$what: $how" [expr {$why eq ""}] $why
}

# The node given a set: once per member, its tables stacked with a first
# column system, each member's rows those it gives alone.
proc ::vmdkit::nodetest::_set_check {d name s sm in mols state1} {
    set alone [_run $d $name $sm $in]
    set ports [lmap ip [dict get $s inputs] { if {[dict get $ip kind] ni {mol sel} || ![dict exists $in [dict get $ip port]]} continue; dict get $ip port }]
    if {[llength $ports]} {
        lassign [_sample_inputs $sm " (copy)"] in2 mols2
        try {
            set both $in
            foreach port $ports {
                dict set both $port [::vmdkit::node::make_set [list [dict get $in $port] [dict get $in2 $port]] {one two}]
            }
            set code [catch {_run $d $name $sm $both} r opts]
        } finally {
            if {[dict get $s changes]} { catch {::vmdkit::vmd::putback -by $name -mols [concat [dict values $mols] [dict values $mols2]]} }
            _delete [dict values $mols2]
        }
    } else {
        set tports [lmap ip [dict get $s inputs] { if {[dict get $ip kind] ne "table" || ![dict exists $in [dict get $ip port]]} continue; dict get $ip port }]
        if {![llength $tports]} return
        set both $in
        foreach port $tports {
            set t [dict get $in $port]
            dict set both $port [::vmdkit::table::stack system {one two} [list $t $t]]
        }
        set code [catch {_run $d $name $sm $both -alone 1} r opts]
    }
    if {$code} { _c V0 "a set of two: it runs once for each" 0 $r; return }
    set why ""
    dict for {port v} [dict get $alone outputs] {
        if {![::vmdkit::table::is $v]} {
            set got [dict get $r outputs $port]
            if {![::vmdkit::node::is_set $got] || [dict get $got labels] ne {one two}} { set why "$port: not a set of the two members" }
            continue
        }
        set t [dict get $r outputs $port]
        if {[lindex [::vmdkit::table::columns $t] 0] ne "system"} { set why "$port: its first column is not system"; break }
        foreach lab {one two} {
            set w [_tables_differ [::vmdkit::table::only $t system $lab] $v 0 0]
            if {$w ne ""} { set why "$port: system $lab: $w"; break }
        }
        if {$why ne ""} break
    }
    _c V0 "a set of two: it runs once for each, and stacks its tables with a column system" [expr {$why eq ""}] $why
    _tidy $name
    set left [_diff $state1 [_state [dict values $mols]]]
    _c V0 "a set of two: VMD as it found it" [expr {![llength $left]}] [join $left "; "]
}

# The example: example.tcl run at the global level, VMD left as found.
proc ::vmdkit::nodetest::_example {d} {
    set f [file join $d example.tcl]
    if {![file isfile $f]} return
    set before [_state]
    set code [catch {uplevel #0 [list source -encoding utf-8 $f]} err]
    _tidy [file tail $d]
    set why [_diff $before [_state]]
    if {$code} { set why [linsert $why 0 "it fails: $err"] }
    _c V0 "its example runs, and leaves VMD as it found it" [expr {![llength $why]}] [join $why "; "]
}

# "" when two tables have the same columns and rows, numbers within atol +
# rtol·|b| and text alike; else the first difference.
proc ::vmdkit::nodetest::_tables_differ {got want rtol atol} {
    if {![::vmdkit::table::is $got]} { return "it is not a table" }
    if {[::vmdkit::table::columns $got] ne [::vmdkit::table::columns $want]} {
        return "its columns are [join [::vmdkit::table::columns $got] {, }], not [join [::vmdkit::table::columns $want] {, }]"
    }
    set ng [::vmdkit::table::nrows $got]; set nw [::vmdkit::table::nrows $want]
    if {$ng != $nw} { return "it has $ng rows, not $nw" }
    foreach c [::vmdkit::table::columns $want] {
        set i 0
        foreach a [::vmdkit::table::column $got $c] b [::vmdkit::table::column $want $c] {
            if {[::vmdkit::num::isnum $a] && [::vmdkit::num::isnum $b]} {
                if {![::vmdkit::num::isclose [::vmdkit::num::dec $a] [::vmdkit::num::dec $b] -rtol $rtol -atol $atol]} {
                    return "row $i, $c: [::vmdkit::num::full [::vmdkit::num::dec $a]], not [::vmdkit::num::full [::vmdkit::num::dec $b]]"
                }
            } elseif {$a ne $b} {
                return "row $i, $c: \"$a\", not \"$b\""
            }
            incr i
        }
    }
    return ""
}

# A node's test file, run as a suite inside the check: its own verdict
# file, the suite going on kept and put back; the molecules it made
# deleted, then VMD as it found it.
proc ::vmdkit::nodetest::_run_test {level d rel} {
    variable made {}
    set f [file join $d $rel]
    set verdict [file join [scratch] [file rootname [file tail $rel]].verdict]
    set saved [::vmdkit::testkit::_save]
    set had [info exists ::env(VMDKIT_VERDICT)]
    if {$had} { set was $::env(VMDKIT_VERDICT) }
    set ::env(VMDKIT_VERDICT) $verdict
    set before [_state]
    set code [catch {uplevel #0 [list source -encoding utf-8 $f]} err]
    set counts [::vmdkit::testkit::counts]
    if {$had} { set ::env(VMDKIT_VERDICT) $was } else { unset ::env(VMDKIT_VERDICT) }
    ::vmdkit::testkit::_restore $saved
    _delete $made
    set made {}
    _tidy [file tail $d]
    set error ""
    if {$code} { set error "it raised an error: [string trim $err]" } elseif {![file isfile $verdict]} { set error "it did not end with testkit done" }
    set left [_diff $before [_state]]
    if {$error eq "" && [llength $left]} { set error "it leaves VMD changed: [join $left {; }]" }
    dict create level $level file $rel pass [dict get $counts pass] fail [dict get $counts fail] skip [dict get $counts skip] error $error
}

#---------------------------------------------------------------------------
# The report
#---------------------------------------------------------------------------

# Count a report's checks in the suite going on: a pass for each that
# passed, a failure (with why) for each that did not, a skip for each not
# made. Returns the levels reached.
proc ::vmdkit::nodetest::report {r} {
    foreach c [dict get $r checks] {
        lassign $c level name ok why
        if {$ok eq "skip"} {
            ::vmdkit::testkit::skip "$level $name" $why
        } elseif {$ok} {
            ::vmdkit::testkit::check "$level $name" 1
        } else {
            ::vmdkit::testkit::check "$level $name: $why" 0
        }
    }
    dict get $r levels
}
# A report in a few lines, for people.
proc ::vmdkit::nodetest::summary {r} {
    set lv [dict get $r levels]
    if {[llength $lv]} { set reached "reaches [join $lv {, }]" } else { set reached "reaches no level" }
    set with "VMDKit [dict get $r kit], Tcl [dict get $r tcl]"
    if {[dict get $r vmd] ne ""} { append with ", VMD [dict get $r vmd]" }
    set out [list "[dict get $r node] $reached ($with)"]
    foreach level {V0 V1 V2 V3} {
        set mine [lmap c [dict get $r checks] { if {[lindex $c 0] ne $level} continue; set c }]
        if {![llength $mine]} continue
        set pass [llength [lmap c $mine { if {[lindex $c 2] ne 1} continue; set c }]]
        lappend out "  $level: $pass of [llength $mine] checks pass"
        foreach c $mine {
            if {[lindex $c 2] eq 1} continue
            set how "FAIL"
            if {[lindex $c 2] eq "skip"} { set how "SKIP" }
            lappend out "    $how [lindex $c 1]: [lindex $c 3]"
        }
    }
    return $out
}

# Write a report as the node's validation.json: the levels reached, the
# checks, the versions, and every file's SHA-256 (vmdkit node validation
# tells later whether they are still the files checked).
proc ::vmdkit::nodetest::write_validation {path r} {
    set call "vmdkit nodetest write_validation"
    set d [file normalize [::vmdkit::files::path $path]]
    if {$d ne [dict get $r folder]} { ::vmdkit::fail {NODETEST USAGE} $call "the report is of [dict get $r folder], not $d" }
    set J ::vmdkit::json
    set version [dict get $r version]
    set checks [lmap c [dict get $r checks] {
        lassign $c level name ok why
        if {$ok eq "skip"} { set okj [${J}::str skip] } else { set okj [${J}::bool $ok] }
        ${J}::obj [list level [${J}::str $level] name [${J}::str $name] ok $okj message [${J}::str $why]]
    }]
    set tests [lmap t [dict get $r tests] {
        ${J}::obj [list level [${J}::str [dict get $t level]] file [${J}::str [dict get $t file]] pass [dict get $t pass] \
            fail [dict get $t fail] skip [dict get $t skip] error [${J}::str [dict get $t error]]]
    }]
    # (the build of the kit that checked it, since 1.3.0: a report made by
    # an older nodetest has none, and the kit loaded now is not its)
    set build ""
    if {[dict exists $r kit_build]} { set build [dict get $r kit_build] }
    set files [lmap f [::vmdkit::node::folder_files $d] {
        ${J}::obj [list path [${J}::str $f] sha256 [${J}::str [::vmdkit::files::sha256 [file join $d $f]]]]
    }]
    set lines [list "\{" \
        "  \"format\": \"vmdkit-node-validation\"," \
        "  \"version\": 1," \
        "  \"node\": [${J}::str [dict get $r node]]," \
        "  \"node_version\": [${J}::str $version]," \
        "  \"digest\": [${J}::str [::vmdkit::node::digest $d]]," \
        "  \"checked\": [${J}::str [dict get $r date]]," \
        "  \"kit\": [${J}::str [dict get $r kit]]," \
        "  \"kit_build\": [${J}::str $build]," \
        "  \"tcl\": [${J}::str [dict get $r tcl]]," \
        "  \"vmd\": [${J}::str [dict get $r vmd]]," \
        "  \"levels\": [${J}::strs [dict get $r levels]]," \
        "  \"checks\": \[\n    [join $checks ",\n    "]\n  \]," \
        "  \"tests\": \[\n    [join $tests ",\n    "]\n  \]," \
        "  \"files\": \[\n    [join $files ",\n    "]\n  \]" \
        "\}"]
    ::vmdkit::files::write_text [file join $d validation.json] "[join $lines \n]\n" -replace 1 -by check_node
}

# Write the outputs the sample gives as the files its expect statements
# name (the reviewed act of saying what the sample should give). Returns
# the files written.
proc ::vmdkit::nodetest::write_sample {path args} {
    set call "vmdkit nodetest write_sample"
    set o [::vmdkit::opts NODETEST $call {-rules {}} $args]
    set d [file normalize [::vmdkit::files::path $path]]
    # (the host as it was found: the node added for this goes again)
    set had [expr {[file tail $d] in [::vmdkit::node::names]}]
    set name [::vmdkit::node::add $d -rules [dict get $o -rules]]
    try {
        set s [::vmdkit::node::spec $name]
        set sm [::vmdkit::node::_sample $call $d $s]
        lassign [_sample_inputs $sm] in mols
        set code [catch {_run $d $name $sm $in} r opts]
        # (the tables made while the molecules are there: atoms are read
        # from their molecule)
        set tables [dict create]
        if {!$code} {
            dict for {port ex} [dict get $sm expect] {
                if {[catch {_expected $name $sm $r $port $ex} tb opts2]} { set code 1; set r $tb; set opts $opts2; break }
                dict set tables $port $tb
            }
        }
        if {[dict get $s changes]} { catch {::vmdkit::vmd::putback -by $name -mols [dict values $mols]} }
        _delete [dict values $mols]
        _tidy $name
        if {$code} { return -options $opts $r }
        set out {}
        dict for {port ex} [dict get $sm expect] {
            set f [dict get $ex file]
            file mkdir [file dirname $f]
            lappend out [::vmdkit::table::write_file [dict get $tables $port] $f -format csv -digits full -replace 1 -by check_node]
        }
        return $out
    } finally {
        if {!$had} { catch {::vmdkit::node::remove $name} }
    }
}

# Write the part of the node's README.md made from its folder, keeping the
# rest; a README.md made when there is none. Returns the file.
proc ::vmdkit::nodetest::write_page {path} {
    set d [file normalize [::vmdkit::files::path $path]]
    set part [::vmdkit::node::page $d]
    set f [file join $d README.md]
    if {![file isfile $f]} {
        set text "$part\n"
    } else {
        set text [::vmdkit::files::read_text $f]
        set old [::vmdkit::node::_page_part $text]
        if {$old eq ""} {
            set text "$part\n\n$text"
        } else {
            set a [string first $old $text]
            set text [string replace $text $a [expr {$a + [string length $old] - 1}] $part]
        }
    }
    ::vmdkit::files::write_text $f $text -replace 1 -by check_node
}

#---------------------------------------------------------------------------
# For a node's tests
#---------------------------------------------------------------------------

# The node's folder being checked, and its name.
proc ::vmdkit::nodetest::folder {} {
    variable folder
    if {$folder eq ""} { ::vmdkit::fail {NODETEST STATE} "vmdkit nodetest folder" "no node is being checked (tools/check_node.tcl runs a node's tests)" }
    return $folder
}
proc ::vmdkit::nodetest::name {} { file tail [folder] }

# A molecule made from data (vmdkit sandbox new_molecule), deleted after
# the test file.
proc ::vmdkit::nodetest::new_molecule {spec} {
    variable made
    set m [::vmdkit::sandbox::new_molecule $spec]
    lappend made $m
    return $m
}
# A molecule loaded from files (a name relative to the node's folder),
# deleted after the test file; the options of vmdkit vmd load_molecule.
proc ::vmdkit::nodetest::load_molecule {structure args} {
    variable made
    set d [folder]
    set o [dict merge {-coordinates "" -views keep} $args]
    if {[dict get $o -coordinates] ne ""} { dict set o -coordinates [::vmdkit::files::path [dict get $o -coordinates] -in $d] }
    set m [::vmdkit::vmd::load_molecule [::vmdkit::files::path $structure -in $d] {*}$o]
    lappend made $m
    return $m
}

# A reference file of the node (reference/<file>), read; one check of the
# suite: it was made by its script as the script is now (provenance).
proc ::vmdkit::nodetest::reference {file} {
    set d [folder]
    set why [_provenance $d reference/$file]
    if {$why eq ""} {
        ::vmdkit::testkit::check "reference/$file was made by its script as it is now (provenance)" 1
    } else {
        ::vmdkit::testkit::check "reference/$file was made by its script as it is now (provenance): $why" 0
    }
    ::vmdkit::json::parse [::vmdkit::files::read_text [file join $d reference $file]]
}

# One check: two tables alike, numbers within atol + rtol·|b|.
proc ::vmdkit::nodetest::tables_near {name got want args} {
    set o [::vmdkit::opts NODETEST "vmdkit nodetest tables_near" {-rtol 1e-9 -atol 1e-12} $args]
    set why [_tables_differ $got $want [dict get $o -rtol] [dict get $o -atol]]
    if {$why eq ""} { ::vmdkit::testkit::check $name 1 } else { ::vmdkit::testkit::check "$name: $why" 0 }
    return
}

# A new, empty folder for a check's own files, in the kit's folder
# (VMDKIT_HOME): never the node's.
proc ::vmdkit::nodetest::scratch {} {
    variable scratch_root
    if {$scratch_root eq ""} {
        set scratch_root [file join [::vmdkit::files::home] check_node "[clock format [clock seconds] -format %Y%m%d-%H%M%S]-[pid]"]
    }
    set d [file join $scratch_root [clock clicks]]
    while {[file exists $d]} { set d [file join $scratch_root [clock clicks]] }
    file mkdir $d
    return $d
}

package provide vmdkit::nodetest 1.9.0
