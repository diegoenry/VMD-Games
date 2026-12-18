# vmdkit::record — the record of a run: what a reviewer needs to audit it,
# and to check a rerun against it. The software and the kit that ran it
# (version, build: the CRC-32 of their files, git), where (the platform,
# Tcl, the system); the protocol as it ran (its text and SHA-256); every
# file read and written (size, date, SHA-256); each step's parameters as
# used, typed, what it said, how long it took and what it gave (a table's
# rows, columns, the SHA-256 of its CSV text and its numeric columns' n,
# mean, min and max in full); the changes left behind; the references of
# the methods used. A record is a value, built step by step by the host
# (new, input, step, output, finish; a host may add steps, inputs and
# outputs after finish, the run's times staying the run's), written as JSON
# (format vmdkit-record, version 2: a step names its node's code digest;
# version 1 is read too) and as a methods text, and read back strictly.
# A rerun is checked against a record by recording it too and comparing the
# two (compare). From the first VMDFlow's record.tcl, its run-specific parts
# left to the host. docs/modules/record.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::json 1.9
package require vmdkit::files 1.9
package require vmdkit::table 1.9
package require vmdkit::stats 1.9

namespace eval ::vmdkit::record {
    variable format vmdkit-record
    # 2 (0.6): a step's digest, its node's code; 1 is read (its steps none)
    variable version 2
    # References: key -> {authors year title journal where doi}. These are
    # the first VMDFlow's (record.tcl), copied unchanged: each was checked
    # against Crossref on 2026-11-05 (VMD's and Stride's as VMD prints them
    # when it starts). Add one only after checking it (reference).
    variable refs {
        vmd {"Humphrey W, Dalke A, Schulten K" 1996 "VMD: Visual molecular dynamics" "Journal of Molecular Graphics" "14(1), 33–38" "10.1016/0263-7855(96)00018-5"}
        stride {"Frishman D, Argos P" 1995 "Knowledge-based protein secondary structure assignment" "Proteins" "23(4), 566–579" "10.1002/prot.340230412"}
        tien2013 {"Tien MZ, Meyer AG, Sydykova DK, Spielman SJ, Wilke CO" 2013 "Maximum allowed solvent accessibilites of residues in proteins" "PLoS ONE" "8, e80635" "10.1371/journal.pone.0080635"}
        williams2018 {"Williams CJ et al." 2018 "MolProbity: More and better reference data for improved all-atom structure validation" "Protein Science" "27, 293–315" "10.1002/pro.3330"}
        enghhuber1991 {"Engh RA, Huber R" 1991 "Accurate bond and angle parameters for X-ray protein structure refinement" "Acta Crystallographica A" "47, 392–400" "10.1107/S0108767391001071"}
        lovell2003 {"Lovell SC et al." 2003 "Structure validation by Cα geometry: φ, ψ and Cβ deviation" "Proteins" "50, 437–450" "10.1002/prot.10286"}
        daura1999 {"Daura X, Gademann K, Jaun B, Seebach D, van Gunsteren WF, Mark AE" 1999 "Peptide folding: when simulation meets experiment" "Angewandte Chemie International Edition" "38(1–2), 236–240" "10.1002/(SICI)1521-3773(19990115)38:1/2<236::AID-ANIE236>3.0.CO;2-M"}
        molgedey1994 {"Molgedey L, Schuster HG" 1994 "Separation of a mixture of independent signals using time delayed correlations" "Physical Review Letters" "72(23), 3634–3637" "10.1103/PhysRevLett.72.3634"}
        tica2013 {"Pérez-Hernández G, Paul F, Giorgino T, De Fabritiis G, Noé F" 2013 "Identification of slow molecular order parameters for Markov model construction" "The Journal of Chemical Physics" "139(1)" "10.1063/1.4811489"}
        wunoe2020 {"Wu H, Noé F" 2020 "Variational approach for learning Markov processes from time series data" "Journal of Nonlinear Science" "30, 23–66" "10.1007/s00332-019-09567-y"}
        jarzynski1997 {"Jarzynski C" 1997 "Nonequilibrium equality for free energy differences" "Physical Review Letters" "78(14), 2690–2693" "10.1103/PhysRevLett.78.2690"}
        bell1978 {"Bell GI" 1978 "Models for the specific adhesion of cells to cells" "Science" "200(4342), 618–627" "10.1126/science.347575"}
        evans1997 {"Evans E, Ritchie K" 1997 "Dynamic strength of molecular adhesion bonds" "Biophysical Journal" "72(4), 1541–1555" "10.1016/S0006-3495(97)78802-7"}
        dhs2006 {"Dudko O, Hummer G, Szabo A" 2006 "Intrinsic rates and activation free energies from single-molecule pulling experiments" "Physical Review Letters" "96(10), 108101" "10.1103/PhysRevLett.96.108101"}
        brandes2001 {"Brandes U" 2001 "A faster algorithm for betweenness centrality" "The Journal of Mathematical Sociology" "25(2), 163–177" "10.1080/0022250X.2001.9990249"}
        blondel2008 {"Blondel VD, Guillaume JL, Lambiotte R, Lefebvre E" 2008 "Fast unfolding of communities in large networks" "Journal of Statistical Mechanics: Theory and Experiment" "2008(10), P10008" "10.1088/1742-5468/2008/10/P10008"}
    }
    # the fields of a reference, in order
    variable ref_fields {authors year title journal where doi}
    # the kit's own build (the CRC-32 of its files), made once
    variable kit_build ""
    namespace export {[a-z]*}
    namespace ensemble create
}

#---------------------------------------------------------------------------
# Helpers
#---------------------------------------------------------------------------

# UTC time of seconds since 1970, as ISO 8601.
proc ::vmdkit::record::_iso {s} { clock format $s -format "%Y-%m-%dT%H:%M:%SZ" -gmt 1 }

proc ::vmdkit::record::_rec {call r} {
    if {[catch {dict get $r kind} k] || $k ne "record"} {
        ::vmdkit::fail {RECORD VALUE} $call "not a record (make one with vmdkit record new, or read one with vmdkit record parse)"
    }
}
proc ::vmdkit::record::_dict {call what v keys} {
    if {[catch {dict size $v}]} { ::vmdkit::fail {RECORD USAGE} $call "$what is a dict: [join $keys {, }]" }
    dict for {k -} $v {
        if {[llength $keys] && $k ni $keys} { ::vmdkit::fail {RECORD USAGE} $call "$what has no \"$k\"; it has [join $keys {, }]" }
    }
}
proc ::vmdkit::record::_line {call what v} {
    if {[regexp {[\x00-\x08\x0a-\x1f\x7f]} $v]} { ::vmdkit::fail {RECORD VALUE} $call "$what is one line" }
}
# A file's name as two computers can agree on: relative to the folder when
# it is in it, else its name.
proc ::vmdkit::record::_rel {f folder} {
    set d [string trimright [file normalize $folder] /]/
    if {$d ne "/" && [string first $d $f] == 0} { return [string range $f [string length $d] end] }
    return [file tail $f]
}
# A value other than a table, in words: its text on one line, cut at 200
# characters.
proc ::vmdkit::record::_words {v} {
    set t [string map {\n " " \r " "} $v]
    if {[string length $t] > 200} { set t "[string range $t 0 198]…" }
    return $t
}

#---------------------------------------------------------------------------
# References
#---------------------------------------------------------------------------

# A reference: with entry, it is added (a dict authors year title journal
# where doi, checked against Crossref before; a key known already must
# have the same entry); without, the entry known, as a dict.
proc ::vmdkit::record::reference {key {ref ""}} {
    set call "vmdkit record reference"
    variable refs; variable ref_fields
    if {![regexp {^[a-z][a-z0-9_]*$} $key]} { ::vmdkit::fail {RECORD USAGE} $call "\"$key\" is not a reference's key (lowercase letters, digits, _)" }
    if {$ref eq ""} {
        if {![dict exists $refs $key]} { ::vmdkit::fail {RECORD VALUE} $call "no reference \"$key\" is known (add it with vmdkit record reference key entry, after checking it)" }
        set e [dict create]
        foreach f $ref_fields v [dict get $refs $key] { dict set e $f $v }
        return $e
    }
    _dict $call "the entry" $ref $ref_fields
    set l {}
    foreach f $ref_fields {
        if {![dict exists $ref $f] || [string trim [dict get $ref $f]] eq ""} { ::vmdkit::fail {RECORD VALUE} $call "the entry needs its $f" }
        _line $call "its $f" [dict get $ref $f]
        lappend l [dict get $ref $f]
    }
    if {![regexp {^[0-9]{4}$} [dict get $ref year]]} { ::vmdkit::fail {RECORD VALUE} $call "its year is four digits, not \"[dict get $ref year]\"" }
    if {![regexp {^10\.[0-9]{4,9}/\S+$} [dict get $ref doi]]} { ::vmdkit::fail {RECORD VALUE} $call "its doi is 10.NNNN/…, not \"[dict get $ref doi]\"" }
    if {[dict exists $refs $key]} {
        if {[dict get $refs $key] ne $l} { ::vmdkit::fail {RECORD VALUE} $call "a reference \"$key\" is known already, with another entry" }
        return [reference $key]
    }
    dict set refs $key $l
    return [reference $key]
}
# The keys of the references known.
proc ::vmdkit::record::references {} { variable refs; dict keys $refs }
# A reference as text: Authors (year). Title. Journal where. doi:…
proc ::vmdkit::record::ref_text {key} {
    set e [reference $key]
    _entry_text $e
}
proc ::vmdkit::record::_entry_text {e} {
    return "[dict get $e authors] ([dict get $e year]). [dict get $e title]. [dict get $e journal] [dict get $e where]. doi:[dict get $e doi]"
}
proc ::vmdkit::record::_cite {call r keys} {
    variable refs
    foreach k $keys {
        if {![dict exists $refs $k] && ![dict exists $r refs $k]} {
            ::vmdkit::fail {RECORD VALUE} $call "no reference \"$k\" is known (add it with vmdkit record reference, after checking it)"
        }
        if {$k in [dict get $r references]} continue
        dict lappend r references $k
        if {![dict exists $r refs $k]} { dict set r refs $k [reference $k] }
    }
    return $r
}

#---------------------------------------------------------------------------
# Builds
#---------------------------------------------------------------------------

# The build of a set of files: the CRC-32 of their bytes, in the order of
# their names, as eight hex digits (a version number is not raised at
# every change; the build is).
proc ::vmdkit::record::build {files} {
    set call "vmdkit record build"
    set crc 0
    foreach f [lsort [lmap f $files { file normalize $f }]] {
        if {[catch {open $f rb} fh]} { ::vmdkit::fail {RECORD IO} $call "cannot read $f: $fh" }
        try { set crc [zlib crc32 [read $fh] $crc] } finally { close $fh }
    }
    format %08x $crc
}
# The kit itself: {version build} (its build: of vmdkit.tcl, pkgIndex.tcl
# and lib/, made once).
proc ::vmdkit::record::kit {} {
    variable kit_build
    if {$kit_build eq ""} {
        set root [::vmdkit::root]
        set files [list [file join $root vmdkit.tcl] [file join $root pkgIndex.tcl]]
        foreach d [lsort [glob -nocomplain -types d -directory [file join $root lib] *]] {
            lappend files {*}[glob -nocomplain -directory $d *.tcl]
        }
        set kit_build [build $files]
    }
    dict create version [::vmdkit::version] build $kit_build
}
# The git commit of a folder in a checkout: "abc1234", "abc1234, changed
# since" when its files have changed since, or "" (no checkout, no git).
proc ::vmdkit::record::git {dir} {
    set out ""
    catch {
        set h [exec git -C $dir rev-parse --short HEAD 2>@1]
        set ch [exec git -C $dir status --porcelain -- . 2>@1]
        if {[string trim $ch] eq ""} { set out $h } else { set out "$h, changed since" }
    }
    return $out
}

#---------------------------------------------------------------------------
# Building a record
#---------------------------------------------------------------------------

# A new record, its run starting now. -software {name version build git}
# (the host); -platform {name version cite} (what it runs in: by default
# Tcl); -environment (more fields: name -> text); -folder (where relative
# names are taken, by default the current folder); -protocol {name file
# text} (what was run, as written); -references (keys cited by every run:
# the platform's first); -hash sha256 or none (no SHA-256 made).
proc ::vmdkit::record::new {args} {
    set call "vmdkit record new"
    variable format; variable version
    set o [::vmdkit::opts RECORD $call {-software {} -platform {} -environment {} -folder "" -protocol {} -references {} -hash sha256} $args]
    set hash [dict get $o -hash]
    if {$hash ni {sha256 none}} { ::vmdkit::fail {RECORD USAGE} $call "-hash is sha256 or none, not \"$hash\"" }
    set sw [dict create name "" version "" build "" git ""]
    _dict $call -software [dict get $o -software] [dict keys $sw]
    set sw [dict merge $sw [dict get $o -software]]
    set pf [dict create name Tcl version [info patchlevel] cite ""]
    _dict $call -platform [dict get $o -platform] [dict keys $pf]
    set pf [dict merge $pf [dict get $o -platform]]
    dict for {k v} $sw { _line $call "-software: its $k" $v }
    dict for {k v} $pf { _line $call "-platform: its $k" $v }
    set env [dict create tcl [info patchlevel] os $::tcl_platform(os) os_version $::tcl_platform(osVersion) machine $::tcl_platform(machine) sha256_by ""]
    if {$hash eq "sha256"} { dict set env sha256_by [::vmdkit::files::sha256_tool] }
    _dict $call -environment [dict get $o -environment] {}
    dict for {k v} [dict get $o -environment] {
        if {[dict exists $env $k]} { ::vmdkit::fail {RECORD USAGE} $call "-environment: $k is the record's own" }
        if {![regexp {^[a-z][a-z0-9_]*$} $k]} { ::vmdkit::fail {RECORD USAGE} $call "-environment: \"$k\" is not a name (lowercase letters, digits, _)" }
        _line $call "-environment: $k" $v
        dict set env $k $v
    }
    set folder [dict get $o -folder]
    if {$folder eq ""} { set folder [pwd] }
    set folder [::vmdkit::files::path $folder]
    set pr [dict create name "" file "" text "" sha256 ""]
    _dict $call -protocol [dict get $o -protocol] {name file text}
    set pr [dict merge $pr [dict get $o -protocol]]
    if {[dict get $pr file] ne ""} { dict set pr file [::vmdkit::files::path [dict get $pr file] -in $folder] }
    if {$hash eq "sha256" && [dict get $pr text] ne ""} { dict set pr sha256 [::vmdkit::files::sha256_text [dict get $pr text]] }
    set now [clock milliseconds]
    set r [dict create kind record format $format version $version created [_iso [expr {$now / 1000}]] hash $hash \
        software $sw kit [kit] platform $pf environment $env folder $folder protocol $pr \
        run [dict create started [_iso [expr {$now / 1000}]] ended "" seconds "" status "" message "" started_ms $now] \
        inputs {} steps {} outputs {} changes {} references {} refs [dict create]]
    set keys [dict get $o -references]
    if {[dict get $pf cite] ne ""} { set keys [linsert $keys 0 [dict get $pf cite]] }
    _cite $call $r $keys
}

# A file the run read (by -by, a step's id; a relative name is taken in
# the record's folder): its size, date and SHA-256, taken now. Read again
# by another step: the step is added.
proc ::vmdkit::record::input {r path args} {
    set call "vmdkit record input"
    _rec $call $r
    set o [::vmdkit::opts RECORD $call {-by ""} $args]
    set f [::vmdkit::files::path $path -in [dict get $r folder]]
    set by [dict get $o -by]
    set ins [dict get $r inputs]
    set i 0
    foreach e $ins {
        if {[dict get $e path] eq $f} {
            if {$by ne "" && $by ni [dict get $e read_by]} { dict lappend e read_by $by; lset ins $i $e; dict set r inputs $ins }
            return $r
        }
        incr i
    }
    set e [dict create path $f rel [_rel $f [dict get $r folder]] exists [file isfile $f] size "" modified "" sha256 "" read_by {}]
    if {$by ne ""} { dict set e read_by [list $by] }
    if {[file isfile $f]} {
        dict set e size [file size $f]
        dict set e modified [_iso [file mtime $f]]
        if {[dict get $r hash] eq "sha256"} { dict set e sha256 [::vmdkit::files::sha256 $f] }
    }
    dict lappend r inputs $e
    return $r
}

# A file the run wrote (by -by, a step's id; a relative name is taken in
# the record's folder): its size and SHA-256, now.
proc ::vmdkit::record::output {r path args} {
    set call "vmdkit record output"
    _rec $call $r
    set o [::vmdkit::opts RECORD $call {-by ""} $args]
    set f [::vmdkit::files::path $path -in [dict get $r folder]]
    set e [dict create path $f rel [_rel $f [dict get $r folder]] step [dict get $o -by] exists [file isfile $f] size "" sha256 ""]
    if {[file isfile $f]} {
        dict set e size [file size $f]
        if {[dict get $r hash] eq "sha256"} { dict set e sha256 [::vmdkit::files::sha256 $f] }
    }
    dict lappend r outputs $e
    return $r
}

# A table in a record: {rows columns csv_sha256 stats}, the SHA-256 of its
# CSV text (what vmdkit table write_file writes), stats its numeric
# columns' {column n mean min max} (vmdkit stats summary's, in full).
proc ::vmdkit::record::table {t args} {
    set call "vmdkit record table"
    if {![::vmdkit::table::is $t]} { ::vmdkit::fail {RECORD VALUE} $call "not a table" }
    set o [::vmdkit::opts RECORD $call {-hash sha256} $args]
    if {[dict get $o -hash] ni {sha256 none}} { ::vmdkit::fail {RECORD USAGE} $call "-hash is sha256 or none, not \"[dict get $o -hash]\"" }
    _table $t [dict get $o -hash]
}
proc ::vmdkit::record::_table {t hash} {
    set e [dict create rows [::vmdkit::table::nrows $t] columns [::vmdkit::table::columns $t] csv_sha256 "" stats {}]
    if {$hash eq "sha256"} { dict set e csv_sha256 [::vmdkit::files::sha256_text [::vmdkit::table::to_text $t]] }
    set st {}
    if {![catch {::vmdkit::stats::summary $t} s]} {
        foreach c [::vmdkit::table::column $s column] n [::vmdkit::table::column $s n] mean [::vmdkit::table::column $s mean] \
                min [::vmdkit::table::column $s min] max [::vmdkit::table::column $s max] {
            lappend st [dict create column $c n $n mean $mean min $min max $max]
        }
    }
    dict set e stats $st
    return $e
}

# A step of the run, by its id. -spec: its type, title, version, the kinds
# of its parameters and its references come from the spec; else -type,
# -title, -version, -kinds (name -> kind) and -cites. -params: as used,
# every one; -inputs: port -> {step port} (where each input came from);
# -outputs: port -> value (a table is summarised; another value in words,
# -describe: a command given the value); -computed 0: a result kept from
# before; -seconds, -error, -notes ({tag message} …), -summary (what it
# did, in words), -label; -digest, the digest of the node's code (vmdkit
# node digest: a rerun whose node's code changed is said so).
proc ::vmdkit::record::step {r id args} {
    set call "vmdkit record step"
    _rec $call $r
    set o [::vmdkit::opts RECORD $call {-spec "" -type "" -title "" -version "" -kinds {} -cites {} -params {} -inputs {}
        -outputs {} -describe "" -computed 1 -seconds "" -error "" -notes {} -summary "" -label "" -digest ""} $args]
    if {[string trim $id] eq "" || [regexp {\s} $id]} { ::vmdkit::fail {RECORD USAGE} $call "a step's id is a word, not \"$id\"" }
    foreach e [dict get $r steps] { if {[dict get $e id] eq $id} { ::vmdkit::fail {RECORD VALUE} $call "step $id is in the record already" } }
    foreach k {-params -inputs -outputs -kinds} {
        if {[catch {dict size [dict get $o $k]}]} { ::vmdkit::fail {RECORD USAGE} $call "$k is a dict" }
    }
    set P [dict get $o -params]
    set files {}
    if {[dict get $o -spec] ne ""} {
        set s [dict get $o -spec]
        if {[catch {dict get $s kind} k] || $k ne "spec"} { ::vmdkit::fail {RECORD USAGE} $call "-spec is not a spec (vmdkit spec parse)" }
        foreach k {-type -title -version -kinds -cites} {
            if {[dict get $o $k] ne ""} { ::vmdkit::fail {RECORD USAGE} $call "$k comes from -spec: give one or the other" }
        }
        set type [dict get $s name]; set title [dict get $s title]; set ver [dict get $s version]; set cites [dict get $s cites]
        set kinds [dict create]
        dict for {n p} [dict get $s params] {
            dict set kinds $n [dict get $p kind]
            if {[dict get $p kind] in {file outfile} || ([dict exists $p files] && [dict get $p files])} { lappend files $n }
        }
        dict for {n v} $P {
            if {![dict exists $kinds $n]} { ::vmdkit::fail {RECORD VALUE} $call "-params: $type has no parameter \"$n\"" }
        }
    } else {
        set type [dict get $o -type]; set title [dict get $o -title]; set ver [dict get $o -version]; set cites [dict get $o -cites]
        if {$type eq ""} { ::vmdkit::fail {RECORD USAGE} $call "a step needs -spec or -type" }
        if {$title eq ""} { set title $type }
        set kinds [dict create]
        dict for {n v} $P {
            set kind text
            if {[dict exists [dict get $o -kinds] $n]} { set kind [dict get $o -kinds $n] }
            dict set kinds $n $kind
            if {$kind in {file outfile}} { lappend files $n }
        }
    }
    set ins [dict create]
    dict for {port src} [dict get $o -inputs] {
        if {$src eq ""} { dict set ins $port {}; continue }
        if {[llength $src] != 2} { ::vmdkit::fail {RECORD USAGE} $call "-inputs: $port comes from {step port}, not \"$src\"" }
        dict set ins $port $src
    }
    set notes {}
    foreach nt [dict get $o -notes] {
        if {[llength $nt] != 2} { ::vmdkit::fail {RECORD USAGE} $call "-notes: a note is {tag message}, not \"$nt\"" }
        lappend notes $nt
    }
    set sec [dict get $o -seconds]
    if {$sec ne "" && ![::vmdkit::num::isnum $sec]} { ::vmdkit::fail {RECORD USAGE} $call "-seconds is a number, not \"$sec\"" }
    if {![string is boolean -strict [dict get $o -computed]]} { ::vmdkit::fail {RECORD USAGE} $call "-computed is 1 or 0" }
    if {[regexp {\s} [dict get $o -digest]]} { ::vmdkit::fail {RECORD USAGE} $call "-digest is a word (vmdkit node digest), not \"[dict get $o -digest]\"" }
    set outs {}
    dict for {port v} [dict get $o -outputs] {
        if {[::vmdkit::table::is $v]} {
            lappend outs [dict merge [dict create port $port kind table] [_table $v [dict get $r hash]]]
        } else {
            if {[dict get $o -describe] ne ""} { set w [{*}[dict get $o -describe] $v] } else { set w [_words $v] }
            lappend outs [dict create port $port kind value words $w]
        }
    }
    foreach f {-summary -label -error} { _line $call $f [dict get $o $f] }
    set computed 0
    if {[dict get $o -computed]} { set computed 1 }
    set e [dict create id $id type $type title $title version $ver label [dict get $o -label] summary [dict get $o -summary] \
        params $P kinds $kinds files $files inputs $ins computed $computed seconds $sec error [dict get $o -error] \
        notes $notes outputs $outs cites $cites digest [dict get $o -digest]]
    set r [_cite $call $r $cites]
    dict lappend r steps $e
    return $r
}

# The run ended: -status (done, stopped, failed …), -message, -changes (the
# changes it left behind, in words).
proc ::vmdkit::record::finish {r args} {
    set call "vmdkit record finish"
    _rec $call $r
    set o [::vmdkit::opts RECORD $call {-status done -message "" -changes {}} $args]
    if {![regexp {^[a-z][a-z_]*$} [dict get $o -status]]} { ::vmdkit::fail {RECORD USAGE} $call "-status is a word, not \"[dict get $o -status]\"" }
    if {![string is list [dict get $o -changes]]} { ::vmdkit::fail {RECORD USAGE} $call "-changes is a list" }
    set now [clock milliseconds]
    set run [dict get $r run]
    dict set run ended [_iso [expr {$now / 1000}]]
    if {[dict exists $run started_ms] && [dict get $run started_ms] ne ""} {
        dict set run seconds [expr {($now - [dict get $run started_ms]) / 1000.0}]
    }
    dict set run status [dict get $o -status]
    dict set run message [dict get $o -message]
    dict set r run $run
    dict set r changes [lrange [dict get $o -changes] 0 end]
    return $r
}

#---------------------------------------------------------------------------
# As JSON, and read back
#---------------------------------------------------------------------------

# A parameter's value in JSON by its kind: a number, a boolean, text, null.
proc ::vmdkit::record::_param_json {kind v} {
    if {[::vmdkit::num::blank $v]} { return null }
    if {$kind in {int float} && [::vmdkit::num::isnum $v]} { return [::vmdkit::json::num $v] }
    if {$kind eq "bool" && [string is boolean -strict $v]} { return [::vmdkit::json::bool $v] }
    ::vmdkit::json::str $v
}

# The record as JSON.
proc ::vmdkit::record::to_json {r} {
    _rec "vmdkit record to_json" $r
    set J ::vmdkit::json
    set o {}
    lappend o format [${J}::str [dict get $r format]] version [dict get $r version] created [${J}::str [dict get $r created]] \
        hash [${J}::str [dict get $r hash]]
    set sw [dict get $r software]
    lappend o software [${J}::obj [list name [${J}::str [dict get $sw name]] version [${J}::str [dict get $sw version]] \
        build [${J}::strnull [dict get $sw build]] git [${J}::strnull [dict get $sw git]]]]
    lappend o kit [${J}::obj [list version [${J}::str [dict get $r kit version]] build [${J}::str [dict get $r kit build]]]]
    set pf [dict get $r platform]
    lappend o platform [${J}::obj [list name [${J}::str [dict get $pf name]] version [${J}::str [dict get $pf version]] cite [${J}::strnull [dict get $pf cite]]]]
    set ev {}
    dict for {k v} [dict get $r environment] { lappend ev $k [${J}::strnull $v] }
    lappend o environment [${J}::obj $ev]
    lappend o folder [${J}::str [dict get $r folder]]
    set pr [dict get $r protocol]
    lappend o protocol [${J}::obj [list name [${J}::str [dict get $pr name]] file [${J}::strnull [dict get $pr file]] \
        sha256 [${J}::strnull [dict get $pr sha256]] text [${J}::str [dict get $pr text]]]]
    set run [dict get $r run]
    lappend o run [${J}::obj [list started [${J}::str [dict get $run started]] ended [${J}::strnull [dict get $run ended]] \
        seconds [${J}::num [dict get $run seconds]] status [${J}::strnull [dict get $run status]] message [${J}::str [dict get $run message]]]]
    lappend o inputs [${J}::arr [lmap x [dict get $r inputs] {
        ${J}::obj [list path [${J}::str [dict get $x path]] rel [${J}::str [dict get $x rel]] exists [${J}::bool [dict get $x exists]] \
            size [${J}::num [dict get $x size]] modified [${J}::strnull [dict get $x modified]] sha256 [${J}::strnull [dict get $x sha256]] \
            read_by [${J}::strs [dict get $x read_by]]]
    }]]
    lappend o steps [${J}::arr [lmap x [dict get $r steps] { _step_json $x }]]
    lappend o outputs [${J}::arr [lmap x [dict get $r outputs] {
        ${J}::obj [list path [${J}::str [dict get $x path]] rel [${J}::str [dict get $x rel]] step [${J}::str [dict get $x step]] \
            exists [${J}::bool [dict get $x exists]] size [${J}::num [dict get $x size]] sha256 [${J}::strnull [dict get $x sha256]]]
    }]]
    lappend o changes [${J}::strs [dict get $r changes]]
    lappend o references [${J}::arr [lmap k [dict get $r references] {
        set e [dict get $r refs $k]
        ${J}::obj [list key [${J}::str $k] authors [${J}::str [dict get $e authors]] year [${J}::num [dict get $e year]] \
            title [${J}::str [dict get $e title]] journal [${J}::str [dict get $e journal]] where [${J}::str [dict get $e where]] \
            doi [${J}::str [dict get $e doi]] text [${J}::str [_entry_text $e]]]
    }]]
    return "[${J}::obj $o]\n"
}
proc ::vmdkit::record::_step_json {x} {
    set J ::vmdkit::json
    set ps {}
    dict for {k v} [dict get $x params] {
        set kind text
        if {[dict exists $x kinds $k]} { set kind [dict get $x kinds $k] }
        lappend ps $k [_param_json $kind $v]
    }
    set ks {}
    dict for {k v} [dict get $x kinds] { lappend ks $k [${J}::str $v] }
    set ins {}
    dict for {port src} [dict get $x inputs] {
        if {![llength $src]} { lappend ins $port null; continue }
        lappend ins $port [${J}::obj [list step [${J}::str [lindex $src 0]] port [${J}::str [lindex $src 1]]]]
    }
    set outs [lmap ou [dict get $x outputs] {
        if {[dict get $ou kind] eq "table"} {
            ${J}::obj [list port [${J}::str [dict get $ou port]] kind [${J}::str table] rows [${J}::num [dict get $ou rows]] \
                columns [${J}::strs [dict get $ou columns]] csv_sha256 [${J}::strnull [dict get $ou csv_sha256]] \
                stats [${J}::arr [lmap s [dict get $ou stats] {
                    ${J}::obj [list column [${J}::str [dict get $s column]] n [${J}::num [dict get $s n]] mean [${J}::num [dict get $s mean]] \
                        min [${J}::num [dict get $s min]] max [${J}::num [dict get $s max]]]
                }]]]
        } else {
            ${J}::obj [list port [${J}::str [dict get $ou port]] kind [${J}::str value] words [${J}::str [dict get $ou words]]]
        }
    }]
    ${J}::obj [list id [${J}::str [dict get $x id]] type [${J}::str [dict get $x type]] title [${J}::str [dict get $x title]] \
        version [${J}::strnull [dict get $x version]] label [${J}::str [dict get $x label]] summary [${J}::str [dict get $x summary]] \
        params [${J}::obj $ps] kinds [${J}::obj $ks] files [${J}::strs [dict get $x files]] inputs [${J}::obj $ins] \
        computed [${J}::bool [dict get $x computed]] seconds [${J}::num [dict get $x seconds]] error [${J}::strnull [dict get $x error]] \
        notes [${J}::arr [lmap nt [dict get $x notes] { ${J}::obj [list tag [${J}::str [lindex $nt 0]] message [${J}::str [lindex $nt 1]]] }]] \
        outputs [${J}::arr $outs] cites [${J}::strs [dict get $x cites]] digest [${J}::strnull [dict get $x digest]]]
}

# A record read back from its JSON, checked (format vmdkit-record, a
# version this kit reads): the value new and step build, numbers as
# written, booleans 1 and 0, none "". Never evaluated.
proc ::vmdkit::record::parse {src} {
    set call "vmdkit record parse"
    variable format; variable version
    if {[catch {::vmdkit::json::parse $src} j]} { ::vmdkit::fail {RECORD VALUE} $call "not a record: [regsub {^vmdkit json parse: } $j {}]" }
    if {[catch {dict size $j}]} { ::vmdkit::fail {RECORD VALUE} $call "not a record (not a JSON object)" }
    foreach k {format version created software kit platform environment folder protocol run inputs steps outputs changes references} {
        if {![dict exists $j $k]} { ::vmdkit::fail {RECORD VALUE} $call "not a record (no \"$k\")" }
    }
    if {[dict get $j format] ne $format} { ::vmdkit::fail {RECORD VALUE} $call "not a record (its format is \"[dict get $j format]\")" }
    if {![string is entier -strict [dict get $j version]] || [dict get $j version] > $version || [dict get $j version] < 1} {
        ::vmdkit::fail {RECORD VALUE} $call "a record of version [dict get $j version]: this kit reads versions 1 to $version"
    }
    if {[catch {
        set r [dict create kind record format $format version [dict get $j version] created [dict get $j created] hash sha256 \
            software [dict get $j software] kit [dict get $j kit] platform [dict get $j platform] environment [dict get $j environment] \
            folder [dict get $j folder] protocol [dict get $j protocol] run [dict get $j run] inputs [dict get $j inputs] steps {} \
            outputs [dict get $j outputs] changes [dict get $j changes] references {} refs [dict create]]
        if {[dict exists $j hash]} { dict set r hash [dict get $j hash] }
        foreach f {name version build git} { if {![dict exists $r software $f]} { error "its software has no $f" } }
        foreach x [dict get $j inputs] { foreach f {path rel exists size modified sha256 read_by} { if {![dict exists $x $f]} { error "an input has no $f" } } }
        foreach x [dict get $j outputs] { foreach f {path rel step exists size sha256} { if {![dict exists $x $f]} { error "an output has no $f" } } }
        foreach x [dict get $j steps] {
            foreach f {id type title version label summary params kinds files inputs computed seconds error notes outputs cites} {
                if {![dict exists $x $f]} { error "a step has no $f" }
            }
            # (version 1: no digest; from 2 every step has one, "" for none)
            if {[dict exists $x digest]} {
                if {[dict get $j version] < 2} { error "a step of a version [dict get $j version] record has a digest" }
            } elseif {[dict get $j version] >= 2} {
                error "a step has no digest"
            } else {
                dict set x digest ""
            }
            set ins [dict create]
            dict for {port src} [dict get $x inputs] {
                if {$src eq ""} { dict set ins $port {} } else { dict set ins $port [list [dict get $src step] [dict get $src port]] }
            }
            dict set x inputs $ins
            dict set x notes [lmap nt [dict get $x notes] { list [dict get $nt tag] [dict get $nt message] }]
            foreach ou [dict get $x outputs] {
                foreach f {port kind} { if {![dict exists $ou $f]} { error "an output of step [dict get $x id] has no $f" } }
            }
            dict lappend r steps $x
        }
        foreach e [dict get $j references] {
            set k [dict get $e key]
            dict lappend r references $k
            dict set r refs $k [dict create authors [dict get $e authors] year [dict get $e year] title [dict get $e title] \
                journal [dict get $e journal] where [dict get $e where] doi [dict get $e doi]]
        }
    } err]} { ::vmdkit::fail {RECORD VALUE} $call "not a record: $err" }
    return $r
}

#---------------------------------------------------------------------------
# As a methods text
#---------------------------------------------------------------------------

# A start for a paper's methods section: what ran, where, in what order,
# with each step's references; the files read and written with their
# SHA-256; what the steps said; the references in full.
proc ::vmdkit::record::methods {r} {
    _rec "vmdkit record methods" $r
    set sw [dict get $r software]; set pf [dict get $r platform]; set e [dict get $r environment]
    set run [dict get $r run]; set pr [dict get $r protocol]
    set refs [dict get $r references]
    set out {}
    set by [dict get $sw name]
    if {$by eq ""} { set by "a Tcl script" }
    lappend out "Methods (written by $by from the run of [dict get $run started]; edit before use)" ""
    if {[dict get $sw name] eq ""} {
        set para "The analysis was run by a Tcl script"
    } else {
        set para "The analysis was run with [dict get $sw name]"
        if {[dict get $sw version] ne ""} { append para " [dict get $sw version]" }
        set b {}
        if {[dict get $sw build] ne ""} { lappend b "build [dict get $sw build]" }
        if {[dict get $sw git] ne ""} { lappend b "git [dict get $sw git]" }
        if {[llength $b]} { append para " ([join $b {, }])" }
    }
    append para " on VMDKit [dict get $r kit version] (build [dict get $r kit build]), in [dict get $pf name] [dict get $pf version]"
    if {[dict get $pf cite] ne "" && [dict get $pf cite] in $refs} { append para " \[[expr {[lsearch -exact $refs [dict get $pf cite]] + 1}]\]" }
    append para " on [dict get $e os] [dict get $e os_version], [dict get $e machine]"
    if {[dict get $pr name] ne "" || [dict get $pr file] ne ""} {
        set what [list]
        if {[dict get $pr file] ne ""} { lappend what [file tail [dict get $pr file]] } else { lappend what "not saved" }
        if {[dict get $pr sha256] ne ""} { lappend what "SHA-256 [dict get $pr sha256]" }
        append para ", as the protocol \"[dict get $pr name]\" ([join $what {; }])"
    }
    set ni [llength [dict get $r inputs]]; set ns [llength [dict get $r steps]]
    set files "files"; if {$ni == 1} { set files "file" }
    set steps "steps"; if {$ns == 1} { set steps "step" }
    append para ". It read $ni $files and ran $ns $steps, in this order:"
    lappend out $para ""
    set i 0
    foreach x [dict get $r steps] {
        incr i
        set line "$i. [dict get $x title] ([dict get $x id]"
        if {[dict get $x label] ne "" && [dict get $x label] ne [dict get $x title]} { append line ", \"[dict get $x label]\"" }
        append line ")"
        if {[dict get $x summary] ne ""} { append line ": [dict get $x summary]" }
        set ks {}
        foreach k [dict get $x cites] {
            if {$k eq [dict get $pf cite]} continue
            lappend ks [expr {[lsearch -exact $refs $k] + 1}]
        }
        if {[llength $ks]} { append line " \[[join $ks {, }]\]" }
        append line "."
        lappend out $line
    }
    lappend out "" "Input files:"
    if {!$ni} { lappend out "  none" }
    foreach f [dict get $r inputs] {
        set line "  [dict get $f rel]"
        if {![dict get $f exists]} {
            append line " (missing)"
        } else {
            append line ", [dict get $f size] bytes"
            if {[dict get $f sha256] ne ""} { append line ", SHA-256 [dict get $f sha256]" }
        }
        lappend out $line
    }
    if {[llength [dict get $r outputs]]} {
        lappend out "" "Files written:"
        foreach f [dict get $r outputs] {
            set line "  [dict get $f rel]"
            if {[dict get $f step] ne ""} { append line " ([dict get $f step])" }
            if {[dict get $f exists] && [dict get $f sha256] ne ""} { append line ", SHA-256 [dict get $f sha256]" }
            lappend out $line
        }
    }
    set notes {}
    foreach x [dict get $r steps] {
        foreach nt [dict get $x notes] { if {[lindex $nt 0] ni {info debug}} { lappend notes "  [dict get $x id]: [lindex $nt 1]" } }
    }
    if {[llength $notes]} { lappend out "" "Notes the steps gave:" {*}$notes }
    if {[llength [dict get $r changes]]} {
        lappend out "" "Changes left behind:"
        foreach c [dict get $r changes] { lappend out "  $c" }
    }
    if {[llength $refs]} {
        lappend out "" "References:"
        set k 0
        foreach key $refs { incr k; lappend out "  \[$k\] [_entry_text [dict get $r refs $key]]" }
    }
    return "[join $out \n]\n"
}

#---------------------------------------------------------------------------
# Comparing a rerun with a record
#---------------------------------------------------------------------------

# A parameter recorded and as it is now (either read back from JSON:
# numbers as text, booleans 1 or 0, none ""): the same?
proc ::vmdkit::record::_same_param {kind old now} {
    if {[::vmdkit::num::blank $old] || [::vmdkit::num::blank $now]} {
        return [expr {[::vmdkit::num::blank $old] && [::vmdkit::num::blank $now]}]
    }
    switch -- $kind {
        int - float {
            if {[::vmdkit::num::isnum $old] && [::vmdkit::num::isnum $now]} { return [expr {[::vmdkit::num::dec $old] == [::vmdkit::num::dec $now]}] }
        }
        bool {
            if {[string is boolean -strict $old] && [string is boolean -strict $now]} { return [expr {[string is true -strict $old] == [string is true -strict $now]}] }
        }
    }
    expr {$old eq $now}
}
proc ::vmdkit::record::_close {a b rtol atol} { ::vmdkit::num::isclose $a $b -rtol $rtol -atol $atol }
proc ::vmdkit::record::_step_of {r id} {
    foreach x [dict get $r steps] { if {[dict get $x id] eq $id} { return $x } }
    return ""
}
# The steps a step's inputs come from, and theirs.
proc ::vmdkit::record::_ancestors {r id} {
    set out {}; set todo [list $id]
    while {[llength $todo]} {
        set todo [lassign $todo x]
        set st [_step_of $r $x]
        if {$st eq ""} continue
        dict for {port src} [dict get $st inputs] {
            if {![llength $src]} continue
            set u [lindex $src 0]
            if {$u ni $out} { lappend out $u; lappend todo $u }
        }
    }
    return $out
}

# A rerun's record (new) against the record of the run it repeats (old):
# a dict {verdict summary recorded environment protocol inputs outputs
# steps first inputs_differ}. The verdict: reproduced, "reproduced within
# tolerance" (a table's text differs, its statistics within |a − b| ≤ atol
# + rtol·|b|), differs or incomplete (a step not run, or missing).
proc ::vmdkit::record::compare {old new args} {
    set call "vmdkit record compare"
    _rec $call $old; _rec $call $new
    set o [::vmdkit::opts RECORD $call {-rtol 1e-5 -atol 1e-6} $args]
    set rtol [dict get $o -rtol]; set atol [dict get $o -atol]
    foreach {k v} [list -rtol $rtol -atol $atol] {
        if {![::vmdkit::num::isnum $v] || [::vmdkit::num::dec $v] < 0} { ::vmdkit::fail {RECORD USAGE} $call "$k is a number, 0 or more, not \"$v\"" }
    }
    set out [dict create recorded [dict create created [dict get $old created] software [dict get $old software name] \
        version [dict get $old software version] platform "[dict get $old platform name] [dict get $old platform version]" \
        protocol [dict get $old protocol name]]]
    # the environment: said, never a difference of the results' own
    set env {}
    foreach {what a b} [list software [dict get $old software name] [dict get $new software name] \
            version [dict get $old software version] [dict get $new software version] \
            build [dict get $old software build] [dict get $new software build] \
            VMDKit [dict get $old kit version] [dict get $new kit version] "VMDKit build" [dict get $old kit build] [dict get $new kit build] \
            platform "[dict get $old platform name] [dict get $old platform version]" "[dict get $new platform name] [dict get $new platform version]"] {
        if {$a ne $b} { lappend env [dict create what $what recorded $a now $b] }
    }
    set eo [dict get $old environment]; set en [dict get $new environment]
    foreach k [lsort -unique [concat [dict keys $eo] [dict keys $en]]] {
        if {$k eq "sha256_by"} continue
        set a ""; set b ""
        if {[dict exists $eo $k]} { set a [dict get $eo $k] }
        if {[dict exists $en $k]} { set b [dict get $en $k] }
        if {$a ne $b} { lappend env [dict create what $k recorded $a now $b] }
    }
    dict set out environment $env
    # the protocol: its text, then step by step
    set same_text [expr {[dict get $old protocol text] eq [dict get $new protocol text]}]
    set pdiff {}; set oldids {}
    foreach x [dict get $old steps] {
        set id [dict get $x id]; lappend oldids $id
        set y [_step_of $new $id]
        if {$y eq ""} { lappend pdiff [dict create step $id what "not in the rerun"]; continue }
        if {[dict get $y type] ne [dict get $x type]} { lappend pdiff [dict create step $id what "a [dict get $y type] now, [dict get $x type] recorded"]; continue }
        if {[dict get $y version] ne [dict get $x version]} { lappend pdiff [dict create step $id what "its method's version is [dict get $y version], recorded [dict get $x version]"] }
        # (its node's code: when both records name it, version 2)
        if {[dict get $x digest] ne "" && [dict get $y digest] ne "" && [dict get $x digest] ne [dict get $y digest]} {
            lappend pdiff [dict create step $id what "its node's code is not the code recorded (digest [string range [dict get $y digest] 0 11]…, recorded [string range [dict get $x digest] 0 11]…)"]
        }
        set now [dict get $y params]
        dict for {k v} [dict get $x params] {
            if {![dict exists $now $k]} { lappend pdiff [dict create step $id what "\"$k\" is no parameter now"]; continue }
            set kind text
            if {[dict exists $x kinds $k]} { set kind [dict get $x kinds $k] }
            if {![_same_param $kind $v [dict get $now $k]]} {
                set d [dict create step $id what "$k is [list [dict get $now $k]], recorded [list $v]"]
                if {$k in [dict get $x files]} { dict set d file 1 }
                lappend pdiff $d
            }
        }
        dict for {k v} $now {
            if {![dict exists $x params $k]} { lappend pdiff [dict create step $id what "\"$k\" is a parameter now, not recorded"] }
        }
    }
    foreach y [dict get $new steps] {
        if {[dict get $y id] ni $oldids} { lappend pdiff [dict create step [dict get $y id] what "not in the record"] }
    }
    dict set out protocol [dict create same_text $same_text differences $pdiff]
    # the files read: matched by their place in the folder, else by their
    # name; compared by SHA-256
    set by_rel [dict create]; set by_name [dict create]
    foreach x [dict get $new inputs] { dict set by_rel [dict get $x rel] $x; dict lappend by_name [file tail [dict get $x rel]] $x }
    set ins {}; set used {}
    foreach x [dict get $old inputs] {
        set rel [dict get $x rel]
        set y ""
        if {[dict exists $by_rel $rel]} {
            set y [dict get $by_rel $rel]
        } elseif {[dict exists $by_name [file tail $rel]] && [llength [dict get $by_name [file tail $rel]]] == 1} {
            set y [lindex [dict get $by_name [file tail $rel]] 0]
        }
        set e [dict create file $rel recorded [dict get $x sha256] now "" path "" status ""]
        if {$y eq ""} {
            dict set e status "not read now"
        } else {
            dict set e path [dict get $y path]; dict set e now [dict get $y sha256]
            lappend used [dict get $y path]
            if {![dict get $y exists]} {
                dict set e status missing
            } elseif {[dict get $x sha256] eq "" || [dict get $y sha256] eq ""} {
                dict set e status "not compared (no SHA-256)"
            } elseif {[dict get $x sha256] eq [dict get $y sha256]} {
                dict set e status same
            } else {
                dict set e status differs
            }
        }
        lappend ins $e
    }
    foreach y [dict get $new inputs] {
        if {[dict get $y path] ni $used} { lappend ins [dict create file [dict get $y rel] recorded "" now [dict get $y sha256] path [dict get $y path] status "not in the record"] }
    }
    dict set out inputs $ins
    # the files written: by step and name
    set outs_cmp {}
    foreach x [dict get $old outputs] {
        set tail [file tail [dict get $x path]]
        set y ""
        foreach w [dict get $new outputs] { if {[dict get $w step] eq [dict get $x step] && [file tail [dict get $w path]] eq $tail} { set y $w } }
        set e [dict create step [dict get $x step] file $tail path "" status ""]
        if {$y eq "" || ![dict get $y exists]} {
            dict set e status "not written by the rerun"
        } else {
            dict set e path [dict get $y path]
            if {[dict get $x sha256] eq "" || [dict get $y sha256] eq ""} {
                dict set e status "not compared (no SHA-256)"
            } elseif {[dict get $x sha256] eq [dict get $y sha256]} {
                dict set e status same
            } else {
                dict set e status differs
            }
        }
        lappend outs_cmp $e
    }
    dict set out outputs $outs_cmp
    # each step's results
    set steps {}; set bad {}
    foreach x [dict get $old steps] {
        set id [dict get $x id]
        set e [dict create step $id title [dict get $x title] verdict "" detail ""]
        set y [_step_of $new $id]
        if {$y eq "" || [dict get $y type] ne [dict get $x type]} {
            dict set e verdict missing; dict set e detail "not in the rerun (or of another type)"
            lappend steps $e; lappend bad $id; continue
        }
        if {[dict get $y error] ne ""} {
            dict set e verdict "not run"; dict set e detail "it failed: [dict get $y error]"
            lappend steps $e; lappend bad $id; continue
        }
        set nouts [dict create]
        foreach ou [dict get $y outputs] { dict set nouts [dict get $ou port] $ou }
        set worst identical; set why {}
        foreach ou [dict get $x outputs] {
            set port [dict get $ou port]
            if {![dict exists $nouts $port]} { set worst differs; lappend why "no output $port now"; continue }
            set nu [dict get $nouts $port]
            if {[dict get $ou kind] ne "table" || [dict get $nu kind] ne "table"} {
                if {[dict get $ou kind] ne [dict get $nu kind]} { set worst differs; lappend why "$port is a [dict get $nu kind] now, a [dict get $ou kind] recorded"; continue }
                if {[dict get $nu words] ne [dict get $ou words]} { set worst differs; lappend why "$port: [dict get $nu words], recorded [dict get $ou words]" }
                continue
            }
            if {[dict get $nu columns] ne [dict get $ou columns] || [dict get $nu rows] != [dict get $ou rows]} {
                set worst differs
                lappend why "$port: [::vmdkit::table::_n [dict get $nu rows] row] × [::vmdkit::table::_n [llength [dict get $nu columns]] column], recorded [dict get $ou rows] × [llength [dict get $ou columns]]"
                continue
            }
            # the same text (to 8 digits, as written) and the same statistics
            # in full: identical; else within the tolerances, or not
            set hashed [expr {[dict get $ou csv_sha256] ne "" && [dict get $nu csv_sha256] ne ""}]
            set same_text [expr {$hashed && [dict get $ou csv_sha256] eq [dict get $nu csv_sha256]}]
            set nowst [dict create]
            foreach st [dict get $nu stats] { dict set nowst [dict get $st column] $st }
            set exact 1; set off {}
            foreach st [dict get $ou stats] {
                set c [dict get $st column]
                if {![dict exists $nowst $c]} { set exact 0; lappend off "$port.$c: no statistics now"; continue }
                foreach q {n mean min max} {
                    set a [dict get $nowst $c $q]; set b [dict get $st $q]
                    if {[_close $a $b 0 0]} continue
                    set exact 0
                    if {![_close $a $b $rtol $atol]} { lappend off "$port.$c $q [::vmdkit::num::fmt $a], recorded [::vmdkit::num::fmt $b]" }
                }
            }
            if {[llength $off]} {
                set worst differs; lappend why {*}$off
            } elseif {$same_text && !$exact} {
                if {$worst eq "identical"} { set worst "within tolerance" }
                lappend why "$port: the same text, its statistics not the same in full but within the tolerances"
            } elseif {$hashed && !$same_text} {
                if {$worst eq "identical"} { set worst "within tolerance" }
                lappend why "$port: not the same text, its statistics within the tolerances"
            } elseif {!$hashed && !$exact} {
                if {$worst eq "identical"} { set worst "within tolerance" }
                lappend why "$port: its statistics within the tolerances"
            }
        }
        # a file it wrote that differs: as its tables do when they are within
        # the tolerances (a table written again, its last digits apart);
        # else a difference of its own
        foreach w $outs_cmp {
            if {[dict get $w step] ne $id || [dict get $w status] ne "differs"} continue
            if {$worst eq "within tolerance"} {
                set why [linsert $why 0 "the file it wrote, [dict get $w file], differs (as its tables do, within the tolerances)"]
            } else {
                set worst differs
                set why [linsert $why 0 "the file it wrote, [dict get $w file], differs"]
            }
        }
        dict set e verdict $worst
        dict set e detail [join [lrange $why 0 4] "; "]
        if {$worst eq "differs"} { lappend bad $id }
        lappend steps $e
    }
    # a step whose own parameters differ says so; the others follow from
    # a difference before them
    set own [dict create]
    foreach d $pdiff { if {![dict exists $d file]} { dict lappend own [dict get $d step] [dict get $d what] } }
    set first ""
    foreach e $steps { if {[dict get $e step] in $bad} { set first [dict get $e step]; break } }
    set steps [lmap e $steps {
        set id [dict get $e step]
        if {[dict exists $own $id] && [dict get $e verdict] eq "differs"} { dict set e own [join [dict get $own $id] "; "] }
        if {$id in $bad && $id ne $first && ![dict exists $e own]} {
            set graph $new
            if {[_step_of $new $id] eq ""} { set graph $old }
            foreach a [_ancestors $graph $id] { if {$a in $bad} { dict set e follows $a; break } }
        }
        set e
    }]
    dict set out steps $steps
    dict set out first $first
    set count [dict create identical 0 "within tolerance" 0 differs 0 "not run" 0 missing 0]
    foreach e $steps { dict incr count [dict get $e verdict] }
    dict set out summary $count
    set nbad 0
    foreach x $ins { if {[dict get $x status] in {differs missing "not read now"}} { incr nbad } }
    dict set out inputs_differ $nbad
    if {[dict get $count missing] || [dict get $count "not run"]} {
        set verdict incomplete
    } elseif {[dict get $count differs]} {
        set verdict differs
    } elseif {[dict get $count "within tolerance"]} {
        set verdict "reproduced within tolerance"
    } else {
        set verdict reproduced
    }
    dict set out verdict $verdict
    return $out
}

# A comparison as text.
proc ::vmdkit::record::compare_text {v} {
    set call "vmdkit record compare_text"
    foreach k {recorded summary verdict environment protocol inputs outputs steps first inputs_differ} {
        if {[catch {dict get $v $k}]} { ::vmdkit::fail {RECORD VALUE} $call "not a comparison (vmdkit record compare)" }
    }
    set rc [dict get $v recorded]
    set c [dict get $v summary]
    set sw [dict get $rc software]
    if {$sw eq ""} { set sw "a Tcl script" } else { append sw " [dict get $rc version]" }
    set head "Compared with the record of [dict get $rc created] ($sw in [dict get $rc platform]"
    if {[dict get $rc protocol] ne ""} { append head ", protocol \"[dict get $rc protocol]\"" }
    set out [list "$head)."]
    set parts {}
    foreach k {identical "within tolerance" differs "not run" missing} { if {[dict get $c $k]} { lappend parts "[dict get $c $k] $k" } }
    if {![llength $parts]} { lappend parts "no steps" }
    set line "Verdict: [dict get $v verdict] ([join $parts {, }])"
    set nd [dict get $v inputs_differ]
    if {$nd == 1} { append line "; a file read differs from the record" } elseif {$nd > 1} { append line "; $nd files read differ from the record" }
    lappend out "$line."
    if {[dict get $v first] ne ""} {
        foreach e [dict get $v steps] {
            if {[dict get $e step] ne [dict get $v first]} continue
            set line "First difference: [dict get $e step] [dict get $e title]"
            if {[dict exists $e own]} { append line " (its parameters differ: [dict get $e own])" }
            lappend out "$line: [dict get $e detail]"
        }
    }
    lappend out "" "Environment:"
    if {![llength [dict get $v environment]]} { lappend out "  as recorded." }
    foreach e [dict get $v environment] { lappend out "  [dict get $e what] [dict get $e now] (recorded [dict get $e recorded])" }
    lappend out "" "Protocol:"
    set pr [dict get $v protocol]
    if {[dict get $pr same_text]} { lappend out "  the one recorded (the same text)." }
    if {![dict get $pr same_text] && ![llength [dict get $pr differences]]} { lappend out "  the same steps and parameters (its text differs)." }
    foreach d [dict get $pr differences] {
        set line "  [dict get $d step]: [dict get $d what]"
        if {[dict exists $d file]} { append line " (a file name: its content is compared below)" }
        lappend out $line
    }
    lappend out "" "Files read:"
    if {![llength [dict get $v inputs]]} { lappend out "  none" }
    foreach x [dict get $v inputs] { lappend out "  [dict get $x file]: [dict get $x status]" }
    if {[llength [dict get $v outputs]]} {
        lappend out "" "Files written:"
        foreach x [dict get $v outputs] { lappend out "  [dict get $x file] ([dict get $x step]): [dict get $x status]" }
    }
    lappend out "" "Steps:"
    foreach e [dict get $v steps] {
        set line "  [dict get $e step] [dict get $e title]: [dict get $e verdict]"
        if {[dict exists $e follows]} { append line " (follows from [dict get $e follows])" }
        if {[dict exists $e own]} { append line " (its parameters differ: [dict get $e own])" }
        if {[dict get $e detail] ne ""} { append line " — [dict get $e detail]" }
        lappend out $line
    }
    return "[join $out \n]\n"
}

package provide vmdkit::record 1.9.0
