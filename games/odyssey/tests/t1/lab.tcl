# T1 · The lab in VMD: three structures, the turn back and forth, and the flight where it
# was left.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source -encoding utf-8 [file join $::plugintest::root tests drive.tcl]
testkit begin lab
proc shown {} { lsort [lmap {k m} $::odyssey::stage::Mols { if {![molinfo $m get drawn]} continue; set k }] }
proc labs {} { lsearch -all -inline [shown] lab/* }
proc L {k} { set ::odyssey::lab::S($k) }
set before [vmdkit sandbox state]
::d::start 1 5
press lab
testkit same "not before all is built" [st state] title
begin_run
go 2.0
set was [list [st s] [st x] [st air] [shown]]
testkit check "none of it is in the flight's picture" {[labs] eq ""}
press lab
go 0.1
testkit same "the first, and nothing of the flight" [list [st state] [lsearch -all -inline -not [shown] hud*]] {lab lab/0}
testkit same "four hemes" [molinfo [::odyssey::stage::id lab/0] get numreps] 5
set sel [atomselect [::odyssey::stage::id lab/0] "name FE"]
testkit same "with their iron" [$sel num] 4
$sel delete
set a [L about]
press right right up
testkit check "the arrows turn it" {[L about] == $a + 18 && [L over] == 6}
go 3.0
testkit check "left alone it turns" {[L about] > $a + 30}
press 2
go 0.1
testkit same "2: the form with oxygen" [labs] {lab/1a lab/1b}
testkit same "its two halves stand as in the file" [molinfo [::odyssey::stage::id lab/1a] get rotate_matrix] [molinfo [::odyssey::stage::id lab/1b] get rotate_matrix]
proc turned {} {
    # (between what VMD has of the two halves, degrees)
    lassign [lmap i {1a 1b} { lindex [molinfo [::odyssey::stage::id lab/$i] get rotate_matrix] 0 }] a b
    set trace 0.0
    foreach p [lrange $a 0 2] q [lrange $b 0 2] { foreach u [lrange $p 0 2] v [lrange $q 0 2] { set trace [expr {$trace + $u * $v}] } }
    expr {acos(max(-1.0, min(1.0, ($trace - 1) / 2))) * 180 / acos(-1)}
}
testkit near "not turned" [turned] 0 0.1
press act
go 1.6
testkit near "D: one half has turned by 14.15 degrees" [turned] 14.15 0.05
testkit same "and the oxygen is gone" [mol showrep [::odyssey::stage::id lab/1a] 4] 0
testkit check "said so" {[string match "*14.1*" [lindex [st lab] 1]] || [string match "*14.2*" [lindex [st lab] 1]]}
press act
go 1.6
testkit near "D again: back" [turned] 0 0.1
testkit same "with its oxygen" [mol showrep [::odyssey::stage::id lab/1a] 4] 1
press 1 act
go 1.6
testkit same "from the form without oxygen: it comes" [list [labs] [expr {[L part] == 0}]] {{lab/1a lab/1b} 1}
press 3
go 0.1
testkit same "3: myoglobin" [labs] lab/2
press act faster
testkit check "nearer" {[L near] > 1.1}
press lab
testkit same "I: the flight, paused, where it was" [list [st state] [list [st s] [st x] [st air] [shown]]] [list paused $was]
press go
go 0.5
testkit check "and on" {[st state] eq "flight" && [st s] > [lindex $was 0]}
testkit same "all of it seen again" [labs] {}
# a difficulty chosen in the panel while the lab is open
press lab
go 0.1
::d::start 2 5
go 0.1
testkit same "a new title from the lab: no lab in it, and all the rest" \
    [list [st state] [st level] [labs] [lmap k {solid glow finch} { molinfo [::odyssey::stage::id $k] get drawn }] [lmap m [::odyssey::effects::mols] { molinfo $m get drawn }]] {title 2 {} {1 1 1} {1 1}}
::d::stop
testkit same "VMD as it was" [vmdkit sandbox diff $before [vmdkit sandbox state]] {}
testkit done -min 23
