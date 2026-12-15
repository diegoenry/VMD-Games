# vmdkit::node — the node runtime (layer L1). A node is a folder: its
# spec (node.spec, read as data, never run), its code (node.tcl: proc run
# {ctx P in} and its own procedures, in a namespace of its own), its page,
# sample, example, tests and references (docs/nodes.md). A node is added on
# purpose, all or nothing; it is run one at a time by this host, by a
# plugin, or by a host of many (VMDFlow). A run checks what the node is
# given (the spec's ports and parameters) and what it gives back (a value
# of each output's kind, a table with the columns its spec says); it frees
# the selections the node borrowed and the temporary folders it made, also
# after an error or a stop; it runs the node once per member of a set of
# molecules and stacks the tables with a first column system. The node's
# code calls the node API (frames, atoms, tick, note, change …) without a
# prefix, and the kit's commands. From the first VMDFlow (nodes.tcl's run
# and apply, extend.tcl's node API, its checks and its loading all or
# nothing). docs/modules/node.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::json 1.9
package require vmdkit::files 1.9
package require vmdkit::table 1.9
package require vmdkit::spec 1.9
package require vmdkit::record 1.9
package require vmdkit::vmd 1.9
package require vmdkit::job 1.9

namespace eval ::vmdkit::node {
    # the nodes added: name -> {name folder spec ns digest stamp}
    variable nodes {}
    # name -> how many times it was added (a result names the stamp)
    variable loads {}
    # the runs going on, the innermost last: {id node spec notes temps progress log read wrote}
    variable running {}
    variable tokens 0
    # {host id} under which nodes made molecules their own (own, adopt):
    # adopt takes only theirs
    variable owners {}
    # how deep run calls are (a stop asked is forgotten when the outermost begins)
    variable depth 0
    # how deep run calls are in each coroutine (depth: all of them): a
    # coroutine deleted while paused takes its own with it
    variable depths {}
    # (a stop asked, per host, and what each host runs: vmdkit job's, which
    # a run counts in with _enter, so that one stop stops a host's jobs and
    # its node runs; since 0.9.0, node's own before)
    variable tempn 0
    # Tcl's own commands (a new interpreter's), when first asked
    variable tcl_commands ""
    # what a node's folder holds: path -> {need what}
    variable layout {
        node.spec {required "Its spec: name, title, version, help, ports and parameters (vmdkit spec), read as data and never run."}
        node.tcl {required "Its code: proc run {ctx P in}, which returns {port value …}, and its own procedures, in its namespace. It calls the node API without a prefix, and the kit's commands."}
        lib/ {optional "More of its code: .tcl files that node.tcl sources (part of its digest)."}
        README.md {checked "Its page: a part made from node.spec, sample/ and tests/ (tools/check_node.tcl -page write), and the rest by hand: the method, its limits."}
        sample/sample.spec {checked "Its sample: the molecules and tables it runs on, its parameters and frames, and the outputs expected (statements, read as data)."}
        sample/expected/ {checked "The outputs the sample gives, as CSV files (tools/check_node.tcl -sample write)."}
        example.tcl {checked "An example: the node run by the kit's host (vmdkit node run), as a plugin or a script would run it."}
        tests/v1_*.tcl {optional "V1 · known answers: inputs whose answer is known exactly or analytically, made in the test."}
        tests/v2_*.tcl {optional "V2 · an independent reference: the same computation by another program (numpy, scipy …) on the same data."}
        tests/v3_*.tcl {optional "V3 · real data: a published system against published numbers, or a reference program run here."}
        reference/ {optional "What V2 and V3 compare with, made by a script kept beside it, never by hand: each file names the script, its SHA-256, the programs' versions and the date."}
        validation.json {made "What tools/check_node.tcl -write 1 found: the levels reached, the versions, and every file's SHA-256 (vmdkit node validation tells whether it is still current)."}
    }
    # the validation levels (docs/testing.md)
    variable levels {
        V0 {"the contract" "Its spec, its code's rules, its page, sample and example; what it is given checked, what it gives checked; VMD left as found; refusals in its own words; a stop; a set of molecules (tools/check_node.tcl)."}
        V1 {"known answers" "Inputs whose answer is known exactly or analytically, made in the test (tests/v1_*.tcl)."}
        V2 {"an independent reference" "The same computation by another program on the same data (tests/v2_*.tcl, reference/)."}
        V3 {"real data" "A published system against published numbers, or a reference program run here (tests/v3_*.tcl)."}
    }
    # the values on ports: kind -> {what {field what …}}
    variable values {
        "mol" {"A molecule." {kind "mol" molid "its number in VMD" name "its name" frames "its frames" atoms "its atoms"}}
        sel {"Atoms of a molecule, selected at one frame." {kind sel molid "its molecule's number" "text" "the selection" at "the frame it was made at" atoms "how many atoms"}}
        table {"A table (vmdkit table)." {kind table cols "the column names" data "one list of values per column, all as long"}}
        set {"Several molecules or atoms on one port (replicas, systems): a node runs once per member, and its tables get a first column system." {kind set items "the members' values" labels "their names" vars "per member, what {name} stands for in text, selection, file, output file and column parameters"}}
    }
    # a run's context, as the node's code sees it (ctx)
    variable context {
        id "The node's id in the run (the host's; by default its name): its changes are recorded under it."
        node "The node's name."
        folder "The run's folder: names of files to read are taken in it (path)."
        outdir "The folder files written go to (outpath): the run's folder unless the host says otherwise."
        frames "{first F last L step S}: the frames it measures (frames)."
        member "In a set: the member's number, from 0; \"\" otherwise."
        "label" "In a set: the member's name (its system); \"\" otherwise."
        vars "In a set: what {name} stands for (system, and a systems table's columns); {} otherwise."
        first "In a set: the first member's name; \"\" otherwise."
        firsts "In a set: the first member's value of each input that carries the set."
    }
    # the statements of sample/sample.spec: name -> {least most usage what}
    variable sample_statements {
        molecule {2 3 {name structure ?coordinates?} "A molecule loaded from files in sample/ (a PDB's models are its frames)."}
        atoms {3 4 {port molecule selection ?frame?} "An atoms input: atoms of a molecule, selected at a frame (0 when not given)."}
        "mol" {2 2 {port molecule} "A molecule input."}
        table {2 2 {port file} "A table input, read from a CSV or TSV file in sample/."}
        param {2 2 {name value} "A parameter's value; the others keep their defaults."}
        frames {3 3 {first last step} "The frames the run is given (by default 0, -1, 1: every frame)."}
        expect {2 4 {port file ?rtol? ?atol?} "An output expected (a table output, or the file an outfile parameter names: what the node writes), as a CSV file in sample/; numbers compared within atol + rtol·|b| (by default 1e-9 and 1e-12)."}
        picture {1 3 {port ?width height?} "A picture the node writes (the file the outfile parameter port names): a whole PPM, TGA, BMP or PNG, of width × height pixels when they are given. Its pixels are not compared: a render depends on VMD's display."}
    }
    # the rules a node's code keeps
    variable code_rules {
        "It calls the node API (without a prefix), the kit's commands (vmdkit …), VMD's commands and its own procedures."
        "Its procedures are in its namespace, none named like a Tcl or VMD command or like a call of the node API; loading it changes nothing else."
        "It calls tick in every loop over frames: the host shows progress and can stop it there."
        "It takes atoms with atoms, and never deletes or keeps them."
        "It leaves VMD as it found it. A node that declares changes records each change it makes with change."
        "Files it reads are named through path, files it writes through outpath, and written with vmdkit files or vmdkit table write_file."
        "It writes nothing to stdout (note says what it did), and puts no data through expr's ?: (T-EXPR1)."
        "It returns a value for each of its outputs, of the output's kind: a table with the columns its spec says."
    }
    set layout [dict create {*}$layout]
    set levels [dict create {*}$levels]
    set values [dict create {*}$values]
    set context [dict create {*}$context]
    set sample_statements [dict create {*}$sample_statements]
    set code_rules [lrange $code_rules 0 end]
    namespace export {[a-z]*}
    namespace ensemble create
}
# where the node API lives (on the path of every node's namespace), and the
# nodes' namespaces
namespace eval ::vmdkit::node::api {}
namespace eval ::vmdkit::nodes {}

#---------------------------------------------------------------------------
# A node's folder: read as data
#---------------------------------------------------------------------------

proc ::vmdkit::node::_folder {call folder} {
    if {[string trim $folder] eq ""} { ::vmdkit::fail {NODE USAGE} $call "give a node's folder" }
    set d [file normalize [::vmdkit::files::path $folder]]
    if {![file isdirectory $d]} { ::vmdkit::fail {NODE IO} $call "there is no folder $d" }
    return $d
}
proc ::vmdkit::node::_is_name {s} { regexp {^[a-z][a-z0-9_]{0,31}$} $s }

# The files of a folder, by their place in it, sorted: every file, through
# no link to a folder; names starting with a dot, __pycache__ and
# validation.json left out.
proc ::vmdkit::node::folder_files {folder} {
    set d [_folder "vmdkit node folder_files" $folder]
    lsort [_walk $d ""]
}
proc ::vmdkit::node::_walk {d rel} {
    set out {}
    foreach name [lsort [glob -nocomplain -tails -directory [file join $d $rel] *]] {
        if {[string index $name 0] eq "." || $name eq "__pycache__"} continue
        set r $name
        if {$rel ne ""} { set r $rel/$name }
        set p [file join $d $r]
        if {[file type $p] eq "directory"} {
            lappend out {*}[_walk $d $r]
        } elseif {$r ne "validation.json"} {
            lappend out $r
        }
    }
    return $out
}

# The SHA-256 of a node's code: node.spec, node.tcl and the .tcl files in
# lib/, each by its place and its text. A result keeps it: a node whose
# code changed gives results of its own.
proc ::vmdkit::node::digest {folder} {
    set call "vmdkit node digest"
    set d [_folder $call $folder]
    set parts {}
    foreach r [_walk $d ""] {
        if {$r ni {node.spec node.tcl} && !([string match lib/* $r] && [file extension $r] eq ".tcl")} continue
        lappend parts $r [::vmdkit::files::read_text [file join $d $r]]
    }
    ::vmdkit::files::sha256_text [join $parts \0]
}

# The rules a spec is read with: the host's, the port kinds those the node
# host knows (mol, sel, table).
proc ::vmdkit::node::_spec_rules {call rules} {
    if {[catch {dict size $rules}]} { ::vmdkit::fail {NODE USAGE} $call "-rules is a dict (as vmdkit spec parse takes)" }
    set r $rules
    set kinds [list "mol" sel table]
    if {[dict exists $r port_kinds] && [llength [dict get $r port_kinds]]} {
        set other [lmap k [dict get $r port_kinds] { if {$k in $kinds} continue; set k }]
        if {[llength $other]} { ::vmdkit::fail {NODE USAGE} $call "-rules: the node host knows the port kinds mol, sel and table, not [join $other {, }]" }
        set kinds [dict get $r port_kinds]
    }
    dict set r port_kinds $kinds
    return $r
}

# What is wrong with a node's spec beyond what the spec language says.
proc ::vmdkit::node::_node_problems {s name} {
    set out {}
    if {[dict get $s name] ne "" && [dict get $s name] ne $name} {
        lappend out "its name is [dict get $s name], its folder's $name: a node's folder is named like the node"
    }
    if {[dict get $s version] eq ""} { lappend out "it needs a version statement (records keep it with every result)" }
    if {![llength [dict get $s outputs]] && ![dict get $s changes]} {
        set writes 0
        dict for {n p} [dict get $s params] { if {[dict get $p kind] eq "outfile"} { set writes 1 } }
        if {!$writes} { lappend out "it gives no output, changes nothing and writes no file: give it an out statement" }
    }
    return $out
}

# A node's spec read from its folder, checked; an error (VALUE) says every
# problem.
proc ::vmdkit::node::_read_spec {call d rules} {
    set f [file join $d node.spec]
    if {![file isfile $f]} { ::vmdkit::fail {NODE IO} $call "$d has no node.spec (the node's spec)" }
    set src [::vmdkit::files::read_text $f]
    set probs [::vmdkit::spec::lint $src -rules $rules]
    if {![llength $probs]} {
        set s [::vmdkit::spec::parse $src -rules $rules]
        set probs [_node_problems $s [file tail $d]]
    }
    if {[llength $probs]} { ::vmdkit::fail {NODE VALUE} $call "[file tail $d]/node.spec: [join $probs {; }]" }
    return $s
}

# What is wrong with a node's folder, read as data (nothing is run): its
# name, its spec, its sample's statements. A list of sentences.
proc ::vmdkit::node::lint {folder args} {
    set call "vmdkit node lint"
    set o [::vmdkit::opts NODE $call {-rules {}} $args]
    set d [_folder $call $folder]
    set rules [_spec_rules $call [dict get $o -rules]]
    set name [file tail $d]
    set out {}
    if {![_is_name $name]} { lappend out "the folder's name, \"$name\", is not a node's name: a lowercase letter, then lowercase letters, digits or _ (at most 32)" }
    foreach f {node.spec node.tcl} {
        if {![file isfile [file join $d $f]]} { lappend out "there is no $f" }
    }
    if {[file isfile [file join $d node.spec]]} {
        set src [::vmdkit::files::read_text [file join $d node.spec]]
        set sp [::vmdkit::spec::lint $src -rules $rules]
        lappend out {*}[lmap p $sp { string cat "node.spec: " $p }]
        if {![llength $sp]} {
            set s [::vmdkit::spec::parse $src -rules $rules]
            lappend out {*}[lmap p [_node_problems $s $name] { string cat "node.spec: " $p }]
            if {[file isfile [file join $d sample sample.spec]]} {
                if {[catch {_sample $call $d $s} why]} { lappend out [_unprefix $call $why] }
            }
        }
    }
    return $out
}
proc ::vmdkit::node::_unprefix {call msg} {
    if {[string match "$call: *" $msg]} { return [string range $msg [string length "$call: "] end] }
    return $msg
}

#---------------------------------------------------------------------------
# The sample: sample/sample.spec, statements read as data
#---------------------------------------------------------------------------

# A node's sample, read: {molecules {name {structure coordinates}} inputs
# {port {kind … }} params {name value} frames {first last step} expect
# {port {file rtol atol}}}. Files are full paths in sample/. A spec (of the
# node) checks the ports and parameters named.
proc ::vmdkit::node::sample {folder} {
    set call "vmdkit node sample"
    set d [_folder $call $folder]
    set s [_read_spec $call $d {}]
    _sample $call $d $s
}
proc ::vmdkit::node::_sample {call d s} {
    variable sample_statements
    set dir [file join $d sample]
    set f [file join $dir sample.spec]
    if {![file isfile $f]} { ::vmdkit::fail {NODE IO} $call "[file tail $d] has no sample/sample.spec" }
    if {[catch {::vmdkit::spec::_commands [::vmdkit::files::read_text $f]} sts]} {
        ::vmdkit::fail {NODE VALUE} $call "sample/sample.spec: [_unprefix {vmdkit spec parse} $sts]"
    }
    set out [dict create molecules {} inputs {} params {} frames {first 0 last -1 step 1} expect {} pictures {}]
    set probs {}
    foreach st $sts {
        lassign $st line words
        set w [lassign $words what]
        set at "sample/sample.spec line $line"
        if {![dict exists $sample_statements $what]} {
            lappend probs "$at: \"$what\" is not a statement of a sample ([join [dict keys $sample_statements] {, }])"
            continue
        }
        lassign [dict get $sample_statements $what] least most usage
        if {[llength $w] < $least || [llength $w] > $most} {
            lappend probs "$at: $what takes $usage"
            continue
        }
        switch -- $what {
            molecule {
                lassign $w name structure coords
                if {[dict exists $out molecules $name]} { lappend probs "$at: a molecule $name is there already"; continue }
                set files [list [file join $dir $structure]]
                if {$coords ne ""} { lappend files [file join $dir $coords] }
                foreach x $files { if {![file isfile $x]} { lappend probs "$at: there is no file [_rel $d $x]" } }
                set c ""
                if {$coords ne ""} { set c [file join $dir $coords] }
                dict set out molecules $name [list [file join $dir $structure] $c]
            }
            atoms - "mol" - table {
                set port [lindex $w 0]
                if {[catch {::vmdkit::spec::port $s in $port} pd]} { lappend probs "$at: the node has no input $port"; continue }
                set kind [dict get $pd kind]
                set want [dict get {atoms sel "mol" mol table table} $what]
                if {$kind ne $want} { lappend probs "$at: input $port is of kind $kind, not $want"; continue }
                if {[dict exists $out inputs $port]} { lappend probs "$at: input $port is given twice"; continue }
                if {$what eq "table"} {
                    set x [file join $dir [lindex $w 1]]
                    if {![file isfile $x]} { lappend probs "$at: there is no file [_rel $d $x]"; continue }
                    dict set out inputs $port [dict create kind table file $x]
                } else {
                    set m [lindex $w 1]
                    if {![dict exists $out molecules $m]} { lappend probs "$at: no molecule $m comes before (a molecule statement)"; continue }
                    if {$what eq "atoms"} {
                        set fr [lindex $w 3]
                        if {$fr eq ""} { set fr 0 }
                        if {[catch {::vmdkit::num::whole $fr -min 0} fr]} { lappend probs "$at: the frame is a whole number, 0 or more"; continue }
                        dict set out inputs $port [dict create kind sel molecule $m "text" [lindex $w 2] at $fr]
                    } else {
                        dict set out inputs $port [dict create kind "mol" molecule $m]
                    }
                }
            }
            param {
                lassign $w n v
                if {![dict exists $s params $n]} { lappend probs "$at: the node has no parameter $n"; continue }
                set why [::vmdkit::spec::why $s $n $v]
                if {$why ne ""} { lappend probs "$at: [dict get $s params $n title] $why"; continue }
                dict set out params $n $v
            }
            frames {
                set fr [dict create]
                foreach k {first last step} v $w lo {0 -1 1} {
                    if {[catch {::vmdkit::num::whole $v -min $lo} n]} { lappend probs "$at: $k is a whole number, $lo or more"; continue }
                    dict set fr $k $n
                }
                if {[dict size $fr] == 3} { dict set out frames $fr }
            }
            expect {
                lassign $w port file rtol atol
                # (an output, or the file an outfile parameter names: what a
                # node that writes files writes)
                if {![catch {::vmdkit::spec::port $s out $port} pd]} {
                    # (a molecule or atoms output is compared as a table of
                    # what it is: its frames and atoms, the atoms it holds)
                    if {[dict get $pd kind] ni {table mol sel}} { lappend probs "$at: output $port is of kind [dict get $pd kind]: tables, molecules and atoms are compared"; continue }
                    set what output
                } elseif {[dict exists $s params $port] && [dict get $s params $port kind] eq "outfile"} {
                    set what written
                } else {
                    lappend probs "$at: the node has no output $port, nor a file parameter $port (outfile)"; continue
                }
                if {$rtol eq ""} { set rtol 1e-9 }
                if {$atol eq ""} { set atol 1e-12 }
                foreach t [list $rtol $atol] {
                    if {![::vmdkit::num::isnum $t] || [::vmdkit::num::dec $t] < 0} { lappend probs "$at: a tolerance is a number, 0 or more, not \"$t\"" }
                }
                dict set out expect $port [dict create file [file join $dir $file] rtol $rtol atol $atol what $what]
            }
            picture {
                lassign $w port pw ph
                if {![dict exists $s params $port] || [dict get $s params $port kind] ne "outfile"} {
                    lappend probs "$at: the node has no file parameter $port (outfile): a picture is a file it writes"; continue
                }
                if {[llength $w] == 2} { lappend probs "$at: a picture's width and height come together"; continue }
                set ok 1
                foreach v [list $pw $ph] {
                    if {$v ne "" && [catch {::vmdkit::num::whole $v -min 1 -max 100000}]} { set ok 0 }
                }
                if {!$ok} { lappend probs "$at: a picture's width and height are whole numbers of pixels, 1 or more"; continue }
                if {[dict exists $out pictures $port] || [dict exists $out expect $port]} { lappend probs "$at: $port is expected twice"; continue }
                set size {}
                if {$pw ne ""} { set size [list [::vmdkit::num::whole $pw] [::vmdkit::num::whole $ph]] }
                dict set out pictures $port [dict create size $size]
            }
        }
    }
    foreach ip [dict get $s inputs] {
        set port [dict get $ip port]
        if {![dict get $ip optional] && ![dict exists $out inputs $port]} { lappend probs "sample/sample.spec: it gives no input $port" }
    }
    if {[llength $probs]} { ::vmdkit::fail {NODE VALUE} $call [join $probs {; }] }
    return $out
}
proc ::vmdkit::node::_rel {d f} {
    set n [string length $d]
    if {[string range $f 0 $n] eq "$d/"} { return [string range $f [expr {$n + 1}] end] }
    return $f
}

#---------------------------------------------------------------------------
# Adding a node: its code, in its own namespace, all or nothing
#---------------------------------------------------------------------------

# Add the node of a folder: its spec read and checked, its code sourced in
# its namespace (::vmdkit::nodes::<name>, whose path is the node API).
# Added again from the same folder, the new code takes the old one's
# place. Nothing changes when it fails: a node's code may define its own
# procedures only. Returns the node's name.
proc ::vmdkit::node::add {folder args} {
    set call "vmdkit node add"
    variable nodes; variable running; variable loads
    set o [::vmdkit::opts NODE $call {-rules {}} $args]
    if {[llength $running]} { ::vmdkit::fail {NODE STATE} $call "a node is running: add nodes when it is over" }
    set d [_folder $call $folder]
    set name [file tail $d]
    if {![_is_name $name]} {
        ::vmdkit::fail {NODE VALUE} $call "the folder's name, \"$name\", is not a node's name: a lowercase letter, then lowercase letters, digits or _ (at most 32)"
    }
    if {[dict exists $nodes $name] && [dict get $nodes $name folder] ne $d} {
        ::vmdkit::fail [list NODE EXISTS $name] $call "a node $name is added already, from [dict get $nodes $name folder]: remove it first"
    }
    set rules [_spec_rules $call [dict get $o -rules]]
    set s [_read_spec $call $d $rules]
    set code [file join $d node.tcl]
    if {![file isfile $code]} { ::vmdkit::fail {NODE IO} $call "$d has no node.tcl (the node's code)" }
    set ns ::vmdkit::nodes::$name
    # the node as it was, when it was added before: put back if this fails
    set old ""
    if {[namespace exists $ns]} { set old [_save_ns $ns] }
    set before [_world $ns]
    catch {namespace delete $ns}
    namespace eval $ns [list namespace path ::vmdkit::node::api]
    set failed [catch {namespace eval $ns [list ::source -encoding utf-8 $code]} err]
    if {$failed} {
        set why "node.tcl: [string trim $err]"
    } else {
        set why [_code_problems $ns $before]
    }
    if {$why ne ""} {
        _undo_world $ns $before
        catch {namespace delete $ns}
        if {$old ne ""} { _restore_ns $ns $old }
        ::vmdkit::fail {NODE VALUE} $call "$name: $why"
    }
    dict incr loads $name
    dict set nodes $name [dict create name $name folder $d spec $s ns $ns digest [digest $d] stamp [dict get $loads $name]]
    return $name
}

# Why a node's code, just sourced, breaks the rules ("" when it does not):
# no proc run {ctx P in}; procedures named like Tcl's, VMD's or the API's
# commands; anything changed outside its namespace.
proc ::vmdkit::node::_code_problems {ns before} {
    if {[info procs ${ns}::run] eq ""} { return "node.tcl defines no proc run {ctx P in}" }
    set args [info args ${ns}::run]
    set defaults [lmap a $args { if {![info default ${ns}::run $a -]} continue; set a }]
    if {$args ne {ctx P in} || [llength $defaults]} {
        return "its proc run takes \{[join $args]\}: it takes ctx P in, the node's context, parameters and inputs"
    }
    set bad {}
    set tcl [_tcl_commands]
    set vmd [::vmdkit::vmd::commands]
    set api [dict keys [api]]
    foreach p [lsort [info procs ${ns}::*]] {
        set t [namespace tail $p]
        if {$t in $api} {
            lappend bad "its procedure $t is named like the node API's $t: name it otherwise"
        } elseif {$t in $tcl} {
            lappend bad "its procedure $t is named like Tcl's command $t, which it would hide from its own code (T-NS2): name it otherwise"
        } elseif {$t in $vmd} {
            lappend bad "its procedure $t is named like VMD's command $t, which it would hide from its own code (T-NS2): name it otherwise"
        }
    }
    set after [_world $ns]
    lappend bad {*}[_world_diff $before $after]
    join $bad "; "
}

# Tcl's own commands (a new interpreter's, as this Tcl has them).
proc ::vmdkit::node::_tcl_commands {} {
    variable tcl_commands
    if {$tcl_commands eq ""} {
        set i [interp create]
        set tcl_commands [lmap c [$i eval {info commands}] { string trimleft $c : }]
        interp delete $i
    }
    return $tcl_commands
}

# What a node's code could change outside its namespace: the procedures of
# every other namespace, the namespaces, the global variables (scalars by
# value), the packages provided.
proc ::vmdkit::node::_world {ns} {
    set procs [dict create]
    _procs_in :: $ns procs
    set spaces [lsort [_spaces :: $ns]]
    set vars [dict create]
    foreach v [info vars ::*] {
        set t [string trimleft $v :]
        if {$t in {errorInfo errorCode}} continue
        if {[array exists $v]} {
            dict set vars $t [list array [array size $v]]
        } elseif {[info exists $v]} {
            dict set vars $t [list scalar [set $v]]
        }
    }
    set pkgs [dict create]
    foreach p [package names] {
        set v [package provide $p]
        if {$v ne ""} { dict set pkgs $p $v }
    }
    dict create procs $procs spaces $spaces vars $vars packages $pkgs
}
proc ::vmdkit::node::_procs_in {space skip var} {
    upvar 1 $var out
    foreach p [info procs [string trimright $space :]::*] { dict set out $p [_procdef $p] }
    foreach c [namespace children $space] {
        if {$c eq $skip} continue
        _procs_in $c $skip out
    }
}
proc ::vmdkit::node::_spaces {space skip} {
    set out {}
    foreach c [namespace children $space] {
        if {$c eq $skip} continue
        lappend out $c {*}[_spaces $c $skip]
    }
    return $out
}
proc ::vmdkit::node::_procdef {p} {
    set args {}
    foreach a [info args $p] {
        if {[info default $p $a d]} { lappend args [list $a $d] } else { lappend args $a }
    }
    list $args [info body $p]
}
# The kit's own packages a node's code loaded (package require
# vmdkit::linalg: what it needs, said where it is added): their namespaces
# and procedures are not changes of the node's.
proc ::vmdkit::node::_kit_loaded {before after} {
    set out {}
    foreach p [dict keys [dict get $after packages]] {
        if {[dict exists $before packages $p] || ![string match vmdkit::* $p]} continue
        lappend out ::$p
    }
    return $out
}
proc ::vmdkit::node::_kits {name spaces} {
    foreach k $spaces { if {$name eq $k || [string match ${k}::* $name]} { return 1 } }
    return 0
}
# What changed outside the node's namespace, in sentences.
proc ::vmdkit::node::_world_diff {before after} {
    set out {}
    set kits [_kit_loaded $before $after]
    set b [dict get $before procs]; set a [dict get $after procs]
    dict for {p d} $a { if {![dict exists $b $p] && [_kits [namespace qualifiers $p] $kits]} { dict unset a $p } }
    set added [lmap p [dict keys $a] { if {[dict exists $b $p]} continue; set p }]
    set changed [lmap p [dict keys $a] { if {![dict exists $b $p] || [dict get $b $p] eq [dict get $a $p]} continue; set p }]
    set removed [lmap p [dict keys $b] { if {[dict exists $a $p]} continue; set p }]
    if {[llength $added]} { lappend out "it defines [_some $added] outside its namespace (define its procedures as proc name, in its own)" }
    if {[llength $changed]} { lappend out "it changes [_some $changed], which are not its own" }
    if {[llength $removed]} { lappend out "it removes [_some $removed], which are not its own" }
    set sb [dict get $before spaces]
    set new [lmap n [dict get $after spaces] { if {$n in $sb || [_kits $n $kits]} continue; set n }]
    if {[llength $new]} { lappend out "it makes the namespace [_some $new] when it is added (a package it loads? load it in run, with need_plugin)" }
    set vb [dict get $before vars]; set va [dict get $after vars]
    set gv [lmap v [dict keys $va] { if {[dict exists $vb $v] && [dict get $vb $v] eq [dict get $va $v]} continue; set v }]
    if {[llength $gv]} { lappend out "it sets the global variable [_some $gv] (a variable of its own is declared with variable)" }
    set pb [dict get $before packages]
    set np [lmap p [dict keys [dict get $after packages]] { if {[dict exists $pb $p] || [string match vmdkit::* $p]} continue; set p }]
    if {[llength $np]} { lappend out "it loads the package [_some $np] when it is added (load it in run, with need_plugin)" }
    return $out
}
proc ::vmdkit::node::_some {l} {
    set l [lsort $l]
    set t [join [lrange $l 0 4] ", "]
    if {[llength $l] > 5} { append t " …" }
    return $t
}
# Put back what a refused node's code changed outside its namespace.
proc ::vmdkit::node::_undo_world {ns before} {
    set after [_world $ns]
    # (the kit's packages it loaded stay: they are whole, and harmless)
    set kits [_kit_loaded $before $after]
    set b [dict get $before procs]
    dict for {p d} [dict get $after procs] {
        if {![dict exists $b $p] && ![_kits [namespace qualifiers $p] $kits]} { catch {rename $p ""} }
    }
    dict for {p d} $b {
        if {[info procs $p] eq "" || [_procdef $p] ne $d} {
            catch { namespace eval [namespace qualifiers $p] {}; proc $p {*}$d }
        }
    }
    foreach n [lsort -decreasing [dict get $after spaces]] {
        if {$n ni [dict get $before spaces] && ![_kits $n $kits]} { catch {namespace delete $n} }
    }
    set vb [dict get $before vars]
    dict for {v d} [dict get $after vars] {
        if {![dict exists $vb $v]} { catch {unset ::$v} }
    }
    dict for {v d} $vb {
        if {[lindex $d 0] eq "scalar" && ![array exists ::$v]} { catch {set ::$v [lindex $d 1]} }
    }
    dict for {p v} [dict get $after packages] {
        if {![dict exists $before packages $p] && ![string match vmdkit::* $p]} { catch {package forget $p} }
    }
}
# A node's namespace kept (its procedures and variables), and made again.
proc ::vmdkit::node::_save_ns {ns} {
    set procs [dict create]
    foreach p [info procs ${ns}::*] { dict set procs [namespace tail $p] [_procdef $p] }
    set vars [dict create]
    foreach v [info vars ${ns}::*] {
        if {[array exists $v]} { dict set vars [namespace tail $v] [list array [array get $v]] } elseif {[info exists $v]} { dict set vars [namespace tail $v] [list scalar [set $v]] }
    }
    dict create procs $procs vars $vars path [namespace eval $ns {namespace path}]
}
proc ::vmdkit::node::_restore_ns {ns saved} {
    namespace eval $ns [list namespace path [dict get $saved path]]
    dict for {p d} [dict get $saved procs] { proc ${ns}::$p {*}$d }
    dict for {v d} [dict get $saved vars] {
        if {[lindex $d 0] eq "array"} { array set ${ns}::$v [lindex $d 1] } else { set ${ns}::$v [lindex $d 1] }
    }
}

# Remove a node: its namespace and its entry.
proc ::vmdkit::node::remove {name} {
    set call "vmdkit node remove"
    variable nodes; variable running
    if {[llength $running]} { ::vmdkit::fail {NODE STATE} $call "a node is running: remove nodes when it is over" }
    set e [_entry $call $name]
    catch {namespace delete [dict get $e ns]}
    dict unset nodes $name
    return
}
# The nodes added, sorted.
proc ::vmdkit::node::names {} { variable nodes; lsort [dict keys $nodes] }
# A node added: {name folder spec ns digest stamp}.
proc ::vmdkit::node::about {name} { _entry "vmdkit node about" $name }
# A node's spec.
proc ::vmdkit::node::spec {name} { dict get [_entry "vmdkit node spec" $name] spec }
proc ::vmdkit::node::_entry {call name} {
    variable nodes
    if {![dict exists $nodes $name]} {
        set have [lsort [dict keys $nodes]]
        if {[llength $have]} { set w "the nodes added: [join $have {, }]" } else { set w "no node is added" }
        ::vmdkit::fail {NODE VALUE} $call "there is no node $name ($w; add one with vmdkit node add folder)"
    }
    dict get $nodes $name
}

#---------------------------------------------------------------------------
# Values on ports
#---------------------------------------------------------------------------

# A molecule as a value: {kind mol molid M name N frames F atoms A}.
proc ::vmdkit::node::molecule_value {m} {
    set call "vmdkit node molecule_value"
    ::vmdkit::vmd::_need $call
    if {![::vmdkit::vmd::exists $m]} { ::vmdkit::fail {NODE STATE} $call "molecule $m is not loaded in VMD" }
    ::vmdkit::vmd::value $m
}
# Atoms of a molecule as a value: {kind sel molid M text T at F atoms A},
# selected at frame -at (0 by default).
proc ::vmdkit::node::atoms_value {m sel_text args} {
    set call "vmdkit node atoms_value"
    ::vmdkit::vmd::_need $call
    set o [::vmdkit::opts NODE $call {-at 0} $args]
    if {![::vmdkit::vmd::exists $m]} { ::vmdkit::fail {NODE STATE} $call "molecule $m is not loaded in VMD" }
    set m [::vmdkit::num::whole $m]
    if {[catch {::vmdkit::num::whole [dict get $o -at] -min 0} at]} { ::vmdkit::fail {NODE USAGE} $call "-at is a frame, 0 or more, not \"[dict get $o -at]\"" }
    set nf [::molinfo $m get numframes]
    if {$at >= $nf} { ::vmdkit::fail {NODE VALUE} $call "frame $at: molecule $m has $nf frames" }
    set n [::vmdkit::vmd::scope {
        set s [::vmdkit::vmd::sel $m $sel_text -frame $at]
        $s num
    }]
    dict create kind sel molid $m "text" $sel_text at $at atoms $n
}
# Several molecules or atoms on one port: {kind set items labels vars}.
# Each member has a name (its system), all different; -vars, per member,
# what {name} stands for (by default {system <its name>}).
proc ::vmdkit::node::make_set {items labels args} {
    set call "vmdkit node make_set"
    set o [::vmdkit::opts NODE $call {-vars {}} $args]
    if {[llength $items] != [llength $labels]} { ::vmdkit::fail {NODE VALUE} $call "give a name per member ([llength $items] members, [llength $labels] names)" }
    if {![llength $items]} { ::vmdkit::fail {NODE VALUE} $call "a set has members" }
    if {[llength [lsort -unique $labels]] != [llength $labels]} { ::vmdkit::fail {NODE VALUE} $call "the members' names must differ ([join $labels {, }])" }
    set vars [dict get $o -vars]
    if {![llength $vars]} {
        set vars [lmap l $labels { dict create system $l }]
    } elseif {[llength $vars] != [llength $items]} {
        ::vmdkit::fail {NODE VALUE} $call "give -vars per member ([llength $items] members, [llength $vars] of -vars)"
    }
    set kind ""
    foreach it $items {
        if {[catch {dict get $it kind} k] || $k ni {mol sel}} { ::vmdkit::fail {NODE VALUE} $call "a member is a molecule or atoms value (molecule_value, atoms_value)" }
        if {$kind ne "" && $k ne $kind} { ::vmdkit::fail {NODE VALUE} $call "the members are all molecules, or all atoms" }
        set kind $k
    }
    dict create kind set items $items labels $labels vars $vars
}
proc ::vmdkit::node::is_set {v} {
    expr {![catch {dict get $v kind} k] && $k eq "set" && ![::vmdkit::table::is $v]}
}
# "" when v is a whole value of the kind (mol, sel or table; or a set of
# molecules or atoms), else what is wrong. A molecule must still be loaded.
proc ::vmdkit::node::value_problem {kind v} {
    if {$kind eq "table"} { return [::vmdkit::table::check $v] }
    if {$kind ni {mol sel}} { return "\"$kind\" is not a kind of value (mol, sel or table)" }
    if {[catch {dict get $v kind} k]} { return "it is not a value" }
    if {$k eq "set"} {
        foreach f {items labels} { if {![dict exists $v $f]} { return "a set without $f" } }
        set items [dict get $v items]; set labels [dict get $v labels]
        if {![llength $items]} { return "a set with no member" }
        if {[llength $items] != [llength $labels]} { return "a set of [llength $items] members and [llength $labels] names" }
        if {[llength [lsort -unique $labels]] != [llength $labels]} { return "a set whose members' names are not all different" }
        if {[dict exists $v vars] && [llength [dict get $v vars]] != [llength $items]} { return "a set with vars for [llength [dict get $v vars]] of its [llength $items] members" }
        foreach it $items lab $labels {
            set w [value_problem $kind $it]
            if {$w ne ""} { return "its member $lab: $w" }
        }
        return ""
    }
    if {$k ne $kind} { return "a value of kind $k" }
    if {$kind eq "mol"} { set fields {molid name frames atoms} } else { set fields {molid "text" at atoms} }
    foreach f $fields { if {![dict exists $v $f]} { return "a value without $f" } }
    if {[::vmdkit::vmd::available] && ![::vmdkit::vmd::exists [dict get $v molid]]} { return "molecule [dict get $v molid] is not loaded" }
    return ""
}
# A value in words, for records and messages (no molecule's number: it
# differs from one session to the next).
proc ::vmdkit::node::_describe {v} {
    if {[::vmdkit::table::is $v]} { return [::vmdkit::table::describe $v] }
    if {[catch {dict get $v kind} k]} { return [::vmdkit::record::_words $v] }
    switch -- $k {
        "mol" { return "molecule [dict get $v name]: [dict get $v frames] frames, [dict get $v atoms] atoms" }
        sel { return "atoms \"[dict get $v text]\" of a molecule, at frame [dict get $v at]: [dict get $v atoms] atoms" }
        set { return "a set of [llength [dict get $v items]]: [join [dict get $v labels] {, }]" }
    }
    ::vmdkit::record::_words $v
}

#---------------------------------------------------------------------------
# Running a node
#---------------------------------------------------------------------------

# Run a node added: its inputs (-in, port -> value) and parameters
# (-params, name -> value; the others their defaults) checked, the frames
# the run is given (-frames {first last step}), the folders where names
# are taken (-folder, -outdir), the node's id (-id, by default its name),
# progress (-progress, a command prefix given done and total), notes as
# they come (-log, a command prefix given tag and message), -alone 1: a
# table input with a column system is split by it, the node run on each
# system's rows. Given a set, the node runs once per member (unless whole).
# A node that declares changes first has its own earlier changes put back
# (-putback 0: the host does it).
# Returns {node version id digest stamp kit outputs params frames notes
# seconds read wrote members}.
proc ::vmdkit::node::run {name args} {
    set call "vmdkit node run"
    variable depth; variable depths
    set o [::vmdkit::opts NODE $call {-in {} -params {} -frames {} -folder "" -outdir "" -id "" -progress "" -log "" -alone 0 -putback 1 -alive "" -host "\0"} $args]
    set e [_entry $call $name]
    set s [dict get $e spec]
    # what it is given: checked before anything runs
    set in [_inputs $call $s [dict get $o -in]]
    set P [_params $call $s [dict get $o -params]]
    set frames [_frames_given $call [dict get $o -frames]]
    set folder [dict get $o -folder]
    if {$folder eq ""} { set folder [pwd] }
    set folder [file normalize [::vmdkit::files::path $folder]]
    if {![file isdirectory $folder]} { ::vmdkit::fail {NODE IO} $call "-folder: there is no folder $folder" }
    set outdir [dict get $o -outdir]
    if {$outdir eq ""} { set outdir $folder }
    set outdir [file normalize [::vmdkit::files::path $outdir -in $folder]]
    if {![file isdirectory $outdir]} { ::vmdkit::fail {NODE IO} $call "-outdir: there is no folder $outdir" }
    set id [dict get $o -id]
    if {$id eq ""} { set id $name }
    if {[regexp {\s} $id] || $id eq ""} { ::vmdkit::fail {NODE USAGE} $call "-id is a word, not \"$id\"" }
    # (whose register its changes and molecules are in: -host, else the
    # host of the node running this one, else "")
    set host [dict get $o -host]
    if {$host eq "\0"} { set host [::vmdkit::vmd::host] }
    if {$host ne "" && ![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,63}$} $host]} {
        ::vmdkit::fail {NODE USAGE} $call "-host is a plugin's name (a letter, then letters, digits, _ . -), or \"\" for scripts, not \"$host\""
    }
    foreach k {-alone -putback} {
        if {![string is boolean -strict [dict get $o $k]]} { ::vmdkit::fail {NODE USAGE} $call "$k is 1 or 0" }
    }
    foreach k {-progress -log -alive} {
        if {![string is list [dict get $o $k]]} { ::vmdkit::fail {NODE USAGE} $call "$k is a command prefix" }
    }
    # (its own frames, when it has the frame parameters and they are given)
    if {[dict exists $s params first] && [dict exists $s params last] && [dict exists $s params step]} {
        foreach k {first last step} {
            if {![::vmdkit::num::blank [dict get $P $k]]} { dict set frames $k [dict get $P $k] }
        }
    }
    set ctx [dict create id $id node $name folder $folder outdir $outdir frames $frames member "" "label" "" vars {} first "" firsts {}]
    # (a node that changes VMD, run again: its own changes undone first, as
    # it made them, so that two runs do not add up)
    set undone {}
    if {[dict get $s changes] && [string is true [dict get $o -putback]] && [::vmdkit::vmd::available]} {
        set pb [::vmdkit::vmd::putback -by $id -host $host]
        foreach m [dict get $pb messages] { lappend undone [list warning $m] }
    }
    set co [::vmdkit::vmd::_co]
    incr depth
    dict incr depths $co
    # (a stop asked while the host ran nothing is forgotten: vmdkit job)
    ::vmdkit::job::_enter $host $co
    try {
        set r [_apply $call $e $ctx $P $in [dict get $o -progress] [dict get $o -log] [string is true [dict get $o -alone]] [list [dict get $o -alive] $host]]
    } finally {
        if {[dict exists $depths $co]} {
            incr depth -1
            dict incr depths $co -1
            if {[dict get $depths $co] <= 0} { dict unset depths $co }
        }
        ::vmdkit::job::_leave $host $co
    }
    dict create node $name version [dict get $s version] id $id digest [dict get $e digest] stamp [dict get $e stamp] \
        kit [::vmdkit::version] outputs [dict get $r outputs] params $P frames $frames notes [concat $undone [dict get $r notes]] \
        seconds [dict get $r seconds] read [dict get $r read] wrote [dict get $r wrote] members [dict get $r members] \
        stamps [dict get $r stamps] looked [dict get $r looked]
}

# The inputs given, checked: every port declared, every one not optional
# given, each value of its port's kind (or a set of it).
proc ::vmdkit::node::_inputs {call s given} {
    if {[catch {dict size $given}]} { ::vmdkit::fail {NODE USAGE} $call "-in is a dict, port value …" }
    set ports [lmap ip [dict get $s inputs] { dict get $ip port }]
    dict for {port v} $given {
        if {$port ni $ports} {
            if {[llength $ports]} { set w "its inputs are [join $ports {, }]" } else { set w "it has none" }
            ::vmdkit::fail {NODE USAGE} $call "[dict get $s name] has no input $port ($w)"
        }
    }
    set in [dict create]
    foreach ip [dict get $s inputs] {
        set port [dict get $ip port]
        if {![dict exists $given $port] || [dict get $given $port] eq ""} {
            if {[dict get $ip optional]} continue
            ::vmdkit::fail {NODE USAGE} $call "[dict get $s name] needs its input $port ([dict get $ip title])"
        }
        set v [dict get $given $port]
        set kind [dict get $ip kind]
        if {$kind in {mol sel}} { ::vmdkit::vmd::_need $call }
        set why [value_problem $kind $v]
        if {$why ne ""} {
            set make [dict get {table "vmdkit table new" mol "vmdkit node molecule_value" sel "vmdkit node atoms_value"} $kind]
            ::vmdkit::fail {NODE VALUE} $call "input $port ([dict get $ip title]): $why (make it with $make)"
        }
        dict set in $port $v
    }
    return $in
}
# The parameters given, checked; every one as kept (the defaults for those
# not given).
proc ::vmdkit::node::_params {call s given} {
    if {[catch {dict size $given}]} { ::vmdkit::fail {NODE USAGE} $call "-params is a dict, name value …" }
    set probs [::vmdkit::spec::problems $s $given]
    if {[llength $probs]} { ::vmdkit::fail {NODE VALUE} $call "[dict get $s name]: [join [lmap p $probs { lindex $p 1 }] {; }]" }
    set P [dict create]
    dict for {n p} [dict get $s params] {
        # (left out: its default; given empty: not given)
        set v [dict get $p default]
        if {[dict exists $given $n]} { set v [dict get $given $n] }
        if {[dict get $p kind] ni [list "text" selection]} { set v [string trim $v] }
        dict set P $n [::vmdkit::spec::_norm $p $v]
    }
    return $P
}
# -frames: {first F last L step S}, any left out its default (0, -1, 1).
proc ::vmdkit::node::_frames_given {call f} {
    if {[catch {dict size $f}]} { ::vmdkit::fail {NODE USAGE} $call "-frames is a dict, {first F last L step S}" }
    set out [dict create first 0 last -1 step 1]
    dict for {k v} $f {
        if {![dict exists $out $k]} { ::vmdkit::fail {NODE USAGE} $call "-frames has first, last and step, not $k" }
        if {[::vmdkit::num::blank $v]} continue
        set lo [dict get {first 0 last -1 step 1} $k]
        if {[catch {::vmdkit::num::whole $v -min $lo} n]} { ::vmdkit::fail {NODE USAGE} $call "-frames: $k is a whole number, $lo or more, not \"$v\"" }
        dict set out $k $n
    }
    return $out
}

# A node run: once, or once per member of the sets its inputs carry (the
# member of each set input, the member's rows of each table input with a
# column system); then its tables stacked with a first column system, its
# molecules and atoms made a set again. A node whole runs once.
proc ::vmdkit::node::_apply {call e ctx P in progress log alone alive} {
    set s [dict get $e spec]
    set labels {}; set setports {}
    if {![dict get $s whole]} {
        dict for {port v} $in {
            if {![is_set $v]} continue
            if {[llength $labels] && [dict get $v labels] ne $labels} {
                ::vmdkit::fail {NODE VALUE} $call "[dict get $ctx id]: its inputs carry different sets ([join $labels {, }]; [join [dict get $v labels] {, }])"
            }
            set labels [dict get $v labels]
            lappend setports $port
        }
    }
    if {![llength $setports] && $alone} {
        set seen [dict create]
        dict for {port v} $in {
            if {![::vmdkit::table::is $v] || ![::vmdkit::table::has $v system]} continue
            foreach lab [::vmdkit::table::column $v system] {
                if {![dict exists $seen $lab]} { dict set seen $lab 1; lappend labels $lab }
            }
        }
    }
    if {![llength $labels]} {
        set r [_run1 $call $e $ctx $P $in $progress $log $alive]
        dict set r members {}
        return $r
    }
    set stamps {}; set looked {}
    set n [llength $labels]
    set setvars ""
    foreach port $setports {
        set sv [dict get $in $port]
        if {[dict exists $sv vars] && [llength [dict get $sv vars]] == $n} { set setvars [dict get $sv vars]; break }
    }
    set firsts [dict create]
    foreach port $setports { dict set firsts $port [lindex [dict get $in $port items] 0] }
    set outs [dict create]
    set notes {}; set seconds 0.0; set read {}; set wrote {}
    set i 0
    foreach lab $labels {
        _stopped [dict get $ctx id] [lindex $alive 1]
        set one [dict create]
        dict for {port v} $in {
            if {$port in $setports} {
                dict set one $port [lindex [dict get $v items] $i]
            } elseif {[::vmdkit::table::is $v] && [::vmdkit::table::has $v system]} {
                dict set one $port [::vmdkit::table::only $v system $lab]
            } else {
                dict set one $port $v
            }
        }
        if {$setvars eq ""} { set vars [dict create system $lab] } else { set vars [lindex $setvars $i] }
        set c [dict merge $ctx [dict create member $i "label" $lab vars $vars first [lindex $labels 0] firsts $firsts]]
        set Pm [_with_vars $call [dict get $ctx id] $s $P $vars]
        set part [::vmdkit::part $progress [expr {double($i) / $n}] [expr {double($i + 1) / $n}]]
        set r [_run1 $call $e $c $Pm $one $part $log $alive $lab]
        dict for {port v} [dict get $r outputs] { dict lappend outs $port $v }
        foreach nt [dict get $r notes] { lappend notes [list [lindex $nt 0] "$lab: [lindex $nt 1]"] }
        set seconds [expr {$seconds + [dict get $r seconds]}]
        foreach f [dict get $r read] { if {$f ni $read} { lappend read $f } }
        foreach f [dict get $r wrote] { if {$f ni $wrote} { lappend wrote $f } }
        lappend stamps {*}[dict get $r stamps]
        foreach q [dict get $r looked] { if {$q ni $looked} { lappend looked $q } }
        incr i
    }
    set out [dict create]
    dict for {port vs} $outs {
        if {[::vmdkit::table::is [lindex $vs 0]]} {
            lassign [_same_columns $s $port $labels $vs] tables note
            if {$note ne ""} { lappend notes [list note $note]; _say $log note $note }
            dict set out $port [::vmdkit::table::stack system $labels $tables]
        } else {
            set vars $setvars
            if {$vars eq ""} { set vars [lmap l $labels { dict create system $l }] }
            dict set out $port [dict create kind set items $vs labels $labels vars $vars]
        }
    }
    dict create outputs $out notes $notes seconds $seconds read $read wrote $wrote members $labels stamps $stamps looked $looked
}

# The members' tables of one output, given the same columns before they are
# stacked: when they differ, every column any has (in the order they come),
# the cells a table lacks empty, and a note that says so.
proc ::vmdkit::node::_same_columns {s port labels tables} {
    set all {}
    foreach t $tables { foreach c [::vmdkit::table::columns $t] { if {$c ne "system" && $c ni $all} { lappend all $c } } }
    set lacking {}
    foreach lab $labels t $tables {
        set miss [lmap c $all { if {[::vmdkit::table::has $t $c]} continue; set c }]
        if {[llength $miss]} { lappend lacking "$lab has no [_some $miss]" }
    }
    if {![llength $lacking]} { return [list $tables ""] }
    set title [dict get [::vmdkit::spec::port $s out $port] title]
    set note "$title: the systems' tables differ in columns ([join [lrange $lacking 0 2] {; }][expr {[llength $lacking] > 3 ? "; …" : ""}]): the cells a system lacks are empty"
    set out [lmap t $tables {
        set n [::vmdkit::table::nrows $t]
        ::vmdkit::table::new $all [lmap c $all { if {[::vmdkit::table::has $t $c]} { ::vmdkit::table::column $t $c } else { lrepeat $n "" } }]
    }]
    list $out $note
}

# A node's parameters for one member of a set: {name} in a text,
# selection, file, outfile, column or columns parameter becomes the
# member's value of name. A file written may not take a full path or ../
# from them (a shared table's name would climb out of the folder).
proc ::vmdkit::node::_with_vars {call id s P vars} {
    if {![dict size $vars]} { return $P }
    set map {}
    dict for {k v} $vars { lappend map "\{$k\}" $v }
    dict map {n value} $P {
        set kind [dict get $s params $n kind]
        if {$kind in [list "text" selection file outfile column columns] && [string first "\{" $value] >= 0} {
            if {$kind eq "outfile"} {
                dict for {k v} $vars {
                    if {[string first "\{$k\}" $value] >= 0 && [_climbs $v]} {
                        ::vmdkit::fail {NODE VALUE} $call "$id: \{$k\} is \"$v\" here: a file written may not take a full path or ../ from it ([dict get $s params $n title]: $value)"
                    }
                }
            }
            string map $map $value
        } else {
            set value
        }
    }
}
proc ::vmdkit::node::_climbs {v} {
    if {[string index $v 0] eq "~" || [file pathtype $v] ne "relative"} { return 1 }
    expr {".." in [file split $v] || ".." in [split $v "\\"]}
}

# One run of the node's code: in a scope (its selections freed when it
# ends), its temporary folders removed, the files it wrote heard, its
# outputs checked. An error comes out with its own code, named after the
# node (and the member).
proc ::vmdkit::node::_run1 {call e ctx P in progress log alive {lab ""}} {
    variable running
    set id [dict get $ctx id]
    set who $id
    if {$lab ne ""} { append who ": $lab" }
    lassign $alive alive host
    _stopped $id $host
    set tok [incr ::vmdkit::node::tokens]
    set kept0 [lmap k [::vmdkit::vmd::_kept_keys] { lindex $k 0 }]
    set token [::vmdkit::files::listen [list ::vmdkit::node::_heard $tok]]
    lappend running [dict create id $id node [dict get $e name] spec [dict get $e spec] notes {} temps {} progress $progress log $log alive $alive host $host read {} wrote {} co [::vmdkit::vmd::_co] tok $tok listen $token stamps {} looked {}]
    set t0 [clock microseconds]
    set code [catch {::vmdkit::vmd::_as $host [list ::vmdkit::vmd::scope [list [dict get $e ns]::run $ctx $P $in]]} out opts]
    set seconds [expr {([clock microseconds] - $t0) / 1e6}]
    ::vmdkit::files::unlisten $token
    # (its own frame, found by its token: another coroutine's run may have
    # begun since, while this one was paused)
    set i [_frame_of $tok]
    set fr [lindex $running $i]
    set running [lreplace $running $i $i]
    set gone [_remove_temps [dict get $fr temps]]
    # (coordinates and fields its code kept and gave to no change: let go,
    # also after an error or a stop; since 0.7.1, they were held for good;
    # fields since 0.9.0)
    foreach k [::vmdkit::vmd::_kept_keys] {
        lassign $k key stamp
        if {$stamp eq "" && $key ni $kept0 && [::vmdkit::vmd::_kept_co $key] eq [dict get $fr co]} { ::vmdkit::vmd::_kept_free $key }
    }
    if {$code == 1} {
        set ec [dict get $opts -errorcode]
        if {[lrange $ec 0 2] eq {VMDKIT NODE CANCEL}} { throw {VMDKIT NODE CANCEL} "$who: stopped" }
        # (a molecule deleted while it ran: said so, rather than in VMD's words alone)
        set gone [_gone $in]
        if {[llength $gone]} {
            throw [list VMDKIT NODE STATE] "$who: molecule [join $gone {, }] was deleted while the node ran (VMD: $out)"
        }
        return -code error -errorcode $ec -errorinfo [dict get $opts -errorinfo] "$who: $out"
    }
    if {$code != 0} { ::vmdkit::fail {NODE VALUE} $call "$who: its run ended with [dict get {2 return 3 break 4 continue} $code] (a fault of its code)" }
    set why [_output_problem [dict get $e spec] $P $out]
    if {$why ne ""} { ::vmdkit::fail {NODE VALUE} $call "$who: $why (a fault of its code)" }
    set notes [dict get $fr notes]
    foreach g $gone { lappend notes [list warning "the temporary folder $g could not be removed whole"] }
    dict create outputs $out notes $notes seconds $seconds read [dict get $fr read] wrote [dict get $fr wrote] stamps [dict get $fr stamps] \
        looked [dict get $fr looked]
}
# The molecules of a run's inputs no longer loaded.
proc ::vmdkit::node::_gone {in} {
    if {![::vmdkit::vmd::available]} { return {} }
    set out {}
    dict for {port v} $in {
        if {[::vmdkit::table::is $v] || [catch {dict get $v kind} k]} continue
        set vs [list $v]
        if {$k eq "set"} { set vs [dict get $v items] }
        foreach x $vs {
            if {[dict exists $x molid] && ![::vmdkit::vmd::exists [dict get $x molid]] && [dict get $x molid] ni $out} { lappend out [dict get $x molid] }
        }
    }
    return $out
}
# A stop asked for the run's host (vmdkit node stop, vmdkit job stop), or
# for the job it runs in (vmdkit job cancel)?
proc ::vmdkit::node::_stopped {id host} {
    if {[::vmdkit::job::_asked_host $host] || [::vmdkit::job::_pause]} { throw {VMDKIT NODE CANCEL} "$id: stopped" }
}

# "" when what a node's code returned is its outputs, each of its kind (a
# table with the columns its spec says), else what is wrong.
proc ::vmdkit::node::_output_problem {s P out} {
    if {[catch {dict size $out}]} { return "its run returned \"[string range $out 0 60]\", not {port value …}" }
    set ports [lmap op [dict get $s outputs] { dict get $op port }]
    foreach p [dict keys $out] {
        if {$p ni $ports} {
            if {[llength $ports]} { set w "its outputs are [join $ports {, }]" } else { set w "it has none" }
            return "its run gave \"$p\", which is not one of its outputs ($w)"
        }
    }
    foreach op [dict get $s outputs] {
        set port [dict get $op port]
        if {![dict exists $out $port]} { return "its run gave no value for its output $port" }
        set v [dict get $out $port]
        set why [value_problem [dict get $op kind] $v]
        if {$why ne ""} { return "its output $port: $why" }
        if {[dict get $op kind] eq "table"} {
            set want [::vmdkit::spec::columns $s $port $P]
            set have [::vmdkit::table::columns $v]
            # (a table of several systems: a first column system, then the
            # columns the spec says)
            set cmp $have
            if {[llength $want] && [lindex $have 0] eq "system" && [lindex $want 0] ne "system"} { set cmp [lrange $have 1 end] }
            if {[llength $want] && $cmp ne $want} {
                return "its output $port has the columns [join $have {, }], not [join $want {, }] as its spec says"
            }
        }
    }
    return ""
}

# A file written while a node ran (vmdkit files' listener): the run whose
# token it is hears it when its own code wrote it (its coroutine), and so
# do the runs it is in.
proc ::vmdkit::node::_heard {tok what path} {
    variable running
    if {$what ne "wrote"} return
    set i [_frame_of $tok]
    if {$i < 0} return
    set fr [lindex $running $i]
    # (written by the run's own code: its coroutine's, not by code the event
    # loop ran while it was paused)
    if {[dict get $fr co] ne [info coroutine]} return
    if {$path ni [dict get $fr wrote]} {
        dict lappend fr wrote $path
        lset running $i $fr
    }
}
# A coroutine deleted (ended, or deleted while paused, as a plugin reloaded
# mid-run): its runs go, their listeners and temporary folders with them.
proc ::vmdkit::node::_co_gone {co} {
    variable running; variable depth; variable depths
    set left {}
    foreach fr $running {
        if {[dict get $fr co] ne $co} { lappend left $fr; continue }
        catch {::vmdkit::files::unlisten [dict get $fr listen]}
        catch {_remove_temps [dict get $fr temps]}
    }
    set running $left
    if {[dict exists $depths $co]} {
        incr depth -[dict get $depths $co]
        dict unset depths $co
    }
    ::vmdkit::job::_co_gone $co
}
lappend ::vmdkit::vmd::co_hooks ::vmdkit::node::_co_gone
# The place in running of the run with this token, or -1.
proc ::vmdkit::node::_frame_of {tok} {
    variable running
    set i 0
    foreach fr $running {
        if {[dict get $fr tok] == $tok} { return $i }
        incr i
    }
    return -1
}
# The place in running of the innermost run of the code running (its
# coroutine's), or -1.
proc ::vmdkit::node::_mine {} {
    variable running
    set co [info coroutine]
    for {set i [expr {[llength $running] - 1}]} {$i >= 0} {incr i -1} {
        if {[dict get [lindex $running $i] co] eq $co} { return $i }
    }
    return -1
}

# A temporary folder made by tempdir, removed when the node ends: one file
# at a time, through no link, then the folders, inside the kit's own
# temporary folder only. Returns the folders that could not be removed.
proc ::vmdkit::node::_remove_temps {temps} {
    set root [_temp_root]
    set left {}
    foreach d $temps {
        if {[string range $d 0 [string length $root]] ne "$root/"} { lappend left $d; continue }
        if {[catch {_remove_tree $d}] || [file exists $d]} { lappend left $d }
    }
    return $left
}
proc ::vmdkit::node::_remove_tree {d} {
    foreach name [glob -nocomplain -tails -directory $d * .*] {
        if {$name in {. ..}} continue
        set p [file join $d $name]
        if {[file type $p] eq "directory"} { _remove_tree $p } else { file delete -- $p }
    }
    file delete -- $d
}
proc ::vmdkit::node::_temp_root {} { file join [::vmdkit::files::home] tmp }

# A note: kept with the run, and told to -log.
proc ::vmdkit::node::_say {log tag msg} {
    if {$log eq ""} return
    if {[catch {{*}$log $tag $msg} err]} { ::vmdkit::log warning "vmdkit node: the -log command failed: $err" }
}

# The regular files of folder whose names match one of patterns (* and ?
# only: [ ] { } are names' own), sorted, in full: what the node API's
# files_in finds, and what a host keys on for a result that looked
# (looked: {folder patterns} each). An empty list when the folder is not
# there. Since 0.7.2.
proc ::vmdkit::node::files_in {folder patterns} {
    set call "vmdkit node files_in"
    if {![string is list $patterns]} { ::vmdkit::fail {NODE USAGE} $call "the patterns are a list of words" }
    set out {}
    foreach pat $patterns {
        if {[string first / $pat] >= 0 || [string first \\ $pat] >= 0 || $pat in {. ..} || $pat eq ""} {
            ::vmdkit::fail {NODE USAGE} $call "a pattern names files of the folder (* and ?), not a path: \"$pat\""
        }
        foreach f [::vmdkit::files::glob_path [file join $folder $pat]] {
            if {[file isfile $f] && $f ni $out} { lappend out $f }
        }
    }
    lsort $out
}

# Stop a host's runs (-host, by default the current host's: vmdkit vmd
# host): each stops at its next tick (an error {VMDKIT NODE CANCEL}), a set
# before its next member; other hosts' runs go on (since 0.8.0: before, a
# stop was every host's), and the host's jobs stop too (vmdkit job stop
# asks the same, since 0.9.0). A stop asked while the host runs nothing is
# forgotten when it next begins something. Returns the host.
proc ::vmdkit::node::stop {args} {
    set call "vmdkit node stop"
    set o [::vmdkit::opts NODE $call {-host "\0"} $args]
    set h [dict get $o -host]
    if {$h eq "\0"} { set h [::vmdkit::vmd::host] }
    if {$h ne "" && ![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,63}$} $h]} {
        ::vmdkit::fail {NODE USAGE} $call "-host is a plugin's name (a letter, then letters, digits, _ . -), or \"\" for scripts, not \"$h\""
    }
    ::vmdkit::job::_ask $h
    return $h
}

# A step of a record (vmdkit record) for a run: its spec, parameters,
# outputs, seconds and notes; the files it read and wrote. -inputs: port ->
# {step port}, where each input came from.
proc ::vmdkit::node::record_step {r result args} {
    set call "vmdkit node record_step"
    set o [::vmdkit::opts NODE $call {-inputs {} -label "" -summary ""} $args]
    foreach k {node id outputs params notes seconds read wrote} {
        if {[catch {dict get $result $k}]} { ::vmdkit::fail {NODE USAGE} $call "not a run's result (vmdkit node run): no $k" }
    }
    set s [spec [dict get $result node]]
    set r [::vmdkit::record::step $r [dict get $result id] -spec $s -params [dict get $result params] \
        -outputs [dict get $result outputs] -describe ::vmdkit::node::_describe -seconds [dict get $result seconds] \
        -notes [dict get $result notes] -inputs [dict get $o -inputs] -label [dict get $o -label] -summary [dict get $o -summary]]
    foreach f [dict get $result read] { set r [::vmdkit::record::input $r $f -by [dict get $result id]] }
    foreach f [dict get $result wrote] { set r [::vmdkit::record::output $r $f -by [dict get $result id]] }
    return $r
}

#---------------------------------------------------------------------------
# The node API: what a node's code calls, without a prefix
#---------------------------------------------------------------------------

# name -> {args returns what}
proc ::vmdkit::node::api {} {
    dict create \
        frames {{ctx molid} "frame numbers" "The frames the node measures: its own first, last and step when it has them and they are given, else the run's."} \
        atoms {{value ?selection?} "an atom selection" "An atoms value as an atom selection, made at the value's frame; with a selection, other atoms of the same molecule at that frame. It is freed when the node ends: never delete it, never keep it."} \
        molid {{value} "a molecule's number" "The molecule of a molecule or atoms value; an error when it is no longer loaded."} \
        need_atoms {{sel what} "nothing" "An error, \"<what> has no atoms\", when the selection holds none."} \
        tick {{done total} "nothing" "Progress: done of total steps. Call it in every loop over frames: the host shows it, and stops the node there when asked."} \
        progress {{?lo? ?hi?} "a command prefix" "A progress command for the kit's own computations (-progress): their progress as the share lo to hi (0 to 1) of the node's."} \
        note {{line ?-tag note?} "nothing" "A line of the node's notes, kept with its result and its record (-tag note, warning or info)."} \
        path {{ctx name} "a full path" "A file to read: a relative name is taken in the run's folder, ~ is the home folder. The run notes it as read."} \
        outpath {{ctx name} "a full path" "A file to write: a relative name is taken in the run's output folder."} \
        tempdir {{} "a folder" "A new, empty folder for the node's own files, removed with them when the node ends."} \
        need_plugin {{name ?-version v?} "its version" "Load one of VMD's plugins (package require); an error that names it when this VMD has none."} \
        change {{ctx molid what undo ?-kind other? ?-kept \"\"?} "its stamp" "For a node that declares changes: a change it made to VMD, in words, and the script that undoes it (run at the global level by put back). -kind coords when it moves atoms; -kept: the key of the coordinates it kept before moving them (vmdkit vmd keep_coords), let go with the change."} \
        molecule_value {{molid} "a molecule value" "The value a molecule output carries: {kind mol molid M name N frames F atoms A}."} \
        atoms_value {{molid selection ?-at 0?} "an atoms value" "The value an atoms output carries: {kind sel molid M text T at F atoms A}, the selection made at frame -at."} \
        own {{ctx molid ?-stamp \"\"? ?-member \"\"?} "the molecule" "A molecule the node loaded becomes its own: kept between runs (owned), its earlier one going (deleted, unless the user changed it since). -stamp: what it was loaded from (files and their dates, frames). Under the run's id, a set's member under id/member (-member k: as member k of a set the node makes, since 0.7.2); the checks remove them."} \
        owned {{ctx ?-stamp s? ?-member \"\"?} "a molecule, or \"\"" "The molecule the node made its own in an earlier run, if it is still there; with -stamp, only when it was loaded from that."} \
        adopt {{ctx -stamp s ?-member \"\"?} "a molecule, or \"\"" "A molecule loaded from the same files (-stamp, as own has it) by a node no longer there (the host says which are: vmdkit node run -alive; only molecules nodes made their own are taken), or by another member of the node's set, unchanged since: it becomes the node's own (a note says so), the one it owned before going as own has it. \"\" when there is none."} \
        disown {{ctx -from k} "what was done, a line each" "A node that makes a set (owning its members with -member): the members from k on go, as own has it (a set grown smaller); notes say so. Since 0.7.2."} \
        files_in {{ctx folder patterns} "files, sorted" "The regular files of a folder (a relative name taken in the run's folder) whose names match one of the patterns (* and ?), each noted as read. The run's result says it looked (looked), so that a host keys on what they match: a file added or removed later makes the result stale (vmdkit node files_in). Since 0.7.2."}
}

# The run this call is in (the innermost of the code running: its
# coroutine's); an error when no node runs.
proc ::vmdkit::node::_top {what} {
    variable running
    set i [_mine]
    if {$i < 0} { throw {VMDKIT NODE STATE} "$what: no node is running (the node API is for a node's code)" }
    lindex $running $i
}
proc ::vmdkit::node::_set_top {fr} {
    variable running
    lset running [_mine] $fr
}
proc ::vmdkit::node::_ctx {what ctx} {
    if {[catch {dict get $ctx frames} f] || [catch {dict get $ctx id}] || [catch {dict get $f first}]} {
        throw {VMDKIT NODE USAGE} "$what: its first argument is the node's ctx"
    }
}

proc ::vmdkit::node::api::frames {ctx molid} {
    ::vmdkit::node::_ctx frames $ctx
    set f [dict get $ctx frames]
    if {[catch {::vmdkit::vmd::frames $molid -first [dict get $f first] -last [dict get $f last] -step [dict get $f step]} r opts]} {
        return -code error -errorcode [dict get $opts -errorcode] [::vmdkit::node::_unprefix "vmdkit vmd frames" $r]
    }
    return $r
}
proc ::vmdkit::node::api::atoms {value {sel_text ""}} {
    ::vmdkit::node::_top atoms
    if {[catch {dict get $value kind} k] || $k ne "sel"} { throw {VMDKIT NODE USAGE} "atoms takes an atoms value (an input of kind sel)" }
    set m [molid $value]
    if {$sel_text eq ""} { set sel_text [dict get $value text] }
    if {[catch {::vmdkit::vmd::sel $m $sel_text -frame [dict get $value at]} s opts]} {
        return -code error -errorcode [dict get $opts -errorcode] [::vmdkit::node::_unprefix "vmdkit vmd sel" $s]
    }
    return $s
}
proc ::vmdkit::node::api::molid {value} {
    if {[catch {dict get $value molid} m]} { throw {VMDKIT NODE USAGE} "molid takes a molecule or atoms value" }
    if {![::vmdkit::vmd::exists $m]} { throw {VMDKIT NODE STATE} "molecule $m is no longer loaded in VMD" }
    ::vmdkit::num::whole $m
}
proc ::vmdkit::node::api::need_atoms {sel what} {
    if {[info commands $sel] eq "" || [catch {$sel num} n]} { throw {VMDKIT NODE USAGE} "need_atoms: \"$sel\" is not an atom selection" }
    if {$n == 0} { throw {VMDKIT NODE VALUE} "$what has no atoms" }
    return
}
proc ::vmdkit::node::api::tick {done total} {
    set fr [::vmdkit::node::_top tick]
    ::vmdkit::node::_tick $done $total
}
proc ::vmdkit::node::_tick {done total} {
    variable running
    set i [_mine]
    if {$i < 0} { set h [::vmdkit::vmd::host] } else { set h [dict get [lindex $running $i] host] }
    if {[::vmdkit::job::_asked_host $h]} { throw {VMDKIT NODE CANCEL} "stopped" }
    if {$i < 0} return
    ::vmdkit::tick [dict get [lindex $running $i] progress] $done $total
    # (in a job, the event loop's turn every slice: a Stop pressed is seen,
    # the window stays usable; since 0.9.0)
    if {[::vmdkit::job::_pause]} { throw {VMDKIT NODE CANCEL} "stopped" }
}
proc ::vmdkit::node::api::progress {{lo 0.0} {hi 1.0}} {
    ::vmdkit::node::_top progress
    ::vmdkit::part [list ::vmdkit::node::_tick] $lo $hi
}
proc ::vmdkit::node::api::note {line args} {
    set fr [::vmdkit::node::_top note]
    set o [::vmdkit::opts NODE note {-tag note} $args]
    set tag [dict get $o -tag]
    if {$tag ni {note warning info}} { throw {VMDKIT NODE USAGE} "note: -tag is note, warning or info, not \"$tag\"" }
    set line [string map {\n " " \r " "} $line]
    dict lappend fr notes [list $tag $line]
    ::vmdkit::node::_set_top $fr
    ::vmdkit::node::_say [dict get $fr log] $tag "[dict get $fr id]: $line"
    return
}
proc ::vmdkit::node::api::path {ctx name} {
    ::vmdkit::node::_ctx path $ctx
    set f [::vmdkit::files::path $name -in [dict get $ctx folder]]
    if {![catch {::vmdkit::node::_top path} fr] && $f ni [dict get $fr read]} {
        dict lappend fr read $f
        ::vmdkit::node::_set_top $fr
    }
    return $f
}
proc ::vmdkit::node::api::outpath {ctx name} {
    ::vmdkit::node::_ctx outpath $ctx
    ::vmdkit::files::path $name -in [dict get $ctx outdir]
}
proc ::vmdkit::node::api::tempdir {} {
    set fr [::vmdkit::node::_top tempdir]
    set root [::vmdkit::node::_temp_root]
    file mkdir $root
    set d ""
    for {set k 0} {$k < 100} {incr k} {
        set try [file join $root "node-[pid]-[clock clicks]-[incr ::vmdkit::node::tempn]"]
        if {![file exists $try]} { set d $try; break }
    }
    # (never a folder that was there: it is removed when the node ends)
    if {$d eq ""} { throw {VMDKIT NODE IO} "tempdir: no free name for a temporary folder in $root" }
    file mkdir $d
    dict lappend fr temps $d
    ::vmdkit::node::_set_top $fr
    return $d
}
proc ::vmdkit::node::api::need_plugin {name args} {
    set o [::vmdkit::opts NODE need_plugin {-version ""} $args]
    set v [dict get $o -version]
    set req [list $name]
    if {$v ne ""} { lappend req $v }
    if {[catch {package require {*}$req} got]} {
        set w ""
        if {$v ne ""} { set w " (version $v)" }
        throw [list VMDKIT NODE STATE $name] "this node needs VMD's $name plugin$w, which this VMD does not have: $got"
    }
    return $got
}
proc ::vmdkit::node::api::change {ctx molid what undo args} {
    ::vmdkit::node::_ctx change $ctx
    set fr [::vmdkit::node::_top change]
    set o [::vmdkit::opts NODE change {-kind other -kept ""} $args]
    if {![dict get $fr spec changes]} {
        throw {VMDKIT NODE USAGE} "change: [dict get $fr node] does not declare changes (add the changes statement to its spec)"
    }
    if {[catch {::vmdkit::vmd::change $molid $what $undo -by [dict get $ctx id] -kind [dict get $o -kind] -kept [dict get $o -kept] -host [dict get $fr host]} st opts]} {
        return -code error -errorcode [dict get $opts -errorcode] "change: [::vmdkit::node::_unprefix {vmdkit vmd change} $st]"
    }
    dict lappend fr stamps $st
    ::vmdkit::node::_set_top $fr
    return $st
}
# The key a run's molecules are owned under: its id, a set's member's
# id/member.
proc ::vmdkit::node::_owner {ctx {member ""}} {
    if {$member ne ""} {
        if {[catch {::vmdkit::num::whole $member -min 0} k]} { throw {VMDKIT NODE USAGE} "-member is a member's number, 0 or more, not \"$member\"" }
        return [dict get $ctx id]/$k
    }
    if {[dict get $ctx member] ne ""} { return [dict get $ctx id]/[dict get $ctx member] }
    dict get $ctx id
}
proc ::vmdkit::node::api::own {ctx molid args} {
    ::vmdkit::node::_ctx own $ctx
    set h [dict get [::vmdkit::node::_top own] host]
    set o [::vmdkit::opts NODE own {-stamp "" -member ""} $args]
    set key [::vmdkit::node::_owner $ctx [dict get $o -member]]
    if {![::vmdkit::vmd::exists $molid]} { throw {VMDKIT NODE USAGE} "own: there is no molecule $molid" }
    set old [::vmdkit::vmd::owned $key -host $h]
    if {$old ne "" && $old != $molid} {
        set said [::vmdkit::vmd::retire $key -host $h]
        if {$said ne ""} { note $said }
    }
    dict set ::vmdkit::node::owners [list $h [dict get $ctx id]] 1
    ::vmdkit::vmd::own $key $molid -stamp [dict get $o -stamp] -host $h
}
proc ::vmdkit::node::api::owned {ctx args} {
    ::vmdkit::node::_ctx owned $ctx
    set h [dict get [::vmdkit::node::_top owned] host]
    set o [::vmdkit::opts NODE owned {-stamp "" -member ""} $args]
    set key [::vmdkit::node::_owner $ctx [dict get $o -member]]
    if {[dict get $o -stamp] eq ""} { return [::vmdkit::vmd::owned $key -host $h] }
    ::vmdkit::vmd::owned $key -stamp [dict get $o -stamp] -host $h
}
proc ::vmdkit::node::api::adopt {ctx args} {
    ::vmdkit::node::_ctx adopt $ctx
    set fr [::vmdkit::node::_top adopt]
    set o [::vmdkit::opts NODE adopt {-stamp "\0" -member ""} $args]
    if {[dict get $o -stamp] eq "\0"} { throw {VMDKIT NODE USAGE} "adopt: -stamp is needed (what the molecule is loaded from, as own has it)" }
    set key [::vmdkit::node::_owner $ctx [dict get $o -member]]
    set h [dict get $fr host]
    # (its own already: nothing to take over)
    set m [::vmdkit::vmd::owned $key -stamp [dict get $o -stamp] -host $h]
    if {$m ne ""} { return $m }
    set alive [list ::vmdkit::node::_there $h [dict get $fr alive]]
    if {[catch {::vmdkit::vmd::adopt $key [dict get $o -stamp] $alive -host $h} got opts]} {
        return -code error -errorcode [dict get $opts -errorcode] "adopt: [::vmdkit::node::_unprefix {vmdkit vmd adopt} $got]"
    }
    if {$got eq ""} { return "" }
    dict set ::vmdkit::node::owners [list $h [dict get $ctx id]] 1
    set m [dict get $got molid]
    set from [dict get $got from]
    if {[string match #* $from]} {
        set whose "of an earlier run"
    } elseif {[lindex [split $from /] 0] eq [dict get $ctx id]} {
        set whose "of another member of the set"
    } else {
        set whose "of [lindex [split $from /] 0], which is gone"
    }
    note "molecule $m ($whose, loaded from the same files and unchanged since) taken over"
    if {[dict get $got said] ne ""} { note [dict get $got said] }
    return $m
}
# Whether the key of id is there, for adopt: a key of the host's that no
# node made its own (the host's own, not a node's) always is; a node's, as
# the host's -alive says (none: every node is). (Other hosts' keys are in
# their own registers: adopt never sees them, since 0.7.0.)
proc ::vmdkit::node::_there {host alive id} {
    variable owners
    if {![dict exists $owners [list $host $id]] || ![llength $alive]} { return 1 }
    {*}$alive $id
}
proc ::vmdkit::node::api::disown {ctx args} {
    ::vmdkit::node::_ctx disown $ctx
    set h [dict get [::vmdkit::node::_top disown] host]
    set o [::vmdkit::opts NODE disown {-from "\0"} $args]
    if {[catch {::vmdkit::num::whole [dict get $o -from] -min 0} k]} { throw {VMDKIT NODE USAGE} "disown: -from is a member's number, 0 or more" }
    set said [::vmdkit::vmd::remove_owned_from [dict get $ctx id] $k -host $h]
    foreach line $said { note $line }
    return $said
}
proc ::vmdkit::node::api::files_in {ctx folder patterns} {
    ::vmdkit::node::_ctx files_in $ctx
    set fr [::vmdkit::node::_top files_in]
    set dir [::vmdkit::files::path $folder -in [dict get $ctx folder]]
    if {[catch {::vmdkit::node::files_in $dir $patterns} found opts]} {
        return -code error -errorcode [dict get $opts -errorcode] "files_in: [::vmdkit::node::_unprefix {vmdkit node files_in} $found]"
    }
    set q [list $dir $patterns]
    if {$q ni [dict get $fr looked]} { dict lappend fr looked $q }
    foreach f $found { if {$f ni [dict get $fr read]} { dict lappend fr read $f } }
    ::vmdkit::node::_set_top $fr
    return $found
}
proc ::vmdkit::node::api::molecule_value {molid} {
    if {[catch {::vmdkit::node::molecule_value $molid} v opts]} {
        return -code error -errorcode [dict get $opts -errorcode] [::vmdkit::node::_unprefix "vmdkit node molecule_value" $v]
    }
    return $v
}
proc ::vmdkit::node::api::atoms_value {molid selection args} {
    if {[catch {::vmdkit::node::atoms_value $molid $selection {*}$args} v opts]} {
        return -code error -errorcode [dict get $opts -errorcode] [::vmdkit::node::_unprefix "vmdkit node atoms_value" $v]
    }
    return $v
}

#---------------------------------------------------------------------------
# For people and agents: the contract, a node's page, its validation
#---------------------------------------------------------------------------

# The node contract as data: {layout levels api values context sample code_rules}.
proc ::vmdkit::node::contract {} {
    variable layout; variable levels; variable values; variable context; variable sample_statements; variable code_rules
    set st [dict create]
    dict for {k v} $sample_statements { dict set st $k [list [lindex $v 2] [lindex $v 3]] }
    dict create layout $layout levels $levels api [api] values $values context $context sample $st code_rules $code_rules
}
# The node contract as JSON (format vmdkit-node-contract, version 1), for
# agents and programs writing nodes; the spec language is vmdkit spec
# language_json.
proc ::vmdkit::node::contract_json {} {
    set J ::vmdkit::json
    set c [contract]
    set lay {}
    dict for {k v} [dict get $c layout] { lappend lay [${J}::obj [list path [${J}::str $k] need [${J}::str [lindex $v 0]] what [${J}::str [lindex $v 1]]]] }
    set lev {}
    dict for {k v} [dict get $c levels] { lappend lev $k [${J}::obj [list name [${J}::str [lindex $v 0]] what [${J}::str [lindex $v 1]]]] }
    set api {}
    dict for {k v} [dict get $c api] {
        lassign $v a r w
        lappend api [${J}::obj [list name [${J}::str $k] args [${J}::str $a] returns [${J}::str $r] what [${J}::str $w]]]
    }
    set vals {}
    dict for {k v} [dict get $c values] {
        lassign $v what fields
        set fs {}
        dict for {f d} $fields { lappend fs $f [${J}::str $d] }
        lappend vals $k [${J}::obj [list what [${J}::str $what] fields [${J}::obj $fs]]]
    }
    set ctx {}
    dict for {k v} [dict get $c context] { lappend ctx $k [${J}::str $v] }
    set st {}
    dict for {k v} [dict get $c sample] { lappend st [${J}::obj [list name [${J}::str $k] usage [${J}::str [lindex $v 0]] what [${J}::str [lindex $v 1]]]] }
    ${J}::obj [list format [${J}::str vmdkit-node-contract] version 1 kit [${J}::str [::vmdkit::version]] \
        layout [${J}::arr $lay] levels [${J}::obj $lev] api [${J}::arr $api] values [${J}::obj $vals] \
        context [${J}::obj $ctx] sample [${J}::arr $st] code_rules [${J}::strs [dict get $c code_rules]]]
}

# What VMD shows, as a node that pictures it sees it (its spec's scene):
# vmdkit vmd scene, the frames shown left out when the spec's frame
# parameter is given in P; "" for a node that pictures nothing. A host
# keeps it in a result's key, taken after the run (the node puts back what
# it changed), so that a view turned or a representation added makes the
# picture stale, and back as it was makes it current again.
proc ::vmdkit::node::shown {s P} {
    set call "vmdkit node shown"
    if {![::vmdkit::spec::is $s]} { ::vmdkit::fail {NODE USAGE} $call "not a spec (vmdkit node spec name, or vmdkit spec parse)" }
    if {[catch {dict size $P}]} { ::vmdkit::fail {NODE USAGE} $call "the parameters are a dict, name value ..." }
    if {![dict exists $s scene] || ![dict get $s scene]} { return "" }
    set frames 1
    set fr [dict get $s scene_frame]
    if {$fr ne "" && [dict exists $P $fr] && ![::vmdkit::num::blank [dict get $P $fr]]} { set frames 0 }
    ::vmdkit::vmd::scene -frames $frames
}

# The part of a node's page made from its folder (node.spec, sample/,
# tests/, reference/), as Markdown between its two marks. Nothing is run.
proc ::vmdkit::node::page {folder} {
    set call "vmdkit node page"
    set d [_folder $call $folder]
    set s [_read_spec $call $d {}]
    set out [list [_page_mark begin] "" "# [dict get $s title]" ""]
    set line "`[dict get $s name]` · version [dict get $s version]"
    if {[dict get $s category] ne ""} { append line " · [dict get $s category]" }
    if {[llength [dict get $s tasks]]} { append line " · tasks: [join [dict get $s tasks] {, }]" }
    lappend out $line "" [dict get $s help] ""
    if {[llength [dict get $s inputs]]} {
        lappend out "## Inputs" ""
        foreach ip [dict get $s inputs] {
            set t "- `[dict get $ip port]` ([dict get $ip kind]): [dict get $ip title]"
            if {[dict get $ip optional]} { append t ", may be left out" }
            lappend out $t
        }
        lappend out ""
    }
    if {[llength [dict get $s outputs]]} {
        lappend out "## Outputs" ""
        foreach op [dict get $s outputs] {
            set t "- `[dict get $op port]` ([dict get $op kind]): [dict get $op title]"
            set cols [lmap cn [dict get $op columns] {
                set w "`$cn`"
                if {[dict exists $op about $cn unit]} { append w " ([dict get $op about $cn unit])" }
                set w
            }]
            if {[llength $cols]} { append t ": [join $cols {, }]" }
            lappend out $t
        }
        lappend out ""
    }
    if {[dict size [dict get $s params]]} {
        lappend out "## Parameters" "" "| Parameter | Default | |" "|---|---|---|"
        dict for {n p} [dict get $s params] {
            set dv [dict get $p default]
            if {$dv ne ""} { set dv "`[::vmdkit::spec::_md $dv]`" }
            set w "**[::vmdkit::spec::_md [dict get $p title]]** ([::vmdkit::spec::_md [::vmdkit::spec::_kind_words $p $s]]). [::vmdkit::spec::_md [dict get $p help]]"
            if {[dict get $p required]} { append w " Required." }
            lappend out "| `$n` | $dv | $w |"
        }
        lappend out ""
    }
    set flags [::vmdkit::spec::_flags $s]
    if {[llength $flags]} { lappend out [join $flags " "] "" }
    if {[llength [dict get $s checks]]} {
        lappend out "Rules:" ""
        foreach ch [dict get $s checks] { lappend out "- [dict get $ch message]" }
        lappend out ""
    }
    if {[llength [dict get $s deviations]]} {
        lappend out "## How it differs from what it follows" ""
        foreach dv [dict get $s deviations] { lappend out "- $dv" }
        lappend out ""
    }
    if {[llength [dict get $s cites]]} {
        lappend out "## References" ""
        foreach k [dict get $s cites] {
            if {[catch {::vmdkit::record::ref_text $k} t]} { set t "`$k` (a reference the kit does not know)" }
            lappend out "- $t"
        }
        lappend out ""
    }
    lappend out {*}[_page_sample $d $s]
    lappend out {*}[_page_validation $d]
    lappend out [_page_mark end]
    join $out \n
}
proc ::vmdkit::node::_page_mark {which} {
    if {$which eq "begin"} {
        return "<!-- vmdkit node page: made from node.spec, sample/, tests/ and reference/ by tools/check_node.tcl -page write. Edit those, not this part. -->"
    }
    return "<!-- end of the part made by tools/check_node.tcl -->"
}
# The page's part, as a node's README.md has it now: "" when it has none.
proc ::vmdkit::node::_page_part {text} {
    set a [string first [_page_mark begin] $text]
    set b [string first [_page_mark end] $text]
    if {$a < 0 || $b < $a} { return "" }
    string range $text $a [expr {$b + [string length [_page_mark end]] - 1}]
}
proc ::vmdkit::node::_page_sample {d s} {
    if {[catch {_sample "vmdkit node page" $d $s} sm]} { return [list "## Sample" "" "The sample cannot be read: [_unprefix {vmdkit node page} $sm]" ""] }
    set out [list "## Sample" ""]
    set ins {}
    dict for {port v} [dict get $sm inputs] {
        switch -- [dict get $v kind] {
            sel {
                lassign [dict get $sm molecules [dict get $v molecule]] st co
                set w "atoms `[dict get $v text]` of [_files_words $d $st $co] at frame [dict get $v at]"
            }
            "mol" {
                lassign [dict get $sm molecules [dict get $v molecule]] st co
                set w [_files_words $d $st $co]
            }
            table { set w "the table `[_rel $d [dict get $v file]]`" }
        }
        lappend ins "`$port`: $w"
    }
    set t "It runs on [join $ins {; }]"
    set fr [dict get $sm frames]
    if {$fr ne {first 0 last -1 step 1}} { append t ", frames [dict get $fr first] to [dict get $fr last] by [dict get $fr step]" }
    if {[dict size [dict get $sm params]]} {
        append t ", with [join [lmap {n v} [dict get $sm params] { string cat "`$n` " [::vmdkit::spec::_md $v] }] {, }]"
    }
    lappend out "$t." ""
    dict for {port pc} [dict get $sm pictures] {
        if {[llength [dict get $pc size]]} {
            lappend out "It writes `$port`: a picture of [join [dict get $pc size] { × }] pixels." ""
        } else {
            lappend out "It writes `$port`: a picture." ""
        }
    }
    dict for {port ex} [dict get $sm expect] {
        if {[dict exists $ex what] && [dict get $ex what] eq "written"} {
            lappend out "It writes `$port` (`[_rel $d [dict get $ex file]]`):" ""
        } else {
            lappend out "It gives `$port` (`[_rel $d [dict get $ex file]]`):" ""
        }
        if {[catch {::vmdkit::table::read_file [dict get $ex file]} tab]} {
            lappend out "(not written yet: tools/check_node.tcl -sample write)" ""
            continue
        }
        set cols [::vmdkit::table::columns $tab]
        lappend out "| [join $cols { | }] |" "|[string repeat ---| [llength $cols]]"
        set n [::vmdkit::table::nrows $tab]
        for {set i 0} {$i < min($n, 5)} {incr i} {
            lappend out "| [join [lmap v [::vmdkit::table::row $tab $i] { ::vmdkit::spec::_md [_cell $v] }] { | }] |"
        }
        if {$n > 5} { lappend out "" "… [expr {$n - 5}] rows more ($n in all)." }
        lappend out ""
    }
    return $out
}
proc ::vmdkit::node::_cell {v} {
    if {[::vmdkit::num::isnum $v] && [string first . $v] >= 0} { return [::vmdkit::num::fmt [::vmdkit::num::dec $v]] }
    return $v
}
proc ::vmdkit::node::_files_words {d st co} {
    set w "`[_rel $d $st]`"
    if {$co ne ""} { append w " with `[_rel $d $co]`" }
    return $w
}
proc ::vmdkit::node::_page_validation {d} {
    variable levels
    set out [list "## Validation" "" "- **V0**, the contract: checked by `tools/check_node.tcl` (its spec, its code's rules, this page, its sample and example; what it is given and gives; VMD left as found; refusals; a stop; a set)."]
    foreach lv {1 2 3} {
        set files [lsort [glob -nocomplain -tails -directory [file join $d tests] v${lv}_*.tcl]]
        foreach f $files {
            set what [_first_comment [file join $d tests $f]]
            set t "- **V$lv**, [lindex [dict get $levels V$lv] 0]: `tests/$f`"
            if {$what ne ""} { append t ". $what" }
            lappend out $t
        }
    }
    foreach f [lsort [glob -nocomplain -tails -directory [file join $d reference] *.json]] {
        if {[catch {::vmdkit::json::parse [::vmdkit::files::read_text [file join $d reference $f]]} ref] || ![dict exists $ref made_by]} continue
        set t "- `reference/$f`: made by `[dict get $ref made_by]`"
        set by {}
        foreach k [lsort [dict keys $ref]] {
            if {$k in {made_by script_sha256 date cases inputs note}} continue
            set v [dict get $ref $k]
            if {[llength $v] == 1 && [string length $v] < 24} { lappend by "$k $v" }
        }
        if {[llength $by]} { append t " ([join $by {, }])" }
        if {[dict exists $ref date]} { append t ", [dict get $ref date]" }
        lappend out $t
    }
    lappend out "" "Whether a check found these, and when: `validation.json` (`vmdkit node validation`)." ""
    return $out
}
# The comment a file begins with, as one paragraph ("" when none).
proc ::vmdkit::node::_first_comment {f} {
    if {[catch {::vmdkit::files::read_text $f} src]} { return "" }
    set words {}
    foreach line [split $src \n] {
        set t [string trim $line]
        if {$t eq "" && ![llength $words]} continue
        if {[string index $t 0] ne "#"} break
        set t [string trim [string trimleft $t #]]
        if {$t eq ""} break
        lappend words $t
    }
    join $words " "
}

# Whether a node's validation.json is still current: {status levels
# checked kit vmd tcl changed added removed kit_build kit_status}. status:
# none (no file), unreadable, current (every file as it was checked) or
# changed. kit_build: the build of the kit that checked it (kit_build; ""
# for a record made before 1.3.0); kit_status: same (the kit loaded now),
# other, or unknown (no build in the record, or none read).
proc ::vmdkit::node::validation {folder} {
    set call "vmdkit node validation"
    set d [_folder $call $folder]
    set f [file join $d validation.json]
    set out [dict create status none levels {} checked "" kit "" vmd "" tcl "" changed {} added {} removed {} kit_build "" kit_status unknown]
    if {![file isfile $f]} { return $out }
    if {[catch {::vmdkit::json::parse [::vmdkit::files::read_text $f]} v] ||
            [catch {dict get $v format} fmt] || $fmt ne "vmdkit-node-validation" || ![dict exists $v files]} {
        dict set out status unreadable
        return $out
    }
    foreach k {levels checked kit vmd tcl kit_build} { if {[dict exists $v $k]} { dict set out $k [dict get $v $k] } }
    if {[dict get $out kit_build] ne ""} {
        if {[dict get $out kit_build] eq [kit_build]} { dict set out kit_status same } else { dict set out kit_status other }
    }
    set was [dict create]
    foreach e [dict get $v files] { dict set was [dict get $e path] [dict get $e sha256] }
    set now [_walk $d ""]
    set changed {}; set added {}; set removed {}
    foreach r $now {
        if {![dict exists $was $r]} { lappend added $r; continue }
        if {[::vmdkit::files::sha256 [file join $d $r]] ne [dict get $was $r]} { lappend changed $r }
    }
    foreach r [dict keys $was] { if {$r ni $now} { lappend removed $r } }
    dict set out changed $changed
    dict set out added $added
    dict set out removed $removed
    if {[llength $changed] || [llength $added] || [llength $removed]} { dict set out status changed } else { dict set out status current }
    return $out
}

# The build of the kit loaded now: the SHA-256 of its code, the files of
# lib, vendor and tools and vmdkit.tcl and pkgIndex.tcl, each by its place
# and its SHA-256 (a line each, "place sha256", in order). The kit's
# repository at a release and a plugin's copy of that release give the
# same. A node's validation.json keeps the build that checked it (since
# 1.3.0). Kept for the session.
proc ::vmdkit::node::kit_build {} {
    variable kit_build
    if {[info exists kit_build] && $kit_build ne ""} { return $kit_build }
    set kit_build [_build_of [::vmdkit::root]]
}
# The build of the kit in folder root (as kit_build).
proc ::vmdkit::node::_build_of {root} {
    set rels {}
    foreach top {lib vendor tools} {
        if {[file isdirectory [file join $root $top]]} { lappend rels {*}[_kit_walk $root $top] }
    }
    foreach f {vmdkit.tcl pkgIndex.tcl} { if {[file isfile [file join $root $f]]} { lappend rels $f } }
    set rels [lsort $rels]
    set sums [::vmdkit::files::sha256_all [lmap r $rels { file join $root {*}[split $r /] }]]
    ::vmdkit::files::sha256_text [join [lmap r $rels h $sums { string cat $r " " $h }] \n]
}
# The files under rel of the kit's folder, by their places; what a
# computer adds by itself (hidden files, .DS_Store, __pycache__, Thumbs.db,
# desktop.ini) left out.
proc ::vmdkit::node::_kit_walk {root rel} {
    set out {}
    foreach name [lsort [glob -nocomplain -tails -directory [file join $root {*}[split $rel /]] *]] {
        if {[string index $name 0] eq "." || $name in {__pycache__ Thumbs.db desktop.ini}} continue
        set r $rel/$name
        if {[file type [file join $root {*}[split $r /]]] eq "directory"} {
            lappend out {*}[_kit_walk $root $r]
        } else {
            lappend out $r
        }
    }
    return $out
}

package provide vmdkit::node 1.9.0
