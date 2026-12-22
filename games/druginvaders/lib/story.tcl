# druginvaders::story — the words (pure Tcl): what each protein does, what became of each
# boss in life, and the levels. Where each sentence comes from: docs/facts.md.

package require Tcl 8.6-
package require druginvaders::targets 0.1

namespace eval ::druginvaders::story {
    namespace export does life level levels
    variable DOES {
        abl   {"A switch that passes phosphates on. Stuck on, it drives a leukemia." "Fires a phosphate at you."}
        hivpr {"Scissors: cuts HIV's long chains into the parts of a new virus." "Its chain is cut in two on the way."}
        a2a   {"Hears adenosine. Caffeine sits in its place." "Adenosine makes you slow."}
        er    {"Turns genes on when estrogen binds." "Dives at you."}
        na    {"Lets new flu viruses go from the cell." "Sends small viruses. Any drug stops them."}
        dhfr  {"Makes the folate that cells need to make DNA." "Left alone, there are soon two."}
        pde5  {"Breaks cyclic GMP down." "A thin line, then a beam: step aside."}
        egfr  {"A switch for growth at the cell's surface." "Fires three phosphates at once."}
        ache  {"Breaks acetylcholine down, between nerve and muscle." "Glows, then fires four in a row."}
    }
    variable LIFE {
        abl  "In six of nine patients whose leukemia came back on imatinib, one threonine of Abl had become isoleucine: T315I. The drug no longer held. Ponatinib was made to hold that mutant too."
        na   "Flu with the mutation H274Y resists oseltamivir. Zanamivir, which was there already, still blocks it strongly."
        egfr "Lung cancers held back by erlotinib or its kin can return with T790M in EGFR. Osimertinib holds that mutant: in a trial, half the patients went 10 months before the cancer grew, against 4 with chemotherapy."
    }
    variable LEVELS {
        {Cadet "Five hearts. The drugs are loaded for you, and each protein shows its button."}
        {Pilot "Four hearts. New drugs are loaded for you, the others you remember."}
        {Ace   "Three hearts, and they do not wait."}
    }
}

proc ::druginvaders::story::does {kind} { variable DOES; lindex [dict get $DOES $kind] 0 }
proc ::druginvaders::story::fights {kind} { variable DOES; lindex [dict get $DOES $kind] 1 }
proc ::druginvaders::story::life {boss} { variable LIFE; dict get $LIFE $boss }
proc ::druginvaders::story::level {n} { variable LEVELS; lindex $LEVELS $n 0 }
proc ::druginvaders::story::about {n} { variable LEVELS; lindex $LEVELS $n 1 }

package provide druginvaders::story 0.1.0
