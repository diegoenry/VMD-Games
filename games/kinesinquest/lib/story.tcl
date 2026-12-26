# kinesinquest::story — the words: what a sign in a level says, and what is told after it
# (pure Tcl). A sentence told as true is in docs/facts.md, word for word, with its source.

package require Tcl 8.6-

namespace eval ::kinesinquest::story {
    # level -> {column row words}; <run> <jump> <duck> <boost> <shoot> <put> are the keys, or the buttons
    variable SIGNS {
        0 {
            6 6 "<run>  run"
            13 5 "<jump>  jump: hold it to go higher"
            32 6 "Mind the gap"
            42 5 "Take the cargo: carrying it, you are big.\nA hit knocks it off you, and you live."
            51 9 "<shoot>  shoot tau, 1 ATP"
            56 7 "Neck linkers: longer legs, higher jumps.\nA hit takes them first, not your cargo."
            69 7 "<duck>  duck, and crawl"
            106 6 "Big, you break crust"
            118 5 "Lysosomes glow before they throw"
            144 6 "Hold <boost>: burn ATP and run faster.\nFast enough, you run round the loop."
            174 5 "Too big for the tunnel?\n<put>  put the cargo down"
            202 6 "Jump on: it carries you"
            240 9 "After a spring, jump once more"
            350 5 "The synapse is waiting"
        }
        1 {
            9 6 "Up through the Golgi"
            32 5 "Golgi membranes throw you up:\nhold <jump> to go high, <duck> to stay"
            84 5 "SNAREs snap shut on a beat"
            222 6 "One more stack"
        }
        2 {
            9 6 "Something here takes proteins apart"
            40 6 "Wait, then go"
            113 5 "The proteasome. It opens: it pulls you in, and\nit can be hit. Two shots, and it shuts."
            123 5 "<duck>: hold on"
            150 4 "Well done. Go on"
        }
        3 {
            9 6 "This track is old. Bring your cargo"
            24 4 "The track falls apart behind you: run!"
            62 6 "Taxol holds it up for a while"
            122 5 "Solid ground again"
            148 5 "And once more: run!"
            240 5 "Nothing falls here"
        }
    }
    variable KEYS {
        keys {<run> "Left Right" <jump> Space <duck> Down <boost> Shift <shoot> J <put> C}
        pad {<run> "Left stick" <jump> A <duck> "Stick down" <boost> RT <shoot> X <put> B}
    }
    # what is met -> {its picture, its name, what is true of it, what to do about it (who hurts only)}
    variable NOTES {
        kinesin {s_stand_r "Kinesin" "This is you: a motor protein. Most kinesins walk towards a microtubule's plus end." ""}
        microtubule {ring "Microtubule" "Your track: a hollow tube about 25 nanometres wide, built of tubulin." ""}
        atp {atp "ATP" "Your fuel: kinesin uses one for each step of 8 nanometres." ""}
        dynein {dynein0_l "Dynein" "The motor that walks the other way: in an axon, back to the cell body." "Jump on it, or shoot it"}
        cargo {cargo "A vesicle, your cargo" "The kinesin KIF1A carries the makings of a synapse's vesicles down the axon." ""}
        tau {tau "Tau" "It sits on microtubules. Tangles of it are a mark of Alzheimer's disease." "Shoot it, jump it, or duck under it"}
        linker {linkers "Neck linker" "About 15 amino acids that change shape and so drive kinesin's steps." ""}
        actin {actin1 "Actin" "A thin filament, about 7 nanometres wide. Myosin motors walk on it." ""}
        lysosome {lyso "Lysosome" "The cell's digestive system. Its enzymes need the acid inside." "Go when its acid has fallen"}
        golgi {sac_icon "Golgi" "A stack of flat sacs. It sorts proteins and sends them on in vesicles." ""}
        snare {snare_icon "SNARE" "SNAREs zip together, and so pull a vesicle onto the membrane it is to join." "Go through while it is open"}
        proteasome {barrel "Proteasome" "A barrel that unfolds proteins and cuts them into short pieces." "Shoot into its open mouth"}
        catastrophe {floor1 "Catastrophe" "The real word for it: a microtubule stops growing and shrinks fast." "Run!"}
        taxol {taxol "Taxol" "A cancer drug: it keeps microtubules from coming apart." ""}
        synapse {nerve "Synapse" "Where a nerve cell passes its signal on: vesicles release the messenger." ""}
    }
    # level -> what is told at its end, in turn
    variable FACTS {
        0 {
            "Kinesin takes one step of 8 nanometres for each ATP it uses."
            "Kinesin without a cargo folds up and waits: folded, it hardly works."
            "Where tau sits on a microtubule, kinesin tends to fall off and dynein tends to turn round."
            "It is sour inside a lysosome: about pH 4.8."
        }
        1 {
            "What comes into the Golgi at one face leaves it, sorted, at the other."
            "After two membranes have joined, another protein, NSF, takes the SNAREs apart again."
        }
        2 {
            "Many proteins are tagged for the proteasome with ubiquitin. It takes the tag off as it pulls them in."
            "A proteasome cuts inside its barrel: only what fits through a narrow pore gets in."
        }
        3 {
            "Fresh tubulin at a growing end, still holding GTP, is the cap that keeps a microtubule from falling apart."
            "Microtubules made with taxol do not come apart even in the cold."
        }
    }
}

proc ::kinesinquest::story::signs {level} { variable SIGNS; if {[dict exists $SIGNS $level]} { return [dict get $SIGNS $level] }; return "" }
proc ::kinesinquest::story::worded {text used} { variable KEYS; string map [dict get $KEYS $used] $text }
proc ::kinesinquest::story::note {what} { variable NOTES; dict get $NOTES $what }
proc ::kinesinquest::story::notes {} { variable NOTES; dict keys $NOTES }
proc ::kinesinquest::story::facts {level} { variable FACTS; dict get $FACTS $level }

package provide kinesinquest::story 0.1.0
