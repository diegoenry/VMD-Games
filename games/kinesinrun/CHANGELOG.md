# Changelog

Newest first.

## Unreleased

- **Changed** (2026-12-27): what Odyssey has too is in `shared/arcade`, once: the command's
  common subcommands (part `command`), the panel's Stop, best run, sound, calm and keys
  (`panel`), the drive's closing and choices (`clock`). Nothing plays otherwise.
- **Changed** (2026-12-27): nothing of VMDKit is used any more (`docs/decisions/0003`). The
  panel is Tk's own, in the look VMD's Tk has; the records are where they were.
- **Faster** (2026-12-27), with the same shapes in the same order in every picture (300 of a
  run compared; a place differs by 0.00002 at most). A picture takes 2.5 ms of Tcl, not
  4.9 (VMD 2.1, a run of the first circuit): the discs of the screen (the lives, the ATP,
  the ring) are reckoned once for a place and said again from what was kept; VMD has a
  script procedure in the place of Tcl's `lassign`, ten times slower, and what runs for
  each picture no longer calls it; a colour is found in a dict; the shapes of an object
  that stand still are sorted once, and written with 5 decimals, which VMD reads faster;
  the runner's neck says its colour once, not twelve times.
- **Fixed**: a letter let go with Shift held is let go; its next press acts.
- **Docs**: left and right choose the circuit between runs; every jump key goes on.

## 0.1.0 — not released

The courses, rules, speeds and scores are those of the game's first version, made before
it came to this repository, and held to it by recorded runs.

- Drawn at VMD's own pace, 60 frames a second where that was measured; a camera that follows with a little lag, shadows and glow.
- A title, a replay of the best four seconds, medals, records, one fact a circuit.
- Every event is seen and heard at once; sound is optional, and so is all movement of the
  view (calm).
- A new screen: lives, pickups and the next instruction, readable from 900 x 600 up.
