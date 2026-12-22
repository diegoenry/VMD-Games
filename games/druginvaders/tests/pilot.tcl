# A player made of code, for tests: it sees the field a moment late, as a person does, goes
# under a protein, holds the button of its drug and steps out of the way. "wild" fires every
# button in turn instead, whatever is above it (2: and does not step aside either).
namespace eval ::pilot {
    variable Then {}     ;# states it has not reacted to yet
}

# What it does now. late: how many steps behind it sees. skill: share of right choices.
proc ::pilot::input {st late {wild 0}} {
    variable Then
    lappend Then $st
    if {[llength $Then] > $late} { set Then [lrange $Then end-$late end] }
    set old [lindex $Then 0]
    set x [dict get $st x]
    set y [dict get $st y]
    set n [expr {int([dict get $st t] * 60)}]
    # where to be: under something it has the drug for
    set to 640
    set fire {}
    set best 1e9
    set aboard [dict create]
    dict for {b d} [dict get $st slots] { if {$d ne ""} { dict set aboard $d $b } }
    set ahead [expr {($late + 18) / 60.0}]
    foreach {id e} [dict get $old enemies] {
        set drug [::druginvaders::targets::of [dict get $e kind] drug]
        if {![dict get $e seen] || (![dict exists $aboard $drug] && !$wild)} continue
        set ex [dict get $e x]
        if {[dict get $e mode] eq "hold"} { set ex [expr {$ex + [::druginvaders::rules::Sway [expr {[dict get $old t] + $ahead}]] - [::druginvaders::rules::Sway [dict get $old t]]}] }
        # (the lowest of a column is the one that can be hit)
        set cost [expr {abs($ex - $x) - 0.6 * [dict get $e y]}]
        if {$cost < $best} { set best $cost; set to $ex; set fire [expr {[dict exists $aboard $drug] ? [dict get $aboard $drug] : ""}] }
    }
    if {[dict get $old boss] ne ""} {
        set b [dict get $old boss]
        set drug [::druginvaders::rules::bossdrug $b]
        if {[dict exists $aboard $drug] && (![dict size [dict get $old enemies]] || $n % 240 < 150)} { set to [dict get $b x]; set fire [dict get $aboard $drug] }
    }
    foreach c [dict get $old capsules] { if {[dict get $c y] > 150} { set to [dict get $c x] } }
    set mx [expr {max(-1.0, min(1.0, ($to - $x) / 40.0))}]
    set my [expr {max(-1.0, min(1.0, (585 - $y) / 40.0))}]
    set close [expr {abs($to - $x) < 30}]
    set dodge 0
    if {$wild < 2} {
        # out of the way of what comes: away from the nearest threats
        set px 0.0
        foreach b [dict get $old bullets] {
            set bx [expr {[dict get $b x] + [dict get $b vx] * $late / 60.0}]
            set by [expr {[dict get $b y] + [dict get $b vy] * $late / 60.0}]
            foreach s {0.0 0.15 0.3 0.45} {
                set dx [expr {$x - $bx - [dict get $b vx] * $s}]
                set dy [expr {$y - $by - [dict get $b vy] * $s}]
                set d [expr {hypot($dx, $dy) - [dict get $b r]}]
                if {$d < 60} { set px [expr {$px + ($dx >= 0 ? 1 : -1) * (60 - $d) / 40.0}]; if {$d < 26 && $s < 0.2} { set dodge 1 } }
            }
        }
        foreach {id e} [dict get $old enemies] {
            set dx [expr {$x - [dict get $e x]}]
            if {[dict get $e mode] eq "beam" && [dict get $e t] > 0.5 && abs($dx) < 70} { set px [expr {$px + ($dx >= 0 ? 3 : -3)}] }
            if {[dict get $e mode] eq "dive" && [dict get $e y] > 250 && abs($dx) < 110} { set px [expr {$px + ($dx >= 0 ? 3 : -3)}]; if {[dict get $e y] > 480 && abs($dx) < 60} { set dodge 1 } }
        }
        if {$x < 90 && $px < 0 || $x > 1190 && $px > 0} { set px [expr {-$px}]; set dodge 1 }
        if {abs($px) > 0.15} { set mx [expr {max(-1.0, min(1.0, $px))}] }
    }
    if {$wild} { set fire [lindex {X Y A B} [expr {$n / 9 % 4}]]; set close 1 }
    dict create mx $mx my $my fire [expr {$close && $fire ne "" ? [list $fire] : {}}] \
        dodge [expr {$dodge && [dict get $st rest] <= 0}] blast [expr {[dict get $st blast] >= 14 && ([llength [dict get $old bullets]] > 9 || [dict size [dict get $old enemies]] > 5)}]
}

# A whole run; loads what is needed before each stage. The state at its end.
proc ::pilot::fly {level seed {late 14} {wild 0} {watch ""}} {
    variable Then {}
    set st [::druginvaders::rules::fresh $level $seed]
    for {set n 0} {$n < 60 * 1200} {incr n} {
        switch [dict get $st mode] {
            brief {
                set Then {}
                set known [::druginvaders::stages::known [dict get $st stage]]
                if {![dict exists $st plan boss]} {
                    foreach k [dict get $st plan kinds] b {X Y A B} {
                        if {$k eq ""} continue
                        ::druginvaders::rules::put st $b [::druginvaders::targets::of $k drug]
                    }
                }
                ::druginvaders::rules::go st
            }
            clear { ::druginvaders::rules::go st }
            play {
                set ev [::druginvaders::rules::step st [input $st $late $wild]]
                if {$watch ne ""} { uplevel #0 [list {*}$watch $st $ev] }
            }
            default { return $st }
        }
    }
    return $st
}
