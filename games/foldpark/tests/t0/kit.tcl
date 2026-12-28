# T0 · What FoldPark and RaceTrack do alike around VMDKit (shared/foldpark/kit.tcl): the
# kit's errors as the game's, a timer's step; and a car as graphics items (carts).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require foldpark::kit
package require foldpark::carts
package require vmdkit::spec
testkit begin kit

# the kit's errors, as a game's
proc asked {script} { uplevel 1 [list ::foldpark::kit::as MYGAME $script] }
proc checks {argv} {
    set spec [vmdkit spec parse {
        name build
        title "Build"
        help {A build.}
        param n int 1 "N" {A number.} min 0 max 9
    }]
    asked { vmdkit spec values $spec $argv -call "mygame build" }
}
testkit same "a check that passes gives its values" [dict get [checks {-n 3}] n] 3
set code [catch { checks {-n 30} } err opts]
testkit same "a value the kit refuses is the game's error, in the kit's words" [list $code [lrange [dict get $opts -errorcode] 0 1] [string match "mygame build*" $err]] {1 {MYGAME VALUE} 1}
set code [catch { checks {-m 3} } err opts]
testkit same "a wrong option is the game's usage" [list $code [lindex [dict get $opts -errorcode] 0] [expr {[lindex [dict get $opts -errorcode] 1] in {USAGE VALUE}}]] {1 MYGAME 1}
set code [catch { asked { error "another error" "" {OTHER THING} } } err opts]
testkit same "an error that is not the kit's is left as it is" [list $code $err [dict get $opts -errorcode]] {1 {another error} {OTHER THING}}
proc there {} { set x 5; asked { incr x }; return $x }
testkit same "the script runs where the caller is" [there] 6

# those who listen
namespace eval ::heard { variable Listeners [dict create]; variable NextListener 0; variable Said {} }
::foldpark::kit::listeners ::heard hl {My game: a listener}
set log {}
set before [vmdkit logto [list apply {{level text} { lappend ::log [list $level $text] }}]]
set a [::heard::on {lappend ::heard::Said a}]
set b [::heard::on {error "no"}]
set c [::heard::on {lappend ::heard::Said c}]
::heard::Told tick 5
vmdkit logto $before
testkit same "tokens of its own, in turn" [list $a $b $c] {hl1 hl2 hl3}
testkit same "each is told what is said; one that fails stops no other" $::heard::Said {a tick 5 c tick 5}
testkit same "and is said in the console, as whose it is" $log {{error {My game: a listener failed: no}}}
testkit same "off: 1 when it was listening" [list [::heard::off $b] [::heard::off $b] [dict size $::heard::Listeners]] {1 0 2}

# a timer's step
set last [expr {[clock milliseconds] - 50}]
set dt [::foldpark::kit::since last]
testkit check "the seconds since the last step ($dt)" {$dt >= 0.05 && $dt < 0.1}
testkit check "the last step is now" {abs([clock milliseconds] - $last) < 20}
set last [expr {[clock milliseconds] - 5000}]
testkit same "after a long wait a step is 0.1 s" [::foldpark::kit::since last] 0.1
set last [expr {[clock milliseconds] + 5000}]
testkit same "a clock set back gives no step" [::foldpark::kit::since last] 0.0

# a car, as what VMD's graphics take
set items [::foldpark::carts::items comet 1 {Opaque Glossy Steel HardPlastic Diffuse}]
set kinds [lsort -unique [lmap i $items { lindex $i 0 }]]
testkit same "a car is colours, materials, triangles, cylinders and spheres" [lsort -unique [concat $kinds sphere]] [lsort {color material trinorm cylinder sphere}]
set n 0
foreach p [::foldpark::carts::parts comet 1] { incr n }
set finishes [llength [lsort -unique [lmap p [::foldpark::carts::parts comet 1] { lindex $p 0 }]]]
testkit same "every part once, a colour and a material for each finish" [llength $items] [expr {$n + 2 * $finishes}]
testkit same "a finish whose material this VMD lacks is Opaque" [lsort -unique [lmap i [::foldpark::carts::items comet 1 {Opaque}] { if {[lindex $i 0] ne "material"} continue; lindex $i 1 }]] Opaque
testkit check "numbers have four decimals" {[regexp {^-?\d+\.\d{4}$} [lindex [lsearch -inline -index 0 $items trinorm] 1 0]]}
testkit same "the second car is another shape" [expr {[::foldpark::carts::items comet 0 {Opaque}] ne [::foldpark::carts::items comet 1 {Opaque}]}] 1
testkit done -min 18
