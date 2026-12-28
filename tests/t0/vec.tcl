# T0 · The arithmetic of points and directions (shared/vec.tcl), and the games' own vectors,
# which have it under the same names and add only what is theirs.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin vec
package require vmdgames::vec
set V ::vmdgames::vec
set a {1.0 2.0 3.0}
set b {-4.0 0.5 2.0}
testkit same "add, sub, mul" [list [${V}::add $a $b] [${V}::sub $a $b] [${V}::mul $a 2]] {{-3.0 2.5 5.0} {5.0 1.5 1.0} {2.0 4.0 6.0}}
testkit same "a and b times a number" [${V}::addscaled $a $b 2] {-7.0 3.0 7.0}
testkit same "dot, cross" [list [${V}::dot $a $b] [${V}::cross $a $b]] {3.0 {2.5 -14.0 8.5}}
testkit same "the cross is at right angles to both" [list [${V}::dot [${V}::cross $a $b] $a] [${V}::dot [${V}::cross $a $b] $b]] {0.0 0.0}
testkit same "len, dist2, dist" [list [${V}::len {3 4 12}] [${V}::dist2 $a $b] [${V}::dist {1 1 1} {4 5 13}]] {13.0 28.25 13.0}
testkit same "whole numbers stay whole" [${V}::add {1 2 3} {4 5 6}] {5 7 9}

# the games' vectors: these, by the same names, and their own beside them
package require foldpark::vec
package require virusassembler::vec
foreach {ns own} {::foldpark::vec {norm lerp q_slerp} ::virusassembler::vec {unit moved compose}} {
    set same {}
    foreach op {add sub mul addscaled dot cross len dist} { lappend same [expr {[namespace origin ${ns}::$op] eq "::vmdgames::vec::$op"}] }
    testkit same "$ns has the shared eight, not copies" $same {1 1 1 1 1 1 1 1}
    testkit same "and its own: $own" [lmap op $own { expr {[namespace origin ${ns}::$op] eq "${ns}::$op"} }] {1 1 1}
}
# (FoldPark's are imported from it by others in their turn)
namespace eval ::try { namespace import ::foldpark::vec::* }
testkit same "what imports FoldPark's vectors has the shared ones too" [::try::add $a $b] {-3.0 2.5 5.0}
proc text_of {file} { set f [open $file]; fconfigure $f -encoding utf-8; set t [read $f]; close $f; return $t }
set files {}
foreach f {shared/vec.tcl shared/foldpark/vec.tcl shared/foldpark/chain.tcl shared/arcade/view.tcl games/virusassembler/lib/vec.tcl} {
    lappend files $f [regexp -all -line {^proc (\S*::)?(add|sub|mul|dot|cross|Cross|Dot|along) } [text_of [file join $::plugintest::root $f]]]
}
testkit same "they are written once" $files {shared/vec.tcl 5 shared/foldpark/vec.tcl 0 shared/foldpark/chain.tcl 0 shared/arcade/view.tcl 0 games/virusassembler/lib/vec.tcl 0}
testkit done -min 12
