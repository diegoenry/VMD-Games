# vmdkit::smd — steered molecular dynamics: pulls read from NAMD's logs,
# Colvars trajectories and GROMACS's pull files; the work along each pull;
# Jarzynski's free energy over pulls; rupture forces against loading rates
# fitted with Bell–Evans or Dudko–Hummer–Szabo (dynamic force
# spectroscopy). Files are data: lines are scanned for numbers, never
# evaluated.
#
# NAMD's constant-velocity SMD: its log says the pull's settings (Info: SMD
# VELOCITY, DIRECTION, K, TIMESTEP) and, every SMDOutputFreq steps, a line
# SMD <step> <x> <y> <z> <fx> <fy> <fz>: the centre of the SMD atoms (Å) and
# the force the spring puts on them (pN). The spring's end moves by v each
# step along the direction; the work done pulling it is W(t) = ∫ f v dt, f
# the force along the direction. A pull run in several parts (continuation
# runs) is several files, each starting where the one before ended.
#
# From the first VMDFlow (SMD in smd.tcl, and its nodes Read SMD pulls,
# Colvars pulls, GROMACS pulls, Jarzynski free energy, Rupture-force fit),
# unchanged in its arithmetic. docs/modules/smd.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::table 1.9
package require vmdkit::linalg 1.9
package require vmdkit::files 1.9

namespace eval ::vmdkit::smd {
    variable pn 69.479                 ;# pN per kcal/mol/Å, as NAMD converts its SMD forces (PNPERKCALMOL)
    variable kB 0.0019872043           ;# kcal/mol/K
    variable gamma 0.5772156649015329  ;# Euler's constant
    variable kB_pNA 0.1380649          ;# pN·Å per K
    variable pn_exact 69.47695         ;# pN per kcal/mol/Å
    namespace export {[a-z]*}
    namespace ensemble create
}

proc ::vmdkit::smd::_has {t name} { expr {$name in [dict get $t cols]} }
proc ::vmdkit::smd::_col {t name} {
    set i [lsearch -exact [dict get $t cols] $name]
    if {$i < 0} { throw {VMDKIT SMD VALUE} "the table has no column \"$name\" (it has: [join [dict get $t cols] {, }])" }
    lindex [dict get $t data] $i
}
proc ::vmdkit::smd::_from_rows {cols rows} {
    set data [lrepeat [llength $cols] {}]
    foreach r $rows { set i 0; foreach v $r { lset data $i end+1 $v; incr i } }
    dict create kind table cols $cols data $data
}
# The sum of numbers, left to right as ::tcl::mathop::+ adds them (which,
# given a list with {*}, gives every number a text form: T-SHIM3).
proc ::vmdkit::smd::_sum {l} {
    if {![llength $l]} { return 0 }
    set s [lindex $l 0]
    foreach v [lrange $l 1 end] { set s [expr {$s + $v}] }
    return $s
}
proc ::vmdkit::smd::_iota {n} { set out {}; for {set i 0} {$i < $n} {incr i} { lappend out $i }; return $out }
proc ::vmdkit::smd::_named {call msg opts} {
    set code [dict get $opts -errorcode]
    if {[lrange $code 0 1] eq {VMDKIT SMD}} { throw $code "$call: $msg" }
    if {[lrange $code 0 1] eq {VMDKIT LINALG}} { throw [list VMDKIT SMD {*}[lrange $code 2 end]] "$call: $msg" }
    return -options $opts $msg
}
proc ::vmdkit::smd::_whole {call name v min} {
    if {[catch {::vmdkit::num::whole $v -min $min} w]} { ::vmdkit::fail {SMD USAGE} $call "$name is a whole number of $min or more, not \"$v\"" }
    return $w
}
proc ::vmdkit::smd::_number {call name v {blank 0}} {
    if {$blank && [::vmdkit::num::blank $v]} { return "" }
    if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {SMD USAGE} $call "$name is a number, not \"$v\"" }
    ::vmdkit::num::dec $v
}
proc ::vmdkit::smd::_files {call files} {
    if {![llength $files]} { ::vmdkit::fail {SMD USAGE} $call "give the files of the pull (its parts)" }
    lmap f $files { ::vmdkit::files::target $f }
}
proc ::vmdkit::smd::_choice {call name v choices} {
    if {$v ni $choices} { ::vmdkit::fail {SMD USAGE} $call "$name is [join [lrange $choices 0 end-1] {, }] or [lindex $choices end], not \"$v\"" }
    return $v
}

#---------------------------------------------------------------------------
# Reading a pull's files
#---------------------------------------------------------------------------

# One NAMD log: a dict {file velocity direction k k2 timestep temperature
# rows}: velocity in Å/step, the direction a unit vector, k in
# kcal/mol/Å², the time step in fs, the temperature "" when the log does
# not say; rows {{step x y z fx fy fz} …}.
proc ::vmdkit::smd::read_log {file} {
    set call "vmdkit smd read_log"
    try { _read_log [::vmdkit::files::target $file] } on error {msg opts} { _named $call $msg $opts }
}

# One pull from its logs (one or several parts): the parts in the order of
# their steps, each taking over from its first step (a part restarted from
# an earlier point replaces what the one before had from there). A dict
# {settings rows notes}; an error when the parts are not of one pull.
proc ::vmdkit::smd::join_logs {logs} {
    set call "vmdkit smd join_logs"
    if {![llength $logs]} { ::vmdkit::fail {SMD USAGE} $call "give the logs read_log read" }
    try {
        lassign [_join_logs $logs] settings rows notes
    } on error {msg opts} { _named $call $msg $opts }
    dict create settings $settings rows $rows notes $notes
}

# A NAMD pull's values along it: a dict {cols summary}: cols the columns
# step time pulled extension force work x y z (time in ns and pulled in Å
# from its first step; extension: how far the SMD atoms moved along the
# direction, Å; force along the direction, pN; work, kcal/mol), every row;
# summary a dict steps time velocity k rupture pulled_at_rupture
# time_at_rupture loading_rate work (velocity Å/ns, loading rate pN/ns).
proc ::vmdkit::smd::along {settings rows} {
    lassign [_along $settings $rows] cols sum
    dict create cols $cols summary [_sumdict {steps time velocity k rupture pulled_at_rupture time_at_rupture loading_rate work} $sum]
}
proc ::vmdkit::smd::_sumdict {names values} {
    set d [dict create]
    foreach n $names v $values { dict set d $n $v }
    return $d
}

# Every n-th row of columns, n making at most keep rows (0: all), the last
# row always kept (keep 1: the last row only).
proc ::vmdkit::smd::thin {cols keep} {
    _thin $cols [_whole "vmdkit smd thin" keep $keep 0]
}

# The columns a Colvars trajectory names (its first header).
proc ::vmdkit::smd::colvars_header {file} {
    try { _colvars_header [::vmdkit::files::target $file] } on error {msg opts} { _named "vmdkit smd colvars_header" $msg $opts }
}

# A Colvars trajectory: a dict {file cols parts}, parts a list of rows
# {{step v …} …} (a step going back starts a part: a run continued in the
# same file from an earlier point); a vector's value, ( a , b , c ), a
# list. -keep: the columns kept besides the step (none: all); the others
# are not read.
proc ::vmdkit::smd::read_colvars {file args} {
    set call "vmdkit smd read_colvars"
    set o [::vmdkit::opts SMD $call {-keep {}} $args]
    try { _read_colvars [::vmdkit::files::target $file] [dict get $o -keep] } on error {msg opts} { _named $call $msg $opts }
}

# The moving harmonic restraint of a Colvars configuration file on colvar
# cv ("": on any colvar the trajectory has a column of, -columns): a dict
# {colvar name c0 c1 steps k width}, "" when the file has none, or a dict
# with a key why when it has one this reader does not follow (stages).
proc ::vmdkit::smd::colvars_config {file cv args} {
    set o [::vmdkit::opts SMD "vmdkit smd colvars_config" {-columns {}} $args]
    _colvars_config [::vmdkit::files::target $file] $cv [dict get $o -columns]
}

# The colvar a pull follows: cv when named, else the first with a moving
# centre (x0_), else the configuration's restraint's, else the first.
proc ::vmdkit::smd::colvars_choose {cols cv args} {
    set o [::vmdkit::opts SMD "vmdkit smd colvars_choose" {-config ""} $args]
    _colvars_choose $cols $cv [dict get $o -config]
}

# A GROMACS .xvg file: a dict {file kind legends rows}: kind x (Pull COM,
# Pull Average COM) or f (Pull force, Pull Average force), by its title,
# else (no title) its name (pullx, pullf). Another .xvg is not a pull file.
proc ::vmdkit::smd::read_xvg {file} {
    try { _read_xvg [::vmdkit::files::target $file] } on error {msg opts} { _named "vmdkit smd read_xvg" $msg $opts }
}

# A .mdp file's settings of pull coordinate c: a dict {rate k} (nm/ps,
# kJ/mol/nm²; each "" when not set).
proc ::vmdkit::smd::read_mdp {file coord} {
    set call "vmdkit smd read_mdp"
    set c [_whole $call coord $coord 1]
    try { _read_mdp [::vmdkit::files::target $file] $c } on error {msg opts} { _named $call $msg $opts }
}

#---------------------------------------------------------------------------
# One pull from its files, and pulls as tables
#---------------------------------------------------------------------------

# One NAMD pull from its logs (the parts of one run): a dict {table summary
# notes files}: the table step time pulled extension force work x y z, at
# most -rows rows (1000; 0: every row; the work from every line), the
# summary as along gives it.
proc ::vmdkit::smd::namd_pull {files args} {
    set call "vmdkit smd namd_pull"
    set o [::vmdkit::opts SMD $call {-rows 1000} $args]
    set keep [_whole $call -rows [dict get $o -rows] 0]
    set files [_files $call $files]
    try {
        set logs [lmap f $files { _read_log $f }]
        lassign [_join_logs $logs] st rows notes
        lassign [_along $st $rows] cols sum
    } on error {msg opts} { _named $call $msg $opts }
    dict create table [dict create kind table cols {step time pulled extension force work x y z} data [_thin $cols $keep]] \
        summary [_sumdict {steps time velocity k rupture pulled_at_rupture time_at_rupture loading_rate work} $sum] \
        notes $notes files [llength $files]
}

# One pull from Colvars trajectories (the parts of one run): the colvar
# (-colvar; else the first with a moving centre), the restraint's moving
# centre, the force on the colvar, the work. The centre: its column x0_
# (outputCenters), else the moving restraint of one of -configs (Colvars
# configuration files: the first with a restraint on a colvar the
# trajectory has), else moving at -velocity (Å/ns) from where the
# restraint's energy puts it. -units namd (kcal/mol, Å) or gromacs (kJ/mol,
# nm); -timestep (fs, 2); -k the spring ("": the configuration's, else from
# the force against the stretch). A dict {table summary notes files}: the
# table step time pulled extension force work position center (Å, ns, pN,
# kcal/mol), at most -rows rows.
proc ::vmdkit::smd::colvars_pull {files args} {
    set call "vmdkit smd colvars_pull"
    set o [::vmdkit::opts SMD $call {-colvar "" -units namd -timestep 2 -k "" -velocity "" -configs {} -rows 1000} $args]
    set keep [_whole $call -rows [dict get $o -rows] 0]
    _choice $call -units [dict get $o -units] {namd gromacs}
    set dt [_number $call -timestep [dict get $o -timestep]]
    if {$dt <= 0} { ::vmdkit::fail {SMD USAGE} $call "-timestep is above 0, not $dt" }
    set k [_number $call -k [dict get $o -k] 1]
    set velocity [_number $call -velocity [dict get $o -velocity] 1]
    set files [_files $call $files]
    set cv [string trim [dict get $o -colvar]]
    try {
        set cols [_colvars_header [lindex $files 0]]
        # (the moving restraint of a configuration, when the trajectories do
        # not give the colvar's centre: one on a colvar they follow)
        set config ""; set notes {}
        set c1 [_colvars_choose $cols $cv ""]
        if {[_cvcol x0_ $c1] ni $cols} {
            foreach f [dict get $o -configs] {
                set config [_colvars_config [::vmdkit::files::target $f] $cv $cols]
                if {$config eq ""} continue
                if {[dict exists $config why]} {
                    lappend notes "[file tail $f]: [dict get $config why]"
                    set config ""
                    continue
                }
                lappend notes "the moving restraint read from [file tail $f]"
                break
            }
        }
        set cv [_colvars_choose $cols $cv $config]
        # the columns read: the colvar's, and the biases' work and energy
        set use [list [_cvcol "" $cv] [_cvcol x0_ $cv] [_cvcol fa_ $cv]]
        foreach c $cols { if {[string match W_* $c] || [string match E_* $c]} { lappend use $c } }
        set trajs [lmap f $files { _read_colvars $f $use }]
        lassign [_colvars_pull $trajs $cv [dict get $o -units] $dt $k $velocity $config more] c sum
    } on error {msg opts} { _named $call $msg $opts }
    dict create table [dict create kind table cols {step time pulled extension force work position center} data [_thin $c $keep]] \
        summary [_sumdict {steps time velocity k rupture pulled_at_rupture time_at_rupture loading_rate work} $sum] \
        notes [concat $notes $more] files [llength $files]
}

# One pull from GROMACS's pull files (pullx and pullf, each perhaps in parts,
# as mdrun -noappend writes them), coordinate -coord (1): the work ∫ f
# d(ref), the reference moving at -rate (nm/ps) or as printed ("c ref"),
# the spring -k (kJ/mol/nm²; "": from the force against the reference's
# lead). A rate or spring not given is read from -mdps (the run's .mdp
# files: they must agree). Files that are not pull files are left out,
# said in the notes. A dict {table summary notes files}: the table time
# pulled extension force work position (ns, Å, pN, kcal/mol), at most
# -rows rows.
proc ::vmdkit::smd::gromacs_pull {files args} {
    set call "vmdkit smd gromacs_pull"
    set o [::vmdkit::opts SMD $call {-coord 1 -rate "" -k "" -mdps {} -rows 1000} $args]
    set keep [_whole $call -rows [dict get $o -rows] 0]
    set c [_whole $call -coord [dict get $o -coord] 1]
    set rate [_number $call -rate [dict get $o -rate] 1]
    set k [_number $call -k [dict get $o -k] 1]
    set files [_files $call $files]
    try {
        set xs {}; set notes {}
        foreach f $files {
            if {[catch {_read_xvg $f} x xo]} {
                if {[string match "*is not a pull file*" $x]} { lappend notes "$x: left out"; continue }
                return -options $xo $x
            }
            lappend xs $x
        }
        if {$rate eq "" || $k eq ""} {
            set mdp [dict create]
            foreach m [dict get $o -mdps] { set m [::vmdkit::files::target $m]; dict set mdp [file tail $m] [_read_mdp $m $c] }
            foreach what {rate k} {
                if {[set $what] ne ""} continue
                set from [dict create]
                dict for {m st} $mdp { if {[dict get $st $what] ne ""} { dict set from $m [dict get $st $what] } }
                if {![dict size $from]} continue
                set vals [lsort -unique -real [dict values $from]]
                if {[llength $vals] > 1} {
                    if {$what eq "k"} { set say spring } else { set say rate }
                    throw {VMDKIT SMD VALUE} "[join [dict keys $from] { and }] give pull-coord$c-$what [join [dict values $from] { and }]: keep the run's own .mdp beside its files, or give the $say"
                }
                set $what [lindex $vals 0]
                lappend notes "pull-coord$c-$what [lindex $vals 0] from [join [dict keys $from] { and }]"
            }
        }
        lassign [_gromacs_pull $xs $c $rate $k more] cols sum
    } on error {msg opts} { _named $call $msg $opts }
    dict create table [dict create kind table cols {time pulled extension force work position} data [_thin $cols $keep]] \
        summary [_sumdict {time velocity k rupture pulled_at_rupture time_at_rupture loading_rate work} $sum] \
        notes [concat $notes $more] files [llength $files]
}

# Pulls as tables: labels and the pulls namd_pull, colvars_pull or
# gromacs_pull made (one each, of one kind). A dict {table pulls notes}:
# the table of one pull, or of several stacked (a first column system
# naming each pull); pulls, a row per pull (pull files and its summary:
# statistics pool the pulls by it); notes (each pull's, named, and when
# the pulls differ in velocity or spring).
proc ::vmdkit::smd::pulls {labels results} {
    set call "vmdkit smd pulls"
    if {[llength $labels] != [llength $results] || ![llength $labels]} {
        ::vmdkit::fail {SMD USAGE} $call "give one label for each pull ([llength $labels] labels, [llength $results] pulls)"
    }
    if {[llength [lsort -unique $labels]] != [llength $labels]} { ::vmdkit::fail {SMD USAGE} $call "two pulls cannot have the same label" }
    set several [expr {[llength $labels] > 1}]
    set tables {}; set rows {}; set notes {}; set protocols {}
    set scols ""
    foreach lab $labels r $results {
        foreach k {table summary notes files} {
            if {[catch {dict get $r $k}]} { ::vmdkit::fail {SMD USAGE} $call "the pull $lab is not one namd_pull, colvars_pull or gromacs_pull made" }
        }
        set s [dict get $r summary]
        if {$scols eq ""} { set scols [dict keys $s] } elseif {[dict keys $s] ne $scols} {
            ::vmdkit::fail {SMD USAGE} $call "the pulls are of different kinds (their summaries differ): pulls of one program at a time"
        }
        lappend tables [dict get $r table]
        lappend rows [list $lab [dict get $r files] {*}[dict values $s]]
        foreach m [dict get $r notes] { if {$several} { lappend notes "$lab: $m" } else { lappend notes $m } }
        lappend protocols [list [format %.6g [dict get $s velocity]] [format %.6g [dict get $s k]]]
    }
    if {[llength [lsort -unique $protocols]] > 1} {
        lappend notes "the pulls differ in velocity or spring: Jarzynski's free energy averages pulls of one protocol"
    }
    set pt [_from_rows [concat pull files $scols] $rows]
    if {$several} { set t [::vmdkit::table::_stack $call system $labels $tables] } else { set t [lindex $tables 0] }
    dict create table $t pulls $pt notes $notes
}

#---------------------------------------------------------------------------
# Free energies and fits
#---------------------------------------------------------------------------

# Jarzynski's equality along the pulls of a table: at -points points (100)
# evenly spaced along -x (pulled) where every pull has been, each pull's
# -work (work) there (linear between its rows), and over the pulls their
# mean, standard deviation, the free energy −kT ln⟨exp(−W/kT)⟩ and its
# second-order cumulant ⟨W⟩ − σ²/2kT (kcal/mol) at -temperature (300 K).
# -by: the column naming the pulls (system when the table has one; "":
# one pull). A table {x pulls work_mean work_sd dg dg_cumulant}, x named as
# the column it comes from (one named pulls, work_mean, work_sd, dg or
# dg_cumulant gets _x after it, since 0.6.1: before, the table had two
# columns of that name).
proc ::vmdkit::smd::jarzynski {t args} {
    set call "vmdkit smd jarzynski"
    if {![::vmdkit::table::is $t]} { ::vmdkit::fail {SMD VALUE} $call "the table is not a table" }
    set by ""
    if {[_has $t system]} { set by system }
    set o [::vmdkit::opts SMD $call [list -x pulled -work work -by $by -temperature 300 -points 100 -progress ""] $args]
    set T [_number $call -temperature [dict get $o -temperature]]
    if {$T <= 0} { ::vmdkit::fail {SMD USAGE} $call "-temperature is above 0 K, not $T" }
    set points [_whole $call -points [dict get $o -points] 2]
    try {
        _jarzynski $t [dict get $o -x] [dict get $o -work] [dict get $o -by] $T $points [dict get $o -progress]
    } on error {msg opts} { _named $call $msg $opts }
}

# The model's force (pN) at a loading rate r (pN/ns): nu 1 (Bell–Evans), 2/3
# or 1/2 (Dudko–Hummer–Szabo), G Euler's constant for the mean force (0 for
# the most probable), kT in pN·Å, p {ln x‡ (Å), ln k0 (1/ns), ln ΔG‡ (pN·Å)
# for ν < 1}.
proc ::vmdkit::smd::model {nu G kT p r} {
    set call "vmdkit smd model"
    foreach {n v} [list nu $nu G $G kT $kT r $r] { _number $call $n $v }
    _model [::vmdkit::num::dec $nu] [::vmdkit::num::dec $G] [::vmdkit::num::dec $kT] [lmap x $p { _number $call p $x }] [::vmdkit::num::dec $r]
}

# The fit of rupture forces (pN) against loading rates (pN/ns): -model
# bell, dhs_2_3 or dhs_1_2; -estimate mean (the mean force, γ) or mode (the
# most probable); -temperature (300 K). A dict: x x_err (Å), k0 k0_err
# (1/s), dG dG_err (kcal/mol), dG_kT, fmax (pN) ("" for Bell–Evans, and
# when the forces do not find a barrier), rss, rms, n, m, rates, kT, nu,
# G, p, notes (what the fit could not do). Errors from the covariance
# rss/(n − m) (JᵀJ)⁻¹, "" when the forces do not determine the parameters.
# Every pull counts: the fit is of each rate's mean force weighted by its
# pulls (the same minimum as of the forces one by one); ΔG‡ from many
# starts (3 to 400 kT, x‡ a quarter to four times Bell–Evans').
proc ::vmdkit::smd::forcefit {forces rates args} {
    set call "vmdkit smd forcefit"
    set o [::vmdkit::opts SMD $call {-model bell -estimate mean -temperature 300 -progress ""} $args]
    set nu [dict get [dict create "bell" 1 dhs_2_3 0.6666666666666666 dhs_1_2 0.5] [_choice $call -model [dict get $o -model] [list "bell" dhs_2_3 dhs_1_2]]]
    _choice $call -estimate [dict get $o -estimate] {mean mode}
    set T [_number $call -temperature [dict get $o -temperature]]
    if {$T <= 0} { ::vmdkit::fail {SMD USAGE} $call "-temperature is above 0 K, not $T" }
    if {[llength $forces] != [llength $rates]} { ::vmdkit::fail {SMD USAGE} $call "give one rate for each force ([llength $forces] forces, [llength $rates] rates)" }
    set F [lmap f $forces { _number $call "a force" $f }]
    set R [lmap r $rates { _number $call "a rate" $r }]
    try { _forcefit $F $R $nu [dict get $o -estimate] $T [dict get $o -progress] } on error {msg opts} { _named $call $msg $opts }
}

# The rupture-force fit's tables from a table of pulls (a column of forces,
# -force rupture, and of rates, -rate loading_rate, in -unit pN/ns or
# pN/s): a fit per system when it has a column system. A dict: fit (a
# table parameter value error unit), curve (the fitted force over the rates
# and half a decade beyond, -points points: loading_rate log10_rate force),
# points (each pull: pull loading_rate log10_rate rupture fit residual) and
# notes. -model, -estimate and -temperature as forcefit's.
proc ::vmdkit::smd::rupture_fit {t args} {
    set call "vmdkit smd rupture_fit"
    if {![::vmdkit::table::is $t]} { ::vmdkit::fail {SMD VALUE} $call "the table is not a table" }
    set o [::vmdkit::opts SMD $call {-force rupture -rate loading_rate -unit pN/ns -model bell -estimate mean -temperature 300 -points 100 -progress ""} $args]
    _choice $call -unit [dict get $o -unit] {pN/ns pN/s}
    _choice $call -model [dict get $o -model] [list "bell" dhs_2_3 dhs_1_2]
    _choice $call -estimate [dict get $o -estimate] {mean mode}
    set T [_number $call -temperature [dict get $o -temperature]]
    if {$T <= 0} { ::vmdkit::fail {SMD USAGE} $call "-temperature is above 0 K, not $T" }
    try {
        lassign [_fit_tables $t [dict get $o -force] [dict get $o -rate] [dict get $o -unit] [dict get $o -model] \
            [dict get $o -estimate] $T [dict get $o -points] [dict get $o -progress]] fit curve points notes
    } on error {msg opts} { _named $call $msg $opts }
    dict create fit $fit curve $curve points $points notes $notes
}

#---------------------------------------------------------------------------
# The computations (from the first VMDFlow)
#---------------------------------------------------------------------------

# One log: {file F velocity v direction {x y z} k k k2 k2 timestep dt
# temperature T rows {{step x y z fx fy fz} ...}} (velocity in Å/step,
# direction made a unit vector, k in kcal/mol/Å², dt in fs, T "" when the
# log does not say).
proc ::vmdkit::smd::_read_log {f} {
    if {![file isfile $f]} { throw {VMDKIT SMD VALUE} "there is no file $f" }
    set s [dict create file $f velocity "" direction "" k "" k2 0 timestep "" temperature ""]
    set rows {}
    set fh [open $f r]
    try {
        fconfigure $fh -encoding utf-8
        catch {fconfigure $fh -profile tcl8}
        set ln 0
        while {[gets $fh l] >= 0} {
            incr ln
            if {[string match "SMD *" $l]} {
                # (scan: decimal numbers only, nothing evaluated; the step a
                # whole number, followed by a space: SMD 100.5 … is no step)
                if {[scan $l "SMD %ld%c%f %f %f %f %f %f %s" st sp x y z fx fy fz extra] != 8 || $sp ni {9 32}} {
                    throw {VMDKIT SMD VALUE} "[file tail $f] line $ln: an SMD line holds a step and six numbers"
                }
                foreach v [list $x $y $z $fx $fy $fz] {
                    if {$v != $v || abs($v) == Inf} { throw {VMDKIT SMD VALUE} "[file tail $f] line $ln: a number that is not finite" }
                }
                lappend rows [list $st $x $y $z $fx $fy $fz]
            } elseif {[string match "Info: *" $l]} {
                _info s $l
            }
        }
    } finally {
        close $fh
    }
    if {[dict exists $s bad]} { throw {VMDKIT SMD VALUE} "[file tail $f]: [dict get $s bad] is not a number" }
    if {![llength $rows]} { throw {VMDKIT SMD VALUE} "[file tail $f] has no SMD lines (is SMD on, with an SMDOutputFreq?)" }
    foreach k {velocity direction k timestep} {
        if {[dict get $s $k] eq ""} { throw {VMDKIT SMD VALUE} "[file tail $f] does not give the SMD [string toupper $k] (the Info lines NAMD writes at its start)" }
    }
    if {[dict get $s timestep] <= 0} { throw {VMDKIT SMD VALUE} "[file tail $f]: its TIMESTEP is [dict get $s timestep]: no time passes" }
    dict set s rows $rows
    return $s
}

# The settings an Info line gives.
proc ::vmdkit::smd::_info {var l} {
    upvar 1 $var s
    set w [regexp -all -inline {\S+} $l]
    switch -glob -- [lrange $w 1 2] {
        "SMD VELOCITY" { _info_num s velocity [lindex $w 3] "SMD VELOCITY" }
        "SMD K"        { _info_num s k [lindex $w 3] "SMD K" }
        "SMD K2"       { _info_num s k2 [lindex $w 3] "SMD K2" }
        "SMD DIRECTION" {
            set d [lmap c [lrange $w 3 5] { _num $c }]
            if {[llength $d] != 3 || "" in $d} return
            lassign $d dx dy dz
            set n [expr {sqrt($dx * $dx + $dy * $dy + $dz * $dz)}]
            if {$n == 0} return
            dict set s direction [list [expr {$dx / $n}] [expr {$dy / $n}] [expr {$dz / $n}]]
        }
        "TIMESTEP *" { _info_num s timestep [lindex $w 2] TIMESTEP }
        "LANGEVIN TEMPERATURE" { dict set s temperature [_num [lindex $w 3]] }
    }
}
# A setting's number; one that is not a number is said (0x10 is no velocity).
proc ::vmdkit::smd::_info_num {var key v what} {
    upvar 1 $var s
    set n [_num $v]
    if {$n eq "" && ![dict exists $s bad]} { dict set s bad "its $what ($v)" }
    dict set s $key $n
}
proc ::vmdkit::smd::_num {v} {
    if {[catch {::vmdkit::num::decimal $v} d]} { return "" }
    expr {double($d)}
}

# One pull from its logs (one or several parts): the parts in the order of
# their steps, each one taking over from its first step (a part restarted
# from an earlier point replaces what the one before had from there).
# Returns {settings rows notes}; an error when the parts are not of one pull.
proc ::vmdkit::smd::_join_logs {logs} {
    set logs [lsort -real -index 0 [lmap g $logs { list [lindex [dict get $g rows] 0 0] $g }]]
    set first [lindex $logs 0 1]
    foreach e [lrange $logs 1 end] {
        set g [lindex $e 1]
        foreach k {velocity k timestep} {
            if {![_same [dict get $g $k] [dict get $first $k]]} {
                throw {VMDKIT SMD VALUE} "[file tail [dict get $g file]] and [file tail [dict get $first file]] differ in SMD [string toupper $k] ([dict get $g $k], [dict get $first $k]): parts of one pull share their settings"
            }
        }
        foreach a [dict get $g direction] b [dict get $first direction] {
            if {abs($a - $b) > 1e-9} { throw {VMDKIT SMD VALUE} "[file tail [dict get $g file]] and [file tail [dict get $first file]] pull in different directions: parts of one pull share their settings" }
        }
    }
    lassign [_join_parts [lmap e $logs { list [lindex $e 0] [dict get [lindex $e 1] rows] [file tail [dict get [lindex $e 1] file]] }] step] rows notes
    list [dict remove $first rows file] $rows $notes
}

# The rows of the parts of one run (continuation runs, restarts) as one:
# each part takes over from its first step (or time), a part restarted from
# an earlier point replacing what the one before had from there. parts:
# {first rows name} each, a row starting with its step (time). Returns
# {rows notes}; an error when the parts look like two runs (two starting
# together, or one within another).
proc ::vmdkit::smd::_join_parts {parts what} {
    set parts [lsort -real -index 0 $parts]
    lassign [lindex $parts 0] - rows before
    set notes {}
    set two "two pulls in one place? (give the parts of one pull at a time)"
    foreach pt [lrange $parts 1 end] {
        lassign $pt s0 prows name
        set first [lindex $rows 0 0]; set last [lindex $rows end 0]; set plast [lindex $prows end 0]
        set at [format %.12g $s0]
        if {$s0 == $first} { throw {VMDKIT SMD VALUE} "$name and $before both start at $what $at: $two" }
        if {$s0 <= $last} {
            if {$plast <= $last} { throw {VMDKIT SMD VALUE} "$name ($what $at to [format %.12g $plast]) lies within what comes before it ($before, to [format %.12g $last]): $two" }
            set keep [lsearch -sorted -real -index 0 -bisect $rows [expr {$s0 - 1e-9 * (abs($s0) + 1.0)}]]
            set cut [expr {[llength $rows] - 1 - $keep}]
            if {$cut > 1} { lappend notes "$name takes over from $what $at: the $cut rows from there on before it are replaced" }
            set rows [lrange $rows 0 $keep]
        } elseif {[llength $rows] > 1 && $s0 - $last > 1.5 * ($last - [lindex $rows end-1 0])} {
            lappend notes "${what}s [format %.12g $last] to $at are missing (before $name): the work is taken as a straight line across them"
        }
        lappend rows {*}$prows
        set before $name
    }
    list $rows $notes
}
proc ::vmdkit::smd::_same {a b} { expr {abs($a - $b) <= 1e-9 * max(abs($a), abs($b), 1e-30)} }

# A pull's values along it: {step time pulled extension force work x y z}
# as columns (time in ns and pulled in Å from its first step; extension:
# how far the SMD atoms moved along the direction, Å; force along the
# direction, pN; work, kcal/mol), every row; and its summary {steps time
# velocity k rupture pulled_at_rupture time_at_rupture loading_rate work}.
proc ::vmdkit::smd::_along {settings rows} {
    variable pn
    set v [dict get $settings velocity]
    lassign [dict get $settings direction] nx ny nz
    set dt [dict get $settings timestep]
    lassign [lindex $rows 0] s0 x0 y0 z0
    lassign {} cs ct cp ce cf cw cx cy cz
    set w 0.0
    set pf ""; set ps ""
    set top -Inf; set at 0
    foreach r $rows {
        lassign $r st x y z fx fy fz
        set f [expr {$fx * $nx + $fy * $ny + $fz * $nz}]
        # (the trapezoid rule; f in pN made kcal/mol/Å)
        if {$pf ne ""} { set w [expr {$w + $v * ($st - $ps) * ($pf + $f) / (2.0 * $pn)}] }
        lappend cs $st
        lappend ct [expr {($st - $s0) * $dt * 1e-6}]
        lappend cp [expr {$v * ($st - $s0)}]
        lappend ce [expr {($x - $x0) * $nx + ($y - $y0) * $ny + ($z - $z0) * $nz}]
        lappend cf $f
        lappend cw $w
        lappend cx $x; lappend cy $y; lappend cz $z
        if {$f > $top} { set top $f; set at [expr {[llength $cs] - 1}] }
        set pf $f; set ps $st
    }
    set steps [expr {[lindex $cs end] - $s0}]
    # (velocity in Å/ns; the loading rate k v in pN/ns)
    set vns [expr {$v / ($dt * 1e-6)}]
    set k [dict get $settings k]
    # (NAMD's forces are in pN by its own 69.479; the loading rate k v, made
    # pN/ns here, by the exact one, as for the other programs)
    variable pn_exact
    set summary [list $steps [lindex $ct end] $vns $k $top [lindex $cp $at] [lindex $ct $at] [expr {$k * $pn_exact * $vns}] $w]
    list [list $cs $ct $cp $ce $cf $cw $cx $cy $cz] $summary
}

# Every n-th row of columns, n making at most `keep` rows (0: all), the
# last row always kept (keep 1: the last row only). (Every n-th, a step
# every row: 1001 rows kept at most 1000 are every second, 501.)
proc ::vmdkit::smd::_thin {cols keep} {
    set n [llength [lindex $cols 0]]
    if {$keep <= 0 || $n <= $keep} { return $cols }
    if {$keep == 1} { return [lmap c $cols { lrange $c end end }] }
    set every [expr {int(ceil(($n - 1) / double($keep - 1)))}]
    set idx {}
    for {set i 0} {$i < $n} {incr i $every} { lappend idx $i }
    if {[lindex $idx end] != $n - 1} { lappend idx [expr {$n - 1}] }
    lmap c $cols { lmap i $idx { lindex $c $i } }
}

# Jarzynski's equality along the pulls of a table: at points evenly spaced
# along x (where every pull has been), each pull's work there (linear
# between its rows), and over the pulls their mean, standard deviation,
# the free energy −kT ln⟨exp(−W/kT)⟩ and its second-order cumulant
# ⟨W⟩ − σ²/2kT (kcal/mol). by: the column naming the pulls ("" : one).
proc ::vmdkit::smd::_jarzynski {t xcol wcol by temperature points progress} {
    variable kB
    foreach c [list $xcol $wcol] {
        if {![_has $t $c]} { throw {VMDKIT SMD VALUE} "the table has no column \"$c\" (it has: [::join [dict get $t cols] {, }])" }
    }
    if {$points < 2} { throw {VMDKIT SMD VALUE} "at least two points are needed" }
    if {![::vmdkit::table::_nrows $t]} { throw {VMDKIT SMD VALUE} "the table has no rows" }
    foreach c [list $xcol $wcol] {
        if {![::vmdkit::table::_numbers [_col $t $c]]} { throw {VMDKIT SMD VALUE} "column \"$c\" is not numeric" }
    }
    set kT [expr {$kB * $temperature}]
    # each pull: its x and work, in the order of x
    set pulls {}
    if {$by ne "" && [_has $t $by]} {
        foreach {g idx} [::vmdkit::table::_groups $t $by] { lappend pulls $g [::vmdkit::table::_take $t $idx] }
    } else {
        lappend pulls "" $t
    }
    set curves {}
    set lo -Inf; set hi Inf
    foreach {g p} $pulls {
        set xy [lmap x [_col $p $xcol] w [_col $p $wcol] { list [::vmdkit::num::dec $x] [::vmdkit::num::dec $w] }]
        if {[llength $xy] < 2} {
            if {$g eq ""} { throw {VMDKIT SMD VALUE} "the pull has fewer than two rows" }
            throw {VMDKIT SMD VALUE} "pull $g has fewer than two rows"
        }
        # along a pull, x only grows (or only falls): else two places of the
        # pull have one x, and the work there is not one
        set up 0; set down 0
        set px [lindex $xy 0 0]
        foreach e [lrange $xy 1 end] {
            set x [lindex $e 0]
            if {$x > $px} { set up 1 } elseif {$x < $px} { set down 1 }
            set px $x
        }
        if {$up && $down} {
            throw {VMDKIT SMD VALUE} "[expr {$g eq "" ? "the pull" : "pull $g"}] goes back and forth along $xcol: compare the pulls along a column that only grows (pulled)"
        }
        set xy [lsort -real -index 0 $xy]
        set lo [expr {max($lo, [lindex $xy 0 0])}]
        set hi [expr {min($hi, [lindex $xy end 0])}]
        lappend curves $xy
    }
    if {$hi <= $lo} { throw {VMDKIT SMD VALUE} "the pulls do not cover a common stretch of $xcol" }
    set n [llength $curves]
    set rows {}
    # (the points rounded to 1e-10 of the stretch: those of two tables of one
    # stretch are equal, and join; far from 0 they stay apart)
    set q [expr {10.0 ** (floor(log10($hi - $lo)) - 10)}]
    for {set i 0} {$i < $points} {incr i} {
        if {$i % 50 == 0} { ::vmdkit::tick $progress $i $points }
        set x [expr {round(($lo + ($hi - $lo) * $i / ($points - 1.0)) / $q) * $q}]
        set ws [lmap c $curves { _at $c $x }]
        set mean [expr {[_sum $ws] / double($n)}]
        set var 0.0
        foreach w $ws { set var [expr {$var + ($w - $mean) ** 2}] }
        if {$n > 1} { set var [expr {$var / ($n - 1)}] } else { set var 0.0 }
        # (−kT ln of the mean of exp(−W/kT), from the smallest work: no overflow)
        set m [::tcl::mathfunc::min {*}$ws]
        set s 0.0
        foreach w $ws { set s [expr {$s + exp(-($w - $m) / $kT)}] }
        set dg [expr {$m - $kT * log($s / $n)}]
        lappend rows [list $x $n $mean [expr {sqrt($var)}] $dg [expr {$mean - $var / (2.0 * $kT)}]]
    }
    set own {pulls work_mean work_sd dg dg_cumulant}
    set xname $xcol
    if {$xname in $own} { append xname _x }
    _from_rows [list $xname {*}$own] $rows
}
# A curve's value at x, linear between its points (sorted by x).
proc ::vmdkit::smd::_at {c x} {
    set i [lsearch -sorted -real -index 0 -bisect $c $x]
    if {$i < 0} { return [lindex $c 0 1] }
    if {$i >= [llength $c] - 1} { return [lindex $c end 1] }
    lassign [lindex $c $i] x0 y0
    lassign [lindex $c [expr {$i + 1}]] x1 y1
    if {$x1 == $x0} { return $y0 }
    expr {$y0 + ($y1 - $y0) * ($x - $x0) / ($x1 - $x0)}
}

#---------------------------------------------------------------------------
# Rupture forces against loading rates (dynamic force spectroscopy)
#---------------------------------------------------------------------------
#
# Dudko, Hummer & Szabo (PRL 96, 108101, 2006): the mean rupture force at a
# loading rate r of a barrier ΔG‡ at x‡ crossed at k0 without force, its
# shape ν (1/2: a cusp, 2/3: linear-cubic):
#   F(r) = ΔG‡/(ν x‡) {1 − [1 + (kT/ΔG‡)(ln(kT k0/(x‡ r)) + γ)]^ν}
# and ν = 1, Bell–Evans: F(r) = (kT/x‡)(ln(x‡ r/(kT k0)) − γ). γ (Euler's
# constant) for the mean force; 0 for the most probable one.


# The model's force (pN) at a loading rate r (pN/ns) for the parameters p
# (ln x‡ in Å, ln k0 in 1/ns, and for ν < 1 ln ΔG‡ in pN·Å).
proc ::vmdkit::smd::_model {nu G kT p r} {
    set x [expr {exp([lindex $p 0])}]
    if {$nu == 1} {
        return [expr {($kT / $x) * ([lindex $p 0] + log($r) - log($kT) - [lindex $p 1] - $G)}]
    }
    set g [expr {exp([lindex $p 2])}]
    # 1 − u^ν, u = 1 + t: as −expm1(ν log1p t), which keeps its digits as
    # ΔG‡ grows (u near 1); u ≤ 0: the barrier is gone at that rate, 1
    set t [expr {($kT / $g) * (log($kT) + [lindex $p 1] - [lindex $p 0] - log($r) + $G)}]
    if {$t <= -1.0} {
        set one 1.0
    } else {
        set one [expr {-[_expm1 [expr {$nu * [_log1p $t]}]]}]
    }
    expr {($g / ($nu * $x)) * $one}
}
# ln(1 + t) and e^y − 1 to full precision near 0 (Goldberg's and Kahan's
# forms: Tcl's expr has neither).
proc ::vmdkit::smd::_log1p {t} {
    set u [expr {1.0 + $t}]
    if {$u == 1.0} { return [expr {double($t)}] }
    expr {log($u) * $t / ($u - 1.0)}
}
proc ::vmdkit::smd::_expm1 {y} {
    set u [expr {exp($y)}]
    if {$u == 1.0} { return [expr {double($y)}] }
    set um [expr {$u - 1.0}]
    if {$um == -1.0} { return -1.0 }
    expr {$um * $y / log($u)}
}
# The model at {r w}: w times the force (a rate's mean force, weighted by
# the square root of its pulls: the same fit as of every pull).
proc ::vmdkit::smd::_wmodel {nu G kT p rw} {
    lassign $rw r w
    expr {$w * [_model $nu $G $kT $p $r]}
}

# The fit of forces (pN) against rates (pN/ns): nu 1, 2/3 or 1/2, estimate
# mean or mode. Returns {params {x k0 dG} errors {…} rss n m p0 … notes}: x‡
# in Å, k0 in 1/s, ΔG‡ in kcal/mol ("" for Bell–Evans, and when the forces
# do not find it); errors from the covariance rss/(n − m) (JᵀJ)⁻¹, "" when
# the forces do not determine the parameters. notes: what the fit could
# not do, a line each. Every pull counts: the fit is of each rate's mean
# force weighted by its pulls, the same minimum as of the forces one by one
# (their spread about their mean added to the rss), much faster.
proc ::vmdkit::smd::_forcefit {forces rates nu estimate temperature progress} {
    variable gamma; variable kB_pNA; variable pn_exact
    set n [llength $forces]
    set kT [expr {$kB_pNA * $temperature}]
    if {$estimate eq "mean"} { set G $gamma } else { set G 0.0 }
    set m [expr {$nu == 1 ? 2 : 3}]
    foreach r $rates { if {!($r > 0)} { throw {VMDKIT SMD VALUE} "a loading rate that is not positive ($r)" } }
    foreach f $forces { if {!($f > 0)} { throw {VMDKIT SMD VALUE} "a rupture force that is not positive ($f pN): a pull's rupture force is its largest force" } }
    # the rates (told apart to 9 digits: 1 and 1 + 1e-12 are one), each
    # with its forces' mean, their number and their spread
    set by [dict create]
    foreach r $rates f $forces { dict lappend by [format %.9e $r] [list $r $f] }
    set nr [dict size $by]
    if {$nr < 2} { throw {VMDKIT SMD VALUE} "the loading rates must be at least two different ones (pulls at several velocities or springs)" }
    if {$nr < $m} { throw {VMDKIT SMD VALUE} "$nr loading rates for $m parameters: a barrier's height needs rupture forces at three rates at least (else fit Bell–Evans)" }
    if {$n <= $m} { throw {VMDKIT SMD VALUE} "$n rupture forces for $m parameters: more pulls are needed" }
    set xs {}; set ys {}; set within 0.0; set means {}
    dict for {key rf} $by {
        set k [llength $rf]
        set rbar [expr {[_sum [lmap e $rf { lindex $e 0 }]] / double($k)}]
        set fbar [expr {[_sum [lmap e $rf { lindex $e 1 }]] / double($k)}]
        foreach e $rf { set within [expr {$within + ([lindex $e 1] - $fbar) ** 2}] }
        set w [expr {sqrt($k)}]
        lappend xs [list $rbar $w]; lappend ys [expr {$w * $fbar}]
        lappend means [list $rbar $fbar]
    }
    # Bell–Evans first: F = b ln r + a, a straight line (every force)
    set lr [lmap r $rates { expr {log($r)}}]
    set mx [expr {[_sum $lr] / $n}]; set my [expr {[_sum $forces] / $n}]
    set sxy 0.0; set sxx 0.0; set syy 0.0
    foreach a $lr f $forces {
        set sxy [expr {$sxy + ($a - $mx) * ($f - $my)}]
        set sxx [expr {$sxx + ($a - $mx) ** 2}]
        set syy [expr {$syy + ($f - $my) ** 2}]
    }
    # (forces that do not change with the rate: no slope, whatever rounding says)
    if {$syy == 0 || abs($sxy) <= 1e-9 * sqrt($sxx * $syy)} { throw {VMDKIT SMD VALUE} "the rupture force does not change with the loading rate: no barrier can be fitted" }
    set b [expr {$sxy / $sxx}]
    if {$b <= 0} { throw {VMDKIT SMD VALUE} "the rupture force does not grow with the loading rate: no barrier can be fitted" }
    set a [expr {$my - $b * $mx}]
    set x [expr {$kT / $b}]
    set lk [expr {log($x) - log($kT) - $a / $b - $G}]
    set p [list [expr {log($x)}] $lk]
    set f [list ::vmdkit::smd::_wmodel $nu $G $kT]
    set notes {}
    if {$nu == 1} {
        set fit [::vmdkit::linalg::_levmar $f $p $xs $ys $progress]
        lassign [list [dict get $fit p] [dict get $fit rss] [dict get $fit jtj] [dict get $fit converged]] p rss A conv
    } else {
        # ΔG‡ from many starts: barriers of 3 to 400 kT, x‡ a quarter to four
        # times Bell–Evans', k0 then giving the mean force at the middle rate
        # (from one start, a fit may run off to a barrier ever higher)
        set mid [lindex [lsort -real -index 0 $means] [expr {[llength $means] / 2}]]
        lassign $mid rmed fmed
        set starts {}
        # (and barriers whose force at which they vanish is just above the
        # largest mean force: forces that level off at the fastest rates)
        set ftop [::tcl::mathfunc::max {*}[lmap e $means { lindex $e 1 }]]
        set gs {}
        foreach gk {3 6 12 25 50 100 200 400} { lappend gs [list $gk ""] }
        foreach k {1.001 1.05 1.2} { lappend gs [list "" $k] }
        foreach gg $gs {
            lassign $gg gk fk
            foreach xf {0.25 0.5 1 2 4} {
                set xx [expr {$x * $xf}]
                if {$gk ne ""} { set g [expr {$gk * $kT}] } else { set g [expr {$fk * $ftop * $nu * $xx}] }
                set q [expr {$fmed * $nu * $xx / $g}]
                if {$q >= 1} continue
                set u [expr {(1.0 - $q) ** (1.0 / $nu)}]
                lappend starts [list [expr {log($xx)}] [expr {($u - 1.0) * $g / $kT - log($kT) + log($xx) + log($rmed) - $G}] [expr {log($g)}]]
            }
        }
        # (and above every rate's force at which the barrier vanishes)
        set rmax [::tcl::mathfunc::max {*}$rates]
        set gmin [expr {max(-$kT * (log($kT) + $lk - log($x) - log($rmax) + $G), $nu * $x * [::tcl::mathfunc::max {*}$forces])}]
        foreach k {1.2 2 4 8 16} { lappend starts [list {*}$p [expr {log($k * $gmin)}]] }
        set best ""
        foreach q $starts {
            if {[catch {::vmdkit::linalg::_levmar $f $q $xs $ys $progress} r opts]} {
                # (a start where the model fails, or the fit, is passed over;
                # anything else, a stop asked for, stops the fit)
                set code [dict get $opts -errorcode]
                if {[lindex $code 0] eq "ARITH" || [lrange $code 0 1] eq {VMDKIT LINALG}} continue
                return -options $opts $r
            }
            if {$best eq "" || [dict get $r rss] < [dict get $best rss]} { set best $r }
        }
        if {$best eq ""} { throw {VMDKIT SMD VALUE} "the fit did not converge" }
        lassign [list [dict get $best p] [dict get $best rss] [dict get $best jtj] [dict get $best converged]] p rss A conv
    }
    if {!$conv} { lappend notes "the fit stopped after 2000 steps, not at a minimum: its values may be off" }
    set rss [expr {$rss + $within}]
    # the errors: none when the forces do not determine the parameters
    # (JᵀJ singular, or nearly: one parameter trades for another)
    set errs [lrepeat $m ""]
    set why ""
    if {$n > $m} {
        if {[catch {::vmdkit::linalg::_inverse $A} C]} {
            set why "the forces do not determine the parameters (they trade one for another)"
        } else {
            set d [lmap j [_iota $m] { lindex $A $j $j }]
            set R {}
            foreach i [_iota $m] {
                lappend R [lmap j [_iota $m] {
                    if {[lindex $d $i] > 0 && [lindex $d $j] > 0} { expr {[lindex $A $i $j] / sqrt([lindex $d $i] * [lindex $d $j])} } else { set _ 0.0 }
                }]
            }
            set ev [lindex [::vmdkit::linalg::_eigsym $R] 0]
            set lo [::tcl::mathfunc::min {*}$ev]; set hi [::tcl::mathfunc::max {*}$ev]
            set cjj [lmap j [_iota $m] { lindex $C $j $j }]
            if {$lo <= 1e-12 * $hi || [::tcl::mathfunc::min {*}$cjj] <= 0} {
                set why "the forces do not determine the parameters (they trade one for another)"
            } else {
                set s2 [expr {$rss / ($n - $m)}]
                set errs [lmap c $cjj { expr {sqrt($s2 * $c)} }]
            }
        }
    }
    set g ""
    if {$m == 3} {
        set g [expr {exp([lindex $p 2])}]
        # (u = 1 + t at each rate: near 0, the model turns flat, at the force
        # at which the barrier vanishes; its slope there is not one)
        set kink 0
        foreach e $means {
            set t [expr {($kT / $g) * (log($kT) + [lindex $p 1] - [lindex $p 0] - log([lindex $e 0]) + $G)}]
            if {abs(1.0 + $t) < 1e-4} { set kink 1 }
        }
        if {$g / $kT > 1000} {
            set why ""
            lappend notes "ΔG‡ is not found: the forces do not bend (the fit runs to a barrier over 1000 kT, which is Bell–Evans): fit Bell–Evans"
            set errs [lrepeat $m ""]
        } elseif {$kink} {
            set why "at a rate the fitted force is where the barrier just vanishes, where the model bends sharply: the errors cannot be found"
        }
    }
    if {$why ne ""} { set errs [lrepeat $m ""]; lappend notes $why }
    set x [expr {exp([lindex $p 0])}]
    set k0 [expr {exp([lindex $p 1]) * 1e9}]
    set out [dict create n $n m $m rss $rss rms [expr {sqrt($rss / $n)}] kT $kT nu $nu G $G p $p \
        x $x x_err [_rel $x [lindex $errs 0]] k0 $k0 k0_err [_rel $k0 [lindex $errs 1]] dG "" dG_err "" dG_kT "" fmax "" \
        rates $nr notes $notes]
    if {$m == 3 && $g / $kT <= 1000} {
        dict set out dG [expr {$g / $pn_exact}]
        dict set out dG_err [_rel [expr {$g / $pn_exact}] [lindex $errs 2]]
        dict set out dG_kT [expr {$g / $kT}]
        dict set out fmax [expr {$g / ($nu * $x)}]
    }
    return $out
}
proc ::vmdkit::smd::_rel {v e} { if {$e eq ""} { return "" }; expr {abs($v) * $e} }

#---------------------------------------------------------------------------
# Other programs' pulls: Colvars trajectories, GROMACS's pull files
#---------------------------------------------------------------------------

# A number of a file read as data: decimal and finite, or "" (0x10, 0b1,
# 0o7, nan, inf and 1_000 are not numbers here; 010 is ten).
proc ::vmdkit::smd::_val {t} {
    if {![string is double -strict $t] || [string match {*[xXbBoOnNiIdD_]*} $t]} {
        # (Tcl 8.6 calls 08 and 09 no numbers: octal)
        if {![regexp {^[-+]?[0-9]} $t] || ![::vmdkit::num::isnum $t]} { return "" }
    }
    if {[scan $t %f v] != 1 || $v != $v || abs($v) == Inf} { return "" }
    return $v
}

# The name of a colvar's column as Colvars writes it in its trajectory's
# header: cut to 21 characters; after x0_, fa_ or ft_ to 18, after v_ to 19.
proc ::vmdkit::smd::_cvcol {prefix name} {
    switch -- $prefix {
        "" { return [string range $name 0 20] }
        v_ { return v_[string range $name 0 18] }
        default { return $prefix[string range $name 0 17] }
    }
}
# A bias's column (W_, E_): its name cut to 19 characters.
proc ::vmdkit::smd::_biascol {prefix name} { return $prefix[string range $name 0 18] }

# The columns a Colvars trajectory names (its first header), or an error.
proc ::vmdkit::smd::_colvars_header {f} {
    if {![file isfile $f]} { throw {VMDKIT SMD VALUE} "there is no file $f" }
    set fh [open $f r]
    try {
        fconfigure $fh -encoding utf-8
        catch {fconfigure $fh -profile tcl8}
        while {[gets $fh l] >= 0} {
            set l [string trim $l]
            if {[string index $l 0] ne "#"} {
                if {$l eq ""} continue
                break
            }
            set w [regexp -all -inline {\S+} [string range $l 1 end]]
            if {[lindex $w 0] eq "step"} { return $w }
        }
    } finally {
        close $fh
    }
    throw {VMDKIT SMD VALUE} "[file tail $f] has no header naming its columns (# step …): is it a Colvars trajectory?"
}

# A Colvars trajectory (*.colvars.traj): {file F cols {step name ...} parts
# {rows ...}}, rows {{step v ...} ...}; its header the comment line naming
# its columns (said again where a run continues). keep: the columns kept
# (besides the step; "" all): the others are not read, a long trajectory
# takes less. A step going back starts a part (a run continued in the same
# file from an earlier point). A vector's value, "( a , b , c )", is a list.
proc ::vmdkit::smd::_read_colvars {f keep} {
    if {![file isfile $f]} { throw {VMDKIT SMD VALUE} "there is no file $f" }
    set cols {}; set kept {}; set use {}
    set parts {}; set rows {}; set last ""
    set fh [open $f r]
    try {
        fconfigure $fh -encoding utf-8
        catch {fconfigure $fh -profile tcl8}
        set ln 0
        while {[gets $fh l] >= 0} {
            incr ln
            set l [string trim $l]
            if {$l eq ""} continue
            if {[string index $l 0] eq "#"} {
                set w [regexp -all -inline {\S+} [string range $l 1 end]]
                if {[lindex $w 0] eq "step"} {
                    if {[llength $cols] && $w ne $cols} {
                        throw {VMDKIT SMD VALUE} "[file tail $f] line $ln: its columns change ([join $w { }]): a trajectory of another set of variables"
                    }
                    if {![llength $cols]} {
                        set cols $w
                        # which columns are read
                        set use {}
                        foreach c $cols {
                            lappend use [expr {$c eq "step" || ![llength $keep] || $c in $keep}]
                        }
                        set kept [lmap c $cols u $use { if {!$u} continue; set c }]
                    }
                }
                continue
            }
            if {![llength $cols]} { throw {VMDKIT SMD VALUE} "[file tail $f] line $ln: values before the header naming the columns (# step …)" }
            set row {}; set vec ""; set invec 0; set ci 0
            foreach t [regexp -all -inline {\S+} $l] {
                if {$t eq "("} { set invec 1; set vec {}; continue }
                if {$t eq ")"} {
                    set invec 0
                    if {[lindex $use $ci]} { lappend row $vec }
                    incr ci
                    continue
                }
                if {$t eq ","} continue
                if {!$invec && ![lindex $use $ci]} { incr ci; continue }
                if {$invec && ![lindex $use $ci]} continue
                set v [_val $t]
                if {$v eq ""} { throw {VMDKIT SMD VALUE} "[file tail $f] line $ln: \"[string range $t 0 30]\" is not a number" }
                if {$invec} { lappend vec $v } else { lappend row $v; incr ci }
            }
            if {$ci != [llength $cols]} { throw {VMDKIT SMD VALUE} "[file tail $f] line $ln has $ci values for [llength $cols] columns" }
            set st [lindex $row 0]
            if {[llength $st] != 1 || $st != round($st)} { throw {VMDKIT SMD VALUE} "[file tail $f] line $ln: its step is not a whole number" }
            set st [expr {round($st)}]
            lset row 0 $st
            # (a step going back: a part of its own)
            if {$last ne "" && $st <= $last} { lappend parts $rows; set rows {} }
            lappend rows $row
            set last $st
        }
    } finally {
        close $fh
    }
    if {[llength $rows]} { lappend parts $rows }
    if {![llength $parts]} { throw {VMDKIT SMD VALUE} "[file tail $f] holds no values" }
    dict create file $f cols $kept parts $parts
}

# The moving harmonic restraint of a Colvars configuration file on colvar cv
# ("": on any colvar whose column the trajectory has, cols): {colvar name
# c0 c1 steps k width} (centers, targetCenters, targetNumSteps,
# forceConstant: 1 when not given, as Colvars has it; the bias's name; the
# colvar's width, 1 when not given: Colvars's spring is k/width²), "" when
# the file has none, or a dict with key why when it has one this reader does
# not follow (stages). Read as text: blocks by their braces, a line a keyword
# and its value.
proc ::vmdkit::smd::_colvars_config {f cv cols} {
    if {[catch {open $f r} fh]} { return "" }
    set text ""
    catch {
        fconfigure $fh -encoding utf-8
        catch {fconfigure $fh -profile tcl8}
        if {[file size $f] < 4000000} { set text [::read $fh] }
    }
    close $fh
    # (comments out)
    set lines [lmap l [split $text \n] { lindex [split $l #] 0 }]
    set text [join $lines \n]
    # the blocks: harmonic { … }, colvar { … }
    set blocks {}
    set at 0
    while {[regexp -nocase -indices -start $at {\m(harmonic|colvar)\s*\{} $text m kw]} {
        set open [lindex $m 1]
        set depth 0; set close -1
        for {set i $open} {$i < [string length $text]} {incr i} {
            set ch [string index $text $i]
            if {$ch eq "\{"} { incr depth } elseif {$ch eq "\}"} { incr depth -1; if {$depth == 0} { set close $i; break } }
        }
        if {$close < 0} break
        set at [expr {$close + 1}]
        set kv [dict create]
        foreach l [split [string range $text [expr {$open + 1}] [expr {$close - 1}]] \n] {
            set w [regexp -all -inline {\S+} $l]
            if {[llength $w] >= 2 && ![dict exists $kv [string tolower [lindex $w 0]]]} { dict set kv [string tolower [lindex $w 0]] [lrange $w 1 end] }
        }
        lappend blocks [string tolower [string range $text {*}$kw]] $kv
    }
    set widths [dict create]
    foreach {kind kv} $blocks {
        if {$kind eq "colvar" && [dict exists $kv name]} {
            set w 1.0
            if {[dict exists $kv width]} { set w [_val [lindex [dict get $kv width] 0]] }
            dict set widths [lindex [dict get $kv name] 0] $w
        }
    }
    foreach {kind kv} $blocks {
        if {$kind ne "harmonic"} continue
        if {![dict exists $kv targetcenters] || ![dict exists $kv centers] || ![dict exists $kv colvars]} continue
        set names [dict get $kv colvars]
        if {[llength $names] != 1} continue
        set name [lindex $names 0]
        # (the colvar the trajectory follows: a restraint on another is not this pull's)
        if {$cv ne "" && $name ne $cv && [_cvcol "" $name] ne $cv} continue
        if {$cols ne "" && [_cvcol "" $name] ni $cols} continue
        if {[dict exists $kv targetnumstages] && [_val [lindex [dict get $kv targetnumstages] 0]] > 0} {
            return [dict create colvar $name why "its restraint moves in stages (targetNumStages), which this reader does not follow"]
        }
        if {![dict exists $kv targetnumsteps]} continue
        set c0 [_val [lindex [dict get $kv centers] 0]]; set c1 [_val [lindex [dict get $kv targetcenters] 0]]
        set n [_val [lindex [dict get $kv targetnumsteps] 0]]
        set k 1.0
        if {[dict exists $kv forceconstant]} { set k [_val [lindex [dict get $kv forceconstant] 0]] }
        set w 1.0
        if {[dict exists $widths $name]} { set w [dict get $widths $name] }
        set bias ""
        if {[dict exists $kv name]} { set bias [lindex [dict get $kv name] 0] }
        if {$c0 eq "" || $c1 eq "" || $n eq "" || $n <= 0 || $k eq "" || $w eq "" || $w <= 0} continue
        return [dict create colvar $name name $bias c0 $c0 c1 $c1 steps $n k $k width $w]
    }
    return ""
}

# One pull from Colvars trajectories (parts of one run, joined in the order
# of their steps, a later part taking over from its first step): the colvar
# (or the first with a moving centre), the restraint's moving centre, the
# force on the colvar, the accumulated work W_<bias> when there is one
# (outputAccumulatedWork; else ∫ fa dx0, the trapezoid rule). The centre:
# its column x0_<cv> (outputCenters), else the restraint of a Colvars
# configuration (config, from colvars_config: its centers moving to
# targetCenters over targetNumSteps from the trajectory's first step, where
# Colvars counts them from), else moving at velocity (Å/ns) from where the
# restraint's energy E_<bias> puts it. The force: fa_<cv>
# (outputAppliedForce), else k (x0 − cv). units: namd (kcal/mol, Å) or
# gromacs (kJ/mol, nm); dt the time step (fs); k the spring ("": the
# configuration's, else from fa against x0 − cv). A centre moving to smaller
# values: pulled, extension and force are taken along that way (positive).
# Returns {cols summary}: cols {step time pulled extension force work
# position center}, summary {steps time velocity k rupture pulled_at_rupture
# time_at_rupture loading_rate work}, in Å, ns, pN, kcal/mol (velocity: of
# the centre while it moves). notesvar: what was taken, and from where.
proc ::vmdkit::smd::_colvars_pull {trajs cv units dt k velocity config notesvar} {
    variable pn_exact
    if {$notesvar ne ""} { upvar 1 $notesvar notes }
    set notes {}
    set cols [dict get [lindex $trajs 0] cols]
    foreach t $trajs {
        if {[dict get $t cols] ne $cols} { throw {VMDKIT SMD VALUE} "[file tail [dict get $t file]] and [file tail [dict get [lindex $trajs 0] file]] have other columns: parts of one pull share them" }
    }
    if {$config ne "" && [dict exists $config why]} { set config "" }
    set cv [_colvars_choose $cols $cv $config]
    set vn [_cvcol "" $cv]
    if {$vn ni $cols} { throw {VMDKIT SMD VALUE} "no colvar \"$cv\" in the trajectory (its columns: [join [lrange $cols 1 end] {, }])" }
    set iv [lsearch -exact $cols $vn]; set ic [lsearch -exact $cols [_cvcol x0_ $cv]]; set ia [lsearch -exact $cols [_cvcol fa_ $cv]]
    # the restraint's work and energy: its bias's columns (the configuration's
    # bias when there are several)
    set bias ""
    if {$config ne ""} { set bias [dict get $config name] }
    set iw -1; set ie -1
    foreach {pre var} {W_ iw E_ ie} {
        set cs [lsearch -all -inline -glob $cols $pre*]
        if {[llength $cs] == 1} {
            set $var [lsearch -exact $cols [lindex $cs 0]]
        } elseif {[llength $cs] > 1 && $bias ne "" && [_biascol $pre $bias] in $cs} {
            set $var [lsearch -exact $cols [_biascol $pre $bias]]
        } elseif {[llength $cs] > 1 && $pre eq "W_"} {
            lappend notes "several biases' work ([join $cs {, }]): the work is taken from the force and the centre"
        }
    }
    if {$k eq "" && $config ne ""} {
        set k [expr {[dict get $config k] / ([dict get $config width] ** 2)}]
        if {[dict get $config width] != 1} { lappend notes "the spring [dict get $config k] / width² ([dict get $config width]²): [format %.6g $k]" }
    }
    if {$k ne "" && $k <= 0} { throw {VMDKIT SMD VALUE} "the spring must be stronger than 0" }
    if {$ic < 0 && $config eq "" && $velocity eq ""} {
        throw {VMDKIT SMD VALUE} "the trajectory has no moving centre of $cv ([_cvcol x0_ $cv]): turn on outputCenters in the restraint, put the Colvars configuration beside the trajectories, or give the centre's velocity and the spring"
    }
    if {$ia < 0 && $k eq ""} { throw {VMDKIT SMD VALUE} "the trajectory has no force on $cv ([_cvcol fa_ $cv]): turn on outputAppliedForce for the colvar, or give the spring constant" }
    # the parts, in the order of their steps
    set parts {}
    foreach t $trajs {
        set np [llength [dict get $t parts]]; set j 0
        foreach part [dict get $t parts] {
            incr j
            lappend parts [list [lindex $part 0 0] $part "[file tail [dict get $t file]][expr {$np > 1 ? " (part $j)" : ""}]"]
        }
    }
    lassign [_join_parts $parts step] rows more
    lappend notes {*}$more
    foreach r $rows {
        foreach i [list $iv $ic $ia $iw $ie] { if {$i >= 0 && [llength [lindex $r $i]] != 1} { throw {VMDKIT SMD VALUE} "$cv is not a scalar colvar: a pull follows one number" } }
    }
    if {$units eq "gromacs"} { set L 10.0; set E [expr {1 / 4.184}] } else { set L 1.0; set E 1.0 }
    set F [expr {$pn_exact * $E / $L}]
    lassign [lindex $rows 0] s0
    set ds [lmap r $rows { lindex $r $iv }]
    # the centre at each row
    if {$ic >= 0} {
        set xs [lmap r $rows { lindex $r $ic }]
    } elseif {$config ne ""} {
        lassign [list [dict get $config c0] [dict get $config c1] [dict get $config steps]] a b n
        set xs [lmap r $rows { expr {$a + ($b - $a) * min(max(([lindex $r 0] - $s0) / double($n), 0.0), 1.0)} }]
        lappend notes "the centre from the configuration: [format %.12g $a] to [format %.12g $b] over [format %.12g $n] steps from step $s0 (the trajectory's first, where Colvars counts them from)"
    } else {
        if {$ie < 0} { throw {VMDKIT SMD VALUE} "no centre, and no energy of the restraint to place it (one E_<bias>, outputEnergy): turn on outputCenters" }
        if {$k eq ""} { throw {VMDKIT SMD VALUE} "give the spring constant: the centre is placed from the restraint's energy" }
        if {$k <= 0} { throw {VMDKIT SMD VALUE} "the spring must be stronger than 0" }
        set vstep [expr {$velocity / $L * $dt * 1e-6}]
        set d0 [lindex $ds 0]; set e0 [lindex $rows 0 $ie]
        set best ""
        foreach sgn {1 -1} {
            set x00 [expr {$d0 + $sgn * sqrt(max(0.0, 2.0 * $e0 / $k))}]
            set bad 0.0
            foreach r $rows d $ds { set bad [expr {$bad + ([lindex $r $ie] - $k / 2.0 * ($x00 + $vstep * ([lindex $r 0] - $s0) - $d) ** 2) ** 2}] }
            if {$best eq "" || $bad < [lindex $best 1]} { set best [list $x00 $bad] }
        }
        set x00 [lindex $best 0]
        set xs [lmap r $rows { expr {$x00 + $vstep * ([lindex $r 0] - $s0)} }]
    }
    # the spring, from the force against the stretch when not given
    if {$k eq ""} {
        set sn 0.0; set sd 0.0
        foreach r $rows x $xs d $ds { set q [expr {$x - $d}]; set sn [expr {$sn + [lindex $r $ia] * $q}]; set sd [expr {$sd + $q * $q}] }
        if {$sd == 0} { throw {VMDKIT SMD VALUE} "the spring cannot be found from the trajectory (the colvar never left its centre): give the spring constant" }
        set k [expr {$sn / $sd}]
    }
    # along the pull: the way the centre goes
    set c0 [lindex $xs 0]
    set sg [expr {[lindex $xs end] < $c0 ? -1.0 : 1.0}]
    if {$sg < 0} { lappend notes "the centre moves to smaller values of $cv: pulled, extension and force are taken that way" }
    set v0 [lindex $ds 0]
    lassign {} cs ct cp ce cf cw cx cc
    set w 0.0; set pf ""; set pc ""
    foreach r $rows v $ds c $xs {
        set st [lindex $r 0]
        if {$ia >= 0} { set fa [lindex $r $ia] } else { set fa [expr {$k * ($c - $v)}] }
        if {$iw >= 0} {
            set w [expr {[lindex $r $iw] * $E}]
        } elseif {$pf ne ""} {
            set w [expr {$w + ($pf + $fa) / 2.0 * ($c - $pc) * $E}]
        }
        lappend cs $st
        lappend ct [expr {($st - $s0) * $dt * 1e-6}]
        lappend cp [expr {$sg * ($c - $c0) * $L}]
        lappend ce [expr {$sg * ($v - $v0) * $L}]
        lappend cf [expr {$sg * $fa * $F}]
        lappend cw $w
        lappend cx [expr {$v * $L}]; lappend cc [expr {$c * $L}]
        set pf $fa; set pc $c
    }
    # (with Colvars' own work, the pull's from its first step)
    if {$iw >= 0} { set w0 [lindex $cw 0]; set cw [lmap x $cw { expr {$x - $w0} }] }
    set kk [expr {$k * $E / ($L * $L)}]
    list [list $cs $ct $cp $ce $cf $cw $cx $cc] [_summary [expr {[lindex $cs end] - $s0}] $ct $cp $cf $cw $kk [_moving $ct $cp]]
}

# The colvar a pull follows: cv when named, else the first with a moving
# centre (x0_), else the configuration's restraint's, else the first. (As
# Colvars writes its columns: a name cut to 21 characters.)
proc ::vmdkit::smd::_colvars_choose {cols cv config} {
    if {$cv ne ""} { return $cv }
    foreach c [lrange $cols 1 end] { if {[_cvcol x0_ $c] in $cols} { return $c } }
    if {$config ne "" && ![dict exists $config why] && [_cvcol "" [dict get $config colvar]] in $cols} { return [dict get $config colvar] }
    return [lindex $cols 1]
}

# The velocity of a centre while it moves (Å/ns): from its first move to
# where it stops (a centre held still before or after is no slower).
proc ::vmdkit::smd::_moving {ct cp} {
    set n [llength $cp]
    if {$n < 2} { return 0.0 }
    set a [lindex $cp 0]; set b [lindex $cp end]
    set i0 0
    while {$i0 < $n - 1 && [lindex $cp [expr {$i0 + 1}]] == $a} { incr i0 }
    set i1 [expr {$n - 1}]
    while {$i1 > 0 && [lindex $cp [expr {$i1 - 1}]] == $b} { incr i1 -1 }
    if {$i1 <= $i0} { return 0.0 }
    set T [expr {[lindex $ct $i1] - [lindex $ct $i0]}]
    if {$T <= 0} { return 0.0 }
    expr {abs([lindex $cp $i1] - [lindex $cp $i0]) / $T}
}

# A pull's row: {steps time velocity k rupture pulled_at_rupture
# time_at_rupture loading_rate work}, k in kcal/mol/Å², v in Å/ns (the
# force along the pull: its largest is the rupture force).
proc ::vmdkit::smd::_summary {steps ct cp cf cw k v} {
    variable pn_exact
    set top -Inf; set at 0; set i 0
    foreach f $cf { if {$f > $top} { set top $f; set at $i }; incr i }
    list $steps [lindex $ct end] $v $k $top [lindex $cp $at] [lindex $ct $at] [expr {$k * $pn_exact * $v}] [lindex $cw end]
}

# A GROMACS .xvg file: {file F kind x|f legends {…} rows {{t v ...} ...}}:
# kind from its title (Pull COM, Pull Average COM: x; Pull force, Pull
# Average force: f), else, with no title (-xvg none), its name (pullx,
# pullf). Another .xvg (rmsd.xvg …) is "not a pull file", said before its
# values are read.
proc ::vmdkit::smd::_read_xvg {f} {
    if {![file isfile $f]} { throw {VMDKIT SMD VALUE} "there is no file $f" }
    set kind ""; set title ""; set legends {}; set rows {}
    set fh [open $f r]
    try {
        fconfigure $fh -encoding utf-8
        catch {fconfigure $fh -profile tcl8}
        set ln 0
        set head 1
        while {[gets $fh l] >= 0} {
            incr ln
            set l [string trim $l]
            if {$l eq "" || [string index $l 0] eq "#" || [string index $l 0] eq "&"} continue
            if {[string index $l 0] eq "@"} {
                if {[regexp {^@\s*title\s+"([^"]*)"} $l -> title]} {
                    switch -- [string trim $title] {
                        "Pull COM" - "Pull Average COM" { set kind x }
                        "Pull force" - "Pull Average force" { set kind f }
                    }
                }
                # (the set's number decimal: s08 is set 8)
                if {[regexp {^@\s*s([0-9]+)\s+legend\s+"([^"]*)"} $l -> i lab]} { dict set legends [scan $i %d] $lab }
                continue
            }
            if {$head} {
                # the kind known before any value is read
                set head 0
                if {$kind eq "" && $title eq ""} {
                    if {[string match -nocase *pullf* [file tail $f]]} { set kind f } elseif {[string match -nocase *pullx* [file tail $f]]} { set kind x }
                }
                if {$kind eq ""} {
                    set why ""
                    if {$title ne ""} { set why " (its title: $title)" }
                    throw {VMDKIT SMD VALUE} "[file tail $f] is not a pull file$why"
                }
            }
            set row {}
            foreach t [regexp -all -inline {\S+} $l] {
                set v [_val $t]
                if {$v eq ""} { throw {VMDKIT SMD VALUE} "[file tail $f] line $ln: \"[string range $t 0 30]\" is not a number" }
                lappend row $v
            }
            if {[llength $rows] && [llength $row] != [llength [lindex $rows 0]]} { throw {VMDKIT SMD VALUE} "[file tail $f] line $ln has [::vmdkit::table::_n [llength $row] value], the lines before [llength [lindex $rows 0]]" }
            lappend rows $row
        }
    } finally {
        close $fh
    }
    if {$kind eq ""} {
        set why ""
        if {$title ne ""} { set why " (its title: $title)" }
        throw {VMDKIT SMD VALUE} "[file tail $f] is not a pull file$why"
    }
    if {![llength $rows]} { throw {VMDKIT SMD VALUE} "[file tail $f] holds no values" }
    dict create file $f kind $kind legends $legends rows $rows
}

# The column (from 1, after the time) of coordinate c in an xvg: its legend
# "c" ("c ref" for the reference with ref 1), else the c-th (no legends).
proc ::vmdkit::smd::_xvg_col {x c {ref 0}} {
    set want [expr {$ref ? "$c ref" : "$c"}]
    dict for {i lab} [dict get $x legends] { if {[string trim $lab] eq $want} { return [expr {$i + 1}] } }
    if {$ref} { return -1 }
    if {![dict size [dict get $x legends]]} {
        if {$c < [llength [lindex [dict get $x rows] 0]]} { return $c }
    }
    return -1
}

# A .mdp file's settings of pull coordinate c: {rate nm/ps k kJ/mol/nm²}
# (each "" when not set).
proc ::vmdkit::smd::_read_mdp {f c} {
    set out [dict create rate "" k ""]
    set fh [open $f r]
    try {
        while {[gets $fh l] >= 0} {
            set l [string trim [lindex [split $l ";"] 0]]
            if {![regexp {^([A-Za-z0-9_-]+)\s*=\s*(\S+)} $l -> key v]} continue
            set key [string tolower [string map {_ -} $key]]
            foreach {name what} [list pull-coord$c-rate rate pull-coord$c-k k] {
                if {$key eq $name} {
                    set n [_val $v]
                    if {$n eq ""} { throw {VMDKIT SMD VALUE} "[file tail $f]: $name is not a number ($v)" }
                    dict set out $what $n
                }
            }
        }
    } finally {
        close $fh
    }
    return $out
}

# One pull from GROMACS's pull files (pullx and pullf, each perhaps in
# parts: -noappend), coordinate c, rate (nm/ps) and k (kJ/mol/nm²): the
# work ∫ f d(ref), ref moving at rate (or the printed reference, "c ref").
# A reference moving to smaller values: pulled, extension and force are
# taken that way (positive). Returns {cols summary}: cols {time pulled
# extension force work position}, in ns, Å, pN, kcal/mol.
proc ::vmdkit::smd::_gromacs_pull {xvgs c rate k notesvar} {
    if {$notesvar ne ""} { upvar 1 $notesvar notes }
    if {![info exists notes]} { set notes {} }
    set fx {}; set ff {}
    foreach x $xvgs { if {[dict get $x kind] eq "f"} { lappend ff $x } else { lappend fx $x } }
    if {![llength $ff]} { throw {VMDKIT SMD VALUE} "no pull force file (pullf.xvg) among [join [lmap x $xvgs { file tail [dict get $x file] }] {, }]" }
    if {![llength $fx]} { throw {VMDKIT SMD VALUE} "no pull position file (pullx.xvg) among [join [lmap x $xvgs { file tail [dict get $x file] }] {, }]" }
    set F [_xvg_join $ff $c 0 notes]
    set X [_xvg_join $fx $c 0 notes]
    set R [_xvg_join $fx $c 1 notes]
    if {$rate eq "" && $R eq ""} { throw {VMDKIT SMD VALUE} "no pull rate: give it, put the run's .mdp beside the files, or print the reference (pull-print-ref-value = yes)" }
    if {$k ne "" && $k <= 0} { throw {VMDKIT SMD VALUE} "the spring must be stronger than 0" }
    # (the reference as the run printed it, when it did: what the run did; the rate, else)
    if {$R ne "" && $rate ne "" && [llength $R] > 1} {
        set T [expr {[lindex $R end 0] - [lindex $R 0 0]}]
        if {$T > 0} {
            set seen [expr {([lindex $R end 1] - [lindex $R 0 1]) / $T}]
            if {abs($seen - $rate) > 0.01 * max(abs($rate), 1e-30)} {
                lappend notes "the reference printed moves at $seen nm/ps, the rate given is $rate: the printed reference is taken"
            }
        }
    }
    # the force's times within the positions' (the position past them is not known)
    set xa [lindex $X 0 0]; set xb [lindex $X end 0]
    set n0 [llength $F]
    set F [lmap r $F { if {[lindex $r 0] < $xa - 1e-9 || [lindex $r 0] > $xb + 1e-9} continue; set r }]
    if {[llength $F] < $n0} { lappend notes "the forces past the positions' times ($xa to $xb ps) are left out: [expr {$n0 - [llength $F]}] rows" }
    if {[llength $F] < 2} { throw {VMDKIT SMD VALUE} "the force and position files share fewer than two times" }
    lassign {} ct cp ce cf cw cx
    set t0 [lindex $F 0 0]
    set x0 [_interp $X $t0]
    if {$R eq ""} { set r0 0.0 } else { set r0 [_interp $R $t0] }
    # along the pull: the way the reference goes
    if {$R ne ""} {
        set sg [expr {[_interp $R [lindex $F end 0]] < $r0 ? -1.0 : 1.0}]
    } else {
        set sg [expr {$rate < 0 ? -1.0 : 1.0}]
    }
    if {$sg < 0} { lappend notes "the reference moves to smaller values: pulled, extension and force are taken that way" }
    set w 0.0; set pf ""; set pr ""
    foreach row $F {
        lassign $row t f
        if {$R ne ""} { set ref [expr {[_interp $R $t] - $r0}] } else { set ref [expr {$rate * ($t - $t0)}] }
        if {$pf ne ""} { set w [expr {$w + ($pf + $f) / 2.0 * ($ref - $pr) / 4.184}] }
        set x [_interp $X $t]
        lappend ct [expr {($t - $t0) / 1000.0}]
        lappend cp [expr {$sg * $ref * 10.0}]
        lappend ce [expr {$sg * ($x - $x0) * 10.0}]
        lappend cf [expr {$sg * $f * 1.660539}]
        lappend cw $w
        lappend cx [expr {$x * 10.0}]
        set pf $f; set pr $ref
    }
    # the spring: given, else from the force against the reference's lead
    if {$k eq ""} {
        set ds [lmap p $cp e $ce { expr {($p - $e) / 10.0} }]
        set fs [lmap f $cf { expr {$f / 1.660539} }]
        set n [llength $ds]
        set mx [expr {[_sum $ds] / $n}]; set my [expr {[_sum $fs] / $n}]
        set sn 0.0; set sd 0.0
        foreach d $ds f $fs { set sn [expr {$sn + ($d - $mx) * ($f - $my)}]; set sd [expr {$sd + ($d - $mx) ** 2}] }
        if {$sd == 0} { throw {VMDKIT SMD VALUE} "the spring cannot be found from the files: give it, or put the run's .mdp beside them" }
        set k [expr {$sn / $sd}]
    }
    # (the velocity: the rate's, or the printed reference's while it moves)
    if {$R ne ""} { set v [_moving $ct $cp] } else { set v [expr {abs($rate) * 1e4}] }
    list [list $ct $cp $ce $cf $cw $cx] [lrange [_summary 0 $ct $cp $cf $cw [expr {$k / 418.4}] $v] 1 end]
}
# One coordinate's {t v} over parts of an xvg, in the order of time, a later
# part taking over from its first time; "" when the column is not there.
proc ::vmdkit::smd::_xvg_join {xs c ref {notesvar ""}} {
    if {$notesvar ne ""} { upvar 1 $notesvar notes }
    set parts {}
    foreach x $xs {
        set i [_xvg_col $x $c $ref]
        if {$i < 0} {
            if {$ref} { return "" }
            throw {VMDKIT SMD VALUE} "[file tail [dict get $x file]] has no pull coordinate $c"
        }
        lappend parts [list [lindex [dict get $x rows] 0 0] [lmap r [dict get $x rows] { list [lindex $r 0] [lindex $r $i] }] [file tail [dict get $x file]]]
    }
    lassign [_join_parts $parts time] rows more
    if {!$ref} { lappend notes {*}$more }
    return $rows
}
proc ::vmdkit::smd::_interp {rows t} { _at $rows $t }

# The fit's tables from a table of forces: {fit curve points notes}; a fit
# per system when it has a system column. unit pN/ns or pN/s; model bell,
# dhs_2_3 or dhs_1_2.
proc ::vmdkit::smd::_fit_tables {t fcol rcol unit model estimate temperature points progress} {
    foreach c [list $fcol $rcol] {
        if {![_has $t $c]} { throw {VMDKIT SMD VALUE} "the table has no column \"$c\" (it has: [::join [dict get $t cols] {, }])" }
    }
    if {![::vmdkit::table::_nrows $t]} { throw {VMDKIT SMD VALUE} "the table has no rows" }
    foreach c [list $fcol $rcol] { if {![::vmdkit::table::_numbers [_col $t $c]]} { throw {VMDKIT SMD VALUE} "column \"$c\" is not numeric" } }
    if {$points < 2} { throw {VMDKIT SMD VALUE} "at least two points are needed" }
    if {[_has $t system]} {
        set labels {}; set fs {}; set cs {}; set ps {}; set ns {}
        foreach {g idx} [::vmdkit::table::_groups $t system] {
            if {[catch {_fit_tables [::vmdkit::table::only $t system $g] $fcol $rcol $unit $model $estimate $temperature $points $progress} r opts]} {
                # (the system named in a fit's error; anything else, a stop asked for, as itself)
                if {[lrange [dict get $opts -errorcode] 0 1] eq {VMDKIT SMD}} { throw [dict get $opts -errorcode] "$g: $r" }
                return -options $opts $r
            }
            lassign $r f c p nt
            lappend labels $g; lappend fs $f; lappend cs $c; lappend ps $p
            foreach x $nt { lappend ns "$g: $x" }
        }
        return [list [::vmdkit::table::_stack "vmdkit smd rupture_fit" system $labels $fs] [::vmdkit::table::_stack "vmdkit smd rupture_fit" system $labels $cs] [::vmdkit::table::_stack "vmdkit smd rupture_fit" system $labels $ps] $ns]
    }
    set nu [dict get [dict create "bell" 1 dhs_2_3 0.6666666666666666 dhs_1_2 0.5] $model]
    set to [expr {$unit eq "pN/s" ? 1e-9 : 1.0}]
    set F [lmap v [_col $t $fcol] { ::vmdkit::num::dec $v }]
    set R [lmap v [_col $t $rcol] { ::vmdkit::num::dec $v }]
    set Rn [lmap r $R { expr {$r * $to} }]
    set r [_forcefit $F $Rn $nu $estimate $temperature $progress]
    set kT [dict get $r kT]; set G [dict get $r G]; set p [dict get $r p]
    set rows {}
    lappend rows [list x [dict get $r x] [dict get $r x_err] Å]
    lappend rows [list k0 [dict get $r k0] [dict get $r k0_err] 1/s]
    if {$nu != 1} {
        set de ""
        if {[dict get $r dG_err] ne ""} { set de [_rel [dict get $r dG_kT] [expr {[dict get $r dG_err] / [dict get $r dG]}]] }
        lappend rows [list dG [dict get $r dG] [dict get $r dG_err] kcal/mol]
        lappend rows [list dG_kT [dict get $r dG_kT] $de kT]
        lappend rows [list fmax [dict get $r fmax] "" pN]
    }
    lappend rows [list rms [dict get $r rms] "" pN]
    lappend rows [list pulls [dict get $r n] "" ""]
    lappend rows [list rates [llength [lsort -unique -real $R]] "" ""]
    set fit [_from_rows {parameter value error unit} $rows]
    # the fitted force over the rates, and half a decade beyond
    set lo [expr {log10([::tcl::mathfunc::min {*}$R]) - 0.5}]; set hi [expr {log10([::tcl::mathfunc::max {*}$R]) + 0.5}]
    set crows {}
    for {set i 0} {$i < $points} {incr i} {
        set lg [expr {$lo + ($hi - $lo) * $i / ($points - 1.0)}]
        set rr [expr {10.0 ** $lg}]
        lappend crows [list $rr $lg [_model $nu $G $kT $p [expr {$rr * $to}]]]
    }
    set curve [_from_rows {loading_rate log10_rate force} $crows]
    if {[_has $t pull]} { set ids [_col $t pull] } else { set ids {}; for {set i 1} {$i <= [llength $F]} {incr i} { lappend ids $i } }
    set prows {}
    foreach id $ids f $F rr $R rn $Rn {
        set m [_model $nu $G $kT $p $rn]
        lappend prows [list $id $rr [expr {log10($rr)}] $f $m [expr {$f - $m}]]
    }
    list $fit $curve [_from_rows {pull loading_rate log10_rate rupture fit residual} $prows] [dict get $r notes]
}

package provide vmdkit::smd 1.9.0
