# Changelog

Newest first.

## Unreleased

- **Changed** (2026-12-27): the game is on the parts of `shared/arcade` that were first cut
  from it for Kinesin Quest: `loop` (the clock, the listeners, the controller's part),
  `canvas` (`lib/canvas.tcl` in the place of `lib/art.tcl`), `window`, and the new `command`
  and `fx` (sparks, rising words, shake, banner). The stars are made when first drawn and
  keep their places when the window changes size. Nothing plays otherwise.
- **Changed** (2026-12-27): nothing of VMDKit is used any more: the game took a line in the
  console and the records' file from it, which `shared/arcade` now has.
- **Faster** (2026-12-27): the canvas is told where an item is only when it moved
  (`lib/view.tcl`), and what runs for each picture no longer calls `lassign`, which in VMD
  is a script procedure ten times slower than Tcl's.
- **Docs**: how the level and the drugs are chosen with the keys, and where Backspace and A
  act.

## 0.1.0 — not released

The game's first version made anew, for a controller or the keyboard.

- Four drugs at a time, one on each button, and nine pairs to know.
- Nine stages: six waves that come in on curves, and three bosses that mutate: Abl T315I,
  neuraminidase H274Y, EGFR T790M.
- Each protein has a way of its own to fight.
- A row of right hits, close misses, a blast, a dodge; medals and records at three levels.
- Proteins and drugs rendered by VMD, in four sizes; sound, music, and a calm way to play.
- Started in `wish`, the program ends when the game is closed (it stood still, 2026-12-22).
