#!/usr/bin/env python3
"""Makes Odyssey's sounds: python3 make_sounds.py   (from any folder)

Every sound is reckoned here from sines, saws and noise (the repository's
shared/arcade/synth.py); none comes from elsewhere. The same script gives the same bytes.
Only Python's standard library is needed.
"""
import functools, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, '..', '..', '..', 'shared', 'arcade'))
import synth
from synth import BELL, SAW, SOFT, blank, noise, note, tone

write = functools.partial(synth.write, HERE)

# Kite's own theme: {beat, note, beats}
KITE = [(0, 74, 1), (1, 77, 1), (2, 81, 2), (4, 79, 1), (5, 77, 1), (6, 74, 2)]


def thump(s, at, vol):
    """a heart's double beat"""
    tone(s, at, 0.2, 62, 38, vol, decay=16)
    tone(s, at + 0.19, 0.18, 54, 36, 0.7 * vol, decay=18)


def effects():
    s = blank(0.16); noise(s, 0, 0.15, 1.0, 0.35, 0.1, decay=18, seed=1); write('thrust', s, 0.45)
    s = blank(0.9); noise(s, 0, 0.85, 1.6, 0.03, 0.45, decay=2.6, attack=0.06, seed=2); tone(s, 0, 0.8, 80, 240, 0.6, attack=0.05, decay=3, partials=SAW[:4]); write('faster', s, 0.7)
    s = blank(0.55); noise(s, 0, 0.5, 1.4, 0.4, 0.04, decay=6, attack=0.02, seed=3); tone(s, 0, 0.45, 210, 90, 0.5, decay=6, partials=SOFT); write('slower', s, 0.6)
    # what is recovered: a note higher each time
    for i, m in enumerate((74, 77, 81, 86)):
        s = blank(0.6); tone(s, 0, 0.55, note(m), vol=0.8, decay=7, partials=BELL); tone(s, 0.08, 0.5, note(m + 12), vol=0.45, decay=8, partials=BELL); write('item%d' % (i + 1), s, 0.6)
    # oxygen: a breath, and a chord that opens
    s = blank(1.5); noise(s, 0, 1.0, 1.2, 0.05, 0.35, decay=2.2, attack=0.25, seed=4)
    for i, m in enumerate((62, 69, 74, 78)):
        tone(s, 0.10 + 0.07 * i, 1.25, note(m), vol=0.45, attack=0.03, decay=2.4, partials=BELL)
    write('oxygen', s, 0.7)
    s = blank(0.3); tone(s, 0, 0.28, 520, 430, 0.6, attack=0.02, decay=10, partials=SOFT); write('pass', s, 0.35)
    s = blank(0.6); noise(s, 0, 0.45, 1.3, 0.1, 0.5, decay=7, attack=0.05, seed=5); tone(s, 0.03, 0.5, note(88), vol=0.35, decay=8, partials=BELL); write('near', s, 0.55)
    s = blank(1.0)
    for i, m in enumerate((69, 74, 81)):
        tone(s, 0.06 * i, 0.85, note(m), vol=0.55, decay=4.5, partials=BELL)
    write('gate', s, 0.6)
    s = blank(0.6); tone(s, 0, 0.5, 120, 40, 1.3, decay=8, partials=SOFT); noise(s, 0, 0.35, 1.7, 0.4, 0.05, decay=11, seed=6); tone(s, 0, 0.2, 233, 90, 0.5, decay=14, partials=SAW); write('hit', s, 0.9)
    s = blank(0.9)
    for i in range(2):
        tone(s, 0.4 * i, 0.32, 392, 370, 0.8, decay=5, partials=SAW)
    write('last', s, 0.6)
    # the decoy's two-tone call
    s = blank(0.8)
    for i, f in enumerate((988, 740, 988, 740)):
        tone(s, 0.16 * i, 0.17, f, vol=0.6 - 0.1 * i, decay=7, partials=SOFT)
    write('decoy', s, 0.55)
    s = blank(1.3); tone(s, 0, 1.2, 520, 130, 0.8, attack=0.02, decay=2.2, partials=SOFT); tone(s, 0, 1.2, 524, 131, 0.6, attack=0.02, decay=2.2, partials=SOFT); write('focus', s, 0.6)
    s = blank(0.7); tone(s, 0, 0.3, note(86), vol=0.5, decay=9, partials=BELL); tone(s, 0.1, 0.5, note(93), vol=0.5, decay=8, partials=BELL); write('charge', s, 0.45)
    s = blank(0.16); tone(s, 0, 0.14, 196, 175, 0.8, decay=16, partials=SOFT); write('nope', s, 0.5)
    s = blank(0.45); thump(s, 0, 1.0); write('beat', s, 0.7)
    s = blank(1.3); thump(s, 0, 1.0); thump(s, 0.9, 1.0); write('beats', s, 0.8)
    # the way in: a long fall; the way out: a long rise
    s = blank(3.4); tone(s, 0, 3.2, 880, 55, 0.7, attack=0.1, decay=0.5, partials=SOFT, vib=0.004); tone(s, 0, 3.2, 1320, 82, 0.4, attack=0.1, decay=0.6, partials=SOFT); noise(s, 0, 3.2, 1.6, 0.4, 0.02, decay=0.5, attack=0.8, seed=7); write('shrink', s, 0.75)
    s = blank(2.4); tone(s, 0, 2.2, 55, 660, 0.7, attack=0.2, decay=0.5, partials=SOFT, vib=0.004); noise(s, 0, 2.2, 1.6, 0.02, 0.4, decay=0.5, attack=0.8, seed=8); write('grow', s, 0.75)
    # Kite is found: its theme, once
    s = blank(4.0)
    for at, m, n in KITE:
        tone(s, 0.34 * at, 0.34 * n + 0.5, note(m), vol=0.6, attack=0.01, decay=2.2, partials=BELL)
    for m in (50, 57, 62):
        tone(s, 0, 3.6, note(m), vol=0.28, attack=0.3, decay=0.5, partials=SOFT)
    write('kite', s, 0.75)
    s = blank(1.0)
    for i in range(3):
        tone(s, 0.3 * i, 0.2, 587, 587, 0.7, decay=8, partials=SAW[:3])
    write('alarm', s, 0.5)
    for name, notes in (('clear', (62, 69, 74)), ('gold', (62, 69, 74, 78, 81))):
        s = blank(1.8)
        for i, m in enumerate(notes):
            tone(s, 0.10 * i, 1.3, note(m), vol=0.55, decay=2.6, partials=BELL)
        write(name, s, 0.7)
    s = blank(1.5)
    for i, m in enumerate((62, 60, 57, 50)):
        tone(s, 0.2 * i, 0.8, note(m), note(m) * 0.98, 0.7, decay=3.5, partials=SOFT)
    write('lose', s, 0.65)
    s = blank(3.4)
    for i, m in enumerate((74, 78, 81, 86, 90, 93)):
        tone(s, 0.13 * i, 2.2, note(m), vol=0.5, decay=1.8, partials=BELL)
    for m in (50, 57, 62, 66):
        tone(s, 0.78, 2.5, note(m), vol=0.42, attack=0.04, decay=1.2, partials=SOFT)
    write('win', s, 0.8)
    s = blank(0.2); tone(s, 0, 0.08, 880, vol=0.6, decay=30); tone(s, 0.08, 0.1, 660, vol=0.6, decay=30); write('pause', s, 0.45)


def music():
    """eight bars, a bar as long as a beat of the vessel's heart (2 pi / 3.5 s): 14.4 s; what
    rings past the end rings on at the start"""
    beat, bars = 6.283185307 / 3.5 / 4, 8
    chords = [(50, (57, 62, 65)), (46, (58, 62, 65)), (53, (57, 60, 65)), (48, (55, 60, 64)),
              (50, (57, 62, 65)), (46, (58, 62, 65)), (43, (58, 62, 67)), (45, (57, 61, 64))]
    pad, pulse, run, kite = (blank(beat * 4 * bars) for _ in range(4))
    for b, (root, chord) in enumerate(chords):
        t0 = b * 4 * beat
        # 1: a wide chord, a deep note under it
        for m in chord:
            tone(pad, t0, 4 * beat + 0.8, note(m), vol=0.22, attack=0.5, decay=0.45, partials=SOFT, wrap=True, vib=0.003)
            tone(pad, t0, 4 * beat + 0.8, note(m) * 1.004, vol=0.16, attack=0.6, decay=0.45, partials=SOFT, wrap=True)
        tone(pad, t0, 3.6 * beat, note(root - 12), vol=0.6, attack=0.05, decay=1.0, partials=SOFT, wrap=True)
        # 2: a pulse, and brushes
        for i in range(8):
            tone(pulse, t0 + i * beat / 2, 0.3, note(root + (12 if i % 4 == 3 else 0)), vol=0.55 if i % 2 else 0.75, decay=9, partials=SAW[:3], wrap=True)
        for i in (0, 2):
            tone(pulse, t0 + i * beat, 0.24, 110, 44, 0.9, decay=13, wrap=True)
        for i in range(8):
            noise(pulse, t0 + i * beat / 2, 0.09, 0.30 if i % 2 else 0.14, 0.4, decay=45, seed=30 + i % 4, wrap=True, high=True)
        # 3: broken chords, high
        steps = [chord[0], chord[1], chord[2], chord[1] + 12, chord[2], chord[1]]
        for i in range(12):
            tone(run, t0 + i * beat / 3, 0.4, note(steps[i % 6] + 12), vol=0.35 if i % 3 else 0.6, decay=8, partials=BELL, wrap=True)
    # 4: Kite's theme, twice, with another end
    for at, m, n in KITE + [(8, 77, 1), (9, 81, 1), (10, 84, 2), (12, 82, 1), (13, 79, 1), (14, 76, 2)] \
            + [(16 + a, m, n) for a, m, n in KITE] + [(24, 79, 1), (25, 82, 1), (26, 86, 2), (28, 85, 2), (30, 81, 2)]:
        tone(kite, at * beat, n * beat + 0.4, note(m), vol=0.7, attack=0.02, decay=1.5, partials=SOFT, wrap=True, vib=0.004)
        tone(kite, at * beat, n * beat + 0.2, note(m + 12), vol=0.16, attack=0.02, decay=2.5, partials=SOFT, wrap=True)
    # (together they stay under the top)
    for i, (data, peak) in enumerate(((pad, 0.32), (pulse, 0.24), (run, 0.14), (kite, 0.24))):
        write('music%d' % (i + 1), data, peak)


if __name__ == '__main__':
    effects()
    music()
