# T0 · level files (lib/level.tcl): written and read back; anything else refused with
# its reason before it is used; the five that come with the game; one made again.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests lattices.tcl]
package require virusassembler::level
package require virusassembler::shell
package require vmdkit::json
testkit begin level
set L ::virusassembler::level
set root $::plugintest::root
set out [file join $::plugintest::out levels-[pid]-[clock clicks]]
file mkdir $out

# a small level by hand: T = 3, one chain of four atoms a capsomer
lassign [vatest::t3] centres sizes
set lat [::virusassembler::shell::lattice $centres $sizes]
set chains {}
for {set i 0} {$i < 32} {incr i} { lappend chains [dict create capsomer $i shape 0 matrix [list 1.0 0.0 0.0 [lindex $centres $i 0] 0.0 1.0 0.0 [lindex $centres $i 1] 0.0 0.0 1.0 [lindex $centres $i 2]]] }
set small [dict create name "A small shell" T 3 entry TEST paper "Nobody, 2026" about "Two lines\nof text, with \"quotes\"." pace 0.25 par 12 depth 100.0 \
    centres $centres sizes $sizes nb [dict get $lat nb] normals [dict get $lat normals] outlines [::virusassembler::shell::outline $lat $centres] \
    net [::virusassembler::shell::net [dict get $lat nb]] open {0 1 2 3 20 21} shapes {{{0.0 0.0 0.0} {3.8 0.0 0.0} {3.8 3.8 0.0} {0.0 3.8 1.5}}} chains $chains]
set f [file join $out small.level]
${L}::write_level $small $f
set l [${L}::load_level $f]
testkit same "level_round_trip: what it says" [lmap k {name T entry paper about pace par n open} {dict get $l $k}] [list "A small shell" 3 TEST "Nobody, 2026" "Two lines\nof text, with \"quotes\"." 0.25 12 32 {0 1 2 3 20 21}]
testkit same "level_round_trip: rings and neighbours" [list [dict get $l ring] [dict get $l nb]] [list $sizes [dict get $lat nb]]
testkit same "level_round_trip: the body, what is built already" [llength [dict get $l body]] 26
proc far {P Q} { tcl::mathfunc::max {*}[lmap p $P q $Q {::virusassembler::vec::dist $p $q}] }
testkit check "level_round_trip: places to a tenth of an Å" {[far [dict get $l centre] $centres] < 0.1 && [far [concat {*}[dict get $l outline]] [concat {*}[dict get $small outlines]]] < 0.1 && [far [dict get $l normal] [dict get $lat normals]] < 0.001}
testkit check "level_round_trip: its atoms" {[far [${L}::points $l 5] [lmap p [lindex [dict get $small shapes] 0] {::virusassembler::vec::add $p [lindex $centres 5]}]] < 0.1}
testkit check "level_round_trip: known by its content" {[regexp {^[0-9a-f]{16}$} [dict get $l sha]] && [dict get [${L}::load_level $f] sha] eq [dict get $l sha]}
testkit near "level_round_trip: the spacing" [dict get $l spacing] 66.5 0.1

# --- refused
proc put {bytes} { set f [file join $::out bad-[incr ::bad].level]; set ch [open $f wb]; puts -nonewline $ch $bytes; close $ch; return $f }
proc gz {text} { zlib gzip [encoding convertto utf-8 $text] }
set text [encoding convertfrom utf-8 [zlib gunzip [vmdkit files read_bytes $f]]]
proc refuse {name bytes {why "*"}} { testkit err "level_refused: $name" [list ${::L}::load_level [put $bytes]] $why {VIRUSASSEMBLER VALUE*} }
proc with {from to} { if {[string first $from $::text] < 0} { error "not in the file: $from" }; set i [string first $from $::text]; gz [string replace $::text $i [expr {$i + [string length $from] - 1}] $to] }
refuse "not gzip" "hello"
refuse "cut short" [string range [vmdkit files read_bytes $f] 0 600]
refuse "gzip of junk" [gz "junk"]
refuse "JSON of another kind" [gz {{"format": "something else"}}] "*not a level*"
refuse "a list" [gz {[1,2,3]}]
refuse "another version" [with {"version": 1} {"version": 2}] "*version 2*"
refuse "a ring of four" [with {"ring": 5} {"ring": 4}] "*ring*"
regexp {"neighbours": "(\d+) (\d+)} $text all a b
refuse "a neighbour that is not there" [with $all "\"neighbours\": \"99 $b"] "*neighbour*"
refuse "neighbours not mutual" [with $all "\"neighbours\": \"$b $b"] "*neighbour*"
refuse "a number that is a word" [with {"centre": "} {"centre": "x}] "*number*"
refuse "a number that is a command" [with {"centre": "} {"centre": "[exit] }] "*number*"
refuse "a huge number" [with {"centre": "} {"centre": "99999999999 }] "*number*"
refuse "a chain of a shape that is not there" [with {"chains": ["0 0 } {"chains": ["0 7 }] "*shape*"
refuse "a chain in no capsomer" [with {"chains": ["0 0 } {"chains": ["40 0 }] "*capsomer*"
refuse "a chain squashed" [with {"chains": ["0 0 1.000000} {"chains": ["0 0 3.000000}] "*turn*"
refuse "nothing to build" [with {"open": "0 1 2 3 20 21"} {"open": ""}] "*build*"
refuse "a site twice" [with {"open": "0 1 2 3 20 21"} {"open": "0 1 2 3 3 21"}] "*twice*"
refuse "a site that is not there" [with {"open": "0 1 2 3 20 21"} {"open": "0 1 2 3 20 77"}]
refuse "no pace" [with {"pace": 0.25} {"pace": 0}] "*pace*"
refuse "no par" [with {"par": 12} {"par": -1}] "*par*"
refuse "a name of two lines" [with {"name": "A small shell"} {"name": "A\nB"}] "*name*"
refuse "no name" [with {"name": "A small shell",} {}] "*name*"
refuse "no depth" [with {"depth": 1000} {"depth": ""}] "*depth*"
refuse "two depths" [with {"depth": 1000} {"depth": "1000 5"}] "*depth*"
refuse "a depth above the shell" [with {"depth": 1000} {"depth": -500}] "*depth*"
regexp {"normal": "([^"]*)"} $text normal
refuse "a direction that is none" [with $normal {"normal": "0 0 0"}] "*normal*"
refuse "a direction as long as three" [with $normal {"normal": "30000 0 0"}] "*normal*"
regexp {"ring": 5} $text
refuse "a ring of six with five neighbours" [with {"ring": 5} {"ring": 6}] "*neighbours*"
refuse "text that is not UTF-8" [zlib gzip "\xff\xfe{\"format\": \"\xe9\"}"]
refuse "a file that unpacks to 60 MB" [zlib gzip [string repeat " " 60000000]] "*large*"
testkit err "level_refused: not there" [list ${L}::load_level [file join $out none.level]] "*" {VIRUSASSEMBLER VALUE*}

# --- the five
set five [lmap f [${L}::shipped] {${L}::load_level $f}]
testkit same "level_shipped: five, as the design has them" [lmap l $five {list [dict get $l entry] [dict get $l n] [llength [lsearch -all -integer [dict get $l ring] 5]] [llength [dict get $l open]]}] \
    {{3DKT 12 12 12} {1CWP 32 12 32} {1QGT 42 12 42} {3E8K 72 12 72} {3J3Y 198 12 70}}
testkit same "level_shipped: their pace" [lmap l $five {dict get $l pace}] {0.30 0.25 0.21 0.18 0.22}
testkit same "level_shipped: each with its paper and its page" [lmap l $five {expr {[string match "*et al.*(????)" [dict get $l paper]] && [string length [dict get $l about]] > 150}}] {1 1 1 1 1}
testkit same "level_shipped: their chains" [lmap l $five {tcl::mathop::+ {*}[lmap c [dict get $l chains] {llength $c}]}] {60 180 240 420 1176}
testkit same "level_shipped: only HK97 grows up" [lmap l $five {dict exists $l then}] {0 0 0 1 0}
set hk [lindex $five 3]
set r0 {}; set r1 {}
foreach pair [${L}::states $hk] { lassign $pair a b; foreach p [lrange $a 0 0] q [lrange $b 0 0] { lappend r0 [::virusassembler::vec::len $p]; lappend r1 [::virusassembler::vec::len $q] } }
testkit same "level_shipped: HK97's two states, a pair a chain" [llength $r0] 420
testkit check "level_shipped: and it swells" {[tcl::mathop::+ {*}$r1] > 1.15 * [tcl::mathop::+ {*}$r0]}
# (points writes vec::moved out, for speed: the same numbers, to the last digit)
set by_moved {}
foreach c {0 7 71} { lappend by_moved [concat {*}[lmap x [lindex [dict get $hk chains] $c] { lmap p [lindex [dict get $hk shapes] [lindex $x 0]] { ::virusassembler::vec::moved [lindex $x 1] $p } }]] }
testkit same "level_points: each chain's shape moved to its place, exactly" [expr {[lmap c {0 7 71} {${L}::points $hk $c}] eq $by_moved}] 1
testkit same "level_points: all of a capsomer's chains, one after the other" [lmap c {0 7 71} {llength [${L}::points $hk $c]}] [lmap c {0 7 71} {tcl::mathop::+ {*}[lmap x [lindex [dict get $hk chains] $c] {llength [lindex [dict get $hk shapes] [lindex $x 0]]}]}]
# the cone: its open ends; five rings of five at the narrow one, five more at the wide one
set cone [lindex $five 4]
testkit same "level_shipped: ten of the cone's twelve pentamers are to be placed" [llength [lmap c [dict get $cone open] { if {[lindex [dict get $cone ring] $c] != 5} continue; set c }]] 10

# --- made again from the entry, as the tool does
set again [file join $out again.level]
source [file join $root tools make_level.tcl]
::make_level::one 3DKT [file join $root tests data 3DKT_ca.pdb.gz] $again
set same [expr {[zlib gunzip [vmdkit files read_bytes $again]] eq [zlib gunzip [vmdkit files read_bytes [lindex [${L}::shipped] 0]]]}]
testkit same "level_again: encapsulin made again is the one shipped, to the byte" $same 1
# a good level is not lost to a bad option
set was [vmdkit files read_bytes $again]
foreach {k v} {par 0 pace fast} {
    testkit err "level_tool: -$k $v" [list ::make_level::one 3DKT [file join $root tests data 3DKT_ca.pdb.gz] $again "" [list $k $v]] "*$k*"
}
testkit same "level_tool: and the level there is as it was, alone" [list [expr {[vmdkit files read_bytes $again] eq $was}] [llength [glob -directory $out again*]]] {1 1}
testkit done -min 52
