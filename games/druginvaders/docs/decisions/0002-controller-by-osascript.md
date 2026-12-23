# 0002 · The controller is read by macOS's own osascript

- **Date:** 2026-12-22
- **Status:** accepted; not yet tried with a real controller

Tk knows no game controllers. `shared/arcade/pad.js` (Odyssey's too) reads one through Apple's GameController, run by
`osascript`, which every Mac has: a helper in Swift, as Odyssey had, needs Apple's developer
tools and up to a minute to start. It says a line for each change (`stick 0.5 -1`, `down X`), so that
another helper, for another system, can take its place.

It must ask for events in the background (`setShouldMonitorBackgroundEvents(true)`, called as
a method: assigned as a property it does nothing), because the window in front is VMD's.

Checked so far with a controller that Apple's library makes in software
(`GCController.controllerWithExtendedGamepad`): every button, the stick and its direction, and
the controller going away. Open until a real one is tried: finding it over Bluetooth or a cable,
events while VMD is in front, and the rumble.
