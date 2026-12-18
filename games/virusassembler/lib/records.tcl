# virusassembler::records — the best games on each level, kept between sessions, in
# VMDKit's folder under the level's SHA-256: {clock calm}, each {best medal n games}.
# A file is written whole, merged with what another VMD kept there, and set aside,
# never thrown away, when it does not read as one.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::files
package require vmdkit::json

namespace eval ::virusassembler::records {
    variable VERSION 1
    variable MEDALS {none bronze silver gold}
    variable EMPTY {best {} medal none n 0 games 0}
    # what was said already, so that it is said once: a dict with a key for each
    variable Said [dict create]
}

proc ::virusassembler::records::file_of {sha} { file join [vmdkit files home] VirusAssembler records $sha.json }

proc ::virusassembler::records::Once {key text} {
    variable Said
    if {[dict exists $Said $key]} { return }
    dict set Said $key 1
    vmdkit log warning "Virus Assembler: $text"
}

# A level's records; empty ones when there are none.
proc ::virusassembler::records::fetch {sha} {
    variable EMPTY
    set none [dict create clock $EMPTY calm $EMPTY]
    set f [file_of $sha]
    if {![file exists $f]} { return $none }
    if {![catch { Checked [vmdkit json parse [vmdkit files read_text $f]] } rec]} { return $rec }
    set aside $f.bad-[clock seconds]
    set n 0
    while {[file exists $aside]} { set aside $f.bad-[clock seconds]-[incr n] }
    if {[catch {file rename $f $aside}]} {
        Once [list stuck $f] "the records of a level cannot be read, and could not be set aside: $f"
    } else {
        Once [list aside $aside] "the records of a level could not be read; the file is set aside: $aside"
    }
    return $none
}

proc ::virusassembler::records::Checked {said} {
    variable VERSION
    variable MEDALS
    if {[dict get $said version] ne $VERSION} { error "version" }
    set rec [dict create]
    foreach mode {clock calm} {
        set r [dict get $said $mode]
        set best [dict get $r best]
        if {$best ne "" && ![regexp {^\d{1,9}(\.\d+)?$} $best]} { error "best" }
        if {[dict get $r medal] ni $MEDALS} { error "medal" }
        foreach k {n games} { if {![regexp {^\d{1,9}$} [dict get $r $k]]} { error $k } }
        dict set rec $mode [dict create best $best medal [dict get $r medal] n [dict get $r n] games [dict get $r games]]
    }
    return $rec
}

# A game finished with a score and a medal, in n pieces: {records new}, new what it
# bettered (best, medal).
proc ::virusassembler::records::improve {rec mode score medal n} {
    variable MEDALS
    set r [dict get $rec $mode]
    set new {}
    dict incr r games
    if {[dict get $r best] eq "" || $score < [dict get $r best]} {
        dict set r best $score
        dict set r n $n
        lappend new best
    }
    if {[lsearch -exact $MEDALS $medal] > [lsearch -exact $MEDALS [dict get $r medal]]} {
        dict set r medal $medal
        lappend new medal
    }
    dict set rec $mode $r
    list $rec $new
}

# Keep a level's records: 1, or 0 when they cannot be written (said once).
proc ::virusassembler::records::keep {sha rec name} {
    variable VERSION
    variable MEDALS
    set f [file_of $sha]
    set there [fetch $sha]
    set modes [list version $VERSION name [vmdkit json str $name]]
    foreach mode {clock calm} {
        set a [dict get $rec $mode]; set b [dict get $there $mode]
        if {[dict get $a best] eq "" || ([dict get $b best] ne "" && [dict get $b best] < [dict get $a best])} {
            dict set a best [dict get $b best]
            dict set a n [dict get $b n]
        }
        if {[lsearch -exact $MEDALS [dict get $b medal]] > [lsearch -exact $MEDALS [dict get $a medal]]} { dict set a medal [dict get $b medal] }
        dict set a games [expr {max([dict get $a games], [dict get $b games])}]
        set best [vmdkit json null]
        if {[dict get $a best] ne ""} { set best [vmdkit json num [dict get $a best]] }
        lappend modes $mode [vmdkit json obj [list best $best medal [vmdkit json str [dict get $a medal]] n [dict get $a n] games [dict get $a games]]]
    }
    if {[catch {
        file mkdir [file dirname $f]
        vmdkit files write_text $f "[vmdkit json obj $modes]\n" -by VirusAssembler -replace 1
    } why]} {
        Once [list unwritten [file dirname $f]] "the records cannot be kept: $why"
        return 0
    }
    return 1
}

# A level's records gone.
proc ::virusassembler::records::forget {sha} {
    set f [file_of $sha]
    if {[file exists $f]} { file delete $f }
    return ""
}

# All of them, the levels of one's own too.
proc ::virusassembler::records::forget_all {} {
    foreach f [glob -nocomplain -directory [file dirname [file_of x]] *.json] { file delete $f }
    return ""
}

package provide virusassembler::records 0.1.0
