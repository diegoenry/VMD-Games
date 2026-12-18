# Virus Assembler

Build a virus shell from its own pieces, in VMD.

Each piece is two to four capsomers, rings of five or six protein chains, cut from
a real virus. You turn the shell, turn the piece, and dock it where it fits and
holds. When the last gap closes, what you have built is the virus.

![A piece on its way to the open end of the HIV-1 cone](docs/gallery/hiv.png)

## The game

- **A piece fits** where each of its rings lands on an empty place of its own kind.
  Rings of five are orange, rings of six blue. Every piece you are dealt fits
  somewhere.
- **It holds** when it has enough neighbours: at least one and a half bonds for
  each of its capsomers. With fewer it turns yellow and **trembles**. If the next
  piece does not help it, it falls off. The screen says which it will be before you
  dock.
- **Against the clock** protein keeps arriving, and more than 20 loose capsomers
  clump: the game is lost. Your score is the time, and ten seconds for each piece
  that fell.
- **Calm**, nothing hurries. Z undoes, H hints for the price of a piece, and your
  score is the number of pieces.
- **When the clock gets too much**, press T. The shell stays as it is, and the game
  goes on calm.

Docking well beats docking fast, in both modes. Gold, silver and bronze, and your
best on each shell, are kept between sessions.

| | |
|---|---|
| ![Hepatitis B, against the clock](docs/gallery/hepatitis-b.png) | ![Yellow pieces tremble](docs/gallery/trembling.png) |
| Hepatitis B, against the clock: the net, the next piece, the loose protein. | Yellow trembles: a neighbour now, or it falls. |
| ![A closed shell](docs/gallery/closed.png) | ![HK97 grown up](docs/gallery/hk97.png) |
| Closed. | HK97, the round prohead you built, grows into the angular head. |

## The five shells

| | | Rings of five and six | |
|---|---|---|---|
| 1 | Encapsulin (3DKT) | 12 + 0 | learn the keys; not a virus, but folded like one |
| 2 | Cowpea chlorotic mottle virus (1CWP) | 12 + 20 | the first rings of six |
| 3 | Hepatitis B core (1QGT) | 12 + 30 | a human virus, with spikes |
| 4 | HK97 (3E8K, 1OHG) | 12 + 60 | a shell with a hand; it matures when you close it |
| 5 | HIV-1 (3J3Y) | 12 + 186 | no sphere but a cone: its body is built, both ends are yours |

In these shells a bigger one is the same twelve rings of five, with more rings of six
between them. (Not in every virus: the papillomaviruses are built of rings of five
alone.) `docs/levels.md` says how to make a level of another virus.

## What is the game's, and not nature's

- There are no outlines to fill in life. A shell grows as its pieces meet, and many
  beginnings come to nothing.
- Of these five only HK97 is known to be built from ready-made rings. The others
  grow from smaller pieces, mostly pairs of chains.
- A bond here is a neighbour, counted and not measured. That a compact edge holds
  and a ragged one comes apart is true; the number 1.5 is the game's.
- HK97's way from prohead to head is drawn from its two known ends. What lies
  between is worked out, not observed.

## Install

Put VirusAssembler's folder itself on Tcl's `auto_path`, then load it. In
`~/.vmdrc`:

```tcl
lappend auto_path /path/to/VirusAssembler
package require virusassembler
```

(Its own folder, not the one above it: a folder above that also holds
VMDKit, or another plugin, would give Tcl their copies of the kit too.)

## Use

Extensions → Visualization → Virus Assembler opens the window. Choose a shell, and
Play.

| Key | |
|---|---|
| ← → ↑ ↓ or A D W S | to the next place that way |
| Q E | turn the piece |
| Space or F | dock |
| T | from the clock to calm |
| Z, H | undo, hint (calm) |
| P, R, Esc | pause, start again, stop |

The keys work in the game's window and, while you play, in VMD's 3D window. There F
docks, not Space. The mouse turns the shell freely; the next key brings the view back.

From the console or a script: `virusassembler play 3 -mode clock`.
`docs/commands.md` describes every command.

While you play, your molecules are hidden and the game has VMD's display and keys.
All of it is put back when the game ends, however it ends. A RaceTrack race or a
FoldPark ride and this game end each other.

## Where it runs

Made and tested in VMD 2.1 on a Mac; what needs no VMD is tested in Tcl 8.6 and 9
too. It has not been tried in VMD on Linux or Windows yet.

## Credits

The structures are from the Protein Data Bank, free to use. Each level names its
paper:

- 3DKT: Sutter et al., Nat. Struct. Mol. Biol. 15, 939 (2008)
- 1CWP: Speir et al., Structure 3, 63 (1995)
- 1QGT: Wynne et al., Mol. Cell 3, 771 (1999)
- 3E8K: Gertsman et al., Nature 458, 646 (2009)
- 1OHG: Helgstrand et al., J. Mol. Biol. 334, 885 (2003)
- 3J3Y: Zhao et al., Nature 497, 643 (2013)

A VMD plugin built on VMDKit: it carries an exact copy of VMDKit 1.9.0 in
`vendor/vmdkit` (`VENDOR.json` names the release, its commit and every file's
SHA-256). The geometry that finds a shell in an entry was written for this game
(`docs/decisions/0002`).

## Tests

```sh
sh tests/run.sh                    # tclsh 8.6 and 9
VMD=/path/to/vmd sh tests/run.sh   # inside VMD too
sh vendor/vmdkit/tools/ci.sh       # in a clean Linux (Apple's container): the committed tree
```

They end with `ALL GREEN` (the clean Linux with `ci: passed`). The licence
is MIT (`LICENSE`); the copy of VMDKit keeps its own.
