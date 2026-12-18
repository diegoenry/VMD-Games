# Make a level of the game from a virus shell's entry in the Protein Data Bank.
#
#   tclsh8.6 tools/make_level.tcl <entry file> <out.level> -name "…" -entry 1ABC -paper "…" -about "…"
#       ?-T 3? ?-pace 0.25? ?-par n? ?-open "lo hi"? ?-depth Å? ?-then file -thenname "…" -thenentry … -thenpaper "…"?
#   tclsh8.6 tools/make_level.tcl -again 1QGT <entry file> ?<the second state's file>? <out.level>
#
# The entry: a PDB file with the matrices that build the shell (REMARK 350), or an
# mmCIF file that holds every chain; gzipped or not. No VMD is needed. docs/levels.md
# says what each option is. -again makes one of the game's own levels as it was made.
# Without -par, par is worked out: the median of the pieces the best player needs
# over 200 deals (minutes).
#
# The geometry is lib/shell.tcl's, written for this game (docs/decisions/0002).

# (the repository's folder: tools, the game, games, the repository)
lappend ::auto_path [file normalize [file join [file dirname [file normalize [info script]]] .. .. ..]]
package require virusassembler::shell
package require virusassembler::level
package require vmdkit::linalg

namespace eval ::make_level {
    variable Say 0
    # the game's own levels
    variable OWN {
        3DKT {name "Encapsulin" T 1 pace 0.30 par 4
            paper "Sutter et al., Nat. Struct. Mol. Biol. 15, 939 (2008)"
            about {Not a virus: a compartment that the bacterium Thermotoga maritima builds round an enzyme. Sixty copies of one protein make twelve rings of five (T = 1): the smallest shell that rings of five and six can close.

Its protein is folded like the one of phage HK97, the fourth level. The two probably have a common ancestor.}}
        1CWP {name "Cowpea chlorotic mottle virus" T 3 pace 0.25 par 12
            paper "Speir et al., Structure 3, 63 (1995)"
            about {A virus of the cowpea plant. Its 180 chains make twelve rings of five and, between them, twenty of six (T = 3): the first level with hexamers.

It was one of the first viruses taken apart in a test tube and put together again there, from nothing but its protein and its RNA.}}
        1QGT {name "Hepatitis B core" T 4 pace 0.21 par 16
            paper "Wynne et al., Mol. Cell 3, 771 (1999)"
            about {The inner shell of the virus that causes hepatitis B. Its 240 chains make twelve rings of five and thirty of six (T = 4).

The protein comes in pairs. Each spike is the meeting of two chains, a bundle of four helices. In the body the shell grows pair by pair, not ring by ring as in this game.}}
        3E8K {name "HK97 prohead" T 7 pace 0.18 par 27
            paper "Gertsman et al., Nature 458, 646 (2009)"
            about {The head of HK97, a virus that infects the bacterium E. coli, before it is full grown. Its 420 chains make twelve rings of five and sixty of six (T = 7). From one ring of five to the next is a knight's move, so this shell has a hand: its mirror image is another.

Of the five shells here, this is the one known to be built from ready-made rings. When the DNA goes in, the thick round prohead swells into the thin, angular head. In life one of the twelve rings of five is replaced by the portal, the door for the DNA.}
            thenname "HK97 head" thenentry 1OHG thenpaper "Helgstrand et al., J. Mol. Biol. 334, 885 (2003)"}
        3J3Y {name "HIV-1 cone" T "" pace 0.22 par 26 open {-400 250} depth 250
            paper "Zhao et al., Nature 497, 643 (2013)"
            about {The capsid of HIV-1 is no sphere but a cone: here 1,176 chains in 186 rings of six and, still, twelve of five. Seven of those close the wide end and five the narrow one.

The body is built already, with two of the wide end's pentamers in it. Both ends are yours. The model was fitted to electron microscopy pictures of real capsids.}}
    }
}

proc ::make_level::say {text} {
    variable Say
    if {$Say} { puts $text }
}

# One of the game's own levels, from its entry's file (and its second state's).
proc ::make_level::one {entry file out {second ""} {more {}}} {
    variable OWN
    make $file $out [dict merge [dict get $OWN $entry] [list entry $entry then $second] $more]
}

proc ::make_level::make {file out opts} {
    foreach k {name entry paper about} { if {![dict exists $opts $k] || [dict get $opts $k] eq ""} { error "make_level: -$k is missing" } }
    set opts [dict merge {T "" pace 0.25 par "" open "" depth "" then "" thenname "" thenentry "" thenpaper ""} $opts]
    set m [::virusassembler::shell::model [::virusassembler::shell::read_entry $file]]
    set n [llength [dict get $m centres]]
    say "[dict get $opts entry]: $n rings, [llength [lsearch -all -integer [dict get $m sizes] 5]] of five; [llength [dict get $m chains]] chains, [llength [dict get $m shapes]] different"
    set open {}
    if {[dict get $opts open] eq ""} {
        for {set i 0} {$i < $n} {incr i} { lappend open $i }
    } else {
        lassign [dict get $opts open] lo hi
        set i 0
        foreach h [heights [dict get $m centres]] { if {$h < $lo || $h > $hi} { lappend open $i }; incr i }
        say "  to be built: [llength $open], [llength [lmap c $open {if {[lindex [dict get $m sizes] $c] != 5} continue; set c}]] of five"
    }
    set depth [dict get $opts depth]
    if {$depth eq ""} { set depth [expr {[tcl::mathop::+ {*}[lmap c [dict get $m centres] {::virusassembler::vec::len $c}]] / $n}] }
    set level [dict create centres [dict get $m centres] sizes [dict get $m sizes] nb [dict get $m nb] normals [dict get $m normals] \
        outlines [::virusassembler::shell::outline $m [dict get $m centres]] net [::virusassembler::shell::net [dict get $m nb]] \
        open $open depth $depth shapes [dict get $m shapes] chains [dict get $m chains]]
    foreach k {pace par} { if {![regexp {^(\d+(\.\d+)?)?$} [dict get $opts $k]]} { error "make_level: -$k is a number, not \"[dict get $opts $k]\"" } }
    foreach k {name T entry paper about pace par} { dict set level $k [dict get $opts $k] }
    if {[dict get $opts then] ne ""} {
        dict set level then [dict merge [second $m [dict get $opts then]] \
            [list name [dict get $opts thenname] entry [dict get $opts thenentry] paper [dict get $opts thenpaper]]]
    }
    # (written beside it first, and read: what is there is not lost to a bad option)
    set part $out.part
    if {[catch {
        if {[dict get $level par] eq ""} {
            package require virusassembler::players
            dict set level par 1
            ::virusassembler::level::write_level $level $part
            dict set level par [::virusassembler::players::par [::virusassembler::level::load_level $part] 200]
            say "  par [dict get $level par]"
        }
        ::virusassembler::level::write_level $level $part
        ::virusassembler::level::load_level $part
        file rename -force $part $out
    } err opts]} {
        catch {file delete $part}
        return -options $opts $err
    }
    say "  written: [file tail $out], [file size $out] bytes"
}

# How far along the shell's long axis each centre is, Å; the axis points to the
# wide end (the narrow one reaches farther from the middle).
proc ::make_level::heights {centres} {
    foreach a {0 1 2} { foreach b {0 1 2} { set s($a,$b) 0.0 } }
    foreach c $centres { foreach a {0 1 2} { foreach b {0 1 2} { set s($a,$b) [expr {$s($a,$b) + [lindex $c $a] * [lindex $c $b]}] } } }
    set axis [lindex [vmdkit linalg eigsym [lmap a {0 1 2} {lmap b {0 1 2} {set s($a,$b)}}]] 1 0]
    set hs [lmap c $centres {::virusassembler::vec::dot $c $axis}]
    set cubes 0.0
    foreach h $hs { set cubes [expr {$cubes + $h ** 3}] }
    if {$cubes > 0} { set hs [lmap h $hs {expr {-$h}}] }
    return $hs
}

# The second state of the same shell: {from to chains}. Its lattice is laid onto the
# first's (the hand kept, chains of one name on each other), turned to fit, and only
# the residues both states have are kept.
proc ::make_level::second {m file} {
    set t [::virusassembler::shell::model [::virusassembler::shell::read_entry $file]]
    set ways [::virusassembler::shell::pairs [dict get $m nb] [dict get $t nb]]
    if {![llength $ways]} { error "make_level: the second state has another lattice, or its mirror image" }
    foreach what {m t} {
        set by($what) [lrepeat [llength [dict get $m centres]] {}]
        foreach c [dict get [set $what] chains] { lset by($what) [dict get $c capsomer] [concat [lindex $by($what) [dict get $c capsomer]] [list $c]] }
    }
    set best ""
    foreach way $ways {
        set same 0
        foreach mine $by(m) j $way { if {[lsort [lmap c $mine {lindex [dict get $c from] 0}]] eq [lsort [lmap c [lindex $by(t) $j] {lindex [dict get $c from] 0}]]} { incr same } }
        lassign [::virusassembler::shell::fit [lmap j $way {lindex [dict get $t centres] $j}] [dict get $m centres]] move rms
        set rank [list $same [expr {-$rms}]]
        if {$best eq "" || $same > [lindex $best 0] || ($same == [lindex $best 0] && $rms < [lindex $best 1] - 1e-3)} { set best [list $same $rms $way $move] }
    }
    lassign $best same rms way move
    say "  second state: [llength $ways] ways, [lindex $best 0] rings with the same chains, centres [format %.0f $rms] Å rms apart"
    # the residues both have, shape by shape
    set common ""
    foreach rs [concat [dict get $m resids] [dict get $t resids]] {
        if {$common eq ""} { set common $rs } else { set common [lmap r $common {if {[lsearch -integer -sorted $rs $r] < 0} continue; set r}] }
    }
    foreach {what name} {m from t to} {
        set $name [lmap shape [dict get [set $what] shapes] rs [dict get [set $what] resids] { lmap r $common { lindex $shape [lsearch -integer -sorted $rs $r] } }]
    }
    set chains {}
    set i 0
    foreach mine $by(m) j $way {
        set left [lindex $by(t) $j]
        foreach c $mine {
            # the one of the same name nearest in direction
            set dir [direction [lindex $from [dict get $c shape]] [dict get $c matrix] [lindex [dict get $m centres] $i]]
            set pick ""
            set k 0
            foreach d $left {
                set mat [::virusassembler::vec::compose $move [dict get $d matrix]]
                set near [expr {([lindex [dict get $c from] 0] eq [lindex [dict get $d from] 0]) * 2 + [::virusassembler::vec::dot $dir \
                    [direction [lindex $to [dict get $d shape]] $mat [::virusassembler::vec::moved $move [lindex [dict get $t centres] $j]]]]}]
                if {$pick eq "" || $near > [lindex $pick 0]} { set pick [list $near $k $mat [dict get $d shape]] }
                incr k
            }
            set left [lreplace $left [lindex $pick 1] [lindex $pick 1]]
            lappend chains [dict create capsomer $i shape [lindex $pick 3] matrix [lindex $pick 2]]
        }
        incr i
    }
    dict create from $from to $to chains $chains
}
proc ::make_level::direction {shape matrix centre} {
    ::virusassembler::vec::unit [::virusassembler::vec::sub [::virusassembler::vec::moved $matrix [::virusassembler::vec::mean $shape]] $centre]
}

proc ::make_level::main {argv} {
    variable Say
    set Say 1
    if {[lindex $argv 0] eq "-again"} {
        set rest [lassign $argv - entry]
        switch -- [llength $rest] {
            2 { one $entry [lindex $rest 0] [lindex $rest 1] }
            3 { one $entry [lindex $rest 0] [lindex $rest 2] [lindex $rest 1] }
            default { error "make_level -again <entry> <file> ?<second file>? <out>" }
        }
        return
    }
    set opts [lassign $argv file out]
    if {$out eq "" || [llength $opts] % 2} { error "make_level <entry file> <out.level> -name … -entry … -paper … -about … ?options?" }
    set said [dict create]
    foreach {k v} $opts {
        set k [string range $k 1 end]
        if {$k ni {name T entry paper about pace par open depth then thenname thenentry thenpaper}} { error "make_level: no option -$k" }
        dict set said $k $v
    }
    make $file $out $said
}

if {[info exists ::argv0] && [file normalize $::argv0] eq [file normalize [info script]]} {
    if {[catch {::make_level::main $::argv} err]} { puts stderr $err; exit 1 }
}
