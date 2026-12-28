# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::chromosome — 3D chromosome models: the Nucleome Data Bank's text
# format (.ndb) read by the website's rules (Foldpark/src/chromosome.js), and
# the runs of consecutive beads it rides; in VMD, a molecule of beads: every
# atom's resname CHR (the CNDB reader's mark), the compartment in type, the
# bead's number in resid, its base pairs in beta and occupancy, nm × 10 as Å.
#
# A BEAD is {resSeq type x y z startBp endBp}, with index when it is an atom
# of VMD's, the base pairs "" when not known; {} is a break of the chain. The
# structure is as foldpark::chain makes it (isChromosome 1), its coordinates
# as given, with scale: what brings the median spacing of the beads to 3.8,
# the website's, when the track is built.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require vmdkit::files
package require foldpark::tour 0.1
package require foldpark::colors 0.1

namespace eval ::foldpark::chromosome {
    variable MIN_BEADS 4
    variable SPACING 3.8
    # NUMERIC_COMPARTMENTS: CNDB's numbers for them
    variable NUMERIC {A1 A2 B1 B2 B3 B4 NA}
    # of the molecules opened here, molecule → a {startBp endBp breaks} an atom:
    # VMD keeps beta to 7 digits, and no break between consecutive numbers
    variable Opened [dict create]
}

# A bead's compartment, as its type says it.
proc ::foldpark::chromosome::compartment {type} {
    variable NUMERIC
    set label [string trim [string map [list \0 ""] $type]]
    if {[regexp {^[0-6]$} $label]} { return [lindex $NUMERIC $label] }
    if {$label eq ""} { return NA }
    return $label
}

# A finite decimal number, or "" (read by scan: to expr 010 is 8 in Tcl 8.6).
proc ::foldpark::chromosome::Number {text} {
    set text [string trim $text]
    if {![regexp {^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$} $text]} { return "" }
    scan $text %f x
    if {abs($x) == Inf} { return "" }
    return $x
}

# A whole number of 0 or more, or "" (base pairs may be written 5e4 or 1.0).
proc ::foldpark::chromosome::Whole {text} {
    set x [Number $text]
    if {$x eq "" || $x < 0 || $x > 9007199254740991 || $x != floor($x)} { return "" }
    expr {entier($x)}
}

# A bead, {} when its place is not three finite numbers (makeBead).
proc ::foldpark::chromosome::Bead {seq type x y z start end} {
    foreach v {x y z} {
        set $v [Number [set $v]]
        if {[set $v] eq ""} { return {} }
    }
    set start [Whole $start]
    set end [Whole $end]
    if {$start eq "" || $end eq "" || $end < $start} { set start ""; set end "" }
    dict create resSeq $seq type $type x $x y $y z $z startBp $start endBp $end
}

# The first model of an NDB file's text (parseNDBText): {title T polymers
# {name {BEAD …} …}}. file names it in an error.
proc ::foldpark::chromosome::parse {text {file chromosome.ndb}} {
    set polymers [dict create]
    set titles {}
    set last ""
    set at 0
    foreach line [split $text \n] {
        incr at
        set line [string trimright $line \r]
        switch -- [string trim [string range $line 0 5]] {
            ENDMDL - MODEL { if {[dict size $polymers]} break }
            TITLE { lappend titles [string trim [string range $line 10 end]] }
            TER { if {$last ne ""} { dict lappend polymers $last {} } }
            CHROM {
                # OpenMiChroM writes fixed columns, the chain split ("A   1")
                if {[string index $line 24] eq "A" && [regexp {^\s*\d+$} [string range $line 25 28]] &&
                        [string index $line 29] eq " "} {
                    set type [string range $line 16 17]
                    set id A[string trim [string range $line 25 28]]
                    set rest [lmap {a b} {30 37 38 45 46 53 54 61 62 71 72 81} { string trim [string range $line $a $b] }]
                } else {
                    set f [regexp -all -inline {\S+} $line]
                    set type [lindex $f 2]
                    set id [lindex $f 3]
                    set rest [lrange $f 4 9]
                }
                lassign $rest seq x y z start end
                if {$id eq "" || $z eq "" || ![regexp {^[+-]?\d{1,15}$} $seq]} {
                    return -code error -errorcode {FOLDPARK VALUE} \
                        "$file: line $at: not a CHROM record as the NDB format writes it: $line"
                }
                # (scan: 010 is ten, not Tcl 8's octal)
                scan $seq %lld seq
                if {$seq > 2147483647 || $seq < -2147483648} {
                    return -code error -errorcode {FOLDPARK VALUE} \
                        "$file: line $at: bead number $seq: VMD keeps numbers from -2,147,483,648 to 2,147,483,647"
                }
                dict lappend polymers $id [Bead $seq $type $x $y $z $start $end]
                set last $id
            }
        }
    }
    if {![dict size $polymers]} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "$file: no CHROM records: not a chromosome model in the Nucleome Data Bank's text format (.ndb)"
    }
    dict create title [join $titles " "] polymers $polymers
}

# The runs of 4 or more consecutive beads: {id beads} each, the id the
# chain's, with its first and last bead when the chain is in pieces.
proc ::foldpark::chromosome::Runs {polymers} {
    variable MIN_BEADS
    set out {}
    set ids [dict create]
    foreach {name beads} $polymers {
        if {[llength $beads] && [lindex $beads end] eq ""} { set beads [lrange $beads 0 end-1] }
        set runs {}
        set run {}
        set prev ""
        foreach b $beads {
            if {$b eq "" || ([llength $run] && [dict get $b resSeq] != $prev + 1)} {
                lappend runs $run
                set run {}
            }
            if {$b ne ""} { lappend run $b; set prev [dict get $b resSeq] }
        }
        lappend runs $run
        foreach run $runs {
            if {[llength $run] < $MIN_BEADS} continue
            set label $name
            if {[llength $run] != [llength $beads]} {
                append label " ([dict get [lindex $run 0] resSeq]–[dict get [lindex $run end] resSeq])"
            }
            set id $label
            for {set k 2} {[dict exists $ids $id]} {incr k} { set id "$label #$k" }
            if {![llength [Spacings $run]]} continue
            dict set ids $id 1
            lappend out [list $id $run]
        }
    }
    return $out
}

# The distances above 0 between neighbours of a run.
proc ::foldpark::chromosome::Spacings {run} {
    set out {}
    set prev ""
    foreach b $run {
        set p [list [dict get $b x] [dict get $b y] [dict get $b z]]
        if {$prev ne ""} {
            foreach {ax ay az} $prev break
            foreach {bx by bz} $p break
            set d [expr {sqrt(($ax - $bx) ** 2 + ($ay - $by) ** 2 + ($az - $bz) ** 2)}]
            if {$d > 0} { lappend out $d }
        }
        set prev $p
    }
    return $out
}

proc ::foldpark::chromosome::Median {values} {
    set v [lsort -real $values]
    set mid [expr {[llength $v] / 2}]
    if {[llength $v] % 2} { return [lindex $v $mid] }
    expr {([lindex $v [expr {$mid - 1}]] + [lindex $v $mid]) / 2}
}

# The structure of polymers {name {BEAD …} …}: {center scale chains}, as the
# track builder takes it (finishStructure, the coordinates left as they are).
proc ::foldpark::chromosome::structure {polymers} {
    variable SPACING
    set runs [Runs $polymers]
    if {![llength $runs]} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "no four consecutive beads at places of their own: there is no track to ride"
    }
    set sx 0.0; set sy 0.0; set sz 0.0; set n 0
    set distances {}
    set chains {}
    foreach pair $runs {
        foreach {id run} $pair break
        lappend distances {*}[Spacings $run]
        set residues {}
        foreach b $run {
            set sx [expr {$sx + [dict get $b x]}]
            set sy [expr {$sy + [dict get $b y]}]
            set sz [expr {$sz + [dict get $b z]}]
            incr n
            set index -1
            if {[dict exists $b index]} { set index [dict get $b index] }
            lappend residues [dict create resName [compartment [dict get $b type]] resSeq [dict get $b resSeq] iCode "" \
                x [dict get $b x] y [dict get $b y] z [dict get $b z] ss CHROMATIN bFactor 0.0 index $index \
                startBp [dict get $b startBp] endBp [dict get $b endBp]]
        }
        lappend chains [dict create id $id key [list chromosome $id] label $id isNucleic 0 isChromosome 1 residues $residues]
    }
    dict create center [list [expr {$sx / $n}] [expr {$sy / $n}] [expr {$sz / $n}]] \
        scale [expr {$SPACING / [Median $distances]}] chains $chains
}

# Where a bead is on its chromosome, for people (genomicInterval).
proc ::foldpark::chromosome::interval {bead} {
    if {[dict get $bead startBp] eq "" || [dict get $bead endBp] eq ""} { return "Bead [dict get $bead resSeq]" }
    return "[::foldpark::tour::thousands [dict get $bead startBp]]–[::foldpark::tour::thousands [dict get $bead endBp]] bp"
}

# --- VMD ----------------------------------------------------------------------------------------

# An NDB file opened as a molecule of its own, the top one, as mol new makes
# it; the views of the others stay. Returns its number. It is the user's:
# foldpark clear leaves it.
proc ::foldpark::chromosome::open_file {path} {
    variable Opened
    set file [file tail $path]
    if {[catch {
        set f [::open $path rb]
        set head [read $f 4]
        close $f
    } err]} {
        return -code error -errorcode {FOLDPARK VALUE} "foldpark open: $path: cannot be read: $err"
    }
    if {$head eq "\x89HDF"} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "$file: an HDF5 file (.cndb): load it in VMD with a CNDB reader plugin, then build the ride on that molecule"
    }
    set polymers [dict get [parse [vmdkit files read_text $path] $file] polymers]
    # (refused before a molecule is made)
    try {
        structure $polymers
    } trap {FOLDPARK} {msg opts} {
        return -options $opts "$file: $msg"
    }
    set rows {}
    set known {}
    set places {}
    set bonds {}
    foreach {name beads} $polymers {
        if {[regexp {^(\d+|X|Y|M|MT)$} $name]} { set name chr$name }
        set breaks 1
        set prev ""
        foreach b $beads {
            if {$b eq ""} { set breaks 1; continue }
            set c [compartment [dict get $b type]]
            set i [llength $rows]
            set joined [expr {!$breaks && [dict get $b resSeq] == $prev + 1}]
            set bond {}
            if {$joined} {
                lappend bond [expr {$i - 1}]
                lset bonds end [list {*}[lindex $bonds end] $i]
            }
            lappend bonds $bond
            set a 0
            set z 0
            if {[dict get $b startBp] ne ""} { set a [dict get $b startBp]; set z [dict get $b endBp] }
            lappend rows [list $c $c CHR [dict get $b resSeq] X $name $a $z]
            lappend known [list [dict get $b startBp] [dict get $b endBp] $breaks]
            lappend places [list [expr {10 * [dict get $b x]}] [expr {10 * [dict get $b y]}] [expr {10 * [dict get $b z]}]]
            set breaks 0
            set prev [dict get $b resSeq]
        }
    }
    set views [vmdkit vmd views [molinfo list]]
    set m [mol new atoms [llength $rows]]
    # (an error in VMD leaves no molecule half made)
    try {
        animate dup $m
        mol rename $m $file
        set all [atomselect $m all]
        $all set {name type resname resid chain segname beta occupancy} $rows
        $all set {x y z} $places
        $all set radius [expr {0.3 * [Median [Spacings [lmap p $places { dict create x [lindex $p 0] y [lindex $p 1] z [lindex $p 2] }]]]}]
        $all setbonds $bonds
        $all delete
        mol reanalyze $m
        while {[molinfo $m get numreps] > 0} { mol delrep 0 $m }
        # small beads (an eighth of their spacing: the ride passes among them), in
        # the rails' colours, a representation a colour
        # (chosen by atom number: VMD's selections read $ \\ and quotes in a name)
        set colours [dict create]
        set i 0
        foreach row $rows {
            dict lappend colours [::foldpark::colors::vmd [lindex $row 0] compartment] $i
            incr i
        }
        # (6 sides to a bead on a large model: 3 ms of a frame at 5,000 beads)
    set sides 8
    if {[llength $rows] > 2000} { set sides 6 }
    dict for {colour indices} $colours {
            mol addrep $m
            set i [expr {[molinfo $m get numreps] - 1}]
            mol modstyle $i $m VDW 0.4 $sides
            mol modcolor $i $m ColorID [colorinfo index $colour]
            mol modselect $i $m "index [Ranges $indices]"
        }
        mol top $m
        # (resetview turns every molecule: the others' views put back)
        display resetview
        foreach {o view} $views {
            molinfo $o set {center_matrix rotate_matrix scale_matrix global_matrix} $view
        }
    } on error {msg opts} {
        catch {mol delete $m}
        return -options $opts $msg
    }
    dict set Opened $m $known
    foreach o [dict keys $Opened] { if {$o ni [molinfo list]} { dict unset Opened $o } }
    return $m
}

# Increasing whole numbers as VMD's selections write them: 0 to 3 7 9 to 12.
proc ::foldpark::chromosome::Ranges {numbers} {
    set out {}
    set from [lindex $numbers 0]
    set to $from
    foreach n [list {*}[lrange $numbers 1 end] ""] {
        if {$n ne "" && $n == $to + 1} { set to $n; continue }
        if {$from == $to} { lappend out $from } else { lappend out "$from to $to" }
        set from $n
        set to $n
    }
    join $out " "
}

# Whether molecule m is a chromosome model: every atom a bead.
proc ::foldpark::chromosome::is_beads {m} {
    vmdkit vmd scope {
        set n [[vmdkit vmd sel $m "resname CHR"] num]
        expr {$n > 0 && $n == [molinfo $m get numatoms]}
    }
}

# The polymers of molecule m at the frame shown, as parse gives them.
proc ::foldpark::chromosome::Polymers {m} {
    variable Opened
    set rows [vmdkit vmd scope {
        [vmdkit vmd sel $m all] get {index type resid chain segname x y z beta occupancy}
    }]
    set known {}
    if {[dict exists $Opened $m] && [llength [dict get $Opened $m]] == [llength $rows]} { set known [dict get $Opened $m] }
    set polymers [dict create]
    set names [dict create]
    foreach row $rows k $known {
        foreach {index type resid chain segname x y z beta occupancy} $row break
        set key [list $chain $segname]
        if {![dict exists $names $key]} {
            set name $segname
            if {$name in {"" replica}} { set name chromosome }
            # (two chains of one name apart)
            set base $name
            for {set j 2} {$name in [dict values $names]} {incr j} { set name "$base #$j" }
            dict set names $key $name
        }
        set name [dict get $names $key]
        if {$k ne ""} {
            foreach {start end breaks} $k break
            if {$breaks && [dict exists $polymers $name]} { dict lappend polymers $name {} }
        } else {
            set start [expr {round($beta)}]
            set end [expr {round($occupancy)}]
            # (what an atom has when nothing was said: 0 and 0, or 0 and 1)
            if {$end - $start <= 1} { set start ""; set end "" }
        }
        set bead [Bead $resid $type $x $y $z $start $end]
        if {$bead ne ""} { dict set bead index $index }
        dict lappend polymers $name $bead
    }
    return $polymers
}

# The pieces molecule m offers: {key label count isNucleic isChromosome} each.
proc ::foldpark::chromosome::pieces {m} {
    lmap run [Runs [Polymers $m]] {
        foreach {id beads} $run break
        dict create key [list chromosome $id] label $id count [llength $beads] isNucleic 0 isChromosome 1
    }
}

# Molecule m at the frame shown, as structure makes it, with mol.
proc ::foldpark::chromosome::structure_of {m} {
    set s [structure [Polymers $m]]
    dict set s mol $m
    return $s
}

package provide foldpark::chromosome 0.1.0
