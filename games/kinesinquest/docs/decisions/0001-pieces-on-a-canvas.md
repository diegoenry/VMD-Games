# 0001. The level is pieces on a Tk canvas, and the window is shared code

2026-12-25.

**Decided:** the floor is drawn with pictures of 1, 2, 4 and 8 tiles, and only what is near the
camera is on the canvas. The canvas, the clock and the window are new parts of `shared/arcade`.

**Why:** Tk's canvas draws many small pictures slower than a few long ones, and cannot flip or tint: each
pose is a picture made beforehand, for both sides. The three parts began as Drug Invaders' code.

**What it costs:** Drug Invaders still has its own copy; it can move to the shared parts when it is next
changed. The smoothness was measured on a virtual screen only.
