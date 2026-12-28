# Changelog

Newest first.

## Unreleased

- **Changed** (2026-12-27): the plain arithmetic of vectors (add, sub, mul, dot, cross, len,
  dist) is the repository's `shared/vec.tcl`; `lib/vec.tcl` keeps the rigid moves. `along`
  is `addscaled` there. The keeper of the 3D window's keys is `shared/hotkeys.tcl`'s.
- **Faster** (2026-12-27), with the same numbers to the last digit and the same pictures:
  - a level opens in half the time or less in VMD (the HIV-1 cone: 1.9 s to 0.9 s the first
    time, 1.6 s to 0.5 s again; HK97: 0.7 s to 0.3 s). VMD has a script procedure in the place
    of Tcl's `lassign`, ten times slower: the code that runs for every point, at every step or
    ten times a second no longer calls it (`lib/vec.tcl`, `lib/view.tcl`, `level::points`,
    `shell::tween`, `pieces::lay`, the step of `lib/play.tcl`, the words of `lib/hud.tcl`);
  - a step of play with things moving takes half the Tcl time (0.6 ms to 0.3 ms): the scene
    asks VMDKit once for each of its molecules, not a dozen times a step (`scene::mol_of`);
  - the second state of a shell that grows is worked out faster in the background (a chain's
    way: 63 ms to 13 ms), each chain's move unpacked once and not at each of the 31 steps
    (`lib/mature.tcl`).
- **Fixed**: a letter let go with Shift held is let go; its next press acts. With Kinesin
  Run or Odyssey open too, the 3D window's keys come back to VMD whichever closes first.
- **Docs**: which keys bring the view back; the window's line no longer says Space works
  in the 3D window.
- **In the VMD games' repository**: put that folder on `auto_path`; this one alone no longer
  loads. The code that takes the 3D window's keys is shared with RaceTrack (`shared/hotkeys.tcl`). Nothing else changes in the game.

## 0.1.0 — not released

The first version. The design is
`docs/superpowers/specs/2026-12-16-capsid-game-design.md`.

**The game** (`lib/pieces.tcl`, `lib/game.tcl`)

- Pieces of two to four capsomers, always cut from what is still missing; bonds,
  trembling, falling; against the clock or calm, and the way from the one to the
  other; undo, hints, medals; the same deal again.
- The rules are those of the design's prototype: its recorded games are played
  again in the tests, piece by piece.

**The levels** (`levels/`, `lib/level.tcl`, `lib/shell.tcl`, `tools/make_level.tcl`)

- Encapsulin, CCMV, hepatitis B, HK97 and the HIV-1 cone; a tool that makes more,
  in plain Tcl. Its geometry was written for this game.

**On the screen** (`lib/view.tcl`, `lib/scene.tcl`, `lib/mature.tcl`, `lib/hud.tcl`)

- The shell in surfaces made once, then only shown, hidden and moved; the net, the
  gauge, the next piece, the place in words; HK97 growing up.
- The user's molecules hidden, and VMD's display and keys lent and given back
  however a game ends (`lib/look.tcl`, `lib/hotkeys.tcl`, `lib/play.tcl`).

**Otherwise than the design**, each for its reason

- The cone's net is shown whole, not its two ends: opened another way it does not lie
  over itself.
- The level maker runs without VMD.
- F docks too: VMD cannot give its space bar a command.
- Trembling pieces are yellow as well as shaking; the shaking alone is hard to see.
- What wins gold and silver is on the screen instead of par.
- The panels on the screen are half as wide and half as high as they first were (the
  owner, playing: "way too big"): they cover 7% of it, not 29. The keys are said for the
  first three pieces only.
- The loose protein drifts in a wheel behind the shell; round it, it came between the
  eye and the piece.
- From prohead to head in 31 steps, not 13.

**Found on the way, about VMD 2.1**

- A molecule made or loaded resets the views of the others, and a fixed molecule
  goes on being drawn as it was before, whatever its matrices say.

**Measured** on a Mac with an M1 Max and other work to do, in VMD 2.1.0a3

- A level opened in 0.1 to 0.9 s, the cone in 1 to 2 s (the very first of a session up
  to 3 s); a move of the cursor 1 to 9 ms, a step of play 0.6 ms or less, not counting
  VMD's own drawing.
- Played live, by the keys alone, at the game's own pace: all five levels closed, 450
  key presses, none of them astray; 20 to 33 ms from step to step (HK97 the slowest).
  VMD was as before each time. A script pressed the keys: nobody has played it by
  hand yet, so the pace of the clock is still a guess.

- Made by VMDKit's `tools/scaffold.tcl` on 2026-12-16, on VMDKit 1.9.0
  (`vendor/vmdkit`). Licensed MIT.
