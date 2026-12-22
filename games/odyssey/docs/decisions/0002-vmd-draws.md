# 0002 · VMD draws the pictures, the game never asks it to

- **Date:** 2026-12-21
- **Status:** accepted

A tick sets the scene, asks for the next tick in 1 ms and returns. It never calls `display
update`: a tick that draws keeps VMD's loop from its own part of each frame, and its Metal
renderer then waits for the GPU and after 10 s switches itself off for the session. Found
while making Kinesin Run, whose decision 0002 has the details; both games use the clock of
`shared/arcade/clock.tcl`.
