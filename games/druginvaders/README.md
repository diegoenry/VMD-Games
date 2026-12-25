# Drug Invaders

Proteins come down in waves, and each gives way to one drug only. You carry four, one on each
button of the controller. Fire the right one.

Nine stages, three of them against a protein that mutates in the middle of the fight, three
levels, about five minutes.

![Abl has mutated: its drug holds no more](docs/gallery/mutation.jpg)

## Play

Drug Invaders is one of the [VMD games](../../README.md). In their folder:

```sh
vmd -e games/druginvaders/play.tcl
wish games/druginvaders/play.tcl       # without VMD
```

Or put their folder on Tcl's `auto_path`, `package require druginvaders`, then
Extensions → Visualization → Drug Invaders.

| Controller | Keyboard | |
|---|---|---|
| left stick, or the cross | arrows, or W A S D | fly |
| X Y A B | J I K L, or Z X C V | fire the drug on that button; hold it to go on |
| RB, LB | Space | dodge: for a moment nothing hits you |
| RT, LT | E | blast, when it is full: all that is in sight |
| Menu | P or Esc | pause, and go on |
| A, or Menu | Enter | go on: start, begin a wave, go on from a card |
| View | Backspace | back to the title, from a wave's brief, a pause, or the over and result cards |
| | M, T | sound, calm |
| | − + | the size of the window |

At the title, left and right choose the level (Cadet, Pilot, Ace). Before a Pilot's or an Ace's
wave, left and right choose a drug and X Y A B (J I K L) load it on that button; then only Menu
or Enter begin, since A loads. On the over and result cards, B (L) goes to the title too.

**A controller** (an Xbox controller, or another that macOS knows) needs macOS and nothing to
install. Switch it on before the game or during it. *It has been tested with a stand-in, not
yet with a real one.*
VMD 2.1 moves the molecules in its 3D window with the same controller. While the game is open
and a controller is on, VMD's use of it is off; it is on again when the game is closed (also if you
had turned it off yourself with `gamepad off`, or on for IMD: VMD does not tell).

- **The right drug** ends a protein, and four in a row raise what the next are worth, to eight
  times. It also fills the blast.
- **The wrong drug** bounces off, the row is over, and nothing fires for half a second.
- **Close** misses score, and fill the blast a little.
- **Before a wave** you see who is coming. New pairs are shown and loaded; the others you load
  from memory. A Cadet has all of them loaded, and each protein shows its button. A drug you
  forgot comes in a capsule.
- **A boss** mutates near half its strength, and its drug holds no more. Catch the capsule with
  one that does.
- **Medals** are for all nine stages: bronze; silver with 80% right and no run lost on the way;
  gold with 90% right and two hearts lost at most.

**Calm** (T) stops the shaking, the flashes and the rumble.

| | |
|---|---|
| ![The title](docs/gallery/title.jpg) | ![A wave](docs/gallery/wave.jpg) |
| The title: nine proteins, nine drugs. | Stage 4: neuraminidase sends small viruses. |
| ![A late wave](docs/gallery/late.jpg) | ![The boss with its second drug](docs/gallery/boss.jpg) |
| Stage 7, on Ace. | Abl T315I, with ponatinib loaded. |

## What is true, and what is arcade

The proteins and the drugs are real, each drug from a structure in the Protein Data Bank with
its protein, and so are the three mutations and the drugs that hold them. The rest is arcade:
see `docs/facts.md`, which has the source of each sentence. Nothing here is medical advice.

## Where it runs

Made and tested in VMD 2.1.0a4 and 2.0.1rc5 on a Mac, and in Tcl/Tk 8.6 and 9 without VMD.
Sound and the controller need macOS. Not tried on Linux or Windows.

## Commands and tests

`docs/commands.md` describes every command.

```sh
sh tests/run.sh druginvaders                    # tclsh 8.6 and 9
VMD=/path/to/vmd sh tests/run.sh druginvaders   # inside VMD too
```

The idea and the nine pairs are those of the game's first version. The sounds
are made by `sounds/make_sounds.py`, the pictures by `tools/render.tcl` and
`tools/make_art.py` from the Protein Data Bank's files in `tools/pdb/` (each says how it is run). MIT License (`LICENSE`).
