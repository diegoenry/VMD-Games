# 0002 · VMD draws the pictures, the game never asks it to

- **Date:** 2026-12-21
- **Status:** accepted

A tick sets the scene, asks for the next tick in 1 ms and returns. It never calls `display
update`.

VMD serves Tcl's timers in a loop that ends when none is due. A tick that draws lasts longer
than its timer, so the next is due at once and the loop never ends: VMD's own part of each
frame is not run, its Metal renderer waits for the GPU, and after 10 s switches itself off
for the session ("Metal rendering is disabled"). Seen twice in VMD 2.1.0a4.

With the tick that returns: 16.6 ms a frame, 95% within 17.1 ms, at six sizes of window up
to 1920 x 1018, with shadows, ambient occlusion and 78,120 shapes.
