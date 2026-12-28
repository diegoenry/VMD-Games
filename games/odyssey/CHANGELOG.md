# Changelog

Newest first.

## Unreleased

- **Changed** (2026-12-27): what Kinesin Run has too is in `shared/arcade`, once: the
  command's common subcommands (part `command`), the panel's Stop, best run, sound, calm and
  keys (`panel`), the drive's closing and choices (`clock`). Nothing plays otherwise.
- **Changed** (2026-12-27): nothing of VMDKit is used any more (`docs/decisions/0004`). The
  panel is Tk's own, in the look VMD's Tk has; the records are where they were.
- **Faster** (2026-12-27), with the same shapes in the same order in every picture (300 of a
  flight compared; a place differs by 0.000001 at most). A picture in flight takes 2.2 ms
  of Tcl, not 3.4 (VMD 2.1): VMD has a script procedure in the place of Tcl's `lassign`,
  ten times slower, and what runs for each picture no longer calls it (350 calls a
  picture, most of them placing the molecules: `stage::put`); the discs of the screen are
  kept; a colour is found in a dict; sparks of one colour say it once.
- **Fixed**: a letter let go with Shift held is let go; its next press acts.
- **Docs**: the controller's buttons, the lab's keys, and what Enter, D and P do where.

## 0.1.0 — not released

The rules, legs, times and scores are those of the game's first version, made before it came
to this repository, and held to it by recorded flights.

- The second half is inside a red cell: a crowd of hemoglobins (PDB 2HHB) as close as they
  stand there, oxygen taken from 2DN1, and the way in and out without a cut.
- Finding Kite is a scene; the best four seconds are shown again at the end; medals,
  records, one fact a rescue.
- Every event is seen and heard at once; sound is optional, and so is all movement of the
  view (calm).
- A game controller needs nothing but macOS.
- A new screen, readable from 900 x 600 up. The lab shows the turn between hemoglobin's two
  forms.
