# druginvaders::targets - the proteins, the drugs that fit them, and the bosses (pure Tcl).
# Where each comes from: docs/facts.md.

package require Tcl 8.6-

namespace eval ::druginvaders::targets {
    namespace export kinds of drug drugs boss bosses fits
    # kind -> name, short (under the picture), drug, pdb
    variable KINDS {
        abl   {name "Abl kinase"              short "Abl"          drug imatinib     pdb 1IEP}
        hivpr {name "HIV protease"            short "HIV protease" drug indinavir    pdb 1HSG}
        a2a   {name "Adenosine A2A receptor"  short "A2A receptor" drug caffeine     pdb 3RFM}
        er    {name "Estrogen receptor"       short "Estrogen rec." drug tamoxifen   pdb 3ERT}
        na    {name "Neuraminidase"           short "Neuraminidase" drug oseltamivir pdb 2QWK}
        dhfr  {name "Dihydrofolate reductase" short "DHFR"         drug methotrexate pdb 1RG7}
        pde5  {name "Phosphodiesterase 5"     short "PDE5"         drug sildenafil   pdb 1UDT}
        egfr  {name "EGFR kinase"             short "EGFR"         drug erlotinib    pdb 1M17}
        ache  {name "Acetylcholinesterase"    short "AChE"         drug donepezil    pdb 1EVE}
    }
    # drug -> as it is written
    variable DRUGS {
        imatinib Imatinib indinavir Indinavir caffeine Caffeine tamoxifen Tamoxifen
        oseltamivir Oseltamivir methotrexate Methotrexate sildenafil Sildenafil
        erlotinib Erlotinib donepezil Donepezil
        ponatinib Ponatinib zanamivir Zanamivir osimertinib Osimertinib
    }
    # boss -> the mutation it escapes by, and the drug that still works
    variable BOSSES {
        abl  {mutation T315I then ponatinib   attacks {volley ring sweep}}
        na   {mutation H274Y then zanamivir   attacks {virions fan ring}}
        egfr {mutation T790M then osimertinib attacks {fan spiral ring}}
    }
}

proc ::druginvaders::targets::kinds {} { variable KINDS; dict keys $KINDS }
proc ::druginvaders::targets::of {kind what} { variable KINDS; dict get $KINDS $kind $what }
proc ::druginvaders::targets::drug {name} { variable DRUGS; dict get $DRUGS $name }
proc ::druginvaders::targets::drugs {} { variable DRUGS; dict keys $DRUGS }
proc ::druginvaders::targets::boss {kind what} { variable BOSSES; dict get $BOSSES $kind $what }
proc ::druginvaders::targets::bosses {} { variable BOSSES; dict keys $BOSSES }

# The protein a drug was made for (of a boss's second drug: the boss).
proc ::druginvaders::targets::fits {drug} {
    variable KINDS
    variable BOSSES
    dict for {kind d} $KINDS { if {[dict get $d drug] eq $drug} { return $kind } }
    dict for {kind d} $BOSSES { if {[dict get $d then] eq $drug} { return $kind } }
    error "no drug \"$drug\""
}

package provide druginvaders::targets 0.1.0
