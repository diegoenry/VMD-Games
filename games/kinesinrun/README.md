# Kinesin Run

You are a motor protein. Run along the microtubule, jump what is in the way, and deliver
your cargo.

![Smashing through a wall of spikes on an ATP boost](docs/gallery/smash.jpg)

Six circuits, each four legs and one and a half to two minutes. The track is a tube of 13
lanes, one for each protofilament, and you can run all the way round it.

## Play

Kinesin Run is one of the [VMD games](../../README.md). In their folder:

```sh
vmd -e games/kinesinrun/play.tcl
```

Or put their folder on Tcl's `auto_path`, `package require kinesinrun`, then
Extensions → Visualization → Kinesin Run.

| Key | |
|---|---|
| ← → or A D | another lane; between runs, another circuit |
| ↑ W J Space | jump |
| M | mega jump, over the wide breaks |
| ↓ S | land at once |
| F | ATP boost: smash through what is in the way |
| P | pause |
| V | fly over the circuit, from its title |
| N, C | sound, calm |
| Enter, or a jump key | go on, wherever there is nothing to jump |
| Esc | back to the panel; a run pauses |

The keys work in the panel, and in VMD's 3D window, whose first key gives the panel the
keyboard. Enter and Space work only in the panel: VMD does not give them away.

- **Pickups**: run into them. Some hang higher: jump for those. A delivery needs 50 to 77%
  of them, by circuit.
- **ATP** pays for a boost, up to three. A **shield** takes one hit. **Boots** jump the next
  wide break by themselves, a **spring** lets you jump again on the way down, a **magnet**
  draws every pickup in.
- **Medals**: bronze for a delivery, silver with 80% of all pickups, gold with 95% and no
  life lost.

**Calm** (C) keeps the view still and turns off every flash.

| | |
|---|---|
| ![The title](docs/gallery/title.jpg) | ![The replay](docs/gallery/replay.jpg) |
| The title: choose a circuit, fly over it, or run. | Your best four seconds, from the side. |
| ![The result](docs/gallery/result.jpg) | |
| Delivered: the medal, and a fact with its source. | |

## What is true

The motors, their cargoes and where they take them are from published studies, and after
each delivery the game tells one fact about the motor with its source: `docs/facts.md`. The
13 protofilaments are a microtubule's. The rest is arcade: the motor, the track and the
cell are drawn by the game, not read from structures.

## Where it runs

Made and tested in VMD 2.1.0a4 on a Mac; what needs no VMD is tested in Tcl 8.6 and 9 too.
Sound needs macOS. Not tried on Linux or Windows.

## Commands and tests

`docs/commands.md` describes every command.

```sh
sh tests/run.sh kinesinrun                    # tclsh 8.6 and 9
VMD=/path/to/vmd sh tests/run.sh kinesinrun   # inside VMD too
```

The sounds are made by `sounds/make_sounds.py`, the background is painted by `art/cytoplasm.cjs`,
then softened. MIT License (`LICENSE`).
