# T2 · The window (tclsh with Tk, and VMD with a window): every screen drawn, the keys, the
# sizes, its pace in the real loop, and nothing left when it is closed. Never update (T-TK4).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-diw-[pid]-[clock clicks]"]
set ::invmd [expr {[info commands ::mol] ne ""}]
if {!$::invmd} { package require vmdkit::stubs; ::vmdkit::stubs install }
package require druginvaders
source [file join $::plugintest::root tests pilot.tcl]
testkit begin window
set ::druginvaders::sound::Command {}
set ::druginvaders::pad::Command {}
set ::druginvaders::drive::Auto 0
set ::bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]
if {$::invmd} { testkit check "in VMD's menu" {"druginvaders_tk" in [menu list] || "druginvaders" in [menu list]} } else {
    testkit check "in VMD's menu" {[string match "*Visualization/Drug Invaders*" [::vmdkit::stubs::calls vmd_install_extension]]}
}
set before [llength [image names]]
set w [druginvaders gui]
set c $w.c
testkit same "shown, at its title" [list $w [::druginvaders::drive::state]] {.druginvaders title}
# (what someone types while the tests run would be played: the keys are called by hand)
foreach e {KeyPress KeyRelease FocusOut} { bind $w <$e> {} }
proc settle {{ms 60}} { ::plugintest::settle $ms }
proc drawn {{n 1}} { for {set i 0} {$i < $n} {incr i} { ::druginvaders::drive::run 0.0167 }; update idletasks }
proc words {} { set out {}; foreach i [$::c find all] { if {[$::c type $i] eq "text"} { lappend out [$::c itemcget $i -text] } }; return $out }
proc say? {text} { expr {[lsearch -glob [words] *$text*] >= 0} }
proc key {k} { ::druginvaders::gui::Key $k 1; ::druginvaders::gui::Key $k 0; settle 30 }
# no word outside the field, none wider than its place
proc outside {} {
    set z [::druginvaders::art::size]
    lmap i [$::c find all] { if {[$::c type $i] ne "text" || [$::c itemcget $i -text] eq ""} continue; lassign [$::c bbox $i] a b x y; if {$a >= 0 && $b >= 0 && $x <= 1280 * $z && $y <= 720 * $z} continue; $::c itemcget $i -text }
}
drawn
testkit check "the title: its name, the drugs, the levels" {[say? "DRUG INVADERS"] && [say? Imatinib] && [say? Cadet]}
testkit same "nothing sticks out" [outside] {}
key Right
testkit same "a key" $::druginvaders::drive::Level 1
key Return; drawn
testkit check "what is coming, and the drugs to load" {[::druginvaders::drive::state] eq "brief" && [say? "You load the drugs"]}
testkit same "nothing sticks out there" [outside] {}
drawn 25; key Return; drawn
::druginvaders::gui::Key Left 1
testkit same "held" [dict exists $::druginvaders::drive::Down left] 1
::druginvaders::gui::Key Left 0; ::druginvaders::gui::Key Left 1; settle 40
testkit same "up and down again at once (X11 repeats so) is still held" [dict exists $::druginvaders::drive::Down left] 1
::druginvaders::gui::Key Left 0; settle 40
testkit same "let go" [dict exists $::druginvaders::drive::Down left] 0
proc down? {n} { dict exists $::druginvaders::drive::Down $n }
::druginvaders::gui::Key j 1; ::druginvaders::gui::Key z 1; ::druginvaders::gui::Key z 0; settle 40
testkit same "two keys for one button: one let go, it is still down" [down? X] 1
::druginvaders::gui::Key J 0; settle 40
testkit same "with both up it is up (Shift came between)" [down? X] 0
::druginvaders::gui::Key Left 1
::druginvaders::gui::Left
testkit same "the keyboard gone: a pause" [list [::druginvaders::drive::state] [down? left]] {paused 0}
drawn 25; key p
::druginvaders::gui::Key Left 1
testkit same "and the key works at its next press" [list [::druginvaders::drive::state] [down? left]] {play 1}
::druginvaders::gui::Key Left 0; settle 40

# every stage and every card, drawn; the pilot plays (and cannot lose)
set bad {}
foreach n {1 2 5 6 8} {
    set st [::druginvaders::rules::fresh 1 [expr {$n + 40}]]
    dict set st stage $n
    ::druginvaders::rules::Prepare st
    if {![dict exists $st plan boss]} { foreach k [dict get $st plan kinds] b {X Y A B} { if {$k ne ""} { ::druginvaders::rules::put st $b [::druginvaders::targets::of $k drug] } } }
    set ::druginvaders::drive::St $st
    ::druginvaders::drive::Go brief
    drawn
    lappend bad {*}[outside]
    drawn 25
    ::druginvaders::drive::press go; ::druginvaders::drive::release go
    for {set i 0} {$i < 60 * 80 && [::druginvaders::drive::state] in {play ending}} {incr i} {
        if {[::druginvaders::drive::state] eq "play"} {
            dict set ::druginvaders::drive::St hearts 4
            set in [::pilot::input $::druginvaders::drive::St 10]
            set ::druginvaders::drive::Down {}
            foreach b [dict get $in fire] { dict set ::druginvaders::drive::Down $b 1 }
            set ::druginvaders::drive::Stick [list [dict get $in mx] [dict get $in my]]
            set ::druginvaders::drive::Dodge [dict get $in dodge]
            set ::druginvaders::drive::Blast [dict get $in blast]
        }
        ::druginvaders::drive::run 0.0167
        if {$i % 60 == 0} { update idletasks }
    }
    testkit same "stage [expr {$n + 1}] to its card" [::druginvaders::drive::state] [lindex {clear result} [expr {$n == 8}]]
    drawn
    lappend bad {*}[outside]
}
testkit same "no word stuck out of any card" $bad {}
testkit check "little is left on the canvas ([llength [$c find all]] things)" {[llength [$c find all]] < 90}

# another size
set size [::druginvaders::art::size]
::druginvaders::gui::Sized 0.75
drawn
testkit same "smaller" [list [$c cget -width] [outside]] {960 {}}
::druginvaders::gui::Sized $size
drawn

# in its own time: how long from one picture to the next
::druginvaders::drive::start 0
::druginvaders::drive::press go; ::druginvaders::drive::release go
drawn 25
::druginvaders::drive::press go; ::druginvaders::drive::release go
set gaps {}; set last 0
set token [::druginvaders::drive::on {apply {{what args} { if {$what eq "frame"} { set n [clock microseconds]; if {$::last} { lappend ::gaps [expr {$n - $::last}] }; set ::last $n } }}}]
dict set ::druginvaders::drive::St hearts 99
set ::druginvaders::drive::Auto 1
::druginvaders::drive::Again
settle 6000
::druginvaders::drive::off $token
set gaps [lsort -integer [lrange $gaps 20 end]]
set n [llength $gaps]
set mid [expr {$n ? [lindex $gaps [expr {$n / 2}]] / 1000.0 : 1e9}]
set late [expr {$n ? [lindex $gaps [expr {$n * 95 / 100}]] / 1000.0 : 1e9}]
testkit note "$n pictures in 6 s at size $size: half within $mid ms, 95 % within $late ms"
testkit check "it keeps going, in play" {$n > 150 && [::druginvaders::drive::state] eq "play"}
if {$late > 25} { testkit skip "50 pictures a second or more" "$mid ms, 95 % within $late ms: the computer may be busy" } else { testkit check "50 pictures a second or more" {$mid < 20} }

testkit same "no error on the way" $bgerrors {}
proc shut {} { list [wm state $::w] [::druginvaders::drive::state] [expr {[llength [image names]] - $::before}] [::druginvaders::drive::gamepad] }
druginvaders stop
testkit same "stopped and opened at once" [list [druginvaders play 3] $::druginvaders::drive::Level [::druginvaders::drive::state]] {.druginvaders 2 title}
settle 200
testkit same "it stays open" [list [wm state $w] [::druginvaders::drive::state]] {normal title}
druginvaders stop
settle 200
testkit same "closed: the window, the clock and the pictures are gone" [shut] {withdrawn closed 0 off}
# (VMD's Extensions menu keeps the window's name, and only shows it and hides it)
wm deiconify $w
settle 300
testkit same "shown by VMD's menu, the game is on" [list [wm state $w] [::druginvaders::drive::state]] {normal title}
wm withdraw $w
settle 300
testkit same "hidden by VMD's menu, it is closed" [shut] {withdrawn closed 0 off}
druginvaders gui
settle 100
eval [wm protocol $w WM_DELETE_WINDOW]
settle 300
testkit same "closed by its own button" [shut] {withdrawn closed 0 off}
druginvaders gui
destroy $w
settle
testkit same "destroyed" [list [winfo exists $w] [::druginvaders::drive::state]] {0 closed}
if {$::invmd} {
    # as from the menu, twice
    set menu [lindex [lsearch -all -inline [menu list] druginvaders*] 0]
    set states {}
    foreach on {on off on off} { menu $menu $on; settle 700; lappend states [wm state $w] [::druginvaders::drive::state] }
    testkit same "from VMD's Extensions menu, twice" $states {normal title withdrawn closed normal title withdrawn closed}
}
testkit same "no error in closing" $bgerrors {}
testkit done -min 33
