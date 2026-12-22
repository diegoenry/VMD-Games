# 0001 · A Tk canvas, and pictures made beforehand

- **Date:** 2026-12-22
- **Status:** accepted

The game is flat, so it is drawn on a Tk canvas and not in VMD's 3D window: it works in both
VMD versions alike, needs no molecule of the user's, and runs in `wish`. A canvas cannot turn,
tint or fade a picture. So every state of a picture (white, glowing, in a button's
colour) is made beforehand by `tools/make_art.py` from proteins and drugs that VMD rendered
(`tools/render.tcl`), in strips for each of four sizes.

Measured on the maker's Mac with 89 pictures moving: 60 a second in VMD 2.1.0a4 and 2.0.1rc5,
at the sizes 1 and 1.5. Opening the game, or changing its size, holds Tk still for as long as the
pictures take to load: about a third of a second at 1.25 in strips; one sheet took 1.6 s.
