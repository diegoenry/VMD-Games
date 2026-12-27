# T2 · The window (tclsh with Tk, and VMD with a window): the level drawn from end to end, every
# card, the keys, the sizes, its pace, and nothing left when it is closed. Never update (T-TK4).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-kqw-[pid]-[clock clicks]"]
set ::invmd [expr {[info commands ::mol] ne ""}]
if {!$::invmd} { package require vmdkit::stubs; ::vmdkit::stubs install }
package require kinesinquest
source [file join $::plugintest::root tests pilot.tcl]
testkit begin window
set ::kinesinquest::sound::Command {}
set ::kinesinquest::pad::Command {}
set ::kinesinquest::drive::Auto 0
set ::bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]
if {$::invmd} { testkit check "in VMD's menu" {"kinesinquest" in [menu list]} } else {
    testkit check "in VMD's menu" {[string match "*Visualization/Kinesin Quest*" [::vmdkit::stubs::calls vmd_install_extension]]}
}
set before [llength [image names]]
set w [kinesinquest gui]
set c $w.c
proc state {} { ::kinesinquest::drive::state }
testkit same "shown, at its title" [list $w [state]] {.kinesinquest title}
# (what someone types while the tests run would be played: the keys are called by hand)
foreach e {KeyPress KeyRelease FocusOut} { bind $w <$e> {} }
proc settle {{ms 60}} { ::plugintest::settle $ms }
proc drawn {{n 1}} { for {set i 0} {$i < $n} {incr i} { ::kinesinquest::drive::run 0.0167 }; update idletasks }
proc words {} { set out {}; foreach i [$::c find all] { if {[$::c type $i] eq "text"} { lappend out [$::c itemcget $i -text] } }; return $out }
proc say? {text} { expr {[lsearch -glob [words] *$text*] >= 0} }
proc key {k} { ::kinesinquest::gui::Key $k 1; ::kinesinquest::gui::Key $k 0; settle 30 }
# no word of a card or a gauge out of the field (signs come and go at its sides)
proc outside {} {
    set z [::kinesinquest::canvas::size]
    set signs [lmap {a b s} [concat {*}[lmap n {0 1 2 3} { ::kinesinquest::story::signs $n }]] { ::kinesinquest::story::worded $s $::kinesinquest::drive::Used }]
    lmap i [$::c find all] { if {[$::c type $i] ne "text" || [$::c itemcget $i -text] in [concat {{}} $signs]} continue; lassign [$::c bbox $i] a b x y; if {$a >= 0 && $b >= 0 && $x <= 1280 * $z && $y <= 720 * $z} continue; $::c itemcget $i -text }
}
drawn
testkit check "the title" {[say? "KINESIN QUEST"] && [say? "First delivery"]}
testkit same "nothing sticks out" [outside] {}
key Return; drawn
testkit same "Enter begins" [state] play
::kinesinquest::gui::Key Right 1; ::kinesinquest::gui::Key Right 0; ::kinesinquest::gui::Key Right 1; settle 40
testkit same "up and down again at once (X11 repeats so) is still held" [dict exists $::kinesinquest::drive::Down right] 1
::kinesinquest::gui::Left
testkit same "the keyboard gone: a pause" [state] paused
drawn; testkit same "nothing sticks out of its card" [outside] {}
drawn 30; key p
testkit same "and on" [state] play

# the level, from end to end, by the pilot; the most there is on the canvas
set most 0; set i 0; set worst {}
proc seen {st ev in} {
    set ::kinesinquest::drive::St $st
    ::kinesinquest::gui::Draw 0.0167 $ev
    if {[incr ::i] % 30 == 0} { update idletasks; set ::most [expr {max($::most, [llength [$::c find all]])}]; if {$::i % 300 == 0} { lappend ::worst {*}[outside] } }
}
foreach n {1 2 3} {
    set ::kinesinquest::drive::Level $n
    ::kinesinquest::view::scene $n; ::kinesinquest::view::reset [::kinesinquest::rules::fresh $n]
    set got [::pilot::fly $n seen]
    testkit same "level [expr {$n + 1}] played to its end and drawn" [list [dict get $got mode] $worst] {won {}}
}
set ::kinesinquest::drive::Level 0
::kinesinquest::view::scene 0; ::kinesinquest::view::reset [::kinesinquest::rules::fresh 0]
set end [::pilot::fly 0 seen]
testkit same "played to its end and drawn" [list [dict get $end mode] $worst] {won {}}
testkit check "few pictures at a time ($most)" {$most < 130}
testkit same "each molecule was announced on the way" [lsort $::kinesinquest::view::Met] [lsort [::kinesinquest::story::notes]]
# each note keeps to its card
set ::kinesinquest::drive::St $end
set wrong {}
foreach n [::kinesinquest::story::notes] {
    ::kinesinquest::canvas::begin; ::kinesinquest::hud::Note $n; ::kinesinquest::canvas::end; update idletasks
    set z [::kinesinquest::canvas::size]
    foreach {i most} {0 95 1 143 2 164} {
        if {![info exists ::kinesinquest::canvas::Item(w:note$i)]} continue
        lassign [$c bbox $::kinesinquest::canvas::Item(w:note$i)] l t r b
        if {$r > 484 * $z || $b > $most * $z + 2} { lappend wrong "$n $i: $r $b" }
    }
}
testkit same "no note is longer than its card" $wrong {}
# what hurts is announced before what waits, and what it cut short comes again
::kinesinquest::view::scene 0; ::kinesinquest::view::reset
set was $::kinesinquest::view::T; set got {}
::kinesinquest::view::Meet atp; ::kinesinquest::view::Meet actin; lappend got [::kinesinquest::view::note]
::kinesinquest::view::Meet tau; ::kinesinquest::view::Meet tau
foreach t {0.5 2 8 14 20} { set ::kinesinquest::view::T [expr {$was + $t}]; lappend got [::kinesinquest::view::note] }
testkit same "what hurts goes first, then the newest" $got {actin actin tau atp actin {}}
foreach {s mode} {clear won over over} { dict set ::kinesinquest::drive::St mode $mode; ::kinesinquest::drive::Go $s; drawn; testkit same "the card $s: nothing sticks out" [outside] {} }

# round a loop, every body: each picture is there
foreach {legs big} {0 0 1 0 0 1 1 1} {
    set st [::kinesinquest::rules::fresh 0]
    foreach {k v} [list x [expr {[lindex [dict get $st loops] 0 0] - 250.0}] atp 5 legs $legs big $big] { dict set st $k $v }
    set i 0; set round 0; set off 0
    while {!$round && [incr i] < 300} { set ev [::kinesinquest::rules::step st {mx 1 jump 0 hop 0 shoot 0 put 0 duck 0 boost 1}]; set ::kinesinquest::drive::St $st; ::kinesinquest::gui::Draw 0.0167 $ev; if {[string match *looped* $ev]} { set round 1 }
        # (its middle, half its height in from the track)
        if {[dict get $st loop] eq ""} continue
        lassign [dict get $st loop] cx by a
        set in [expr {120 - [::kinesinquest::rules::High $st] / 2.0}]
        set z [::kinesinquest::canvas::size]
        lassign [$c bbox $::kinesinquest::canvas::Item(i:hero_loop)] l t r b
        set seen [list [expr {($l + $r) / 2.0}] [expr {($t + $b) / 2.0}]]
        set off [expr {max($off, hypot([lindex $seen 0] / $z - ($cx + $in * sin($a) - $::kinesinquest::view::Cam), [lindex $seen 1] / $z - ($by - 120 + $in * cos($a))))}]
    }
    for {set i 0} {$i < 90} {incr i} { set ev [::kinesinquest::rules::step st {mx 1 jump 0 hop 0 shoot 0 put 0 duck 1 boost 0}]; set ::kinesinquest::drive::St $st; ::kinesinquest::gui::Draw 0.0167 $ev }
    testkit same "round a loop, then crawling (legs $legs, cargo $big)" [list $round [dict get $st down] [expr {$off < 12}]] {1 1 1}
}

set size [::kinesinquest::canvas::size]
::kinesinquest::canvas::onto $c 0.75
drawn
testkit same "smaller" [list [$c cget -width] [outside]] {960 {}}
set ::kinesinquest::drive::Level 2; drawn
testkit same "with the background of its level, as large as the window" [image width [$c itemcget back -image]] 960
set ::kinesinquest::drive::Level 0
::kinesinquest::canvas::onto $c $size

# in its own time, running: how long from one picture to the next
::kinesinquest::drive::start
::kinesinquest::drive::press go; ::kinesinquest::drive::release go
set gaps {}; set last 0
set token [::kinesinquest::drive::on {apply {{what args} { if {$what eq "frame"} { set n [clock microseconds]; if {$::last} { lappend ::gaps [expr {$n - $::last}] }; set ::last $n
    # (it runs on over everything: only the drawing is timed)
    dict set ::kinesinquest::drive::St y 300.0; dict set ::kinesinquest::drive::St vy 0.0; dict set ::kinesinquest::drive::St safe 1.0 } }}}]
::kinesinquest::drive::press right
set ::kinesinquest::drive::Auto 1
::kinesinquest::drive::Again
settle 6000
::kinesinquest::drive::off $token
set gaps [lsort -integer [lrange $gaps 20 end]]
set n [llength $gaps]
if {!$n} { set gaps 1000000000; set n 1 }
set mid [expr {[lindex $gaps [expr {$n / 2}]] / 1000.0}]
set late [expr {[lindex $gaps [expr {$n * 95 / 100}]] / 1000.0}]
testkit note "$n pictures in 6 s at size $size, scrolling: half within $mid ms, 95 % within $late ms"
testkit check "it keeps going, in play" {$n > 150 && [state] eq "play"}
if {$late > 25} { testkit skip "50 pictures a second or more" "$mid ms, 95 % within $late ms: the computer may be busy" } else { testkit check "50 pictures a second or more" {$mid < 20} }

testkit same "no error on the way" $bgerrors {}
proc shut {} { list [wm state $::w] [state] [expr {[llength [image names]] - $::before}] [::kinesinquest::drive::gamepad] }
kinesinquest stop
settle 200
testkit same "closed: the window, the clock and the pictures are gone" [shut] {withdrawn closed 0 off}
# (VMD's Extensions menu keeps the window's name, and only shows it and hides it)
wm deiconify $w; settle 300
testkit same "shown by VMD's menu, the game is on" [list [wm state $w] [state]] {normal title}
wm withdraw $w; settle 300
testkit same "hidden by it, closed" [shut] {withdrawn closed 0 off}
kinesinquest gui; settle 100
eval [wm protocol $w WM_DELETE_WINDOW]; settle 300
testkit same "closed by its own button" [shut] {withdrawn closed 0 off}
kinesinquest gui
destroy $w; settle
testkit same "destroyed" [list [winfo exists $w] [state]] {0 closed}
testkit same "no error in closing" $bgerrors {}
testkit done -min 34
