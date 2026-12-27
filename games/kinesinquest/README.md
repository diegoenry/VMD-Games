# Kinesin Quest

You are a motor protein with a parcel. Alone you are small and folded; with a cargo in your
hands you are big. Get it to the synapse.

![Round a loop, at a boost](docs/gallery/loop.jpg)

**Four levels so far**, of nine planned. Finishing one opens the next; at the title, left and right
choose among those that are open.

1. **First delivery**: the first steps.
2. **Golgi heights**: a climb over membranes that throw you up, and SNAREs that snap shut on a beat.
3. **The proteasome**: a boss. It spits, then opens its mouth and pulls you in. Only then can it be hit.
4. **Catastrophe**: the microtubule falls apart behind you. Run.

## Play

Kinesin Quest is one of the [VMD games](../../README.md). In their folder:

```sh
wish games/kinesinquest/play.tcl       # without VMD
vmd -e games/kinesinquest/play.tcl
```

Or put their folder on Tcl's `auto_path`, `package require kinesinquest`, then
Extensions → Visualization → Kinesin Quest.

| Controller | Keyboard | |
|---|---|---|
| left stick, or the cross | ← →, or A D | run |
| the stick or the cross down | ↓ or S | duck; and move: crawl; at a run: slide |
| A | Space, ↑ or W | jump; hold it to go higher |
| RT, or a shoulder button | Shift or K, held | boost: nearly twice as fast, 2 ATP a second |
| X or Y | J, X or F | shoot: big only, 1 ATP |
| B | C | put the cargo down |
| Menu | P or Esc | pause |
| A, or Menu | Enter | go on |
| X, on the card at the end | J | the same level again |
| View | Backspace | back to the title, from a pause or a card |
| | M, T | sound, calm |
| | − + | the size of the window |

- **Small**, you fit through a gap of one tile, and one hit costs a life.
- **Big**, you break crust from below, shoot, and survive a hit: the cargo flies off. You have six
  seconds to catch it. Lost, the last station has another.
- **Neck linkers** (the green item) give you long legs: you jump a tile higher. A hit takes the legs
  first, then the cargo, then a life.
- **Low passages**: duck and crawl. Long legs fold up enough for a gap of one tile; a cargo does not.
- **Loops**: at a boost you run round the inside, for points and ATP; slower, you go past.
- **Golgi membranes** throw you up: hold the jump key to go high, duck to stay on.
- **SNAREs** tremble before they snap shut. Go through while they are open.
- **The proteasome** takes six shots, two each time it opens. Duck, and it cannot pull you. Its ATP comes back.
- **Taxol** holds a track that falls apart for four seconds.
- **Dynein** walks towards you: jump on it, or shoot it. **Tau** hurts, on the floor or
  hanging: jump it, duck it, or shoot it.
  **Lysosomes** glow before they throw acid.
- **ATP** is points, what you shoot with, and what a boost burns.
- **Medals**: bronze for a delivery, silver with two of the three hidden cargoes, gold with all three and
  no life lost.

**Calm** (T) stops the shaking, the blinking and the rumble.

| | | |
|---|---|---|
| ![SNAREs](docs/gallery/snares.jpg) | ![The proteasome](docs/gallery/proteasome.jpg) | ![Catastrophe](docs/gallery/catastrophe.jpg) |
| Level 2: SNAREs, open and shut. | Level 3: the proteasome opens its mouth. | Level 4: the track falls apart. |

## What is true, and what is arcade

Each molecule is announced at the top left when you first meet it: its name, a sentence about it, and
what to do if it hurts (a pause keeps the note there). After a level the game tells one fact more. Each has its source in
`docs/facts.md`, which also says what is
arcade: most of it.

## Where it runs

Tcl/Tk 8.6 and 9, with or without VMD. Sound and the controller need macOS; no real controller
has been tried yet. The pictures are drawn by `tools/make_art.py`, the sounds made by
`sounds/make_sounds.py`.

```sh
sh tests/run.sh kinesinquest                    # tclsh 8.6 and 9
VMD=/path/to/vmd sh tests/run.sh kinesinquest   # inside VMD too
```

MIT License (`LICENSE`).
