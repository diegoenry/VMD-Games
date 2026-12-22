# 0003 · The crowd: beads, copied by VMD

- **Date:** 2026-12-21
- **Status:** accepted

The crowd inside the red cell is PDB 2HHB drawn as one bead a residue and copied with `mol
addinstance`, at the 6.7 nm at which hemoglobins stand in a red cell.

- One bead a residue keeps the shape of the molecule and costs a small part of a surface.
  Surfaces (QuickSurf) were slow to build and looked no better in the haze.
- VMD has no command that deletes copies, so they are made once for a game and the
  molecules are moved, never made again.
- A VMD without `mol addinstance` gets fewer molecules, each drawn by itself.
- When half of 50 pictures inside the crowd take longer than 26 ms, its second layer goes.
  The first keeps the way walled in.
